import SwiftUI

/// The Appearance section: the live preview first, then the Voice visual
/// and Motion and layout groups (CONTEXT.md). Waveform and Glow rows are
/// conditional on the selected visual; hidden values stay persisted.
struct AppearanceSettingsView: View {
  @Bindable var settings: AppSettings

  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  /// Which conditional rows the selected visual exposes; hidden values
  /// stay persisted (CONTEXT.md).
  static func showsWaveformOptions(for visual: HUDVoiceVisualStyle) -> Bool {
    visual == .waveform
  }

  static func showsGlowOptions(for visual: HUDVoiceVisualStyle) -> Bool {
    visual == .glow
  }

  var body: some View {
    Form {
      Section("Voice visual") {
        SettingsPreviewCard(settings: settings)
          .listRowInsets(EdgeInsets(top: 8, leading: 0, bottom: 8, trailing: 0))
          .listRowBackground(Color.clear)

        Picker("While listening", selection: $settings.voiceVisual) {
          ForEach(HUDVoiceVisualStyle.allCases, id: \.self) { style in
            Text(style.rawValue).tag(style)
          }
        }
        .pickerStyle(.menu)
        .help("The visual shown during Direct Dictation")

        if Self.showsWaveformOptions(for: settings.voiceVisual) {
          Picker("Waveform style", selection: $settings.waveformStyle) {
            ForEach(HUDWaveformStyle.allCases, id: \.self) { style in
              Text(style.rawValue).tag(style)
            }
          }
          .pickerStyle(.menu)
          .help("The shape and motion of the waveform")
        }

        if Self.showsGlowOptions(for: settings.voiceVisual) {
          Picker("Glow palette", selection: $settings.glowPalette) {
            ForEach(HUDGlowPalette.allCases, id: \.self) { palette in
              Text(palette.rawValue).tag(palette)
            }
          }
          .pickerStyle(.menu)
          .help("The colors used by the edge beam")

          Picker("Glow center", selection: $settings.glowCenter) {
            ForEach(HUDGlowCenterStyle.settingsCases, id: \.self) { style in
              Text(style.rawValue).tag(style)
            }
          }
          .pickerStyle(.menu)
          .help("The visual inside the edge beam")
        }
      }

      Section("Motion and layout") {
        LabeledContent("HUD size") {
          HStack(spacing: 12) {
            Slider(value: steppedHUDScale, in: hudScaleRange)
              .frame(width: 150)
              .tint(SettingsTheme.accent)
              .accessibilityLabel("HUD size")
              .accessibilityValue("\(Int((hudScaleDisplay * 100).rounded()))%")
            Text("\(Int((hudScaleDisplay * 100).rounded()))%")
              .monospacedDigit()
              .foregroundStyle(.secondary)
              .frame(width: 40, alignment: .trailing)
          }
        }
        .help("How much room the HUD takes on screen")

        Picker("Reveal style", selection: $settings.revealStyle) {
          ForEach(HUDRevealStyle.allCases, id: \.self) { style in
            Text(style.rawValue).tag(style)
          }
        }
        .pickerStyle(.menu)
        .help("How the HUD appears when Direct Dictation starts")

        Picker("Long draft behavior", selection: $settings.longDraftStyle) {
          ForEach(HUDLongDraftStyle.allCases, id: \.self) { style in
            Text(style.rawValue).tag(style)
          }
        }
        .pickerStyle(.menu)
        .help("How the HUD handles longer dictated text")
      }
    }
    .formStyle(.grouped)
    .scrollContentBackground(.hidden)
    .contentMargins(.top, 8, for: .scrollContent)
  }

  // MARK: - HUD scale helpers (step snapping so the slider stays repeatable)

  private var hudScaleRange: ClosedRange<Double> {
    Double(HUDMetrics.minimumScale(for: settings.voiceVisual, reduceMotion: reduceMotion))
      ... Double(HUDMetrics.maximumScale)
  }

  private var hudScaleDisplay: Double {
    min(max(settings.hudScale, hudScaleRange.lowerBound), hudScaleRange.upperBound)
  }

  private var steppedHUDScale: Binding<Double> {
    Binding(
      get: { settings.hudScale },
      set: { newValue in
        let step = 0.05
        let range = hudScaleRange
        let steps = ((newValue - range.lowerBound) / step).rounded()
        let snapped = range.lowerBound + steps * step
        settings.hudScale = min(max(snapped, range.lowerBound), range.upperBound)
      }
    )
  }
}
