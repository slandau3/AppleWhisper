import SwiftUI

struct DictionarySettingsView: View {
  @Bindable var settings: AppSettings

  @Environment(\.colorSchemeContrast) private var contrast

  @State private var newVocabularyWord = ""
  @State private var newHeard = ""
  @State private var newWritten = ""
  @FocusState private var vocabularyFieldFocused: Bool
  @FocusState private var heardFieldFocused: Bool

  var body: some View {
    VStack(alignment: .leading, spacing: 20) {
      vocabularyCard
      replacementsCard
    }
  }

  private var vocabularyCard: some View {
    SettingsCard(title: "Vocabulary") {
      VStack(alignment: .leading, spacing: 0) {
        if settings.dictionary.vocabulary.isEmpty {
          HStack(spacing: 10) {
            Image(systemName: "text.book.closed")
              .font(.system(size: 13))
              .foregroundStyle(.white.opacity(contrast == .increased ? 0.5 : 0.32))
            Text("No vocabulary yet. Add names, products, and jargon you use — AppleWispr will learn to spell them right.")
              .font(.system(size: 12))
              .foregroundStyle(.white.opacity(contrast == .increased ? 0.72 : 0.48))
              .fixedSize(horizontal: false, vertical: true)
          }
          .padding(.vertical, 12)
          .padding(.horizontal, 2)
        } else {
          LazyVStack(alignment: .leading, spacing: 0) {
            ForEach(settings.dictionary.vocabulary, id: \.self) { word in
              HStack(spacing: 12) {
                Text(word)
                  .font(.system(size: 13))
                  .foregroundStyle(.white.opacity(contrast == .increased ? 0.92 : 0.82))
                  .lineLimit(1)
                  .truncationMode(.tail)
                Spacer()
                Button {
                  removeVocabulary(word)
                } label: {
                  Image(systemName: "trash")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.white.opacity(contrast == .increased ? 0.55 : 0.32))
                    .frame(width: 22, height: 22)
                    .background(Color.white.opacity(0.06), in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Remove \(word)")
                .help("Remove \(word)")
              }
              .padding(.vertical, 8)
              .overlay(alignment: .bottom) {
                Rectangle()
                  .fill(.white.opacity(contrast == .increased ? 0.12 : 0.06))
                  .frame(height: 0.5)
              }
            }
          }
        }

        HStack(spacing: 8) {
          TextField("Add a word — e.g. GraphQL", text: $newVocabularyWord)
            .textFieldStyle(.roundedBorder)
            .font(.system(size: 13))
            .focused($vocabularyFieldFocused)
            .onSubmit { addVocabulary() }
            .accessibilityLabel("New vocabulary word")
          Button {
            addVocabulary()
          } label: {
            Text("Add")
          }
          .buttonStyle(SettingsButtonStyle())
          .disabled(addVocabularyDisabled)
        }
        .padding(.top, 12)

        HStack(spacing: 6) {
          Text(vocabularyCountLabel)
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(.white.opacity(contrast == .increased ? 0.6 : 0.38))
          if settings.dictionary.vocabulary.count > UserDictionary.vocabularyBiasCap {
            Text("· first \(UserDictionary.vocabularyBiasCap) bias recognition")
              .font(.system(size: 11))
              .foregroundStyle(.white.opacity(contrast == .increased ? 0.5 : 0.32))
          }
        }
        .padding(.top, 8)

        Text("Fewer words work better — add only the ones AppleWispr gets wrong. Vocabulary biases live dictation; all words are kept for future use.")
          .font(.system(size: 11))
          .foregroundStyle(.white.opacity(contrast == .increased ? 0.62 : 0.42))
          .fixedSize(horizontal: false, vertical: true)
          .padding(.top, 4)
      }
    }
  }

  private var replacementsCard: some View {
    SettingsCard(title: "Replacements") {
      VStack(alignment: .leading, spacing: 0) {
        if settings.dictionary.replacements.isEmpty {
          HStack(spacing: 10) {
            Image(systemName: "arrow.left.arrow.right")
              .font(.system(size: 13))
              .foregroundStyle(.white.opacity(contrast == .increased ? 0.5 : 0.32))
            Text("No replacements yet. Fix a word AppleWispr always gets wrong — e.g. heard “Draught” → written “Draft”.")
              .font(.system(size: 12))
              .foregroundStyle(.white.opacity(contrast == .increased ? 0.72 : 0.48))
              .fixedSize(horizontal: false, vertical: true)
          }
          .padding(.vertical, 12)
          .padding(.horizontal, 2)
        } else {
          LazyVStack(alignment: .leading, spacing: 0) {
            ForEach(settings.dictionary.replacements) { replacement in
              HStack(spacing: 12) {
                Text("\(replacement.heard)")
                  .font(.system(size: 13))
                  .foregroundStyle(.white.opacity(contrast == .increased ? 0.82 : 0.62))
                  .lineLimit(1)
                Image(systemName: "arrow.right")
                  .font(.system(size: 9, weight: .medium))
                  .foregroundStyle(.white.opacity(0.28))
                Text(replacement.written)
                  .font(.system(size: 13, weight: .medium))
                  .foregroundStyle(.white.opacity(contrast == .increased ? 0.92 : 0.82))
                  .lineLimit(1)
                Spacer()
                Button {
                  removeReplacement(id: replacement.id)
                } label: {
                  Image(systemName: "trash")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.white.opacity(contrast == .increased ? 0.55 : 0.32))
                    .frame(width: 22, height: 22)
                    .background(Color.white.opacity(0.06), in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Remove replacement \(replacement.heard)")
                .help("Remove replacement")
              }
              .padding(.vertical, 8)
              .overlay(alignment: .bottom) {
                Rectangle()
                  .fill(.white.opacity(contrast == .increased ? 0.12 : 0.06))
                  .frame(height: 0.5)
              }
            }
          }
        }

        HStack(spacing: 8) {
          TextField("Heard — what AppleWispr writes", text: $newHeard)
            .textFieldStyle(.roundedBorder)
            .font(.system(size: 13))
            .focused($heardFieldFocused)
            .accessibilityLabel("Heard text")
          TextField("Written — what you want", text: $newWritten)
            .textFieldStyle(.roundedBorder)
            .font(.system(size: 13))
            .onSubmit { addReplacement() }
            .accessibilityLabel("Written text")
          Button {
            addReplacement()
          } label: {
            Text("Add")
          }
          .buttonStyle(SettingsButtonStyle())
          .disabled(addReplacementDisabled)
        }
        .padding(.top, 12)

        Text("\(settings.dictionary.replacements.count) replacements")
          .font(.system(size: 11, weight: .medium))
          .foregroundStyle(.white.opacity(contrast == .increased ? 0.6 : 0.38))
          .padding(.top, 8)

        SettingsRow(
          title: "Whole words only",
          description: "Only replace when the heard form stands alone — so “you” won’t change “your”"
        ) {
          Toggle("Whole words only", isOn: $settings.dictionary.replacementsWholeWords)
            .labelsHidden()
            .toggleStyle(.switch)
        }
        .padding(.top, 8)

        Text("Replacements run everywhere — live dictation and file transcripts — before the Text Style rewrite.")
          .font(.system(size: 11))
          .foregroundStyle(.white.opacity(contrast == .increased ? 0.62 : 0.42))
          .fixedSize(horizontal: false, vertical: true)
          .padding(.top, 4)
      }
    }
  }

  private var vocabularyCountLabel: String {
    let count = settings.dictionary.vocabulary.count
    if count == 0 { return "No words yet" }
    if count == 1 { return "1 word" }
    return "\(count) words"
  }

  private var addVocabularyDisabled: Bool {
    let trimmed = newVocabularyWord.trimmingCharacters(in: .whitespacesAndNewlines)
    return trimmed.isEmpty || settings.dictionary.vocabulary.count >= UserDictionary.vocabularyCap
  }

  private var addReplacementDisabled: Bool {
    let heard = newHeard.trimmingCharacters(in: .whitespacesAndNewlines)
    let written = newWritten.trimmingCharacters(in: .whitespacesAndNewlines)
    return heard.isEmpty || written.isEmpty || settings.dictionary.replacements.count >= UserDictionary.replacementsCap
  }

  private func addVocabulary() {
    guard !addVocabularyDisabled else { return }
    let trimmed = newVocabularyWord.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else { return }
    var dict = settings.dictionary
    dict.addVocabulary(trimmed)
    // Only clear if it actually added (not a duplicate)
    if dict.vocabulary.count != settings.dictionary.vocabulary.count {
      settings.dictionary = dict
      newVocabularyWord = ""
    }
    vocabularyFieldFocused = true
  }

  private func removeVocabulary(_ word: String) {
    var dict = settings.dictionary
    dict.removeVocabulary(word)
    settings.dictionary = dict
  }

  private func addReplacement() {
    guard !addReplacementDisabled else { return }
    let heard = newHeard.trimmingCharacters(in: .whitespacesAndNewlines)
    let written = newWritten.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !heard.isEmpty, !written.isEmpty else { return }
    var dict = settings.dictionary
    let before = dict.replacements.count
    dict.addReplacement(heard: heard, written: written)
    guard dict.replacements.count != before else { return }
    settings.dictionary = dict
    newHeard = ""
    newWritten = ""
    heardFieldFocused = true
  }

  private func removeReplacement(id: UUID) {
    var dict = settings.dictionary
    dict.removeReplacement(id: id)
    settings.dictionary = dict
  }
}
