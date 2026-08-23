import MetalKit
import SwiftUI

/// The Edge Glow particle cloud: silver motes chasing the beam's sweeping
/// origin while listening, rendered by a Metal compute pipeline
/// (ParticleCloud.metal) into a transparent MTKView.
///
/// Division of labor: this view pushes *discrete* session state (listening,
/// microphone-alive, palette, session epoch) into the renderer, and the
/// renderer owns both clocks — the sweep origin and the session ramp — so
/// entry and drain are computed per frame in `draw()` rather than animated
/// through SwiftUI. That removes the old failure mode where particles waited
/// on a keyframe chain while the black surface was already up, and it keeps
/// per-frame work out of SwiftUI entirely.
///
/// A dead microphone zeroes the ramp instantly: only the static amber outline
/// may remain (CONTEXT.md: dead microphone ≠ silence).
struct HUDParticleCloudView: View {
  let content: DictationHUDContent
  let settings: DictationSessionSettings
  let cornerRadius: CGFloat
  let topFilletRadius: CGFloat

  var body: some View {
    ParticleCloudSurface(
      isListening: content.showsVoiceVisual,
      isAudioAlive: content.isAudioAlive,
      isPostProcessing: content.isPostProcessing,
      palette: settings.glowPalette,
      sessionEpoch: content.sessionEpoch,
      cornerRadius: cornerRadius,
      topFilletRadius: topFilletRadius
    )
    .allowsHitTesting(false)
    .accessibilityHidden(true)
  }
}

/// Hosts the MTKView. Constructed inside a @Sendable animator closure, so its
/// init is explicitly nonisolated; the representable callbacks stay on the
/// main actor per the protocol.
private struct ParticleCloudSurface: NSViewRepresentable {
  let isListening: Bool
  let isAudioAlive: Bool
  let isPostProcessing: Bool
  let palette: HUDGlowPalette
  let sessionEpoch: Int
  let cornerRadius: CGFloat
  let topFilletRadius: CGFloat

  func makeCoordinator() -> ParticleRenderer {
    ParticleRenderer()
  }

  func makeNSView(context: Context) -> MTKView {
    let view = MTKView(frame: .zero, device: context.coordinator.device)
    view.delegate = context.coordinator
    // The compute pipeline writes straight into the drawable.
    view.framebufferOnly = false
    view.colorPixelFormat = .bgra8Unorm
    // macOS: transparency lives on the backing CAMetalLayer (there is no
    // NSView.backgroundColor to clear); the clear happens in our own render
    // pass, so the view's clearColor is never read.
    view.layer?.isOpaque = false
    view.preferredFramesPerSecond = 60
    view.enableSetNeedsDisplay = false
    ParticleSessionBridge.shared.register(view: view, renderer: context.coordinator)
    push(to: view, coordinator: context.coordinator)
    return view
  }

  static func dismantleNSView(_ view: MTKView, coordinator: ParticleRenderer) {
    ParticleSessionBridge.shared.unregister(view: view)
  }

  func updateNSView(_ view: MTKView, context: Context) {
    push(to: view, coordinator: context.coordinator)
  }

  /// Discrete state only — never per-frame animation values. Unpausing here
  /// is synchronous with the state change, so the next display tick is
  /// already rendering the entry ramp; there is no animation chain to wait
  /// behind.
  private func push(to view: MTKView, coordinator: ParticleRenderer) {
    coordinator.isListening = isListening
    coordinator.isAudioAlive = isAudioAlive
    coordinator.isPostProcessing = isPostProcessing
    coordinator.cornerRadius = cornerRadius
    coordinator.topFilletRadius = topFilletRadius
    coordinator.resetSweepIfNeeded(sessionEpoch)
    coordinator.applyPalette(palette)
    if view.isPaused {
      view.isPaused = false
    }
  }
}

/// Owns the Metal state and drives one pass per frame: clear the drawable via
/// our own render pass, then move and draw every particle. MTKViewDelegate is
/// main-actor-isolated in the macOS 26 SDK, so the renderer lives there too.
@MainActor
final class ParticleRenderer: NSObject {
  /// Mirrors `Particle` in ParticleCloud.metal member-for-member;
  /// HUDParticleLayoutTests pins the layout.
  struct Particle {
    var color: SIMD4<Float>
    var radius: Float
    var lifespan: Float
    var position: SIMD2<Float>
    var velocity: SIMD2<Float>
  }

  /// Mirrors `ParticleCloudInfo` in ParticleCloud.metal.
  struct CloudInfo {
    var center: SIMD2<Float>
    var progress: Float
    /// 0 = chase the sweep origin (listening), 1 = march left to right
    /// together (post-processing).
    var mode: Float
  }

  nonisolated static let particleCount = 32

  var isListening = false
  var isAudioAlive = true
  var isPostProcessing = false
  var cornerRadius: CGFloat = 0
  var topFilletRadius: CGFloat = 0
  private var appliedPalette = HUDGlowPalette.spectrum
  private var sweepStart = Date()
  private var renderedSessionEpoch: Int?
  /// When the active/inactive boundary was last crossed; the ramp is pure
  /// elapsed time from here, so no animation framework is involved.
  private var activityChangedAt = Date.distantPast
  private var lastKnownActivity: Bool?

  let device: MTLDevice?
  private let pipeline: Pipeline?

  private struct Pipeline {
    let commandQueue: MTLCommandQueue
    let drawState: MTLComputePipelineState
    let particleBuffer: MTLBuffer
  }

  /// Built once for the process rather than per renderer. Compiling the compute
  /// kernel costs real milliseconds, and it used to land on the first frame of
  /// a session — every session, since the renderer is remade each time the
  /// visual appears. Only one HUD exists at a time, so one particle buffer is
  /// enough.
  private static let sharedDevice = MTLCreateSystemDefaultDevice()
  private static let sharedPipeline: Pipeline? = sharedDevice.flatMap { makePipeline(device: $0) }

  /// Touches the shared pipeline so the kernels compile before a session wants
  /// them.
  static func warmUp() {
    _ = sharedPipeline
  }

  override init() {
    device = Self.sharedDevice
    pipeline = Self.sharedPipeline
    super.init()
  }

  /// Fail soft: a missing pipeline draws nothing instead of crashing a
  /// menu-bar app over a decorative effect.
  nonisolated private static func makePipeline(device: MTLDevice) -> Pipeline? {
    guard
      let commandQueue = device.makeCommandQueue(),
      let library = try? device.makeDefaultLibrary(bundle: .main),
      let drawFunction = library.makeFunction(name: "drawParticles"),
      let drawState = try? device.makeComputePipelineState(function: drawFunction)
    else {
      return nil
    }

    // Zeroed positions make the kernel's respawn branch scatter the
    // cloud on its first frame.
    let colors = HUDGlowPalette.spectrum.particleColors
    let particles = (0..<particleCount).map { index in
      Particle(
        color: colors[index % colors.count],
        radius: Float.random(in: 3..<12),
        lifespan: 0,
        position: .zero,
        velocity: SIMD2(Float.random(in: 2..<4), Float.random(in: 2..<4))
      )
    }
    guard let particleBuffer = device.makeBuffer(
      bytes: particles,
      length: MemoryLayout<Particle>.stride * particleCount
    ) else {
      return nil
    }

    return Pipeline(
      commandQueue: commandQueue,
      drawState: drawState,
      particleBuffer: particleBuffer
    )
  }

  func resetSweepIfNeeded(_ sessionEpoch: Int) {
    guard renderedSessionEpoch != sessionEpoch else { return }
    renderedSessionEpoch = sessionEpoch
    sweepStart = .now
  }

  /// Recolors the live buffer when the palette pick changes.
  func applyPalette(_ palette: HUDGlowPalette) {
    guard palette != appliedPalette, let pipeline else { return }
    appliedPalette = palette

    let colors = palette.particleColors
    let particles = pipeline.particleBuffer.contents()
      .bindMemory(to: Particle.self, capacity: Self.particleCount)
    for index in 0..<Self.particleCount {
      particles[index].color = colors[index % colors.count]
    }
  }

  /// The session ramp, from the renderer's own clock: effectively instant on
  /// entry (the black surface must never beat the effect), quick on drain.
  private func currentProgress(at now: Date) -> Float {
    let active = isListening && isAudioAlive
    if active != lastKnownActivity {
      lastKnownActivity = active
      activityChangedAt = now
    }
    if active {
      let elapsed = now.timeIntervalSince(activityChangedAt)
      return Float(min(elapsed / HUDEdgeGlowView.entryDuration, 1))
    }
    let elapsed = now.timeIntervalSince(activityChangedAt)
    return Float(max(1 - elapsed / HUDEdgeGlowView.drainDuration, 0))
  }
}

extension ParticleRenderer: MTKViewDelegate {
  func draw(in view: MTKView) {
    guard
      let pipeline,
      let drawable = view.currentDrawable,
      let commandBuffer = pipeline.commandQueue.makeCommandBuffer()
    else {
      return
    }

    let now = Date.now
    let progress = currentProgress(at: now)

    // Fully idle: present one cleared frame per tick and move on. Pausing is
    // NOT decided here — the loop tracks panel visibility instead, so a new
    // session never has to resume a sleeping loop mid-reveal.
    if progress <= 0, !isListening {
      if let clearEncoder = makeClearEncoder(commandBuffer: commandBuffer, drawable: drawable) {
        clearEncoder.endEncoding()
        commandBuffer.present(drawable)
        commandBuffer.commit()
      }
      return
    }

    guard let clearEncoder = makeClearEncoder(commandBuffer: commandBuffer, drawable: drawable) else {
      return
    }
    clearEncoder.endEncoding()
    encodeParticlePass(
      encoder: commandBuffer.makeComputeCommandEncoder(),
      drawable: drawable,
      size: view.bounds.size,
      now: now
    )
    commandBuffer.present(drawable)
    commandBuffer.commit()
  }

  /// One compute pass: the sweeping origin for this instant, then all 32
  /// particles moved and drawn against it.
  private func encodeParticlePass(
    encoder: MTLComputeCommandEncoder?,
    drawable: CAMetalDrawable,
    size: CGSize,
    now: Date
  ) {
    guard let encoder, let pipeline else { return }
    encoder.setTexture(drawable.texture, index: 0)
    encoder.setComputePipelineState(pipeline.drawState)

    let target = HUDGlowSilhouetteShape.point(
      atArcFraction: HUDEdgeGlowView.sweepFraction(
        at: now.timeIntervalSince(sweepStart)
      ),
      cornerRadius: cornerRadius,
      topFilletRadius: topFilletRadius,
      inset: 0,
      in: size
    )
    var info = CloudInfo(
      center: SIMD2(
        Float(target.x / max(size.width, 1)),
        Float(target.y / max(size.height, 1))
      ),
      progress: currentProgress(at: now),
      mode: isPostProcessing ? 1 : 0
    )
    encoder.setBuffer(pipeline.particleBuffer, offset: 0, index: 0)
    encoder.setBytes(&info, length: MemoryLayout<CloudInfo>.stride, index: 1)
    encoder.dispatchThreads(
      MTLSize(width: Self.particleCount, height: 1, depth: 1),
      threadsPerThreadgroup: MTLSize(
        width: pipeline.drawState.threadExecutionWidth,
        height: 1,
        depth: 1
      )
    )
    encoder.endEncoding()
  }

  /// Our own render pass with an explicit load-action clear. Deliberately not
  /// `view.currentRenderPassDescriptor`: that accessor can block on the window
  /// server while SwiftUI holds the main thread in layout, which reads as
  /// occasional stutter exactly like the one being fixed here.
  private func makeClearEncoder(
    commandBuffer: MTLCommandBuffer,
    drawable: CAMetalDrawable
  ) -> MTLRenderCommandEncoder? {
    let pass = MTLRenderPassDescriptor()
    pass.colorAttachments[0].texture = drawable.texture
    pass.colorAttachments[0].loadAction = .clear
    pass.colorAttachments[0].storeAction = .store
    pass.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
    return commandBuffer.makeRenderCommandEncoder(descriptor: pass)
  }

  func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}
}

#Preview("Particle cloud · session cycle") {
  HUDShellPreviewHarness(visual: .glow, simulatesSessionCycle: true)
}
