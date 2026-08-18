import SwiftUI

enum TextStyleProfile: String, CaseIterable, Identifiable {
  case off = "off"
  case casual = "casual"
  case veryCasual = "veryCasual"
  case custom = "custom"

  var id: Self { self }

  var displayName: String {
    switch self {
    case .off: "Off"
    case .casual: "Casual"
    case .veryCasual: "Very Casual"
    case .custom: "Custom"
    }
  }

  var icon: String {
    switch self {
    case .off: return "slash.circle"
    case .casual: return "text.bubble"
    case .veryCasual: return "face.smiling"
    case .custom: return "slider.horizontal.3"
    }
  }

  var description: String {
    switch self {
    case .off: "Raw transcript — exactly what you said"
    case .casual: "Clean & casual — no filler, minimal punctuation"
    case .veryCasual: "Lowercase, no punctuation — like a text"
    case .custom: "Your own instruction"
    }
  }

  var prompt: String {
    switch self {
    case .off: ""
    case .casual: "Rewrite casual: no commas, no trailing period, caps first letter, strip um uh like filler and repeats, keep meaning."
    case .veryCasual: "Rewrite very casual: no commas, no periods, lowercase, strip um uh like you know so actually basically and repeats, keep meaning, no new info."
    case .custom: ""
    }
  }

  var exampleInput: String { "So um hey Steve, like are you free tomorrow?" }
  var exampleOutput: String {
    switch self {
    case .off: return "So um hey Steve, like are you free tomorrow?"
    case .casual: return "Hey Steve are you free tomorrow"
    case .veryCasual: return "hey steve are you free tomorrow"
    case .custom: return "…your prompt decides…"
    }
  }
}

struct TextStyleSettingsView: View {
  @Bindable var settings: AppSettings

  var body: some View {
    VStack(alignment: .leading, spacing: 20) {
      // Hero preview — what you say → what you get
      SettingsCard(title: "Live preview") {
        let profile = settings.textStyleProfile
        let input = profile.exampleInput
        let output = profile == .custom && !settings.customPrompt.isEmpty ? "(custom) \"\(profile.exampleOutput)\"" : profile.exampleOutput

        VStack(alignment: .leading, spacing: 14) {
          HStack(spacing: 8) {
            Image(systemName: "waveform").foregroundStyle(SettingsTheme.accent)
            Text("Try it — hold fn and speak, or read the preview")
              .font(.system(size: 11, weight: .medium)).foregroundStyle(.secondary)
            Spacer()
            Text(profile.displayName).font(.system(size: 11, weight: .semibold)).padding(.horizontal, 8).padding(.vertical, 4).background(SettingsTheme.accent.opacity(0.14), in: Capsule()).foregroundStyle(SettingsTheme.accent)
          }

          VStack(spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
              Image(systemName: "mic.fill").font(.system(size: 11)).foregroundStyle(.secondary).padding(.top, 2)
              Text("\"\(input)\"").font(.system(size: 13)).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
            }
            HStack(spacing: 8) {
              Rectangle().fill(Color.white.opacity(0.08)).frame(height: 1)
              Image(systemName: "arrow.down").font(.system(size: 10, weight: .bold)).foregroundStyle(SettingsTheme.accent)
              Rectangle().fill(Color.white.opacity(0.08)).frame(height: 1)
            }
            HStack(alignment: .top, spacing: 10) {
              Image(systemName: profile.icon).font(.system(size: 11, weight: .semibold)).foregroundStyle(SettingsTheme.accent).padding(.top, 2)
              Text("\"\(output)\"").font(.system(size: 15, weight: .medium)).foregroundStyle(.primary).frame(maxWidth: .infinity, alignment: .leading)
            }
          }
          .padding(14)
          .background(Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
          .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Color.white.opacity(0.06), lineWidth: 0.5))
        }
      }

      // Profile picker — 2x2 native cards
      SettingsCard(title: "Style") {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
          ForEach(TextStyleProfile.allCases) { profile in
            let isSelected = settings.textStyleProfile == profile
            Button {
              withAnimation(.easeOut(duration: 0.18)) { settings.textStyleProfile = profile }
            } label: {
              VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 7) {
                  Image(systemName: profile.icon).font(.system(size: 14, weight: .medium)).foregroundStyle(isSelected ? SettingsTheme.accent : .secondary)
                    .frame(width: 22, height: 22).background(isSelected ? SettingsTheme.accent.opacity(0.14) : Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                  Text(profile.displayName).font(.system(size: 13, weight: .semibold))
                  Spacer()
                  if isSelected { Image(systemName: "checkmark.circle.fill").foregroundStyle(SettingsTheme.accent).font(.system(size: 14)) }
                }
                Text(profile.description).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(2).fixedSize(horizontal: false, vertical: true)
              }
              .frame(maxWidth: .infinity, alignment: .leading)
              .padding(12)
              .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                  .fill(isSelected ? SettingsTheme.accent.opacity(0.10) : Color.white.opacity(0.04))
              )
              .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                  .stroke(isSelected ? SettingsTheme.accent : Color.white.opacity(0.07), lineWidth: isSelected ? 1 : 0.5)
              )
              .shadow(color: .black.opacity(isSelected ? 0.10 : 0), radius: 6, x: 0, y: 2)
            }
            .buttonStyle(.plain)
          }
        }

        if settings.textStyleProfile == .custom {
          VStack(alignment: .leading, spacing: 8) {
            Text("Custom instruction").font(.system(size: 11, weight: .medium)).foregroundStyle(.secondary)
            TextField("e.g. Rewrite casual, keep meaning, no emojis", text: $settings.customPrompt)
              .textFieldStyle(.roundedBorder).font(.system(size: 13))
          }
          .padding(.top, 4)
        }
      }

      Text("Per-app Styles (Slack → Very Casual, Mail → Formal) coming next — like Wispr Flow. This build uses one global profile.")
        .font(.system(size: 11)).foregroundStyle(.tertiary).frame(maxWidth: .infinity, alignment: .leading)
    }
  }
}
