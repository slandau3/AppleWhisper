# Transcript History Design

Date: 2026-08-21
Status: approved direction (capture on by default, forever retention, text only)

## Purpose

Every transcription AppleWispr produces lands and disappears. This adds a
local, searchable transcript history so dictated words and dropped files can
be found again later. It answers "what did I dictate on Tuesday?" without
leaving the app, and gives Drop Transcription's saved files a browsable index
beyond the Finder folders they land in.

## Decisions already made

- Capture defaults **on**, controlled by a Settings toggle.
- Retention is **forever**: nothing auto-deletes; deletion is explicit.
- Storage is **text plus metadata only** — audio is discarded exactly as today.
- Display lives in a **new Settings section**, not a separate window.
- Both sources record: Direct Dictation and Drop Transcription.

## Non-goals

- No iCloud/cloud sync. The database never leaves Application Support.
- No re-transcription from stored audio (no audio is stored).
- No editing of stored transcripts; history is read-only apart from deletion.

## Storage

New module folder `AppleWispr/History/`. The database is SQLite through the
system `sqlite3` C API — no third-party wrapper, keeping the dependency count
at Sparkle alone (a binding decision to raise, not make).

- Path: `~/Library/Application Support/AppleWispr/transcripts.sqlite`
  (created on demand; directory too).
- WAL journal mode: a reader in Settings never blocks the writer mid-session.
- Schema v1:

```sql
CREATE TABLE IF NOT EXISTS transcripts (
  id            INTEGER PRIMARY KEY,
  created_at    REAL    NOT NULL,   -- Date.timeIntervalSinceReferenceDate
  source        TEXT    NOT NULL,   -- 'dictation' | 'drop'
  text          TEXT    NOT NULL,
  language_tag  TEXT,               -- e.g. "en-US"; nil where unknown
  duration      REAL,               -- seconds spoken / media length
  source_file   TEXT                -- drop only: the media file's URL
);
```

- Search v1 is `LIKE` over `text` with escaping. FTS5 is the upgrade path if
  corpus size ever makes that slow; the query seam hides it.
- If the database file fails to open because it is corrupt, it is moved aside
  (`transcripts.corrupt-<timestamp>`) and recreated. History loss beats a
  wedged app.

### TranscriptStore

An actor owning one connection. Every call is safe to fire-and-forget from a
session's tail; failures are logged (`Logger(subsystem:)`) and swallowed by
design — history must never be able to break dictation, including by being
slow. The pure rules worth pinning in tests live in the model type, not the
store: word counting, snippet extraction around a match, age formatting.

API sketch:

```swift
actor TranscriptStore {
  func insert(_ draft: StoredTranscript.Draft) async
  func recent(limit: Int, offset: Int) async -> [StoredTranscript]
  func search(_ query: String, limit: Int) async -> [StoredTranscript]
  func delete(ids: [Int64]) async
  func deleteAll() async
  var count: Int64
}
```

### StoredTranscript

A value type: `id`, `createdAt`, `source`, `text`, `languageTag`,
`duration`, `sourceFileURL`. Its `Draft` subtype is what producers build;
identifiers belong to the store. Snippet and word-count helpers here are
pure and unit-tested.

## Capture wiring

- `AppSettings` gains `savesTranscriptHistory` (default true). The defaults
  key string is load-bearing and documented there.
- **Dictation:** in `DirectDictationController.finishRecognition`, after the
  paste effect has been issued — strictly after insertion, never before, per
  the latency rule — a detached task drafts and inserts. Cancelled sessions,
  rejected begins, and empty finals record nothing.
- **Drop:** when a `StagedTranscript` is written, its text, source media URL,
  and duration are inserted alongside. The card flow itself is untouched.
- Both paths check the settings toggle before drafting. Turning capture off
  stops new writes; existing rows stay until deleted.

## Settings surface

New `SettingsSections.history` case ("History"), placed before Insights.
The pane, built from the existing `Components/` design system:

1. A `Card` holding the capture toggle and a "Clear History…" destructive
   button (confirmation dialog; reports how many rows went).
2. A searchable transcript list below: newest first, each row showing the
   relative date, a source glyph (waveform vs document), language tag where
   present, and a two-line snippet. Row actions: Copy Text; Reveal in Finder
   for drop-sourced rows whose media still exists.
3. Search filters across full text server-side (the store's `search`), not in
   memory, so the pane stays flat no matter how large history grows.
4. Empty states follow the Dictionary pane's pattern.

## Testing

Pure seams get the tests, per repo convention:

- `StoredTranscriptTests` — word counts, snippet extraction, edge cases
  (empty text, match at boundaries, multi-byte input).
- `TranscriptStoreTests` — against a temp-directory database (the volatile
  suite pattern): insert/query round-trip, search incl. escaping (`%`, `_`),
  delete, count, corrupt-file recovery, schema creation idempotence.
- Settings window test extended for the new section, matching the existing
  NavigationSplitView test.

No microphone, no window server, no speech permission required.

## Sequencing

1. Model + store + tests (no UI, no wiring).
2. Capture wiring behind the settings toggle.
3. Settings section UI.
4. Manual live run: dictate, drop, browse, clear.
