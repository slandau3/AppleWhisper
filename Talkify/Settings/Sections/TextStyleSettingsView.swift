import SwiftUI

enum TextStyleProfile: String, CaseIterable, Identifiable {
  case off = "off"
  case casual = "casual"
  case veryCasual = "veryCasual"
  case custom = "custom"

  var id: Self { self }

  var displayName: String {
    switch self {
    case .off: "Off (raw)"
    case .casual: "Casual"
    case .veryCasual: "Very Casual"
    case .custom: "Custom"
    }
  }

  var description: String {
    switch self {
    case .off: "No rewrite — insert exactly what was transcribed"
    case .casual: "No commas, no trailing period, caps first letter, strip um/uh/like filler"
    case .veryCasual: "Lowercase, no punctuation at all, aggressive filler strip"
    case .custom: "Your own prompt — you write the instruction"
    }
  }

  var prompt: String {
    switch self {
    case .off: ""
    case .casual: "Rewrite casual: no commas, no trailing period, caps first letter, strip um uh like filler and repeats, keep meaning."
    case .veryCasual: "Rewrite very casual: no commas, no periods, lowercase, strip um uh like you know so actually basically and repeats, keep meaning, no new info."
    case .custom: "" // filled from AppSettings.customPrompt
    }
  }
}

struct TextStyleSettingsView: View {
  @Bindable var settings: AppSettings

  var body: some View {
    VStack(alignment: .leading, spacing: 18) {
      SettingsCard(title: "Profile — Whisper Flow style") {
        Text("Pick how LocalWispr formats your dictation — like Wispr Flow Styles")
          .font(.caption)
          .foregroundStyle(.secondary)
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 160), spacing: 12)], spacing: 12) {
          ForEach(TextStyleProfile.allCases) { profile in
            let isSelected = settings.textStyleProfile == profile
            let icon: String = {
              switch profile {
              case .off: return "slash.circle"
              case .casual: return "text.quote"
              case .veryCasual: return "face.smiling"
              case .custom: return "pencil"
              }
            }()
            let example: String = {
              switch profile {
              case .off: return "So um hey Steve, like are you free tomorrow?"
              case .casual: return "Hey Steve are you free tomorrow"
              case .veryCasual: return "hey steve are you free tomorrow"
              case .custom: return settings.customPrompt.isEmpty ? "Your prompt will rewrite it" : String(settings.customPrompt.prefix(40))
              }
            }()
            VStack(alignment: .leading, spacing: 8) {
              HStack(spacing: 6) {
                Image(systemName: icon).font(.system(size: 13, weight: .medium)).foregroundStyle(isSelected ? SettingsTheme.accent : .secondary)
                Text(profile.displayName).font(.system(size: 13, weight: .semibold))
                Spacer()
                if isSelected { Image(systemName: "checkmark.circle.fill").foregroundStyle(SettingsTheme.accent).font(.system(size: 13)) }
              }
              Text(profile.description).font(.system(size: 11, weight: .regular)).foregroundStyle(.secondary).lineLimit(2).fixedSize(horizontal: false, vertical: true)
              Text("\"\(example)\"")
                .font(.system(size: 11, weight: .regular, design: .monospaced)).foregroundStyle(.white.opacity(0.88))
                .padding(.horizontal, 8).padding(.vertical, 6)
                .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                .lineLimit(2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background(
              RoundedRectangle(cornerRadius: 8, style: .continuous).fill(isSelected ? SettingsTheme.accent.opacity(0.12) : Color.white.opacity(0.04))
                .shadow(color: .black.opacity(isSelected ? 0.08 : 0), radius: 4, x: 0, y: 2)
            )
            .overlay(
              RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(isSelected ? SettingsTheme.accent.opacity(0.9) : Color.white.opacity(0.07), lineWidth: isSelected ? 1 : 0.5)
            )
            .onTapGesture { withAnimation(.easeOut(duration: 0.15)) { settings.textStyleProfile = profile } }
          }
        }

        if settings.textStyleProfile == .custom {
          VStack(alignment: .leading, spacing: 8) {
            Text("Custom prompt")
              .font(.caption)
              .foregroundStyle(.secondary)
            TextField("e.g. Rewrite casual, no emojis, keep meaning", text: $settings.customPrompt)
              .textFieldStyle(.roundedBorder)
              .font(.callout)
          }
          .padding(.top, 8)
        }
      }

      SettingsCard(title: "Preview") {
        let sample = "So um hey Steve, like I was wondering uh if you're free tomorrow?"
        let preview: String = {
          switch settings.textStyleProfile {
          case .off: return sample
          case .casual: return "Hey Steve are you free tomorrow"
          case .veryCasual: return "hey steve are you free tomorrow"
          case .custom: return settings.customPrompt.isEmpty ? sample : "(custom prompt will rewrite: \"\(sample)\")"
          }
        }()
        VStack(alignment: .leading, spacing: 6) {
          Text("Sample → Preview")
            .font(.caption)
            .foregroundStyle(.secondary)
          Text("\"\(sample)\"")
            .font(.caption)
            .foregroundStyle(.secondary)
          Text("↓")
            .font(.caption)
          Text("\"\(preview)\"")
            .font(.body)
        }
      }

      SettingsCard(title: "Per-app (coming next)") {
        Text("Swap profiles automatically by app — Slack → Very Casual, Mail → Formal — like Wispr Flow Styles. This build has global profile; per-app overrides are next.")
          .font(.caption)
          .foregroundStyle(.secondary)
      }
    }
  }
}
