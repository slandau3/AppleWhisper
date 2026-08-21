import Foundation
import Testing
@testable import AppleWispr

struct DictionaryReplacementsTests {
  @Test func noRulesLeavesTextAlone() {
    let applier = DictionaryReplacements(UserDictionary())
    #expect(applier.apply(to: "hello world") == "hello world")
  }
  @Test func matchesRegardlessOfCaseOutputsConfiguredCase() {
    var dict = UserDictionary()
    dict.addReplacement(heard: "todo", written: "TODO")
    #expect(DictionaryReplacements(dict).apply(to: "make a todo list") == "make a TODO list")
  }
  @Test func wholeWordsPreventsMidWordMatches() {
    var dict = UserDictionary()
    dict.addReplacement(heard: "you", written: "u")
    #expect(DictionaryReplacements(dict).apply(to: "your house") == "your house")
  }
  @Test func wholeWordsOffRewritesMidWord() {
    var dict = UserDictionary()
    dict.replacementsWholeWords = false
    dict.addReplacement(heard: "you", written: "u")
    #expect(DictionaryReplacements(dict).apply(to: "your house") == "ur house")
  }
  @Test func rulesApplyInListOrder() {
    var dict = UserDictionary()
    dict.addReplacement(heard: "a", written: "b")
    dict.addReplacement(heard: "b", written: "c")
    #expect(DictionaryReplacements(dict).apply(to: "a") == "c")
  }
  @Test func symbolsWork() {
    var dict = UserDictionary()
    dict.addReplacement(heard: "at sign", written: "@")
    #expect(DictionaryReplacements(dict).apply(to: "john at sign example") == "john @ example")
  }

  @Test func applyingTwiceIsIdempotent() {
    // The safety-net guarantee: the pass re-runs after the rewrite model, so
    // running it on already-replaced text must change nothing.
    var dict = UserDictionary()
    dict.addReplacement(heard: "talk of fi", written: "Talkify")
    dict.addReplacement(heard: "apple whisper", written: "AppleWispr")
    let pass = DictionaryReplacements(dict)
    let once = pass.apply(to: "I opened talk of fi in apple whisper today")
    #expect(pass.apply(to: once) == once)
    #expect(once == "I opened Talkify in AppleWispr today")
  }

  @Test @MainActor func protectedTermsPickWrittenFormsAndPresentVocabulary() {
    var dict = UserDictionary()
    dict.addReplacement(heard: "talk of fi", written: "Talkify")
    dict.addVocabulary("Kagi")
    dict.addVocabulary("AppleWispr")
    dict.addVocabulary("totally absent word")
    let terms = DirectDictationController.protectedTerms(
      in: "I opened Talkify today and searched with Kagi",
      dictionary: dict
    )
    // Written forms are always protected; vocabulary only when the draft
    // actually contains it, and the absent word never qualifies.
    #expect(terms.contains("Talkify"))
    #expect(terms.contains("Kagi"))
    #expect(!terms.contains("totally absent word"))
    #expect(terms.count == 2)
  }
}
