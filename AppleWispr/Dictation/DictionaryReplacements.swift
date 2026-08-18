import Foundation

/// The deterministic post-recognition pass: replaces heard forms with written forms, case-insensitively, before the Text Style rewrite sees the text.
struct DictionaryReplacements: Sendable {
  let dictionary: UserDictionary
  init(_ dictionary: UserDictionary) { self.dictionary = dictionary }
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
      let pattern = #"(?<!\w)"# + NSRegularExpression.escapedPattern(for: heard) + #"(?!\w)"#
      return (try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive])
        .stringByReplacingMatches(in: text, range: NSRange(text.startIndex..., in: text), withTemplate: NSRegularExpression.escapedTemplate(for: written))) ?? text
    }
    return text.replacingOccurrences(of: heard, with: written, options: [.caseInsensitive])
  }
}
