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
}
