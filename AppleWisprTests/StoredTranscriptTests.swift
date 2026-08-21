import Foundation
import Testing
@testable import AppleWispr

struct StoredTranscriptTests {
  private func transcript(
    _ text: String,
    source: StoredTranscript.Source = .dictation,
    languageTag: String? = "en-US",
    duration: TimeInterval? = nil,
    file: URL? = nil
  ) -> StoredTranscript {
    StoredTranscript(
      id: 1,
      createdAt: Date(timeIntervalSinceReferenceDate: 800_000_000),
      source: source,
      text: text,
      languageTag: languageTag,
      duration: duration,
      sourceFileURL: file
    )
  }

  // MARK: - Word counting

  @Test func wordCountDelegatesToUsageMetrics() {
    #expect(transcript("one two three").wordCount == 3)
    #expect(transcript("").wordCount == 0)
  }

  // MARK: - Snippets

  @Test func shortTextIsReturnedUnchanged() {
    let row = transcript("Hello there")
    #expect(row.snippet(around: "", limit: 40) == "Hello there")
  }

  @Test func newlinesFlattenToOneSpace() {
    let row = transcript("first line\nsecond line")
    #expect(row.snippet(around: "", limit: 40) == "first line second line")
  }

  @Test func longTextWithoutMatchTruncatesFromTheHead() {
    let row = transcript(String(repeating: "word ", count: 30).trimmingCharacters(in: .whitespaces))
    let snippet = row.snippet(around: "zzz", limit: 20)
    #expect(snippet.hasSuffix("…"))
    #expect(!snippet.hasPrefix("…"))
    #expect(snippet.count <= 21)
  }

  @Test func matchIsCentredWithEllipsesOnBothSides() {
    let head = String(repeating: "a ", count: 40)
    let tail = String(repeating: "b ", count: 40)
    let row = transcript(head + "needle here " + tail)
    let snippet = row.snippet(around: "needle", limit: 24)
    #expect(snippet.contains("needle here"))
    #expect(snippet.hasPrefix("…"))
    #expect(snippet.hasSuffix("…"))
  }

  @Test func searchMatchesCaseInsensitively() {
    let row = transcript("The Quick Brown Fox")
    #expect(row.snippet(around: "quick brown", limit: 50).contains("Quick Brown"))
  }
}
