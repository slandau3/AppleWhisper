import Foundation

/// The user's global dictionary: words the recognizer should spell right and
/// corrections applied to every transcript. Caps live here, not in the view,
/// so the rules are testable and the UI cannot break them.
struct UserDictionary: Equatable, Codable, Sendable {
  struct Replacement: Equatable, Codable, Identifiable, Sendable {
    let id: UUID
    /// What the recognizer writes today.
    var heard: String
    /// What it should write instead.
    var written: String

    init(id: UUID = UUID(), heard: String, written: String) {
      self.id = id
      self.heard = heard
      self.written = written
    }

    static func == (lhs: Replacement, rhs: Replacement) -> Bool {
      lhs.heard.caseInsensitiveCompare(rhs.heard) == .orderedSame
        && lhs.written.caseInsensitiveCompare(rhs.written) == .orderedSame
    }
  }

  static let vocabularyCap = 500
  static let replacementsCap = 1000

  /// How many vocabulary words actually bias recognition. Apple’s
  /// contextualStrings caps at 100 — rest are stored but only help the
  /// text pass. Keeps the UX uncapped while the model stays happy.
  static let vocabularyBiasCap = 100

  private(set) var vocabulary: [String] = []
  private(set) var replacements: [Replacement] = []
  /// Matches whole words only, so "you" never rewrites inside "your".
  var replacementsWholeWords: Bool = true

  private enum CodingKeys: String, CodingKey {
    case vocabulary
    case replacements
    case replacementsWholeWords
  }

  init() {}

  init(from decoder: Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    let decodedVocabulary = try container.decodeIfPresent([String].self, forKey: .vocabulary) ?? []
    let decodedReplacements = try container.decodeIfPresent([Replacement].self, forKey: .replacements) ?? []
    let decodedWholeWords = try container.decodeIfPresent(Bool.self, forKey: .replacementsWholeWords) ?? true
    var seen = Set<String>()
    var deduped: [String] = []
    for word in decodedVocabulary {
      let trimmed = word.trimmingCharacters(in: .whitespacesAndNewlines)
      guard !trimmed.isEmpty else { continue }
      let lower = trimmed.lowercased()
      guard !seen.contains(lower) else { continue }
      seen.insert(lower)
      deduped.append(trimmed)
    }
    vocabulary = Array(deduped.prefix(Self.vocabularyCap))
    var seenHeard = Set<String>()
    var dedupedReplacements: [Replacement] = []
    for replacement in decodedReplacements {
      let trimmedHeard = replacement.heard.trimmingCharacters(in: .whitespacesAndNewlines)
      let trimmedWritten = replacement.written.trimmingCharacters(in: .whitespacesAndNewlines)
      guard !trimmedHeard.isEmpty, !trimmedWritten.isEmpty else { continue }
      let lowerHeard = trimmedHeard.lowercased()
      guard !seenHeard.contains(lowerHeard) else { continue }
      seenHeard.insert(lowerHeard)
      if trimmedHeard == replacement.heard && trimmedWritten == replacement.written {
        dedupedReplacements.append(replacement)
      } else {
        dedupedReplacements.append(Replacement(id: replacement.id, heard: trimmedHeard, written: trimmedWritten))
      }
    }
    replacements = Array(dedupedReplacements.prefix(Self.replacementsCap))
    replacementsWholeWords = decodedWholeWords
  }

  func encode(to encoder: Encoder) throws {
    var container = encoder.container(keyedBy: CodingKeys.self)
    try container.encode(vocabulary, forKey: .vocabulary)
    try container.encode(replacements, forKey: .replacements)
    try container.encode(replacementsWholeWords, forKey: .replacementsWholeWords)
  }

  mutating func addVocabulary(_ word: String) {
    let trimmed = word.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else { return }
    guard vocabulary.count < Self.vocabularyCap else { return }
    guard !vocabulary.contains(where: { $0.compare(trimmed, options: .caseInsensitive) == .orderedSame }) else { return }
    vocabulary.append(trimmed)
  }

  mutating func removeVocabulary(_ word: String) {
    vocabulary.removeAll { $0.compare(word, options: .caseInsensitive) == .orderedSame }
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

  mutating func removeReplacement(id: UUID) {
    replacements.removeAll { $0.id == id }
  }
}
