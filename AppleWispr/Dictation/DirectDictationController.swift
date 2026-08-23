import AppKit
import FoundationModels
import os

/// The impure half of Direct Dictation: owns the services, translates
/// trigger-monitor events into DictationSessionMachine actions, runs the
/// begin guards, and executes the machine's effects. Every state transition
/// lives in the machine; async completions come back to it as new actions.
@MainActor
final class DirectDictationController {
  /// Carries the session's captured settings while recording so the shell
  /// can mirror session-scoped looks (the status ghost's palette tint);
  /// nil when the session ends.
  var onRecordingStateChange: ((Bool, DictationSessionSettings?) -> Void)?
  /// Fired by the Read Aloud shortcut, only while no dictation session is
  /// active — speaking through the speaker path mid-dictation would feed
  /// the recognizer its own audio.
  var onReadAloudTriggered: (() -> Void)?
  /// A language model downloading, as a locale identifier and progress (0…1),
  /// or nil progress once it finishes. Settings shows it on the language row.
  var onLanguageDownloadChange: ((String, Double?) -> Void)?

  private static let noSpeechTimeout = Duration.seconds(15)

  private let settings: AppSettings
  private let speechService = SpeechRecognitionService()
  private let hudController: DictationHUDController
  private let textInsertionService = TextInsertionService()
  private let usageTracker: UsageTracker
  private let transcriptStore: TranscriptStore?

  private var keyEventMonitor: GlobalKeyEventMonitor?
  private var machine = DictationSessionMachine()
  private var focusedTarget: TextInsertionService.Target?
  private var noSpeechTask: Task<Void, Never>?
  private var permissionTask: Task<Void, Never>?
  private var permissionWatchTask: Task<Void, Never>?
  private var sessionStartTask: Task<Void, Never>?
  private var isPrepared = false
  private var preparationFailureMessage: String?
  private var currentSessionSettings: DictationSessionSettings?
  /// The languages behind the two trigger keys, resolved to locales Apple
  /// Speech supports. `secondary` is nil unless a second language is chosen.
  private var primaryLocale: Locale?
  private var secondaryLocale: Locale?
  /// Which slot's key began the session in flight, so the session runs in
  /// the language of the key that started it even if Settings change.
  private var activeSlot: GlobalKeyEventMonitor.TriggerSlot = .primary

  init(
    settings: AppSettings,
    hudController: DictationHUDController,
    usageTracker: UsageTracker,
    transcriptStore: TranscriptStore? = nil
  ) {
    self.settings = settings
    self.hudController = hudController
    self.usageTracker = usageTracker
    self.transcriptStore = transcriptStore
    keyEventMonitor = GlobalKeyEventMonitor { [weak self] event in
      Task { @MainActor [weak self] in
        self?.handle(event)
      }
    }
  }

  func start() {
    applyKeyBindings()
    observeModelDownloads()
    // The unit tests host inside the app binary (TEST_HOST); the permission
    // chain would stack microphone, speech, and accessibility dialogs on
    // every test run, and the key tap is never used there.
    guard !Self.isRunningUnderTests else { return }
    requestPermissionsAndPrepare()
  }

  /// True while the app process is hosting a test bundle. The pure seams the
  /// tests exercise never need a microphone, the recognizer, or the key tap.
  static var isRunningUnderTests: Bool {
    ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
  }

  /// Pushes the recorded Settings bindings into the event tap; called at
  /// start and whenever the Shortcuts section changes them.
  func applyKeyBindings() {
    keyEventMonitor?.setBindings(
      trigger: settings.dictationTriggerBinding,
      secondaryTrigger: settings.isSecondLanguageEnabled
        ? settings.secondaryTriggerBinding
        : nil,
      readAloud: settings.readAloudBinding
    )
    keyEventMonitor?.setEventHandlingSuspended(settings.isRecordingKeybind)
  }

  /// Re-resolves both languages and warms them. Called whenever the Language
  /// section changes a pick, so the key you press next is already prepared
  /// rather than building its analyzer on the keypress.
  func applyLanguages() {
    Task { [weak self] in
      guard let self else { return }
      do {
        try await prepareLanguages()
        isPrepared = true
        preparationFailureMessage = nil
      } catch {
        isPrepared = false
        preparationFailed(message: error.localizedDescription)
      }
    }
  }

  /// Resolves both picks, drops anything no longer bound to a key, then warms
  /// the primary language. The second warms behind it and never throws: a
  /// model that still needs downloading must not delay the primary key.
  private func prepareLanguages() async throws {
    let primary = try await speechService.resolveLocale(
      identifier: settings.recognitionLocaleIdentifier
    )
    primaryLocale = primary

    // Resolved strictly: a stored pick this Mac cannot transcribe drops the
    // second language instead of quietly becoming the system default, which
    // would dictate in a language the user never chose.
    var secondary: Locale?
    if settings.isSecondLanguageEnabled {
      secondary = await speechService.supportedLocale(
        identifier: settings.secondaryRecognitionLocaleIdentifier
      )
    }
    // A second language equal to the first is not a second language.
    secondaryLocale = secondary == primary ? nil : secondary

    let bound = [primary, secondaryLocale].compactMap(\.self)
    await speechService.retainOnly(locales: bound)
    try await speechService.prewarm(locale: primary)

    if let secondaryLocale {
      try? await speechService.prewarm(locale: secondaryLocale)
    }
  }

  private func locale(for slot: GlobalKeyEventMonitor.TriggerSlot) -> Locale? {
    switch slot {
    case .primary: primaryLocale
    case .secondary: secondaryLocale ?? primaryLocale
    }
  }

  /// The HUD's language tag, shown only once a second language exists: with
  /// one language there is nothing to disambiguate.
  private var activeLanguageTag: String? {
    guard secondaryLocale != nil, let locale = locale(for: activeSlot) else { return nil }
    return SpeechLanguageCatalog.tag(for: locale)
  }

  func stop() {
    noSpeechTask?.cancel()
    permissionTask?.cancel()
    permissionWatchTask?.cancel()
    sessionStartTask?.cancel()
    keyEventMonitor?.stop()
    isPrepared = false

    Task {
      await speechService.shutDown()
    }
  }

  func toggleFromMenu() {
    // The menu item has no language of its own, so it dictates in the first.
    if !machine.isSessionActive {
      activeSlot = .primary
    }
    send(.menuToggled(now: .now))
  }

  private func handle(_ event: GlobalKeyEventMonitor.Event) {
    switch event {
    case let .triggerPressed(slot):
      // While a session runs, only the key that started it controls it. The
      // other language's key is inert until this session ends, so a latched
      // German session cannot be stopped by the English key.
      if machine.isSessionActive {
        guard slot == activeSlot else { return }
      } else {
        activeSlot = slot
      }
      send(.triggerPressed(now: .now))
    case let .triggerReleased(slot):
      guard slot == activeSlot else { return }
      send(.triggerReleased(now: .now))
    case .cancelPressed:
      send(.escapePressed)
    case .readAloudPressed:
      send(.readAloudPressed)
    }
  }

  private func send(_ action: DictationSessionMachine.Action) {
    perform(machine.reduce(action))
  }

  private func perform(_ effects: [DictationSessionMachine.Effect]) {
    for effect in effects {
      perform(effect)
    }
  }

  private func perform(_ effect: DictationSessionMachine.Effect) {
    switch effect {
    case .checkAndBegin:
      checkAndBegin()
    case .beginRecognition:
      beginRecognition()
    case let .finishRecognition(speakingDuration):
      finishRecognition(speakingDuration: speakingDuration)
    case .cancelRecognition:
      Task { [weak self] in
        guard let self else { return }
        await speechService.cancel()
        send(.sessionEnded)
      }
    case .cancelStartTask:
      sessionStartTask?.cancel()
    case let .setEscapeCapture(enabled):
      keyEventMonitor?.setEscapeCaptureEnabled(enabled)
    case .startNoSpeechTimer:
      startNoSpeechTimer()
    case .stopNoSpeechTimer:
      stopNoSpeechTimer()
    case let .showListening(latched):
      let session = settings.sessionSettings
      currentSessionSettings = session
      hudController.showListening(
        on: focusedTarget?.displayID,
        isLatched: latched,
        settings: session,
        languageTag: activeLanguageTag
      )
    case .showLatched:
      hudController.showLatched()
    case .showLiveText:
      if let pendingLiveText {
        hudController.showLiveText(pendingLiveText)
      }
    case .showFinalizing:
      hudController.showFinalizing()
    case .hideHUD:
      hudController.hide()
    case let .notifyRecording(isRecording):
      if !isRecording {
        focusedTarget = nil
        sessionStartTask = nil
        currentSessionSettings = nil
      }
      onRecordingStateChange?(isRecording, currentSessionSettings)
    case .triggerReadAloud:
      onReadAloudTriggered?()
    }
  }

  /// The text carried alongside the current `updateReceived` action; the
  /// machine decides whether it shows, the controller remembers what.
  private var pendingLiveText: String?

  private func checkAndBegin() {
    guard isPrepared else {
      hudController.showMessage(preparationFailureMessage ?? "Preparing speech…")
      send(.beginRejected)
      return
    }

    if !PermissionService.hasAccessibilityAccess {
      // One dialog that explains it, not the system prompt again on every press.
      PermissionAlert.requestAccessibilitySetup()
      startPermissionWatch()
      send(.beginRejected)
      return
    }

    let target = textInsertionService.captureFocusedTarget()
    if target?.isSecure == true {
      hudController.showMessage("Secure field", on: target?.displayID)
      send(.beginRejected)
      return
    }

    focusedTarget = target
    send(.beginApproved)
  }

  private func beginRecognition() {
    guard let locale = locale(for: activeSlot) else {
      fail(message: "Preparing speech…", wasCancelled: false)
      return
    }
    prewarmRewriteModelIfConfigured()
    sessionStartTask = Task { [weak self] in
      guard let self else { return }
      do {
        try await speechService.start(
          locale: locale,
          updateHandler: { [weak self] update in
            Task { @MainActor [weak self] in
              self?.receive(update)
            }
          },
          failureHandler: { [weak self] message in
            Task { @MainActor [weak self] in
              self?.fail(message: message, wasCancelled: false)
            }
          },
          levelHandler: { [weak self] level in
            Task { @MainActor [weak self] in
              self?.hudController.showAudioLevel(level)
            }
          }
        )
        guard !Task.isCancelled else {
          await speechService.cancel()
          send(.sessionEnded)
          return
        }
        sessionStartTask = nil
        send(.recognitionStarted(now: .now))
      } catch {
        sessionStartTask = nil
        if Task.isCancelled {
          send(.recognitionFailed(wasCancelled: true))
        } else {
          fail(message: error.localizedDescription, wasCancelled: false)
        }
      }
    }
  }

  private func receive(_ update: SpeechRecognitionService.Update) {
    let displayText = update.displayText
    let hasVisibleText = !displayText
      .trimmingCharacters(in: .whitespacesAndNewlines)
      .isEmpty
    pendingLiveText = displayText
    send(.updateReceived(hasVisibleText: hasVisibleText))
    pendingLiveText = nil
  }









}

/// Launch-time preparation: model-download reporting and the permission
/// chain. Split from the class body to keep the session machine readable;
/// these run once at startup, never mid-session. Same-file extension so the
/// private members stay private.
extension DirectDictationController {
  /// Routes model downloads to both places they matter: the Language section,
  /// and the HUD when a session is already waiting on that very language.
  func observeModelDownloads() {
    let handler: @Sendable (SpeechRecognitionService.ModelDownload) -> Void = { [weak self] download in
      Task { @MainActor in
        self?.receive(download)
      }
    }

    Task { [speechService] in
      await speechService.setDownloadHandler(handler)
    }
  }

  func receive(_ download: SpeechRecognitionService.ModelDownload) {
    onLanguageDownloadChange?(download.locale.identifier, download.fraction)

    // Only speak up in the HUD for the language this session is waiting on.
    guard machine.isSessionActive, locale(for: activeSlot) == download.locale else { return }

    guard let fraction = download.fraction else {
      hudController.showModelDownload(nil)
      return
    }
    let name = SpeechLanguageCatalog.shortName(for: download.locale)
    hudController.showModelDownload(
      "Downloading \(name)… \(Int(fraction * 100))%"
    )
  }

  func requestPermissionsAndPrepare() {
    permissionTask?.cancel()
    isPrepared = false
    preparationFailureMessage = nil

    permissionTask = Task { [weak self] in
      guard let self else { return }

      let microphoneGranted = await PermissionService.requestMicrophoneAccess()
      guard !Task.isCancelled else { return }
      guard microphoneGranted else {
        preparationFailed(message: "Microphone permission required")
        return
      }

      let speechGranted = await PermissionService.requestSpeechAccess()
      guard !Task.isCancelled else { return }
      guard speechGranted else {
        preparationFailed(message: "Speech permission required")
        return
      }

      // Ask for one privacy permission at a time. Requesting Accessibility
      // beside the microphone prompt makes macOS stack or suppress dialogs.
      PermissionService.requestAccessibilityAccess()

      do {
        try await prepareLanguages()
      } catch {
        guard !Task.isCancelled else { return }
        preparationFailed(message: error.localizedDescription)
        return
      }

      isPrepared = true
      installTriggerMonitor()
    }
  }

  /// Watches for a permission the user is granting right now.
  ///
  /// Accessibility is granted in System Settings while AppleWispr is already
  /// running, and macOS tells the app nothing when it changes. Checking once at
  /// launch meant the trigger key stayed dead after the user had done everything
  /// right, with no hint that a relaunch was needed. This polls instead, and
  /// installs the tap the moment it is allowed to.
  func startPermissionWatch() {
    guard permissionWatchTask == nil else { return }

    permissionWatchTask = Task { [weak self] in
      while !Task.isCancelled {
        try? await Task.sleep(for: .seconds(1))
        guard !Task.isCancelled, let self else { return }
        // Never interrupt the dialog the user is reading.
        guard !PermissionAlert.isPresenting else { continue }
        guard PermissionService.hasAccessibilityAccess else { continue }

        permissionWatchTask = nil
        if keyEventMonitor?.start() == true {
          hudController.showMessage("AppleWispr is ready")
        } else {
          PermissionAlert.requestRelaunch()
        }
        return
      }
    }
  }
}

/// Finalization and text passes. Same-file extension so private members
/// stay private while the session machine's happy path stays readable.
extension DirectDictationController {
  private func finishRecognition(speakingDuration: TimeInterval) {
    Task { [weak self] in
      guard let self else { return }
      do {
        // The transcript is locked; everything from here is post-processing.
        // The particle cloud switches to its marching animation so the wait
        // reads as work, not as more listening.
        hudController.setPostProcessing(true)
        let rawText = try await speechService.finish()
        let sessionDictionary = currentSessionSettings?.dictionary ?? UserDictionary()
        let appliesReplacements = currentSessionSettings?.appliesReplacements ?? true

        // Deterministic replacements run on the finalized string only —
        // volatile streaming results get overwritten, so mid-stream edits
        // would be lost. Raw SpeechTranscriber output otherwise.
        let replacedText = appliesReplacements
          ? DictionaryReplacements(sessionDictionary).apply(to: rawText)
          : rawText
        let protectedTerms = Self.protectedTerms(in: replacedText, dictionary: sessionDictionary)

        let text: String
        if let sessionSettings = self.currentSessionSettings,
          let prompt = sessionSettings.resolvedPrompt,
          !replacedText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        {
          text = await self.casualRewrite(replacedText, prompt: prompt, protectedTerms: protectedTerms)
        } else if let sessionSettings = self.currentSessionSettings,
          sessionSettings.casualRewriteEnabled,
          !replacedText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        {
          // Back-compat for old toggle
          text = await self.casualRewrite(
            replacedText,
            prompt: TextStyleProfile.casual.prompt,
            protectedTerms: protectedTerms
          )
        } else {
          // Raw SpeechTranscriber text plus replacements; no model involved.
          text = replacedText
        }

        // Safety net: the rewrite model has low precision and may reword a
        // custom term. When replacements are on, the deterministic pass runs
        // again on its output — it is idempotent, so this can only restore,
        // never corrupt.
        let finalText = appliesReplacements
          ? DictionaryReplacements(sessionDictionary).apply(to: text)
          : text
        hudController.hide()
        let outcome = await textInsertionService.insert(finalText, into: focusedTarget)
        switch outcome {
        case .inserted, .copiedToClipboard:
          hudController.playPasteSound()
          send(.sessionEnded)
          let wordCount = UsageMetrics.wordCount(in: finalText)
          await usageTracker.recordSession(
            wordCount: wordCount,
            speakingDuration: speakingDuration
          )
          // Strictly after insertion, per the latency rule: history is a
          // passenger on a finished session, never a stop on the way.
          if settings.savesTranscriptHistory, let transcriptStore {
            await transcriptStore.insert(
              StoredTranscript.Draft(
                source: .dictation,
                text: finalText,
                languageTag: activeLanguageTag,
                duration: speakingDuration
              )
            )
          }
        case .unavailable:
          send(.sessionEnded)
          hudController.showMessage("Couldn't insert text")
        }
      } catch {
        fail(message: error.localizedDescription, wasCancelled: false)
      }
    }
  }

  /// A failure path always ends with the message shown after the reset —
  /// the machine handles the transition, the controller the message.

  /// Whether the text still violates the casual rules the prompts enforce.
  /// Pure, so the skip decision is testable without a model. Deliberately
  /// conservative: when in doubt, rewrite — a skipped rewrite is invisible,
  /// a wrong skip ships dirty text.
  static func needsRewrite(_ text: String) -> Bool {
    let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else { return false }
    if trimmed.hasSuffix(".") { return true }
    if let first = trimmed.first, first.isLowercase { return true }
    if trimmed.contains(",") { return true }
    let lowered = " " + trimmed.lowercased() + " "
    if lowered.contains(" i ") { return true }
    let fillers = [" um ", " uh ", " like ", " you know ", " so ", " actually ", " basically "]
    return fillers.contains { lowered.contains($0) }
  }

  /// Terms worth protecting in the rewrite model's instructions: replacement
  /// targets (they were just written into the text) and vocabulary words the
  /// recognizer already spelled correctly. Substring presence keeps the list
  /// small — a term that is nowhere in the draft cannot be mangled by it.
  static func protectedTerms(in text: String, dictionary: UserDictionary) -> [String] {
    let lowered = text.lowercased()
    var seen = Set<String>()
    var terms: [String] = []
    for candidate in dictionary.replacements.map(\.written) + dictionary.vocabulary
    where terms.count < 30 {
      let trimmed = candidate.trimmingCharacters(in: .whitespacesAndNewlines)
      guard !trimmed.isEmpty else { continue }
      let key = trimmed.lowercased()
      guard seen.insert(key).inserted else { continue }
      if lowered.contains(key) {
        terms.append(trimmed)
      }
    }
    return terms
  }
}

/// Session plumbing: failure reporting, the no-speech watchdog, trigger
/// installation, and rewrite-model warm-up. Same-file extension so private
/// members stay private while the class body stays readable.
extension DirectDictationController {
  /// Finishes recognition and routes the insertion outcome to its terminal UI.
  ///
  /// - Parameter speakingDuration: The completed session's measured speech time.
  private func fail(message: String, wasCancelled: Bool) {
    hudController.setPostProcessing(false)
    let effects = machine.reduce(.recognitionFailed(wasCancelled: wasCancelled))
    guard !effects.isEmpty else { return }

    if effects.contains(.cancelRecognition) {
      // Active failure: cancel recognition, reset, then show why.
      for effect in effects where effect != .cancelRecognition {
        perform(effect)
      }
      Task { [weak self] in
        guard let self else { return }
        await speechService.cancel()
        send(.sessionEnded)
        hudController.showMessage(message)
      }
    } else {
      perform(effects)
    }
  }

  private func startNoSpeechTimer() {
    noSpeechTask?.cancel()
    noSpeechTask = Task { [weak self] in
      try? await Task.sleep(for: Self.noSpeechTimeout)
      guard !Task.isCancelled else { return }
      self?.send(.noSpeechTimedOut)
    }
  }
  private func stopNoSpeechTimer() {
    noSpeechTask?.cancel()
    noSpeechTask = nil
  }
  private func installTriggerMonitor() {
    guard PermissionService.hasAccessibilityAccess else {
      PermissionService.requestAccessibilityAccess()
      startPermissionWatch()
      return
    }

    // Granted, but macOS decides what this process may do when it launches, so
    // the tap can still be refused. Only a fresh launch clears that, and saying
    // so is the whole point of the dialog.
    guard keyEventMonitor?.start() == true else {
      PermissionAlert.requestRelaunch()
      return
    }
  }
  private func preparationFailed(message: String) {
    preparationFailureMessage = message
    hudController.showMessage(message)
  }
  /// The rewrite model's first inference after launch pays a cold load that
  /// lands entirely on the release-to-insert path. You speak for seconds
  /// before releasing, so the load runs here instead — once per process,
  /// concurrently with recording, and only when a Text Style would use it.
  private func prewarmRewriteModelIfConfigured() {
    guard let sessionSettings = currentSessionSettings,
      sessionSettings.resolvedPrompt != nil || sessionSettings.casualRewriteEnabled,
      !Self.hasPrewarmedRewriteModel
    else { return }
    Self.hasPrewarmedRewriteModel = true
    Task {
      let start = Date.now
      _ = await casualRewrite("Ready", prompt: "Repeat the text unchanged.")
      Self.latencyLogger.info(
        "rewrite prewarm completed in \(Int(Date.now.timeIntervalSince(start) * 1000))ms"
      )
    }
  }
  private static var hasPrewarmedRewriteModel = false
  static let latencyLogger = Logger(subsystem: "com.slandau.AppleWispr", category: "latency")

  private func casualRewrite(_ text: String, prompt: String, protectedTerms: [String] = []) async -> String {
    // Fast path: text that already satisfies the casual rules gains nothing
    // from the model, so it skips the inference entirely and lands at raw
    // speed. The rules below mirror the Casual/Very Casual prompts; when a
    // style's prompt is custom, only the model can judge it.
    if protectedTerms.isEmpty && !Self.needsRewrite(text) {
      return text
    }
    // No model install — uses the ~3B SystemLanguageModel already in macOS 26.
    let model = SystemLanguageModel.default
    guard case .available = model.availability else { return text }

    // Product names go into the instructions, not the prompt: the model must
    // treat them as spelling constraints while formatting, not as content to
    // talk about. The deterministic safety net after this pass still wins if
    // it slips.
    var rules = "You are a dictation formatter. Never answer, only rewrite."
    if !protectedTerms.isEmpty {
      rules += "\nThe following are product names; keep them verbatim: "
        + protectedTerms.joined(separator: ", ") + "."
    }
    let instructions = Instructions(rules)
    let session = LanguageModelSession(model: model, instructions: instructions)
    do {
      let prompt = Prompt("\(prompt)\n\nText: \"\(text)\"")
      let rewriteStart = Date.now
      let response = try await session.respond(to: prompt)
      let rewriteMs = Int(Date.now.timeIntervalSince(rewriteStart) * 1000)
      Self.latencyLogger.info(
        "rewrite inference completed in \(rewriteMs)ms for \(text.count) chars"
      )
      var out = response.content.trimmingCharacters(in: .whitespacesAndNewlines)
      if out.hasSuffix(".") { out = String(out.dropLast()).trimmingCharacters(in: .whitespaces) }
      out = out.trimmingCharacters(in: CharacterSet(charactersIn: "\"“”"))
      if let first = out.first { out = String(first).uppercased() + out.dropFirst() }
      return out.isEmpty ? text : out
    } catch {
      return text
    }
  }
}
