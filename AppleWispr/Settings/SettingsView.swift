import SwiftUI

/// The Settings surface: NavigationSplitView sidebar + detail with native
/// window chrome (titled, closable, resizable, fullSizeContentView).
struct SettingsView: View {
  @Bindable var settings: AppSettings
  let sounds: HUDSounds
  let runtimeState: SettingsRuntimeState
  let usageTracker: UsageTracker
  let transcriptStore: TranscriptStore
  let updater: SparkleUpdaterService
  let onClose: () -> Void

  @State private var selectedSection: SettingsSection = .appearance

  var body: some View {
    NavigationSplitView(columnVisibility: .constant(.all)) {
      sidebar
        .navigationSplitViewColumnWidth(min: 200, ideal: 220, max: 260)
        .toolbar(removing: .sidebarToggle)
    } detail: {
      detailView
    }
    .navigationTitle("Settings")
    .navigationSplitViewStyle(.balanced)
    .frame(minWidth: 660, minHeight: 540)
    .tint(SettingsTheme.accent)
    .onExitCommand(perform: onClose)
  }

  // MARK: - Sidebar

  private var sidebar: some View {
    List(selection: $selectedSection) {
      ForEach(SettingsSection.allCases) { section in
        Label(section.title, systemImage: section.icon)
          .tag(section)
      }
    }
    .listStyle(.sidebar)
    .scrollEdgeEffectStyleSoftIfAvailable()
    .navigationTitle("Settings")
  }

  // MARK: - Detail

  private var detailView: some View {
    VStack(spacing: 0) {
      if runtimeState.isDictating && selectedSection != .insights {
        ActiveSessionNotice()
      }

      SettingsContent(
        section: selectedSection,
        settings: settings,
        sounds: sounds,
        usageTracker: usageTracker,
        transcriptStore: transcriptStore,
        runtimeState: runtimeState,
        updater: updater
      )
      .id(selectedSection)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    .contentMargins(.top, 8, for: .scrollContent)
    .scrollEdgeEffectStyleSoftIfAvailable()
    .navigationTitle(selectedSection.title)
  }
}

private struct ActiveSessionNotice: View {
  @Environment(\.colorSchemeContrast) private var contrast

  var body: some View {
    HStack(spacing: 8) {
      Image(systemName: "info.circle.fill")
        .foregroundStyle(SettingsTheme.accent)
      Text("Changes apply to the next Direct Dictation session.")
        .font(.caption.weight(.medium))
        .foregroundStyle(.secondary)
      Spacer()
    }
    .padding(.horizontal, 18)
    .frame(height: 36)
    .background(SettingsTheme.accent.opacity(0.08))
    .overlay(alignment: .bottom) {
      Rectangle()
        .fill(SettingsTheme.accent.opacity(contrast == .increased ? 0.35 : 0.18))
        .frame(height: 1)
    }
  }
}

private struct SettingsContent: View {
  let section: SettingsSection
  @Bindable var settings: AppSettings
  let sounds: HUDSounds
  let usageTracker: UsageTracker
  let transcriptStore: TranscriptStore
  let runtimeState: SettingsRuntimeState
  let updater: SparkleUpdaterService

  @Environment(\.colorSchemeContrast) private var contrast

  var body: some View {
    // Form-based panes provide their own grouped Form + scroll handling;
    // avoid double-wrapping them in the outer ScrollView that VStack+Card panes use.
    if isFormPane {
      formPane
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    } else {
      ScrollView {
        VStack(alignment: .leading, spacing: 24) {
          VStack(alignment: .leading, spacing: 6) {
            Text(section.title)
              .font(.system(.title2, design: .rounded, weight: .semibold))
            Text(section.subtitle)
              .font(.subheadline)
              .foregroundStyle(.secondary)
          }

          switch section {
          case .appearance:
            AppearanceSettingsView(settings: settings)
          case .sounds:
            SoundsSettingsView(settings: settings, sounds: sounds)
          case .textStyle:
            TextStyleSettingsView(settings: settings)
          case .dictionary:
            DictionarySettingsView(settings: settings)
          case .dropTranscription:
            DropTranscriptionSettingsView(settings: settings)
          case .readAloud:
            ReadAloudSettingsView(settings: settings)
          case .language:
            LanguageSettingsView(settings: settings, runtimeState: runtimeState)
          case .shortcuts:
            ShortcutsSettingsView(settings: settings)
          case .updates:
            UpdatesSettingsView(updater: updater)
          case .history:
            HistorySettingsView(settings: settings, store: transcriptStore)
          case .insights:
            InsightsSettingsView(tracker: usageTracker)
          }
        }
        .frame(maxWidth: 620, alignment: .leading)
        .padding(.horizontal, 34)
        .padding(.vertical, 30)
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
      .contentMargins(.top, 8, for: .scrollContent)
      .scrollEdgeEffectStyleSoftIfAvailable()
    }
  }

  private var isFormPane: Bool {
    switch section {
    case .appearance, .sounds, .textStyle, .dictionary: true
    case .dropTranscription, .readAloud, .language, .shortcuts, .updates, .history, .insights: false
    }
  }

  @ViewBuilder
  private var formPane: some View {
    switch section {
    case .appearance:
      AppearanceSettingsView(settings: settings)
    case .sounds:
      SoundsSettingsView(settings: settings, sounds: sounds)
    case .textStyle:
      TextStyleSettingsView(settings: settings)
    case .dictionary:
      DictionarySettingsView(settings: settings)
    default:
      EmptyView()
    }
  }
}

// MARK: - macOS 26 Availability Helpers

private extension View {
  @ViewBuilder
  func scrollEdgeEffectStyleSoftIfAvailable() -> some View {
    if #available(macOS 26.0, *) {
      scrollEdgeEffectStyle(.soft, for: .all)
    } else {
      self
    }
  }
}

#Preview {
  let settings = AppSettings.previewStore()
  SettingsView(
    settings: settings,
    sounds: HUDSounds(),
    runtimeState: SettingsRuntimeState(),
    usageTracker: UsageTracker(store: UsageStore(
      fileURL: FileManager.default.temporaryDirectory
        .appending(path: "AppleWisprSettingsPreview-usage.json")
    )),
    transcriptStore: TranscriptStore(
      url: FileManager.default.temporaryDirectory
        .appending(path: "AppleWisprSettingsPreview-transcripts.sqlite")
    ),
    updater: SparkleUpdaterService(),
    onClose: {}
  )
}
