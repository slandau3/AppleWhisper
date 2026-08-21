import SwiftUI

/// The top-lit rim and glass tint every HUD layer shares.
///
/// Glass reads as glass because of its edges, not its fill: a bright edge at
/// the top falling to almost nothing at the bottom is what says "curved
/// surface" where a uniform hairline says "outline". The dictation shell and
/// the drop surfaces both draw against the same housing, so they share one
/// recipe here rather than drifting apart.
enum HUDGlassEdge {
  /// How dark the housing glass is tinted. Heavy enough that white text keeps
  /// its contrast on any wallpaper; light enough that `glassEffect`'s
  /// refraction and highlight survive. Stacked tints were what flattened the
  /// old look — a 0.72 fill under a 0.72 tint is a black slab with extra steps.
  static let fillOpacity = 0.55
  static let tintOpacity = 0.3

  /// The rim stroke: brightest at the top edge, nearly gone by the bottom.
  static func rim(increasedContrast: Bool = false) -> LinearGradient {
    LinearGradient(
      colors: [
        .white.opacity(increasedContrast ? 0.42 : 0.28),
        .white.opacity(increasedContrast ? 0.08 : 0.04)
      ],
      startPoint: .top,
      endPoint: .bottom
    )
  }

  static var lineWidth: CGFloat { 0.8 }
}
