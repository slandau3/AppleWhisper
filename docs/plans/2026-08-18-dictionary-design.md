# Dictionary — design

Validated design for the Dictionary feature (Wispr Flow parity item #1).
See `docs/wispr-flow-parity.md` for the full comparison and backlog.

## Decisions

- **v1 scope**: vocabulary words + replacement rules, one global list. No
  per-profile dictionaries, no auto-learn, no pronunciations.
- **Recognition mechanism**: `DictationTranscriber` on the live path, biased
  with `AnalysisContext.contextualStrings` (Apple's short-utterance module —
  the successor to `SFSpeechRecognizer`; `SpeechTranscriber` does not accept
  contextual strings). Replacements are a deterministic post-recognition text
  pass. The compiled `SFCustomLanguageModelData` route is the documented
  upgrade if the 100-word cap ever bites (see below).
- **UI**: a new Settings section, "Dictionary", between Text Style and Drop
  Transcription.
- **Application**: recognition bias applies to live dictation only (the only
  path that supports it); replacement rules apply everywhere — live dictation,
  Drop Transcription transcripts — and run *before* the Text Style rewrite.

This matches the architecture every Whisper-based app converged on
(Superwhisper, MetaWhisp, MacWhisper): small vocabulary list for model bias,
deterministic replacements for everything else.

## Data model & storage

A single persisted JSON blob on `AppSettings` (UserDefaults, same pattern as
every other setting):

- `dictionaryVocabulary: [String]` — words/phrases the recognizer should spell
  right. Capped at 100 (Apple's `contextualStrings` limit). List order is
  importance order — first words get the bias first.
- `dictionaryReplacements: [DictionaryReplacement]` — `heard → written` pairs.
  Capped at 1000 (Superwhisper's number). Applied in list order, one pass
  each, no chaining.
- `replacementsWholeWords: Bool` — default true (MacWhisper's "Only Replace
  Separate Words" guard).

Cap enforcement lives in `AppSettings` (not the view) so it is testable.
Duplicates are rejected silently, case-insensitively. Blank entries rejected.

The dictionary snapshots into `DictationSessionSettings` at session start —
editing Settings mid-dictation never changes a live session, the same rule
languages and HUD size already follow.

## Recognition pipeline

`SpeechRecognitionService` currently builds
`SpeechAnalyzer(modules: [SpeechTranscriber])`. Changes:

1. Swap the module for `DictationTranscriber` with Apple's live-dictation
   preset. Locale resolution, availability gating, and the microphone
   pipeline are unchanged — only the module class changes.
2. When the vocabulary is non-empty, build an `AnalysisContext` with
   `contextualStrings` from the session snapshot and set it on the analyzer
   once at session start. Empty dictionary = no context, zero overhead.
3. Drop Transcription keeps `SpeechTranscriber` (long-form model; no
   contextual bias available there anyway).

Replacement pass placement, both pipelines:

```
raw transcript → DictionaryReplacements.apply → Text Style rewrite → insert
```

`DictionaryReplacements` is a pure value type:
`apply(to text: String) -> String`, case-insensitive match, exact-case
output, whole-words option. In `DirectDictationController.finishRecognition`
it slots in one line before `casualRewrite`; in `FileTranscriptionService`
it runs on the completed transcript.

## Settings UI

New `SettingsSection.dictionary`:

- **Vocabulary card**: rows with hover delete, inline add field, a
  "23 of 100" counter (add field disables at the cap), caption noting that
  vocabulary biases live dictation only and fewer words work better.
- **Replacements card**: `heard → written` rows with hover delete, two-field
  add row, one global "Whole words only" toggle, caption noting replacements
  apply everywhere and run before the Text Style rewrite.
- Empty states explain each list in one sentence (Insights style).
- Icon `character.book.closed`; subtitle "Words AppleWispr should recognize,
  and corrections it should make."

The sections pin test (`settingsSectionsStayFocusedOnImplementedFeatures`)
gains `.dictionary`.

## Edge cases

- Second-language sessions share the dictionary (v1; noted in the pane).
- Symbols (`@`, `.com`, `#`) in replacements are a feature.
- No confirmations on delete; no reordering in v1 (list order = apply order).

## Test plan

- Pure `DictionaryReplacements` suite: case-insensitivity, exact-case output,
  whole-words on/off, ordering, no-match passthrough, symbols.
- `AppSettings` suite: persistence round-trip, stable keys, 100/1000 cap
  enforcement, duplicate rejection.
- Sections pin test updated.
- HUDRenderTests unchanged (no visual impact).
- Full suite green before the work is considered done.

## v2 upgrade paths (not in v1)

- **>100 vocabulary words with true bias**: compiled
  `SFCustomLanguageModelData` (pronunciations, phrase counts, per-locale,
  async compile on dictionary edits — Apple's "Recognizing speech in live
  audio" sample does exactly this), or a hybrid keeping the top-100 by usage
  in contextual strings with the long tail on the text pass.
- **Auto-learn**: mine saved transcript history offline
  (the `superwhisper-trainer` pattern) or watch post-insertion edits in the
  target AX element (the Wispr Flow pattern). Parity backlog item #7.
- **Per-profile dictionaries** once the global list proves itself.
