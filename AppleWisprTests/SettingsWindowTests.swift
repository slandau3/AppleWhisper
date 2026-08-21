import AppKit
import Testing
@testable import AppleWispr

@MainActor
struct SettingsWindowTests {
  @Test func controllerBuildsAFixedBorderlessWindow() throws {
    let settings = AppSettings.previewStore()
    let controller = SettingsWindowController(
      settings: settings,
      sounds: HUDSounds(),
      runtimeState: SettingsRuntimeState(),
      usageTracker: UsageTracker(store: UsageStore(
        fileURL: FileManager.default.temporaryDirectory
          .appending(path: "AppleWisprSettingsWindowTests-" + UUID().uuidString + ".json")
      )),
      transcriptStore: TranscriptStore(
        url: FileManager.default.temporaryDirectory
          .appending(path: "AppleWisprSettingsWindowTests-" + UUID().uuidString + ".sqlite")
      ),
      updater: SparkleUpdaterService()
    )
    let window = try #require(controller.window)
    #expect(window.title == "Settings")
    #expect(window.styleMask.contains(.titled))
    #expect(window.styleMask.contains(.closable))
    #expect(window.styleMask.contains(.resizable))
    #expect(window.styleMask.contains(.fullSizeContentView))
    #expect(window.styleMask != .borderless)
    #expect(window.level == .normal)
    #expect(!window.isReleasedWhenClosed)
    #expect(window.minSize == NSSize(width: 660, height: 540))
    #expect(window.maxSize.width > 10000)
  }

  @Test func settingsSectionsStayFocusedOnImplementedFeatures() {
    let expected: [SettingsSection] = [
      .appearance, .sounds, .textStyle, .dictionary, .dropTranscription, .readAloud, .language,
      .shortcuts, .updates, .history, .insights,
    ]
    #expect(SettingsSection.allCases == expected)
    #expect(SettingsSectionGroup.settings.sections == expected)
  }

  @Test func appearanceOptionsFollowTheSelectedVisual() {
    #expect(AppearanceSettingsView.showsWaveformOptions(for: .waveform))
    #expect(!AppearanceSettingsView.showsWaveformOptions(for: .glow))
    #expect(!AppearanceSettingsView.showsWaveformOptions(for: .compact))
    #expect(AppearanceSettingsView.showsGlowOptions(for: .glow))
    #expect(!AppearanceSettingsView.showsGlowOptions(for: .waveform))
    #expect(!AppearanceSettingsView.showsGlowOptions(for: .compact))
  }

  @Test func releaseMetadataExcludesUnlicensedOptions() {
    #expect(DictationSoundSet.synth8.isShippable)
    #expect(!DictationSoundSet.pop.isShippable)
    #expect(HUDGlowCenterStyle.particles.isShippable)
    #expect(!HUDGlowCenterStyle.siriOrb.isShippable)
  }
}
