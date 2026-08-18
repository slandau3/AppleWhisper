import SwiftUI

struct DictionarySettingsView: View {
  @Bindable var settings: AppSettings

  @Environment(\.colorSchemeContrast) private var contrast

  @State private var newVocabularyWord = ""
  @State private var newHeard = ""
  @State private var newWritten = ""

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
          Text("No vocabulary yet. Add names and jargon AppleWispr should spell right.")
            .font(.caption)
            .foregroundStyle(.white.opacity(contrast == .increased ? 0.72 : 0.48))
            .padding(.vertical, 10)
        } else {
          ForEach(settings.dictionary.vocabulary, id: \.self) { word in
            HStack(spacing: 12) {
              Text(word)
                .font(.system(size: 13))
                .foregroundStyle(.white.opacity(contrast == .increased ? 0.92 : 0.82))
                .lineLimit(1)
              Spacer()
              Button {
                removeVocabulary(word)
              } label: {
                Image(systemName: "trash")
                  .font(.system(size: 11, weight: .medium))
                  .foregroundStyle(.white.opacity(contrast == .increased ? 0.72 : 0.48))
              }
              .buttonStyle(.plain)
              .accessibilityLabel("Remove \(word)")
            }
            .padding(.vertical, 8)
            .overlay(alignment: .bottom) {
              Rectangle()
                .fill(.white.opacity(contrast == .increased ? 0.16 : 0.07))
                .frame(height: 1)
            }
          }
        }

        HStack(spacing: 8) {
          TextField("Add a word", text: $newVocabularyWord)
            .textFieldStyle(.roundedBorder)
            .font(.system(size: 13))
          Button {
            addVocabulary()
          } label: {
            Text("Add")
          }
          .buttonStyle(SettingsButtonStyle())
          .disabled(addVocabularyDisabled)
        }
        .padding(.top, 12)

        Text("\(settings.dictionary.vocabulary.count) of 100")
          .font(.caption)
          .foregroundStyle(.white.opacity(contrast == .increased ? 0.72 : 0.48))
          .padding(.top, 8)

        Text("Fewer words work better. Vocabulary biases live dictation only.")
          .font(.caption)
          .foregroundStyle(.white.opacity(contrast == .increased ? 0.72 : 0.48))
          .padding(.top, 4)
      }
    }
  }

  private var replacementsCard: some View {
    SettingsCard(title: "Replacements") {
      VStack(alignment: .leading, spacing: 0) {
        if settings.dictionary.replacements.isEmpty {
          Text("No replacements yet. Add corrections AppleWispr should make.")
            .font(.caption)
            .foregroundStyle(.white.opacity(contrast == .increased ? 0.72 : 0.48))
            .padding(.vertical, 10)
        } else {
          ForEach(settings.dictionary.replacements) { replacement in
            HStack(spacing: 12) {
              Text("\(replacement.heard) → \(replacement.written)")
                .font(.system(size: 13))
                .foregroundStyle(.white.opacity(contrast == .increased ? 0.92 : 0.82))
                .lineLimit(1)
              Spacer()
              Button {
                removeReplacement(id: replacement.id)
              } label: {
                Image(systemName: "trash")
                  .font(.system(size: 11, weight: .medium))
                  .foregroundStyle(.white.opacity(contrast == .increased ? 0.72 : 0.48))
              }
              .buttonStyle(.plain)
              .accessibilityLabel("Remove \(replacement.heard)")
            }
            .padding(.vertical, 8)
            .overlay(alignment: .bottom) {
              Rectangle()
                .fill(.white.opacity(contrast == .increased ? 0.16 : 0.07))
                .frame(height: 1)
            }
          }
        }

        HStack(spacing: 8) {
          TextField("Heard", text: $newHeard)
            .textFieldStyle(.roundedBorder)
            .font(.system(size: 13))
          TextField("Written", text: $newWritten)
            .textFieldStyle(.roundedBorder)
            .font(.system(size: 13))
          Button {
            addReplacement()
          } label: {
            Text("Add")
          }
          .buttonStyle(SettingsButtonStyle())
          .disabled(addReplacementDisabled)
        }
        .padding(.top, 12)

        SettingsRow(
          title: "Whole words only",
          description: "Only replace when the heard form stands alone"
        ) {
          Toggle("Whole words only", isOn: $settings.dictionary.replacementsWholeWords)
            .labelsHidden()
            .toggleStyle(.switch)
        }

        Text("Replacements apply everywhere and run before the Text Style rewrite.")
          .font(.caption)
          .foregroundStyle(.white.opacity(contrast == .increased ? 0.72 : 0.48))
          .padding(.top, 4)
      }
    }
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
    let trimmed = newVocabularyWord.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else { return }
    var dict = settings.dictionary
    dict.addVocabulary(trimmed)
    settings.dictionary = dict
    newVocabularyWord = ""
  }

  private func removeVocabulary(_ word: String) {
    var dict = settings.dictionary
    dict.removeVocabulary(word)
    settings.dictionary = dict
  }

  private func addReplacement() {
    let heard = newHeard.trimmingCharacters(in: .whitespacesAndNewlines)
    let written = newWritten.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !heard.isEmpty, !written.isEmpty else { return }
    var dict = settings.dictionary
    dict.addReplacement(heard: heard, written: written)
    settings.dictionary = dict
    newHeard = ""
    newWritten = ""
  }

  private func removeReplacement(id: UUID) {
    var dict = settings.dictionary
    dict.removeReplacement(id: id)
    settings.dictionary = dict
  }
}
