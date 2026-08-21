import MetalKit

/// The synchronous path from "session starting" to "particles rendering".
///
/// The normal SwiftUI route — observable change, body re-evaluation,
/// `updateNSView`, unpause, next display tick, `nextDrawable` — crosses a
/// transaction commit and a drawable acquisition before the first mote shows,
/// and either hop can land on a busy frame (drawable acquisition alone spikes
/// to 8–16ms+ after the pool went cold). The controller instead calls this
/// bridge in the same runloop turn it starts or ends the voice visual: state
/// lands on the renderer immediately and a first frame is drawn on the spot.
@MainActor
final class ParticleSessionBridge {
  static let shared = ParticleSessionBridge()

  fileprivate weak var view: MTKView?
  fileprivate weak var renderer: ParticleRenderer?

  fileprivate init() {}

  /// Called by the representable when its view enters the hierarchy.
  func register(view: MTKView, renderer: ParticleRenderer) {
    self.view = view
    self.renderer = renderer
  }

  /// Called by the representable when its view leaves the hierarchy. A stale
  /// registration is otherwise harmless — both references are weak — but
  /// clearing it keeps `sessionDidStart` from drawing into an orphaned view.
  func unregister(view: MTKView) {
    guard self.view === view else { return }
    self.view = nil
    self.renderer = nil
  }

  func sessionDidStart(epoch: Int) {
    guard let renderer else { return }
    renderer.isListening = true
    renderer.resetSweepIfNeeded(epoch)
    resumeRendering()
  }

  func sessionDidEnd() {
    renderer?.isListening = false
    // The drain must play even though listening just stopped.
    resumeRendering()
  }

  /// Unpauses only — never draws synchronously. `MTKView.draw()` acquires a
  /// drawable on the main thread, and that acquisition can block for many
  /// milliseconds (documented spikes when the pool went cold), freezing the
  /// whole reveal with it. Unpausing hands the next frame to the display
  /// link instead: on screen within one vsync, main thread never blocks.
  private func resumeRendering() {
    if let view, view.isPaused {
      view.isPaused = false
    }
  }
}
