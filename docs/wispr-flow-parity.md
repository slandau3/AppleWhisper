# Wispr Flow parity

Feature-by-feature comparison against Wispr Flow (the reference product), scoped
to what matters on macOS desktop. Mobile-only, team, and cloud features are
listed once as out of scope.

Legend: ✅ have · 🟡 partial · ❌ missing · ⚪ out of scope

## Speak

| Wispr Flow | AppleWispr | Gap |
|---|---|---|
| Dictate into any app | ✅ paste insertion into the focused element | — |
| Push-to-talk (hold fn) | ✅ | — |
| Hands-free mode | ✅ quick-tap fn toggles a session | — |
| Whispering | ✅ model-level | — |
| Customizable shortcuts | ✅ rebindable, two language triggers | — |
| 100+ languages | 🟡 macOS ships ~30 locales | more locales only as Apple adds them |
| Language auto-detect among configured languages | 🟡 two languages, two keys, no guessing (deliberate, see CONTEXT.md) | Flow detects at session start; parity = 3+ configured languages with a per-session pick, or accept the key model |
| Microphone input device picker | ❌ | settings row; `AVCaptureDevice` list |

## Refine

| Wispr Flow | AppleWispr | Gap |
|---|---|---|
| Remove fillers | ✅ Casual / Very Casual profiles (on-device) | — |
| Auto punctuation | ✅ recognizer + profiles | — |
| Numbered lists / formatting | 🟡 partially via Casual prompt | explicit list-formatting pass |
| Backtrack (mid-session corrections) | ❌ | edit last insertion in place |
| Command Mode: "make this professional", "summarize", "press enter" | ❌ | biggest gap; the FoundationModels pipeline already exists — commands are another prompt class plus an enter-keystroke hook |
| "Press enter" tail command | ❌ | small once Command Mode lands |
| Smart Formatting (learns from your edits) | ❌ | needs the dictionary + edit-watching first |
| Scratchpad | ❌ | niche; revisit after Command Mode |

## Personalize

| Wispr Flow | AppleWispr | Gap |
|---|---|---|
| Dictionary: vocabulary words | ❌ | **the feature**. Apple hooks: `DictationTranscriber` on the live path + `AnalysisContext.contextualStrings` (up to 100 phrases) or a compiled `SFCustomLanguageModelData` with pronunciations |
| Dictionary: replacement rules (misspelling → correct) | ❌ | post-processing rule table, runs after recognition |
| Dictionary: auto-learn from corrections | ❌ | we hold the insertion target (AX element) — watch the inserted region for edits, Flow-style; distinctive-word filter |
| Dictionary: starred / priority / usage ranking | ❌ | small once the table exists |
| Snippets: voice triggers → text blocks (60-char trigger, 4k expansion, rich text, JSON import) | ❌ | match triggers against the transcript before insert; rich text via pasteboard items |
| Styles per app category (Personal / Work / Email / Other × formal / casual / very casual / excited) | 🟡 Text Style profiles exist but are global | per-app mapping — we already know the frontmost app; add "Formal"/"Excited" presets |
| Writing examples (learn your voice) | ❌ | FoundationModels sample prompts; low priority |
| Shared dictionary / snippets (team) | ⚪ | needs an account system |

## Build (developer dictation)

| Wispr Flow | AppleWispr | Gap |
|---|---|---|
| Syntax awareness / dev jargon | 🟡 via Custom profile prompt | a "code" preset if Custom proves weak |
| File tagging (v1/v2 filenames) | ❌ | tiny; maybe a snippet instead |
| Code-switched languages (Hinglish) | ⚪ | Apple model limitation |

## Desktop platform

| Wispr Flow | AppleWispr | Gap |
|---|---|---|
| Transcript history (Hub) | 🟡 Insights has stats only | per-session transcript list; copy/re-delete |
| Paste last transcript shortcut | ❌ | easy win — retain the last inserted text |
| Stats dashboards | ✅ Insights | — |
| Flow Bar / bubble customization | ⚪ | different paradigm; HUD size + visuals already cover it |
| Notes, Siri Shortcuts, widgets, mobile apps | ⚪ | out of scope |
| Meeting recorder | ⚪ | separate roadmap item (Live Captions) |

## Backlog, in v1 order

1. **Dictionary** — recognition bias (`DictationTranscriber` + contextual strings) + replacement rules + Settings UI + per-profile dictionaries. The whole point of this parity push.
2. **Snippets** — trigger matching + expansion table + Settings UI. Plain text v1, rich text after.
3. **Per-app styles** — map frontmost app → Text Style profile (Personal / Work / Email / Other defaults), formal + excited presets.
4. **Command Mode core** — "press enter", "new paragraph", "insert date/time", plus prompt-class commands ("summarize", "make professional") through the existing FoundationModels pipeline.
5. **Paste last transcript + transcript history** — cheap, high daily value.
6. **Backtrack** — edit the last insertion in place.
7. **Auto-learn dictionary** — watch post-insertion edits in the target field.
8. **Mic picker, file tagging, Smart Formatting** — polish once 1–5 land.
