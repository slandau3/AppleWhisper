import SwiftUI

/// The capsule button used by Settings preview and action rows.
struct SettingsButtonStyle: ButtonStyle {
  @Environment(\.isEnabled) private var isEnabled

  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .font(.caption.weight(.semibold))
      .foregroundStyle(.primary)
      .padding(.horizontal, 12)
      .padding(.vertical, 8)
      .background(Color.primary.opacity(configuration.isPressed ? 0.16 : 0.08), in: Capsule())
      .overlay {
        Capsule().stroke(Color.primary.opacity(0.12), lineWidth: 1)
      }
      .scaleEffect(configuration.isPressed ? 0.97 : 1)
      .opacity(isEnabled ? 1 : 0.45)
  }
}
