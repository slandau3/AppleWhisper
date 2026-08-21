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
    case .casual: "Clean & casual — keeps ? and !, no trailing period"
    case .veryCasual: "Lowercase, no punctuation — like a text"
    case .custom: "Your own instruction"
    }
  }

  var prompt: String {
    switch self {
    case .off: ""
    case .casual: """
      Clean up dictated text. Cap I and the first word. Keep ? and ! where \
      natural. Periods only between sentences, never last. No commas. Cut \
      um/uh/like and repeats. Same meaning.
      """
    case .veryCasual: """
      Text-message style. All lowercase. No periods or commas. Keep ? !. \
      Cut um, uh, like, you know, so, actually, basically, and repeats. \
      Same meaning, nothing new.
      """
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
    Form {
      Section("Live preview") {
        let profile = settings.textStyleProfile
        let input = profile.exampleInput
        let output = profile == .custom && !settings.customPrompt.isEmpty ? "(custom) \"\(profile.exampleOutput)\"" : profile.exampleOutput

        VStack(alignment: .leading, spacing: 14) {
          HStack(spacing: 8) {
            Image(systemName: "waveform").foregroundStyle(SettingsTheme.accent)
            Text("Try it — hold fn and speak, or read the preview")
              .font(.caption.weight(.medium)).foregroundStyle(.secondary)
            Spacer()
            Text(profile.displayName)
              .font(.caption.weight(.semibold))
              .padding(.horizontal, 8)
              .padding(.vertical, 4)
              .background(SettingsTheme.accent.opacity(0.14), in: Capsule())
              .foregroundStyle(SettingsTheme.accent)
          }

          VStack(spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
              Image(systemName: "mic.fill").font(.caption).foregroundStyle(.secondary).padding(.top, 2)
              Text("\"\(input)\"").font(.subheadline).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
            }
            HStack(spacing: 8) {
              Rectangle().fill(Color.primary.opacity(0.08)).frame(height: 1)
              Image(systemName: "arrow.down").font(.caption2.weight(.bold)).foregroundStyle(SettingsTheme.accent)
              Rectangle().fill(Color.primary.opacity(0.08)).frame(height: 1)
            }
            HStack(alignment: .top, spacing: 10) {
              Image(systemName: profile.icon).font(.caption.weight(.semibold)).foregroundStyle(SettingsTheme.accent).padding(.top, 2)
              Text("\"\(output)\"").font(.headline.weight(.medium)).foregroundStyle(.primary).frame(maxWidth: .infinity, alignment: .leading)
            }
          }
          .padding(14)
          .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
          .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Color.primary.opacity(0.06), lineWidth: 0.5))
        }
        .listRowInsets(EdgeInsets(top: 12, leading: 12, bottom: 12, trailing: 12))
      }

      Section {
        Picker("Profile", selection: $settings.textStyleProfile) {
          ForEach(TextStyleProfile.allCases) { profile in
            Text(profile.displayName).tag(profile)
          }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .listRowInsets(EdgeInsets(top: 10, leading: 12, bottom: 6, trailing: 12))
        .listRowBackground(Color.clear)

        // Description for the selected profile
        Text(settings.textStyleProfile.description)
          .font(.caption)
          .foregroundStyle(.secondary)
          .fixedSize(horizontal: false, vertical: true)
      } header: {
        Text("Style")
      } footer: {
        VStack(alignment: .leading, spacing: 8) {
          if settings.textStyleProfile == .custom {
            TextField("e.g. Rewrite casual, keep meaning, no emojis", text: $settings.customPrompt)
              .textFieldStyle(.roundedBorder)
              .font(.callout)
          }
          Text("Per-app Styles (Slack → Very Casual, Mail → Formal) coming next — like Wispr Flow. This build uses one global profile.")
            .font(.caption)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.top, 4)
      }
    }
    .formStyle(.grouped)
    .scrollContentBackground(.hidden)
    .contentMargins(.top, 8, for: .scrollContent)
  }
}
