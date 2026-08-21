import AppKit
import Foundation
import Observation
import SwiftUI

/// The application settings: every user-facing preference in one observable,
/// UserDefaults-backed store. Settings binds to it, the HUD observes it, and
/// nothing else touches UserDefaults for these keys.
///
/// The key strings predate this module and must not change — they are what
/// existing users' picks are stored under (and, for sounds, the rawValue also
/// prefixes the bundled asset names).
@MainActor
@Observable
final class AppSettings {
  private enum Keys {
    static let soundSet = "dictationSoundSet"
    static let soundsEnabled = "dictationSoundsEnabled"
    static let soundVolume = "dictationSoundVolume"
    static let voiceVisual = "hudVoiceVisual"
    static let waveformStyle = "hudWaveformStyle"
    static let revealStyle = "hudRevealStyle"
    static let longDraftStyle = "hudLongDraftStyle"
    static let glowPalette = "hudGlowPalette"
    static let glowCenter = "hudGlowCenter"
    static let hudScale = "hudScale"
    static let readAloudVoice = "readAloudVoice"
    static let dictationTriggerBinding = "dictationTriggerBinding"
    static let readAloudBinding = "readAloudBinding"
    static let recognitionLocale = "recognitionLocale"
    static let secondaryRecognitionLocale = "recognitionLocaleSecondary"
    static let secondaryTriggerBinding = "dictationTriggerBindingSecondary"
    static let transcriptDestination = "transcriptDestination"
    static let transcriptFolder = "transcriptFolder"
    static let casualRewriteEnabled = "casualRewriteEnabled"
    static let textStyleProfile = "textStyleProfile"
    static let customPrompt = "customPrompt"
    static let userDictionary = "userDictionary"
    /// Load-bearing: the History capture toggle. Renaming it resets every
    /// existing user back to the default (on).
    static let savesTranscriptHistory = "savesTranscriptHistory"
    /// Load-bearing: the dictionary replacements toggle.
    static let dictionaryReplacementsEnabled = "dictionaryReplacementsEnabled"
  }

  @ObservationIgnored
  private let defaults: UserDefaults

  var soundSet: DictationSoundSet {
    didSet { defaults.set(soundSet.rawValue, forKey: Keys.soundSet) }
  }

  var dictationSoundsEnabled: Bool {
    didSet { defaults.set(dictationSoundsEnabled, forKey: Keys.soundsEnabled) }
  }

  private var storedDictationSoundVolume: Double

  var dictationSoundVolume: Double {
    get { storedDictationSoundVolume }
    set {
      storedDictationSoundVolume = DictationSoundSettings.normalizedVolume(newValue)
      defaults.set(storedDictationSoundVolume, forKey: Keys.soundVolume)
    }
  }

  /// Where a Drop Transcription writes its transcript. The chosen folder is
  /// kept even while the pick is `besideSource`, so switching back and forth
  /// does not lose it.
  var transcriptDestination: TranscriptDestination.Preference {
    didSet { defaults.set(transcriptDestination.rawValue, forKey: Keys.transcriptDestination) }
  }

  var transcriptFolder: URL? {
    didSet { defaults.set(transcriptFolder?.path(percentEncoded: false), forKey: Keys.transcriptFolder) }
  }

  var voiceVisual: HUDVoiceVisualStyle {
    didSet { defaults.set(voiceVisual.rawValue, forKey: Keys.voiceVisual) }
  }

  var waveformStyle: HUDWaveformStyle {
    didSet { defaults.set(waveformStyle.rawValue, forKey: Keys.waveformStyle) }
  }

  var revealStyle: HUDRevealStyle {
    didSet { defaults.set(revealStyle.rawValue, forKey: Keys.revealStyle) }
  }

  var longDraftStyle: HUDLongDraftStyle {
    didSet { defaults.set(longDraftStyle.rawValue, forKey: Keys.longDraftStyle) }
  }

  var glowPalette: HUDGlowPalette {
    didSet { defaults.set(glowPalette.rawValue, forKey: Keys.glowPalette) }
  }

  var glowCenter: HUDGlowCenterStyle {
    didSet { defaults.set(glowCenter.rawValue, forKey: Keys.glowCenter) }
  }

  /// How large the HUD shape is, as a fraction of the standard size.
  /// `HUDMetrics` clamps it to its supported range; a stored value outside
  /// that range comes back clamped rather than refused.
  var hudScale: Double {
    didSet { defaults.set(hudScale, forKey: Keys.hudScale) }
  }

  /// The Read Aloud voice's `AVSpeechSynthesisVoice` identifier; empty
  /// means the system default voice.
  var readAloudVoiceID: String {
    didSet { defaults.set(readAloudVoiceID, forKey: Keys.readAloudVoice) }
  }

  var dictationTriggerBinding: KeyBinding {
    didSet { Self.store(dictationTriggerBinding, in: defaults, key: Keys.dictationTriggerBinding) }
  }

  var readAloudBinding: KeyBinding {
    didSet { Self.store(readAloudBinding, in: defaults, key: Keys.readAloudBinding) }
  }

  /// The dictation language, as a locale identifier; empty means follow the
  /// Mac's own language, which is what every session did before the Language
  /// section existed.
  var recognitionLocaleIdentifier: String {
    didSet {
      defaults.set(recognitionLocaleIdentifier, forKey: Keys.recognitionLocale)
      // Choosing the second language as the first leaves one language behind
      // two keys, so the second turns off rather than becoming a duplicate.
      if !recognitionLocaleIdentifier.isEmpty,
       recognitionLocaleIdentifier == secondaryRecognitionLocaleIdentifier {
        secondaryRecognitionLocaleIdentifier = ""
      }
    }
  }

  /// The second language, with its own trigger key. Empty means off, which
  /// is the default: one key, one language, exactly as before.
  var secondaryRecognitionLocaleIdentifier: String {
    didSet {
      defaults.set(
        secondaryRecognitionLocaleIdentifier,
        forKey: Keys.secondaryRecognitionLocale
      )
    }
  }

  var secondaryTriggerBinding: KeyBinding {
    didSet { Self.store(secondaryTriggerBinding, in: defaults, key: Keys.secondaryTriggerBinding) }
  }

  /// When true, dictated text is rewritten on-device via FoundationModels to be
  /// casual / conversational (lowercase, minimal punctuation). Off by default;
  /// uses the built-in ~3B model on macOS 26 — no extra download.
  var casualRewriteEnabled: Bool {
    didSet { defaults.set(casualRewriteEnabled, forKey: Keys.casualRewriteEnabled) }
  }

  var textStyleProfile: TextStyleProfile {
    didSet { defaults.set(textStyleProfile.rawValue, forKey: Keys.textStyleProfile) }
  }

  var customPrompt: String {
    didSet { defaults.set(customPrompt, forKey: Keys.customPrompt) }
  }

  /// The global vocabulary and replacements, stored whole as one Codable blob.
  var dictionary: UserDictionary {
    didSet { Self.store(dictionary, in: defaults, key: Keys.userDictionary) }
  }

  /// Whether finished transcriptions land in the local history database.
  /// Turning it off stops new writes; existing rows stay until cleared.
  var savesTranscriptHistory: Bool {
    didSet { defaults.set(savesTranscriptHistory, forKey: Keys.savesTranscriptHistory) }
  }

  /// Whether finished transcripts run through the deterministic dictionary
  /// replacement pass (and get its protection around the rewrite model).
  var appliesReplacements: Bool {
    didSet { defaults.set(appliesReplacements, forKey: Keys.dictionaryReplacementsEnabled) }
  }



  /// Resolves the prompt for the current profile — bare minimum to stay under 4K context.
  var resolvedPrompt: String? {
    switch textStyleProfile {
    case .off: return nil
    case .casual, .veryCasual: return textStyleProfile.prompt
    case .custom: return customPrompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : customPrompt
    }
  }

  /// True once a second language is chosen. The second trigger is ignored
  /// while this is false, so an unused binding cannot start a session.
  /// The labels a split Drop Target shows, or empty when one language is
  /// configured and the target stays whole.
  var languageTagsForDrop: [String] {
    guard isSecondLanguageEnabled else { return [] }
    let primary = recognitionLocaleIdentifier.isEmpty
      ? Locale.current.identifier
      : recognitionLocaleIdentifier
    return [primary, secondaryRecognitionLocaleIdentifier]
      .map { SpeechLanguageCatalog.tag(for: Locale(identifier: $0)) }
  }

  /// Which language a drop chose. Index 1 is the second language and only
  /// exists while the target is split; anything else is the primary.
  func localeIdentifierForDrop(languageIndex: Int) -> String {
    guard languageIndex == 1, isSecondLanguageEnabled else {
      return recognitionLocaleIdentifier
    }
    return secondaryRecognitionLocaleIdentifier
  }

  var isSecondLanguageEnabled: Bool {
    !secondaryRecognitionLocaleIdentifier.isEmpty
  }

  /// Transient, never persisted: true while a Shortcuts key recorder is
  /// armed, so global trigger handling pauses and the rebind keystroke
  /// cannot start a session.
  var isRecordingKeybind = false

  init(defaults: UserDefaults = .standard) {
    self.defaults = defaults
    soundSet = Self.stored(in: defaults, key: Keys.soundSet) ?? .synth8
    dictationSoundsEnabled = defaults.object(forKey: Keys.soundsEnabled) as? Bool ?? true
    let storedSoundVolume = defaults.object(forKey: Keys.soundVolume) as? Double ?? 0.5
    storedDictationSoundVolume = DictationSoundSettings.normalizedVolume(storedSoundVolume)
    transcriptDestination = Self.stored(in: defaults, key: Keys.transcriptDestination) ?? .besideSource
    transcriptFolder = (defaults.string(forKey: Keys.transcriptFolder)).map { URL(filePath: $0) }
    voiceVisual = Self.stored(in: defaults, key: Keys.voiceVisual) ?? .waveform
    waveformStyle = Self.stored(in: defaults, key: Keys.waveformStyle) ?? .chartLine
    revealStyle = Self.stored(in: defaults, key: Keys.revealStyle) ?? .slide
    longDraftStyle = Self.stored(in: defaults, key: Keys.longDraftStyle) ?? .growDown
    glowPalette = Self.stored(in: defaults, key: Keys.glowPalette) ?? .spectrum
    glowCenter = Self.stored(in: defaults, key: Keys.glowCenter) ?? .particles
    // `double(forKey:)` reads a missing key as zero, which would start every
    // existing user at the smallest HUD, so absence is checked directly.
    hudScale = defaults.object(forKey: Keys.hudScale) as? Double
      ?? Double(HUDMetrics.maximumScale)
    readAloudVoiceID = defaults.string(forKey: Keys.readAloudVoice) ?? ""
    dictationTriggerBinding = Self.storedBinding(
      in: defaults, key: Keys.dictationTriggerBinding
    ) ?? .fnTrigger
    readAloudBinding = Self.storedBinding(
      in: defaults, key: Keys.readAloudBinding
    ) ?? .optionEscape
    recognitionLocaleIdentifier = defaults.string(forKey: Keys.recognitionLocale) ?? ""
    secondaryRecognitionLocaleIdentifier =
      defaults.string(forKey: Keys.secondaryRecognitionLocale) ?? ""
    secondaryTriggerBinding = Self.storedBinding(
      in: defaults, key: Keys.secondaryTriggerBinding
    ) ?? .rightOptionTrigger
    let storedCasual = defaults.object(forKey: Keys.casualRewriteEnabled) as? Bool ?? false
    casualRewriteEnabled = storedCasual
    // Migrate old bool → new profile if profile not yet set
    if defaults.string(forKey: Keys.textStyleProfile) == nil {
      textStyleProfile = storedCasual ? .casual : .off
    } else {
      textStyleProfile = Self.stored(in: defaults, key: Keys.textStyleProfile) ?? .off
    }
    customPrompt = defaults.string(forKey: Keys.customPrompt) ?? ""
    dictionary = Self.storedDictionary(in: defaults, key: Keys.userDictionary)
    savesTranscriptHistory = defaults.object(forKey: Keys.savesTranscriptHistory) as? Bool ?? true
    appliesReplacements = defaults.object(forKey: Keys.dictionaryReplacementsEnabled) as? Bool ?? true
  }

  private static func stored<Value: RawRepresentable<String>>(
    in defaults: UserDefaults,
    key: String
  ) -> Value? {
    defaults.string(forKey: key).flatMap { Value(rawValue: $0) }
  }

  private static func storedBinding(in defaults: UserDefaults, key: String) -> KeyBinding? {
    defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(KeyBinding.self, from: $0) }
  }

  private static func store(_ binding: KeyBinding, in defaults: UserDefaults, key: String) {
    if let data = try? JSONEncoder().encode(binding) {
      defaults.set(data, forKey: key)
    }
  }

  private static func storedDictionary(in defaults: UserDefaults, key: String) -> UserDictionary {
    if let data = defaults.data(forKey: key),
      let decoded = try? JSONDecoder().decode(UserDictionary.self, from: data) {
      return decoded
    }
    if key == Keys.userDictionary,
      let data = defaults.data(forKey: "dictionary"),
      let decoded = try? JSONDecoder().decode(UserDictionary.self, from: data) {
      return decoded
    }
    return UserDictionary()
  }

  private static func store(_ dictionary: UserDictionary, in defaults: UserDefaults, key: String) {
    if let data = try? JSONEncoder().encode(dictionary) {
      defaults.set(data, forKey: key)
    }
  }
}

/// The preferences captured when Direct Dictation starts. A session keeps
/// this value until its end and paste sounds have played.
struct DictationSessionSettings: Equatable {
  let sounds: DictationSoundSettings
  let voiceVisual: HUDVoiceVisualStyle
  let waveformStyle: HUDWaveformStyle
  let revealStyle: HUDRevealStyle
  let longDraftStyle: HUDLongDraftStyle
  let glowPalette: HUDGlowPalette
  let glowCenter: HUDGlowCenterStyle
  let hudMetrics: HUDMetrics
  let casualRewriteEnabled: Bool
  let textStyleProfile: TextStyleProfile
  let customPrompt: String
  let dictionaryVocabulary: [String]
  let dictionary: UserDictionary
  let appliesReplacements: Bool

  var resolvedPrompt: String? {
    switch textStyleProfile {
    case .off: return nil
    case .casual, .veryCasual: return textStyleProfile.prompt
    case .custom: return customPrompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : customPrompt
    }
  }

  /// The colour a Drop Transcription wears — on the HUD's target and card, and
  /// on the status ghost while a file job fills it. Edge Glow lends its
  /// palette's own hue; every other visual keeps AppleWispr blue. One definition,
  /// so the shape and the menu bar can never drift apart (CONTEXT.md).
  var dropAccent: NSColor {
    voiceVisual == .glow ? glowPalette.statusAccent : SettingsTheme.accentColor
  }

  var hudWaveformTint: AnyShapeStyle {
    switch textStyleProfile {
    case .veryCasual:
      return AnyShapeStyle(LinearGradient(
        colors: [
          Color(red: 1.0, green: 0.55, blue: 0.7).opacity(0.85),
          .white,
          Color(red: 1.0, green: 0.85, blue: 0.6).opacity(0.85),
        ],
        startPoint: .top,
        endPoint: .bottom
      ))
    case .casual:
      let blue = Color(red: 0.62, green: 0.72, blue: 1.0).opacity(0.85)
      return AnyShapeStyle(LinearGradient(
        colors: [blue, .white, blue],
        startPoint: .top,
        endPoint: .bottom
      ))
    case .custom:
      let green = Color(red: 0.5, green: 0.9, blue: 0.6).opacity(0.85)
      return AnyShapeStyle(LinearGradient(
        colors: [green, .white, green],
        startPoint: .top,
        endPoint: .bottom
      ))
    case .off:
      return AnyShapeStyle(LinearGradient(colors: [.white.opacity(0.9), .white.opacity(0.6)], startPoint: .top, endPoint: .bottom))
    }
  }

  @MainActor
  init(settings: AppSettings) {
    sounds = DictationSoundSettings(
      set: settings.soundSet,
      isEnabled: settings.dictationSoundsEnabled,
      volume: settings.dictationSoundVolume
    )
    voiceVisual = settings.voiceVisual
    waveformStyle = settings.waveformStyle
    revealStyle = settings.revealStyle
    longDraftStyle = settings.longDraftStyle
    glowPalette = settings.glowPalette
    glowCenter = settings.glowCenter
    hudMetrics = HUDMetrics(scale: CGFloat(settings.hudScale))
    casualRewriteEnabled = settings.casualRewriteEnabled
    textStyleProfile = settings.textStyleProfile
    customPrompt = settings.customPrompt
    dictionary = settings.dictionary
    appliesReplacements = settings.appliesReplacements
    dictionaryVocabulary = dictionary.vocabulary
  }
}

extension AppSettings {
  var sessionSettings: DictationSessionSettings {
    DictationSessionSettings(settings: self)
  }
}
