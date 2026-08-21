import Foundation

/// The deterministic post-recognition pass: replaces heard forms with written
/// forms, case-insensitively, before the Text Style rewrite sees the text.
/// Idempotent — running it on already-replaced text changes nothing — which is
/// what makes the post-rewrite safety net safe (pinned by test).
struct DictionaryReplacements: Sendable {
  /// One rule in compiled form. A struct rather than a tuple: named fields
  /// read better and the compiler stays quiet about large tuples.
  private struct Matcher: Sendable {
    /// Lowercased heard form, for the substring path.
    let heardLowercased: String
    let written: String
    /// Whole-word matcher, compiled once. Nil when the pass runs in
    /// substring mode, which never consults it.
    let wholeWordRegex: NSRegularExpression?
  }

  private let wholeWords: Bool
  private let matchers: [Matcher]

  init(_ dictionary: UserDictionary) {
    wholeWords = dictionary.replacementsWholeWords
    // Compiled once per pass rather than per rule per apply: the safety net
    // runs the whole pass twice per session, and regex compilation inside the
    // loop made that cost scale with dictionary size.
    matchers = dictionary.replacements.map { rule in
      let heardLowercased = rule.heard.lowercased()
      let pattern = #"(?<!\w)"#
        + NSRegularExpression.escapedPattern(for: rule.heard)
        + #"(?!\w)"#
      let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive])
      return Matcher(
        heardLowercased: heardLowercased,
        written: rule.written,
        wholeWordRegex: regex
      )
    }
  }

  func apply(to text: String) -> String {
    guard !matchers.isEmpty else { return text }
    var result = text
    for matcher in matchers {
      result = wholeWords
        ? replaceWholeWord(matcher, in: result)
        : replaceSubstring(matcher, in: result)
    }
    return result
  }

  private func replaceWholeWord(_ matcher: Matcher, in text: String) -> String {
    guard let regex = matcher.wholeWordRegex else { return text }
    return regex.stringByReplacingMatches(
      in: text,
      range: NSRange(text.startIndex..., in: text),
      withTemplate: NSRegularExpression.escapedTemplate(for: matcher.written)
    )
  }

  private func replaceSubstring(_ matcher: Matcher, in text: String) -> String {
    text.replacingOccurrences(
      of: matcher.heardLowercased,
      with: matcher.written,
      options: [.caseInsensitive]
    )
  }
}
