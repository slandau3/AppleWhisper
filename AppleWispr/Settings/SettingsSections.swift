/// The Settings navigation model: labeled groups of sections with stable
/// typed IDs (CONTEXT.md: sections are registered in code; no empty or
/// disabled sections render).
enum SettingsSectionGroup: String, CaseIterable, Identifiable {
  case settings

  var id: Self { self }
  var title: String { rawValue.uppercased() }

  var sections: [SettingsSection] {
    SettingsSection.allCases.filter { $0.group == self }
  }
}

enum SettingsSection: String, CaseIterable, Identifiable {
  case appearance
  case sounds
  case textStyle
  case dictionary
  case dropTranscription
  case readAloud
  case language
  case shortcuts
  case updates
  case history
  case insights

  var id: Self { self }
  var group: SettingsSectionGroup { .settings }

  var title: String {
    switch self {
    case .appearance: "Appearance"
    case .sounds: "Sounds"
    case .textStyle: "Text Style"
    case .dictionary: "Dictionary"
    case .dropTranscription: "Drop Transcription"
    case .readAloud: "Read Aloud"
    case .language: "Language"
    case .shortcuts: "Shortcuts"
    case .updates: "Updates"
    case .history: "History"
    case .insights: "Insights"
    }
  }

  var subtitle: String {
    switch self {
    case .appearance: "Customize the Direct Dictation HUD"
    case .sounds: "Choose and preview the session sounds"
    case .textStyle: "Swap Casual / Very Casual / Custom prompts (Whisper Flow style)"
    case .dictionary: "Words AppleWispr should recognize, and corrections it should make"
    case .dropTranscription: "Transcribe audio and video files"
    case .readAloud: "Choose the voice that reads selected text"
    case .language: "Pick your dictation languages and their keys"
    case .shortcuts: "Rebind the Direct Dictation and Read Aloud keys"
    case .updates: "Keep AppleWispr current"
    case .history: "Browse what AppleWispr has transcribed"
    case .insights: "Review your local Direct Dictation activity"
    }
  }

  var icon: String {
    switch self {
    case .appearance: "sparkles"
    case .sounds: "waveform"
    case .textStyle: "text.quote"
    case .dictionary: "character.book.closed"
    case .dropTranscription: "square.and.arrow.down"
    case .readAloud: "speaker.wave.2"
    case .language: "globe"
    case .shortcuts: "keyboard"
    case .updates: "arrow.down.circle"
    case .history: "clock.arrow.circlepath"
    case .insights: "chart.bar.xaxis"
    }
  }
}
