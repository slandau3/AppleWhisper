import SwiftUI

/// The HUD's black shape and its reveal, shared by every surface that descends
/// from the notch: the dictation shell, the Drop Transcription target, and the
/// finished transcript card.
///
/// This exists so the rules that break on real hardware live in one file.
/// Bounce is expressed only in top-anchored scale, never in position, because a
/// position overshoot lifts the shape off the screen edge and opens a visible
/// gap. Fillets exist only where there is a physical housing to flare into. The
/// host window never resizes, so the shape top-aligns inside whatever frame it
/// is handed.
struct HUDSurface<Content: View, Overlays: View>: View {
  /// With Reduce Motion every style collapses to a quiet fade.
  static var reducedMotionFade: Animation { .easeOut(duration: 0.12) }

  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
  @Environment(\.colorSchemeContrast) private var contrast

  let screen: HUDScreenSnapshot
  let metrics: HUDMetrics
  let revealStyle: HUDRevealStyle
  let isRevealed: Bool
  let size: CGSize
  /// Bumped to fire the one-shot ripple across the housing; ignored when the
  /// ripple is disabled.
  var rippleTrigger: Int = 0
  var rippleEnabled: Bool = false
  /// Grows the shape out of the housing instead of moving a full-size shape
  /// into place, and overrides `revealStyle` entirely where it is on.
  ///
  /// This is how Drop Transcription opens and closes, after NotchDrop: closed,
  /// the black really is the size of the housing; open, it is the full shape;
  /// and a spring with overshoot carries it between the two. It belongs to the
  /// drop surfaces alone — dictation is a status surface, not a target, and
  /// keeps the reveal styles the user picks between.
  var growsFromHousing: Bool = false
  /// Clips the content to the shape.
  ///
  /// Off by default: the dictation visuals bloom past the silhouette on
  /// purpose. The Drop Transcription surfaces want the opposite — their well
  /// and its border are laid out against a width that is still animating, and
  /// without this they can be drawn outside the black for a frame or two,
  /// which reads as a glitch on a shape whose whole job is to look like
  /// hardware.
  var clipsContent: Bool = false
  @ViewBuilder let content: Content
  @ViewBuilder let overlays: Overlays

  private var filletSize: CGFloat {
    HUDNotchGeometry.filletSize(for: screen)
  }

  private var housingShape: UnevenRoundedRectangle {
    UnevenRoundedRectangle(
      bottomLeadingRadius: cornerRadius,
      bottomTrailingRadius: cornerRadius,
      style: .continuous
    )
  }

  /// Collapsed into the housing, the corners are nearly square; open, the
  /// silhouette takes the same radius every layer drawn against it uses
  /// (`HUDMetrics.surfaceCornerRadius`), so no content can poke past the
  /// shape at any HUD size.
  private var cornerRadius: CGFloat {
    metrics.surfaceCornerRadius(isCollapsedIntoHousing: isCollapsedIntoHousing)
  }

  private var isCollapsedIntoHousing: Bool {
    growsFromHousing && !isRevealed
  }

  private var renderedSize: CGSize {
    isCollapsedIntoHousing ? HUDNotchGeometry.closedSize(for: screen) : size
  }

  /// Growing from the housing, the content exists only while the shape is open
  /// and flies in from behind it, which is NotchDrop's transition exactly.
  @ViewBuilder
  private var contentLayer: some View {
    if growsFromHousing {
      Group {
        if isRevealed { content }
      }
      .transition(
        .scale
          .combined(with: .opacity)
          .combined(with: .offset(y: -size.height / 2))
      )
    } else {
      content
    }
  }

  /// Whether the shape hugs a physical notch. When false the HUD is a
  /// floating bottom pill (no housing to flare into, no top-edge gap risk).
  private var isTopAnchored: Bool {
    HUDNotchGeometry.hasMeasuredNotch(for: screen)
  }

  var body: some View {
    // Anchor and alignment flip for the non-notch fallback so the pill sits
    // at the bottom of its window (HUDNotchGeometry.windowFrame bottom-pins
    // the window to visibleFrame) rather than hugging the top edge where no
    // housing exists.
    let anchor: UnitPoint = isTopAnchored ? .top : .bottom
    let innerAlignment: Alignment = isTopAnchored ? .top : .bottom
    let outerAlignment: Alignment = isTopAnchored ? .top : .bottom
    contentLayer
      .frame(width: renderedSize.width)
      .frame(minHeight: renderedSize.height, alignment: innerAlignment)
      .clipShape(clipsContent ? AnyShape(housingShape) : AnyShape(Rectangle()))
      .background { housingLayer }
      .overlay { overlays }
      // Fillets are already part of housingLayer when grouped; keep separate
      // overlays only for the non-grouped fallback (reduceTransparency or no notch).
      .overlay(alignment: isTopAnchored ? .topLeading : .bottomLeading) {
        if shouldUseSeparateFillets { fillet(.leading) }
      }
      .overlay(alignment: isTopAnchored ? .topTrailing : .bottomTrailing) {
        if shouldUseSeparateFillets { fillet(.trailing) }
      }
      .opacity(revealOpacity)
      .scaleEffect(x: revealScale.x, y: revealScale.y, anchor: anchor)
      .offset(y: revealOffset)
      .animation(revealAnimation, value: isRevealed)
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: outerAlignment)
  }

  /// Growing from the housing never parks: there is no transform to hide the
  /// shape with, because the shape itself is the animation.
  private var isParked: Bool {
    !isRevealed && !reduceMotion && !growsFromHousing
  }

  /// Where position moves at all, hidden means at or above the window's top
  /// edge — never below — so no style can open a gap against the screen edge.
  /// For the non-notch bottom pill the direction flips: the hidden shape sits
  /// below the visibleFrame so no gap opens against the bottom edge either.
  private var revealOffset: CGFloat {
    guard isParked else { return 0 }
    if !isTopAnchored {
      switch revealStyle {
      case .slide: return size.height + 20
      case .unfurl, .bloom: return 0
      case .drift: return 14
      }
    }
    switch revealStyle {
    case .slide: return -(size.height + 20)
    case .unfurl, .bloom: return 0
    case .drift: return -14
    }
  }

  private var revealScale: (x: CGFloat, y: CGFloat) {
    guard isParked else { return (1, 1) }
    switch revealStyle {
    case .slide, .drift: return (1, 1)
    case .unfurl: return (1, 0.001)
    case .bloom: return (0.55, 0.55)
    }
  }

  private var revealOpacity: Double {
    if reduceMotion {
      return isRevealed ? 1 : 0
    }
    // Growing from the housing never fades: the shape is always there, it is
    // just the size of the housing when closed, which is what makes it read as
    // the notch itself.
    if growsFromHousing { return 1 }
    switch revealStyle {
    case .slide, .unfurl: return 1
    case .bloom, .drift: return isRevealed ? 1 : 0
    }
  }

  /// Bounce lives only in top-anchored scale (unfurl, bloom) or in the shape's
  /// own size (growing from the housing); the styles that move position (slide,
  /// drift) stay bounce-free, because a position overshoot would detach the
  /// shape from the screen edge.
  private var revealAnimation: Animation {
    if reduceMotion {
      return Self.reducedMotionFade
    }
    // NotchDrop's spring, verbatim, in both directions — it is symmetric there.
    if growsFromHousing {
      return .interactiveSpring(duration: 0.5, extraBounce: 0.25, blendDuration: 0.125)
    }
    if isRevealed {
      switch revealStyle {
      case .slide: return .spring(duration: 0.4, bounce: 0)
      case .unfurl: return .spring(duration: 0.45, bounce: 0.3)
      case .bloom: return .spring(duration: 0.4, bounce: 0.25)
      case .drift: return .easeOut(duration: 0.24)
      }
    }
    switch revealStyle {
    case .slide, .unfurl, .bloom: return .spring(duration: 0.28, bounce: 0)
    case .drift: return .easeIn(duration: 0.18)
    }
  }

  /// The Tahoe glass fill, shared by the housing and the fillets so the flare
  /// can never read as a solid patch against a translucent shape.
  ///
  /// Decision (liquid-glass.md): solid black would be more faithful to the
  /// physical notch hardware — the camera housing is opaque. We intentionally
  /// keep the translucent Tahoe glass (`0.72 + .ultraThinMaterial`) because the
  /// HUD is a functional layer that benefits from showing a hint of wallpaper
  /// behind it (liquid-glass.md: glass brings focus to underlying content).
  /// The translucency is restrained (72 %) so it still reads as hardware at a
  /// glance, and it falls back to opaque black when Reduce Transparency is on,
  /// per Visual refresh guidance. If a future review decides the island must
  /// match hardware exactly, replace the `else` branch with `Color.black`.
  ///
  /// On macOS 26 the same tint is available as a true Liquid Glass effect
  /// (`glassEffect(.regular.tint(...))`) grouped in a `GlassEffectContainer`.
  /// That container is used for housing + fillets so their glass blends
  /// (liquid-glass.md § Combine multiple views — always use a container for
  /// multiple glass shapes to get correct blending/morphing and performance).
  private var housingFill: some View {
    Group {
      if reduceTransparency {
        Color.black
      } else {
        Color.black.opacity(0.72)
          .background(.ultraThinMaterial)
      }
    }
  }

  /// Whether separate fillet overlays are needed. When the glass container is
  /// active the fillets are drawn inside the same `GlassEffectContainer` as the
  /// housing so they blend (and share the same `glassEffect` when enabled);
  /// otherwise they are added as outside overlays.
  private var shouldUseSeparateFillets: Bool {
    // Grouped path draws fillets inside housingLayer; avoid double-drawing.
    if #available(macOS 26.0, *), !reduceTransparency, isTopAnchored, filletSize > 0 {
      return false
    }
    return true
  }

  /// Housing + fillets grouped so a single `GlassEffectContainer` can blend
  /// their glass (macOS 26) or shared material. Keeps housing and flare as one
  /// visual unit — otherwise the flare reads as a solid patch against a
  /// translucent shape.
  @ViewBuilder
  private var housingLayer: some View {
    if #available(macOS 26.0, *), !reduceTransparency, isTopAnchored, filletSize > 0 {
      // macOS 26 liquid-glass path: housing and both fillets share one
      // GlassEffectContainer so their tinted glass refracts as a single unit.
      // Spacing 0 makes the flare fuse to the housing at rest per
      // liquid-glass.md § Combine multiple views (container required for
      // correct blending/morphing and performance). The three shapes are placed
      // side-by-side: [fillet][housing][fillet] so the flare sits directly
      // beside the housing where hardware meets bezel.
      GlassEffectContainer(spacing: 0) {
        HStack(alignment: .top, spacing: 0) {
          NotchFilletShape(side: .leading)
            .fill(Color.black.opacity(0.72))
            .glassEffect(.regular.tint(.black.opacity(0.72)), in: NotchFilletShape(side: .leading))
            .frame(width: filletSize, height: filletSize)

          housingShape
            .fill(Color.black.opacity(0.72))
            .glassEffect(.regular.tint(.black.opacity(0.72)), in: housingShape)
            .frame(width: renderedSize.width, height: renderedSize.height)
            .overlay {
              housingShape.stroke(
                Color.white.opacity(contrast == .increased ? 0.18 : 0.12),
                lineWidth: 0.5
              )
            }
            .shadow(color: .black.opacity(0.35), radius: 11 * metrics.scale, y: 4 * metrics.scale)
            .keyframeAnimator(
              initialValue: 0.0,
              trigger: rippleTrigger
            ) { view, elapsed in
              view.modifier(
                HUDRippleModifier(
                  origin: CGPoint(
                    x: size.width / 2,
                    y: HUDNotchGeometry.closedSize(for: screen).height
                  ),
                  elapsedTime: elapsed,
                  isEnabled: !reduceMotion && rippleEnabled
                )
              )
            } keyframes: { _ in
              MoveKeyframe(0.0)
              LinearKeyframe(HUDRippleModifier.duration, duration: HUDRippleModifier.duration)
            }

          NotchFilletShape(side: .trailing)
            .fill(Color.black.opacity(0.72))
            .glassEffect(.regular.tint(.black.opacity(0.72)), in: NotchFilletShape(side: .trailing))
            .frame(width: filletSize, height: filletSize)
        }
      }
    } else {
      housing
    }
  }

  /// The ripple sits between the clip and the shadow: it displaces the
  /// housing's pixels, and the shadow outside the effect stays still instead of
  /// shimmering with the wave.
  private var housing: some View {
    // Plain values for the @Sendable keyframeAnimator content closure.
    let rippleOrigin = CGPoint(
      x: size.width / 2,
      y: HUDNotchGeometry.closedSize(for: screen).height
    )
    let ripplePlays = !reduceMotion && rippleEnabled
    return housingFill
      .clipShape(housingShape)
      .overlay {
        if !reduceTransparency {
          housingShape.stroke(
            Color.white.opacity(contrast == .increased ? 0.18 : 0.12),
            lineWidth: 0.5
          )
        } else if contrast == .increased {
          // High-contrast fallback still needs a visible edge when material is gone
          housingShape.stroke(Color.white.opacity(0.14), lineWidth: 0.5)
        }
      }
      .keyframeAnimator(
        initialValue: 0.0,
        trigger: rippleTrigger
      ) { view, elapsed in
        view.modifier(
          HUDRippleModifier(
            origin: rippleOrigin,
            elapsedTime: elapsed,
            isEnabled: ripplePlays
          )
        )
      } keyframes: { _ in
        MoveKeyframe(0.0)
        LinearKeyframe(
          HUDRippleModifier.duration,
          duration: HUDRippleModifier.duration
        )
      }
      .shadow(color: .black.opacity(0.35), radius: 11 * metrics.scale, y: 4 * metrics.scale)
  }

  /// Sits alongside the body rather than inside it. Absent on a display with no
  /// notch: the flare exists to meet a housing (ADR-0001).
  @ViewBuilder
  private func fillet(_ side: HorizontalEdge) -> some View {
    if filletSize > 0 {
      housingFill
        .frame(width: filletSize, height: filletSize)
        .clipShape(NotchFilletShape(side: side))
        .offset(x: side == .leading ? -filletSize : filletSize)
    }
  }
}

extension HUDSurface where Overlays == EmptyView {
  init(
    screen: HUDScreenSnapshot,
    metrics: HUDMetrics,
    revealStyle: HUDRevealStyle,
    isRevealed: Bool,
    size: CGSize,
    growsFromHousing: Bool = false,
    clipsContent: Bool = false,
    @ViewBuilder content: () -> Content
  ) {
    self.init(
      screen: screen,
      metrics: metrics,
      revealStyle: revealStyle,
      isRevealed: isRevealed,
      size: size,
      growsFromHousing: growsFromHousing,
      clipsContent: clipsContent,
      content: content,
      overlays: { EmptyView() }
    )
  }
}
