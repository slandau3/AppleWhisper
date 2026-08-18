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
