import Foundation
import Testing
@testable import AppleWispr

/// Exercises the store against a throwaway database file, per the volatile
/// suite pattern: real SQL, no Application Support, nothing to clean up.
@Suite struct TranscriptStoreTests {
  private func makeStore() -> TranscriptStore {
    TranscriptStore(
      url: FileManager.default.temporaryDirectory
        .appending(component: "transcripts-\(UUID().uuidString).sqlite")
    )
  }

  private func draft(
    _ text: String,
    source: StoredTranscript.Source = .dictation,
    languageTag: String? = "en-US",
    duration: TimeInterval? = 3,
    file: URL? = nil,
    createdAt: Date = Date.now
  ) -> StoredTranscript.Draft {
    var pending = StoredTranscript.Draft(
      source: source,
      text: text,
      languageTag: languageTag,
      duration: duration,
      sourceFileURL: file
    )
    pending.createdAt = createdAt
    return pending
  }

  @Test func insertAndReadRoundTripsEveryField() async {
    let store = makeStore()
    let created = Date(timeIntervalSinceReferenceDate: 800_000_000)
    let media = URL(filePath: "/tmp/memo.m4a")
    await store.insert(
      draft(
        "Hello from dictation",
        languageTag: "de-DE",
        duration: 4.5,
        createdAt: created
      )
    )
    await store.insert(
      draft(
        "/Users/x/notes.txt contents",
        source: .drop,
        languageTag: nil,
        duration: nil,
        file: media,
        createdAt: created.addingTimeInterval(10)
      )
    )

    let rows = await store.recent(limit: 10)
    #expect(rows.count == 2)

    let newest = rows[0]
    #expect(newest.source == .drop)
    #expect(newest.text == "/Users/x/notes.txt contents")
    #expect(newest.languageTag == nil)
    #expect(newest.duration == nil)
    #expect(newest.sourceFileURL == media)

    let oldest = rows[1]
    #expect(oldest.source == .dictation)
    #expect(oldest.text == "Hello from dictation")
    #expect(oldest.languageTag == "de-DE")
    #expect(oldest.duration == 4.5)
    #expect(oldest.sourceFileURL == nil)
  }

  @Test func recentOrdersNewestFirst() async {
    let store = makeStore()
    let base = Date(timeIntervalSinceReferenceDate: 800_000_000)
    for offset in [20, 5, 12] {
      await store.insert(draft("t\(offset)", createdAt: base.addingTimeInterval(TimeInterval(offset))))
    }
    let rows = await store.recent(limit: 10)
    #expect(rows.map { $0.text } == ["t20", "t12", "t5"])
  }

  @Test func searchFindsTextCaseInsensitively() async {
    let store = makeStore()
    await store.insert(draft("Grapefruit season begins"))
    await store.insert(draft("nothing relevant here"))

    let hits = await store.search("grapefruit", limit: 10)
    #expect(hits.count == 1)
    #expect(hits[0].text == "Grapefruit season begins")
  }

  @Test func searchTreatsWildcardsLiterally() async {
    let store = makeStore()
    await store.insert(draft("Progress hit 100% today"))
    await store.insert(draft("snake_case_names are nice"))
    await store.insert(draft("plain text row"))

    #expect(await store.search("100%", limit: 10).count == 1)
    #expect(await store.search("snake_case", limit: 10).count == 1)
  }

  @Test func aBareWildcardOnlyMatchesRowsThatContainIt() async {
    let store = makeStore()
    await store.insert(draft("plain text row"))
    await store.insert(draft("another plain row"))

    // Unescaped, `%` and `_` are LIKE wildcards and would match every row.
    #expect(await store.search("%", limit: 10).isEmpty)
    #expect(await store.search("_", limit: 10).isEmpty)
  }

  @Test func emptySearchAnswersEmptyRatherThanEverything() async {
    let store = makeStore()
    await store.insert(draft("something"))
    #expect(await store.search("", limit: 10).isEmpty)
    #expect(await store.search("   ", limit: 10).isEmpty)
  }

  @Test func deleteRemovesOnlyTheNamedRows() async {
    let store = makeStore()
    await store.insert(draft("keep me"))
    await store.insert(draft("delete me"))
    let doomed = await store.search("delete me", limit: 1)

    await store.delete(ids: doomed.map { $0.id })

    let remaining = await store.recent(limit: 10)
    #expect(remaining.map { $0.text } == ["keep me"])
    let count = await store.count
    #expect(count == 1)
  }

  @Test func deleteAllClearsEverything() async {
    let store = makeStore()
    await store.insert(draft("one"))
    await store.insert(draft("two"))

    await store.deleteAll()

    let rows = await store.recent(limit: 10)
    #expect(rows.isEmpty)
    let count = await store.count
    #expect(count == 0)
  }

  @Test func reopeningTheSameFileKeepsTheRows() async {
    let url = FileManager.default.temporaryDirectory
      .appending(component: "transcripts-\(UUID().uuidString).sqlite")
    let first = TranscriptStore(url: url)
    await first.insert(draft("survives a relaunch"))

    // A second store over the same file is the relaunch path.
    let second = TranscriptStore(url: url)
    let rows = await second.recent(limit: 10)
    #expect(rows.map { $0.text } == ["survives a relaunch"])
  }

  @Test func aCorruptDatabaseIsQuarantinedAndRecreated() async throws {
    let url = FileManager.default.temporaryDirectory
      .appending(component: "transcripts-\(UUID().uuidString).sqlite")
    try Data("this is not a database".utf8).write(to: url)

    let store = TranscriptStore(url: url)
    await store.insert(draft("written after recovery"))

    let rows = await store.recent(limit: 10)
    #expect(rows.map { $0.text } == ["written after recovery"])

    // The old file was moved aside, not destroyed.
    let siblings = try FileManager.default.contentsOfDirectory(
      at: url.deletingLastPathComponent(),
      includingPropertiesForKeys: nil
    )
    #expect(siblings.contains { $0.lastPathComponent.hasPrefix("transcripts.corrupt-") })
  }
}
