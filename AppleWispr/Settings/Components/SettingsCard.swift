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
      let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
      if #available(macOS 26.0, *), !reduceTransparency {
        shape
          .fill(.clear)
          .glassEffect(.regular, in: shape)
      } else if reduceTransparency {
        shape.fill(Color(nsColor: .controlBackgroundColor))
      } else {
        shape.fill(SettingsTheme.cardMaterial)
      }
    }
    .overlay {
      RoundedRectangle(cornerRadius: 16, style: .continuous)
        .stroke(Color.primary.opacity(contrast == .increased ? 0.18 : 0.08), lineWidth: 1)
    }
  }
}
