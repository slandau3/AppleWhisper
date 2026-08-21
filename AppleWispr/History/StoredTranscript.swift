import Foundation

/// One transcription in the local history: what was said, when, and where it
/// came from. A pure value type — the store owns identifiers and persistence,
/// producers only build drafts, and every helper here is testable without a
/// database.
struct StoredTranscript: Identifiable, Equatable, Sendable {
  enum Source: String, Sendable {
    /// Direct Dictation: spoken, inserted into the focused control.
    case dictation
    /// Drop Transcription: a media file transcribed to a staged text file.
    case drop

    var symbol: String {
      switch self {
      case .dictation: "waveform"
      case .drop: "text.document"
      }
    }
  }

  let id: Int64
  let createdAt: Date
  let source: Source
  let text: String
  let languageTag: String?
  /// Seconds spoken (dictation) or media length (drop), where known.
  let duration: TimeInterval?
  /// Drop only: the media file the transcript came from, so the row can
  /// offer Reveal in Finder while that file still exists.
  let sourceFileURL: URL?

  /// What a producer builds. Identifiers and persistence stay with the store.
  struct Draft: Sendable, Equatable {
    var createdAt: Date
    var source: Source
    var text: String
    var languageTag: String?
    var duration: TimeInterval?
    var sourceFileURL: URL?

    init(
      createdAt: Date = .now,
      source: Source,
      text: String,
      languageTag: String? = nil,
      duration: TimeInterval? = nil,
      sourceFileURL: URL? = nil
    ) {
      self.createdAt = createdAt
      self.source = source
      self.text = text
      self.languageTag = languageTag
      self.duration = duration
      self.sourceFileURL = sourceFileURL
    }
  }

  /// The Insights counter, so history and usage can never disagree about
  /// what a word is.
  var wordCount: Int {
    UsageMetrics.wordCount(in: text)
  }

  /// A short excerpt for a list row: the text's head, or a window centred on
  /// the first match of `query` when searching. Newlines flatten to spaces so
  /// multi-paragraph transcripts read as one line.
  func snippet(around query: String, limit: Int) -> String {
    let flat = text.split(whereSeparator: \.isNewline).joined(separator: " ")
    guard flat.count > limit else { return flat }

    func tail(_ prefix: some StringProtocol) -> String {
      prefix.prefix(limit) + "…"
    }

    let needle = query.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !needle.isEmpty,
      let match = flat.range(
        of: needle,
        options: [.caseInsensitive, .diacriticInsensitive]
      )
    else {
      return tail(flat)
    }

    let matchLength = flat.distance(from: match.lowerBound, to: match.upperBound)
    let matchStart = flat.distance(from: flat.startIndex, to: match.lowerBound)
    let windowStart = max(0, matchStart - max(limit - matchLength, 0) / 2)
    let startIndex = flat.index(flat.startIndex, offsetBy: windowStart)
    let endIndex = flat.index(
      startIndex,
      offsetBy: limit,
      limitedBy: flat.endIndex
    ) ?? flat.endIndex

    var excerpt = String(flat[startIndex..<endIndex])
    if windowStart > 0 { excerpt = "…" + excerpt }
    if endIndex < flat.endIndex { excerpt += "…" }
    return excerpt
  }
}
