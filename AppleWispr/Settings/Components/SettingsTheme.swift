import AppKit
import SwiftUI

/// The Settings surface's dark palette — the design tokens every Settings
/// component and the Insights section draw from. The accent is AppleWispr blue
/// (CONTEXT.md: Settings navigation uses a fixed accent; Glow palettes never
/// recolor the shell).
enum SettingsTheme {
  /// Semantic system surfaces — adapt to light/dark, Increase Contrast
  /// and Reduce Transparency via the system. Hard-coded dark RGB removed
  /// per Liquid Glass/HIG; only accent remains custom.
  static var background: Color { Color(nsColor: .windowBackgroundColor) }
  static var sidebar: Color { Color(nsColor: .windowBackgroundColor) }
  static var card: Color { Color(nsColor: .controlBackgroundColor) }
  /// Preferred material for cards when transparency is allowed; the view
  /// falls back to `card` when Reduce Transparency is on.
  static var cardMaterial: Material { .regularMaterial }
  static let accent = Color(nsColor: accentColor)
  /// The same blue for the places that draw into an `NSImage` rather than into
  /// SwiftUI — the status item's icons. Defined once here so the two can never
  /// drift to slightly different blues.
  static let accentColor = NSColor(red: 0.36, green: 0.58, blue: 1.0, alpha: 1)
}
