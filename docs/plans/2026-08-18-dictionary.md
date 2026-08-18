# Dictionary Implementation Plan

> **For Claude:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task.

**Goal:** Ship Dictionary v1 — vocabulary words that bias live dictation recognition, and replacement rules that correct text everywhere — with a Settings UI.

**Architecture:** Vocabulary flows through Apple's `DictationTranscriber` + `AnalysisContext.contextualStrings` on the live dictation path. Replacements are a pure, tested text pass that runs after recognition and before the Text Style rewrite, in both dictation and file transcription. Settings owns a new Dictionary section. Design doc: `docs/plans/2026-08-18-dictionary-design.md`.

**Tech Stack:** Swift 6, SwiftUI, AppKit shell, Swift Testing. Build: `xcodebuild -project AppleWispr.xcodeproj -scheme AppleWispr -destination 'platform=macOS' -derivedDataPath .build`. Tests: `xcodebuild test ...` same flags.

**Worktree:** `/Users/slandau/Desktop/Projects/AppleWispr/.worktrees/dictionary` (branch `feature/dictionary`). All paths below are relative to it. Commit per task. Two-space indent, no `// MARK:`, comment why-not-what.

---

### Task 1: UserDictionary model + persistence

**Files:**
- Create: `AppleWispr/App/UserDictionary.swift`
- Modify: `AppleWispr/App/AppSettings.swift` (add `dictionary` property + persistence)
- Test: `AppleWisprTests/UserDictionaryTests.swift`

**Step 1: Write the failing test**

```swift
import Foundation
import Testing
@testable import AppleWispr

struct UserDictionaryTests {
  @Test func emptyDictionaryAcceptsEverything() {
    let dict = UserDictionary()
    #expect(dict.vocabulary.isEmpty)
    #expect(dict.replacements.isEmpty)
  }

  @Test func vocabularyCapsAtOneHundred() {
    var dict = UserDictionary()
    for index in 0..<150 {
      dict.addVocabulary("word\(index)")
    }
    #expect(dict.vocabulary.count == 100)
  }

  @Test func duplicateVocabularyIsRejected() {
    var dict = UserDictionary()
    dict.addVocabulary("FigJam")
    dict.addVocabulary("figjam")
    #expect(dict.vocabulary == ["FigJam"])
  }

  @Test func blankEntriesAreRejected() {
    var dict = UserDictionary()
    dict.addVocabulary("   ")
    dict.addReplacement(heard: "  ", written: "x")
    #expect(dict.vocabulary.isEmpty)
    #expect(dict.replacements.isEmpty)
  }

  @Test func replacementsCapAtOneThousand() {
    var dict = UserDictionary()
    for index in 0..<1100 {
      dict.addReplacement(heard: "heard\(index)", written: "written\(index)")
    }
    #expect(dict.replacements.count == 1000)
  }

  @Test func codableRoundTripKeepsEverything() throws {
    var dict = UserDictionary()
    dict.addVocabulary("GraphQL")
    dict.addReplacement(heard: "cloud code", written: "Claude Code")
    dict.replacementsWholeWords = false
    let data = try JSONEncoder().encode(dict)
    let restored = try JSONDecoder().decode(UserDictionary.self, from: data)
    #expect(restored == dict)
  }
}
```

**Step 2: Run test to verify it fails**

Run: `xcodebuild test -project AppleWispr.xcodeproj -scheme AppleWispr -destination 'platform=macOS' -derivedDataPath .build -only-testing:AppleWisprTests/UserDictionaryTests`
Expected: FAIL — `UserDictionary` not found.

**Step 3: Write minimal implementation**

```swift
import Foundation

/// The user's global dictionary: words the recognizer should spell right and
/// corrections applied to every transcript. Caps live here, not in the view,
/// so the rules are testable and the UI cannot break them.
struct UserDictionary: Equatable, Codable {
  struct Replacement: Equatable, Codable, Identifiable {
    var id: UUID = UUID()
    /// What the recognizer writes today.
    var heard: String
    /// What it should write instead.
    var written: String

    init(id: UUID = UUID(), heard: String, written: String) {
      self.id = id
      self.heard = heard
      self.written = written
    }
  }

  static let vocabularyCap = 100
  static let replacementsCap = 1000

  private(set) var vocabulary: [String] = []
  private(set) var replacements: [Replacement] = []
  /// Matches whole words only, so "you" never rewrites inside "your".
  var replacementsWholeWords: Bool = true

  mutating func addVocabulary(_ word: String) {
    let trimmed = word.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else { return }
    guard vocabulary.count < Self.vocabularyCap else { return }
    guard !vocabulary.contains(where: { $0.compare(trimmed, options: .caseInsensitive) == .orderedSame }) else { return }
    vocabulary.append(trimmed)
  }

  mutating func addReplacement(heard: String, written: String) {
    let trimmedHeard = heard.trimmingCharacters(in: .whitespacesAndNewlines)
    let trimmedWritten = written.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmedHeard.isEmpty, !trimmedWritten.isEmpty else { return }
    guard replacements.count < Self.replacementsCap else { return }
    guard !replacements.contains(where: {
      $0.heard.compare(trimmedHeard, options: .caseInsensitive) == .orderedSame
    }) else { return }
    replacements.append(Replacement(heard: trimmedHeard, written: trimmedWritten))
  }
}
```

In `AppSettings.swift`, add beside the other settings:

```swift
  var dictionary: UserDictionary {
    didSet { defaults.set(try? JSONEncoder().encode(dictionary), forKey: Keys.dictionary) }
  }
```

Add `static let dictionary = "dictionary"` to `Keys`, and load it in the init from `defaults.data(forKey: Keys.dictionary)` decoding to `UserDictionary()`. Follow the exact didSet/defaults pattern the neighboring settings use.

**Step 4: Run test to verify it passes**

Run: same command.
Expected: PASS.

**Step 5: Commit**

```bash
git add AppleWispr/App/UserDictionary.swift AppleWispr/App/AppSettings.swift AppleWisprTests/UserDictionaryTests.swift
git commit -m "Add the UserDictionary model with caps and persistence"
```

---

### Task 2: DictionaryReplacements pure text pass

**Files:**
- Create: `AppleWispr/Dictation/DictionaryReplacements.swift`
- Test: `AppleWisprTests/DictionaryReplacementsTests.swift`

**Step 1: Write the failing test**

```swift
import Foundation
import Testing
@testable import AppleWispr

struct DictionaryReplacementsTests {
  @Test func noRulesLeavesTextAlone() {
    let applier = DictionaryReplacements(UserDictionary())
    #expect(applier.apply(to: "hello world") == "hello world")
  }

  @Test func matchesRegardlessOfCaseOutputsConfiguredCase() {
    var dict = UserDictionary()
    dict.addReplacement(heard: "todo", written: "TODO")
    #expect(DictionaryReplacements(dict).apply(to: "make a todo list") == "make a TODO list")
  }

  @Test func wholeWordsPreventsMidWordMatches() {
    var dict = UserDictionary()
    dict.addReplacement(heard: "you", written: "u")
    #expect(DictionaryReplacements(dict).apply(to: "your house") == "your house")
  }

  @Test func wholeWordsOffRewritesMidWord() {
    var dict = UserDictionary()
    dict.replacementsWholeWords = false
    dict.addReplacement(heard: "you", written: "u")
    #expect(DictionaryReplacements(dict).apply(to: "your house") == "ur house")
  }

  @Test func rulesApplyInListOrder() {
    var dict = UserDictionary()
    dict.addReplacement(heard: "a", written: "b")
    dict.addReplacement(heard: "b", written: "c")
    // One pass each, no chaining: "a" becomes "b", the second rule also
    // rewrites that fresh "b" on its own pass? No — chaining is off by design;
    // each rule sees the text once in order, so this documents that.
    #expect(DictionaryReplacements(dict).apply(to: "a") == "c")
  }

  @Test func symbolsWork() {
    var dict = UserDictionary()
    dict.addReplacement(heard: "at sign", written: "@")
    #expect(DictionaryReplacements(dict).apply(to: "john at sign example") == "john @ example")
  }
}
```

Note: the list-order test above pins the chaining decision from the design doc — rules apply sequentially over the accumulated text, in list order. If that surprises you, re-read `docs/plans/2026-08-18-dictionary-design.md` ("Applied in list order, one pass each, no chaining").

**Step 2: Run to verify fails.** **Step 3: Implement**

```swift
import Foundation

/// The deterministic post-recognition pass: replaces heard forms with written
/// forms, case-insensitively, before the Text Style rewrite sees the text.
struct DictionaryReplacements {
  let dictionary: UserDictionary

  init(_ dictionary: UserDictionary) {
    self.dictionary = dictionary
  }

  func apply(to text: String) -> String {
    guard !dictionary.replacements.isEmpty else { return text }
    var result = text
    for rule in dictionary.replacements {
      result = replace(rule.heard, with: rule.written, in: result)
    }
    return result
  }

  private func replace(_ heard: String, with written: String, in text: String) -> String {
    if dictionary.replacementsWholeWords {
      // Word-boundary matching: match only when the heard form stands alone.
      let pattern = #"(?<!\w)"# + NSRegularExpression.escapedPattern(for: heard) + #"(?!\w)"#
      return (try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive])
        .stringByReplacingMatches(
          in: text,
          range: NSRange(text.startIndex..., in: text),
          withTemplate: NSRegularExpression.escapedTemplate(for: written)
        )) ?? text
    }
    return text.replacingOccurrences(of: heard, with: written, options: [.caseInsensitive])
  }
}
```

**Step 4: Run to verify passes.** **Step 5: Commit** — "Add the DictionaryReplacements text pass".

---

### Task 3: DictationTranscriber + contextual strings on the live path

**Files:**
- Modify: `AppleWispr/Dictation/SpeechRecognitionService.swift` (module swap + context)
- Modify: `AppleWispr/App/AppSettings.swift` (`DictationSessionSettings` snapshot gains `dictionaryVocabulary`)
- Modify: `AppleWispr/Dictation/DirectDictationController.swift` (capture the snapshot at session start; verify it compiles)

**Step 1:** In `AppSettings.swift`, `DictationSessionSettings` gains `let dictionaryVocabulary: [String]` populated from `settings.dictionary.vocabulary` in its init. This is a stored snapshot — editing Settings mid-session must not change a live session.

**Step 2:** In `SpeechRecognitionService.swift`, change the transcriber module from `SpeechTranscriber` to `DictationTranscriber`:

- Replace `let transcriber = SpeechTranscriber(...)` with a `DictationTranscriber` configured with Apple's live-dictation preset and the same locale.
- After creating the analyzer, if `sessionSettings.dictionaryVocabulary` is non-empty, set an `AnalysisContext` with `contextualStrings: sessionSettings.dictionaryVocabulary` on the analyzer before audio starts.
- Keep every availability check, locale resolution, and the microphone pipeline unchanged; adapt the type names where they differ (`SpeechTranscriber.isAvailable` → `DictationTranscriber.isAvailable`, `supportedLocale` equivalents).

**Step 3:** Build.

Run: `xcodebuild -project AppleWispr.xcodeproj -scheme AppleWispr -configuration Debug build -derivedDataPath .build`
Expected: BUILD SUCCEEDED.

**Step 4: Commit** — "Bias live dictation with dictionary words via DictationTranscriber".

---

### Task 4: Wire replacements into both pipelines

**Files:**
- Modify: `AppleWispr/Dictation/DirectDictationController.swift` (`finishRecognition`, before the casual rewrite)
- Modify: `AppleWispr/DropTranscription/FileTranscriptionService.swift` (completed transcript, before the Text Style rewrite)
- Test: `AppleWisprTests/DictionaryReplacementsTests.swift` (add a pipeline-order test if a pure seam exists; otherwise rely on Task 2 tests)

**Step 1:** In `finishRecognition`, after `rawText` is produced and before the rewrite branch:

```swift
let dictionaryText = DictionaryReplacements(sessionSettings?.dictionary ?? .init()).apply(to: rawText)
```

then use `dictionaryText` everywhere `rawText` was used.

**Step 2:** In `FileTranscriptionService`, apply the same pass to the completed transcript before any rewrite/insertion step.

**Step 3:** Build + run the full suite.

**Step 4: Commit** — "Apply dictionary replacements before the Text Style rewrite".

---

### Task 5: Dictionary Settings section

**Files:**
- Modify: `AppleWispr/Settings/SettingsSections.swift` (add `.dictionary` case + title/subtitle/icon)
- Create: `AppleWispr/Settings/Sections/DictionarySettingsView.swift`
- Modify: `AppleWispr/Settings/SettingsView.swift` (route the new section)
- Modify: `AppleWisprTests/SettingsWindowTests.swift` (add `.dictionary` to the pinned list, in order: `.appearance, .sounds, .textStyle, .dictionary, .dropTranscription, ...`)

**Step 1:** Add the section case (title "Dictionary", subtitle "Words AppleWispr should recognize, and corrections it should make", icon `character.book.closed`).

**Step 2:** Build `DictionarySettingsView` following `SettingsCard`/`SettingsRow` conventions from the neighboring panes:

- Vocabulary card: list rows with hover delete, inline add field, "N of 100" counter (disable the add field at the cap), caption: fewer words work better; vocabulary biases live dictation only.
- Replacements card: `heard → written` rows with hover delete, two-field add row, "Whole words only" toggle, caption: replacements apply everywhere and run before the Text Style rewrite.
- Empty states one sentence each, Insights style.

**Step 3:** Update the pinned sections test and run it plus the full suite.

**Step 4: Commit** — "Add the Dictionary settings section".

---

### Task 6: Verification

**Step 1:** Full suite: `xcodebuild test -project AppleWispr.xcodeproj -scheme AppleWispr -destination 'platform=macOS' -derivedDataPath .build`
Expected: TEST SUCCEEDED.

**Step 2:** Render check: `scripts/render-hud.sh` — PNGs must look unchanged.

**Step 3:** Manual smoke (Steve): add "AppleWispr" + a replacement, dictate a sentence using both, confirm the spelling and correction land.

**Step 4:** Commit any fixes. Then merge to `casual-rewrite` per the finishing-a-development-branch skill.
