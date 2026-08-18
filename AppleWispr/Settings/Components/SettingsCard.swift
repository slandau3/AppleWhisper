import SwiftUI

/// A labeled group of related Settings rows on one rounded card
/// (CONTEXT.md: related rows share rounded cards with subtle separators).
struct SettingsCard<Content: View>: View {
  let title: String
  @ViewBuilder let content: Content

  @Environment(\.colorSchemeContrast) private var contrast
  @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      Text(title)
        .font(.caption.weight(.semibold))
        .tracking(0.6)
        .foregroundStyle(.secondary)
        .padding(.horizontal, 16)
        .padding(.top, 14)
        .padding(.bottom, 4)

      VStack(spacing: 0) {
        content
      }
      .padding(.horizontal, 16)
      .padding(.bottom, 8)
    }
    .background {
      if reduceTransparency {
        RoundedRectangle(cornerRadius: 16, style: .continuous)
          .fill(Color(nsColor: .controlBackgroundColor))
      } else {
        RoundedRectangle(cornerRadius: 16, style: .continuous)
          .fill(.regularMaterial)
      }
    }
    .overlay {
      RoundedRectangle(cornerRadius: 16, style: .continuous)
        .stroke(Color.primary.opacity(contrast == .increased ? 0.18 : 0.08), lineWidth: 1)
    }
  }
}
