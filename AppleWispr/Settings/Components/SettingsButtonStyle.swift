import SwiftUI

/// Settings actions now use the system glass button style on macOS Tahoe.
/// The custom capsule + scaleEffect is removed so the button adopts the
/// native Liquid Glass metrics and pressed feedback. Kept as a typealias
/// for HUD-only custom uses if needed.
struct SettingsButtonStyle: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .font(.caption.weight(.semibold))
  }
}
