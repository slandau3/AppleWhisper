import SwiftUI

/// The Sounds section: session playback controls and the begin/end preview.
/// Preview disables itself while playing, waits out the Begin sound's real
/// duration, and a preference change stops playback (CONTEXT.md).
struct SoundsSettingsView: View {
  @Bindable var settings: AppSettings
  let sounds: HUDSounds

  @State private var isPreviewing = false
  @State private var previewTask: Task<Void, Never>?

  var body: some View {
    Form {
      Section("Sounds") {
        Toggle(isOn: $settings.dictationSoundsEnabled) {
          VStack(alignment: .leading, spacing: 2) {
            Text("Play sounds")
            Text("Play cues when dictation and file transcription begin, end, and deliver their text")
              .font(.caption)
              .foregroundStyle(.secondary)
          }
        }
        .toggleStyle(.switch)

        Picker("Sound set", selection: $settings.soundSet) {
          ForEach(DictationSoundSet.settingsCases, id: \.self) { set in
            Text(set.rawValue).tag(set)
          }
        }
        .pickerStyle(.menu)
        .help("The sounds used when a session begins and ends")
        .disabled(!settings.dictationSoundsEnabled)

        LabeledContent("Volume") {
          HStack(spacing: 12) {
            Slider(value: $settings.dictationSoundVolume, in: DictationSoundSettings.volumeRange)
              .frame(width: 150)
              .tint(SettingsTheme.accent)
              .accessibilityLabel("Volume")
            Text("\(Int((settings.dictationSoundVolume * 100).rounded()))%")
              .monospacedDigit()
              .foregroundStyle(.secondary)
              .frame(width: 40, alignment: .trailing)
          }
        }
        .help("The volume of every sound AppleWispr plays")
        .disabled(!settings.dictationSoundsEnabled)

        HStack {
          VStack(alignment: .leading, spacing: 2) {
            Text("Preview")
            Text("Play the selected begin and end sounds")
              .font(.caption)
              .foregroundStyle(.secondary)
          }
          Spacer()
          Button {
            playPreview()
          } label: {
            Text(isPreviewing ? "Playing…" : "Play preview")
          }
          .buttonStyle(SettingsButtonStyle())
          .controlSize(.small)
          .disabled(
            isPreviewing
              || !settings.dictationSoundsEnabled
              || !sounds.hasPreviewSounds(for: settings.soundSet)
          )
        }
      }
    }
    .formStyle(.grouped)
    .scrollContentBackground(.hidden)
    .contentMargins(.top, 8, for: .scrollContent)
    .onChange(of: settings.soundSet) {
      cancelPreview()
    }
    .onChange(of: settings.dictationSoundsEnabled) {
      cancelPreview()
    }
    .onChange(of: settings.dictationSoundVolume) {
      cancelPreview()
    }
    .onDisappear {
      cancelPreview()
    }
  }

  private func playPreview() {
    let soundSettings = settings.sessionSettings.sounds
    let delay = max(sounds.beginDuration(for: soundSettings.set), 0) + 0.1
    isPreviewing = true
    sounds.playBegin(using: soundSettings)

    previewTask = Task { @MainActor in
      try? await Task.sleep(for: .seconds(delay))
      guard !Task.isCancelled else { return }
      sounds.playEnd(using: soundSettings)
      isPreviewing = false
      previewTask = nil
    }
  }

  private func cancelPreview() {
    previewTask?.cancel()
    previewTask = nil
    sounds.stopAll()
    isPreviewing = false
  }
}
