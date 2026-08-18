import Foundation
import Testing
@testable import AppleWispr

struct UserDictionaryTests {
  @Test func emptyDictionaryAcceptsEverything() {
    let dict = UserDictionary()
    #expect(dict.vocabulary.isEmpty)
    #expect(dict.replacements.isEmpty)
  }

  @Test func vocabularyCapsAtFiveHundred() {
    var dict = UserDictionary()
    for index in 0..<600 {
      dict.addVocabulary("word\(index)")
    }
    #expect(dict.vocabulary.count == UserDictionary.vocabularyCap)
    #expect(UserDictionary.vocabularyCap == 500)
    #expect(UserDictionary.vocabularyBiasCap == 100)
  }

  @Test func duplicateVocabularyIsRejected() {
    var dict = UserDictionary()
    dict.addVocabulary("FigJam")
    dict.addVocabulary("figjam")
    #expect(dict.vocabulary == ["FigJam"])
  }

  @Test func blankEntriesAreRejected() {
    var dict = UserDictionary()
    dict.addVocabulary("   ")
    dict.addReplacement(heard: "  ", written: "x")
    #expect(dict.vocabulary.isEmpty)
    #expect(dict.replacements.isEmpty)
  }

  @Test func replacementsCapAtOneThousand() {
    var dict = UserDictionary()
    for index in 0..<1100 {
      dict.addReplacement(heard: "heard\(index)", written: "written\(index)")
    }
    #expect(dict.replacements.count == 1000)
  }

  @Test func codableRoundTripKeepsEverything() throws {
    var dict = UserDictionary()
    dict.addVocabulary("GraphQL")
    dict.addReplacement(heard: "cloud code", written: "Claude Code")
    dict.replacementsWholeWords = false
    let data = try JSONEncoder().encode(dict)
    let restored = try JSONDecoder().decode(UserDictionary.self, from: data)
    #expect(restored == dict)
  }
}
