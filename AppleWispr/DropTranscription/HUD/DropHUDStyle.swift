import SwiftUI

/// The measurements and colours every Drop Transcription surface draws from,
/// derived once from the session settings so the four state views take one
/// value instead of reaching into preferences apiece.
struct DropHUDStyle {
  let metrics: HUDMetrics
  /// The accent for glyphs, the peek bar, and the notice.
  ///
  /// The drop surfaces speak the voice visual's colour: Edge Glow lends its
  /// palette — the same hue the status ghost takes during a glow session, so
  /// one palette means one colour everywhere — and every other visual keeps
  /// the AppleWispr blue. Settings chrome is unaffected either way; the palette
  /// colours the HUD, never the app (CONTEXT.md).
  let accent: Color
  /// The receptive edge gets the palette's whole gradient rather than one hue
  /// of it: it is the one element long enough to show a palette off.
  let accentStroke: AnyShapeStyle

  var scale: CGFloat { metrics.scale }

  init(settings: DictationSessionSettings) {
    metrics = settings.hudMetrics
    accent = Color(nsColor: settings.dropAccent)
    accentStroke = settings.voiceVisual == .glow
      ? settings.glowPalette.stroke
      : AnyShapeStyle(SettingsTheme.accent)
  }

  /// The corner every inner panel shares — the well, the card.
  /// Concentric with the outer HUD surface (20*scale): inner = outer − 6*scale
  /// so the two radii share a centre and the 6 pt inset stays optically even.
  /// On macOS 26 where ConcentricRectangle / NSView.cornerConfiguration
  /// .containerConcentric is available, prefer that API; until then compute.
  var innerRadius: CGFloat {
    // Outer is HUDMetrics.bottomCornerRadius (20*scale). Subtract the inset
    // that the card's horizontal padding creates (≈6 pt at 1×) to keep
    // outer and inner arcs concentric.
    max(0, metrics.bottomCornerRadius - 6 * scale)
  }

  /// The transcript's icon. `text.document` over `doc.text`: same idea drawn
  /// with the current SF Symbols line weight, and it reads as a page of words
  /// rather than as a generic document at 20 points.
  nonisolated static let transcriptSymbol = "text.document"
}
