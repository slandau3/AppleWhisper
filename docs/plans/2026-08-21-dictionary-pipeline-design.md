# Dictionary Pipeline Design

Date: 2026-08-21
Status: implemented

## Goal

Re-enable the dormant `DictionaryReplacements` pass in its correct position:
on **finalized** text, with protection around the rewrite model, behind a
Settings toggle. Raw `SpeechTranscriber` output remains the recognition
engine; nothing touches recognition.

## Why the old experiment lost, and why this is different

August's attempt combined two mechanisms that were disabled together:

1. **Vocabulary biasing** (`contextualStrings`) — input-side, probabilistic,
   can perturb unrelated words. Stays removed.
2. **`DictionaryReplacements`** — output-side, deterministic string pass.
   Dormant since then, never evaluated on its own merits.

This design re-enables only (2), at the point where it composes cleanly:
streaming volatile results get overwritten mid-session, so replacements must
run on the finalized string.

## Pipeline order

```text
raw transcript
  → [if toggle on] DictionaryReplacements.apply   (deterministic)
  → Text Style rewrite (SystemLanguageModel), with protected terms in instructions
  → [if toggle on] DictionaryReplacements.apply   (safety net; idempotent)
  → insert → history
```

- The safety net is safe because the pass is idempotent (pinned by test):
  running it on already-replaced text changes nothing unless the model
  re-mangled a term, in which case it restores it.
- Protected terms: replacement targets (just written into the text) plus
  vocabulary words already present as substrings of the draft, capped at 30.
  They go into the session *instructions* ("keep these verbatim"), not the
  prompt, so the model treats them as spelling constraints rather than
  content.

## Settings

- New toggle **Apply replacements** in Settings → Dictionary
  (`dictionaryReplacementsEnabled`, default on, load-bearing key).
- Carried on the per-session snapshot (`DictationSessionSettings`) per
  ADR-0004, so a mid-session toggle flip cannot distort an in-flight session.
- Toggle off = exactly today's raw behavior.

## Tests

- Replacement idempotency (the safety-net guarantee).
- `protectedTerms(in:dictionary:)` selection rules.
- Heatmap regression: recorded days across a usage gap still light up
  (the Aug 18 + Aug 21 shape from the field report).
