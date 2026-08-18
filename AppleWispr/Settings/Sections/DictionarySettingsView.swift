import SwiftUI

struct DictionarySettingsView: View {
  @Bindable var settings: AppSettings

  @Environment(\.colorSchemeContrast) private var contrast
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  @State private var newVocabularyWord = ""
  @State private var newHeard = ""
  @State private var newWritten = ""
  @FocusState private var vocabularyFieldFocused: Bool
  @FocusState private var heardFieldFocused: Bool

  /// Deduplicated source for ForEach id:\.self — avoids duplicate-id crash
  /// even if an older defaults blob somehow contained duplicates. UserDictionary
  /// already dedupes on decode, this is a view-level guard.
  private var dedupedVocabulary: [String] {
    var seen = Set<String>()
    var result: [String] = []
    for word in settings.dictionary.vocabulary {
      let lower = word.lowercased()
      if seen.insert(lower).inserted {
        result.append(word)
      }
    }
    return result
  }

  var body: some View {
    Form {
      transcriberSection
      vocabularyRowsSection
      vocabularyInputSection
      replacementsRowsSection
      replacementsInputSection
      replacementsOptionsSection
    }
    .formStyle(.grouped)
    .scrollContentBackground(.hidden)
    .contentMargins(.top, 8, for: .scrollContent)
    .scrollEdgeEffectStyleSoftIfAvailable()
    .onAppear {
      guard !reduceMotion else { return }
      // Defer one runloop so Form has laid out before focusing,
      // avoiding a clipped scroll jump on first appear.
      DispatchQueue.main.async {
        vocabularyFieldFocused = true
      }
    }
  }

  private var transcriberSection: some View {
    Section {
      Toggle(isOn: $settings.useDictationTranscriber) {
        VStack(alignment: .leading, spacing: 2) {
          Text("Bias live dictation with vocabulary")
          Text("Uses DictationTranscriber so your words bias recognition. Off uses SpeechTranscriber.")
            .font(.caption)
            .foregroundStyle(.secondary)
        }
      }
      .toggleStyle(.switch)
    } header: {
      Text("Recognition")
    } footer: {
      Text("SpeechTranscriber is the default — same accuracy as before. Turn on to let vocabulary bias live dictation.")
        .font(.caption)
    }
  }

  // MARK: - Vocabulary

  private var vocabularyRowsSection: some View {
    Section("Vocabulary") {
      if dedupedVocabulary.isEmpty {
        ContentUnavailableView(
          "No Vocabulary",
          systemImage: "text.book.closed",
          description: Text("Add names, products, and jargon you use — AppleWispr will learn to spell them right.")
        )
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isStaticText)
      } else {
        ForEach(dedupedVocabulary, id: \.self) { word in
          HStack(spacing: 12) {
            Label(word, systemImage: "textformat")
              .labelStyle(.titleOnly)
              .lineLimit(1)
              .truncationMode(.tail)
            Spacer()
            Button {
              removeVocabulary(word)
            } label: {
              Image(systemName: "trash")
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
                .frame(width: 22, height: 22)
                .background(Color.primary.opacity(0.06), in: Circle())
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .contentShape(Rectangle())
            .accessibilityLabel("Remove \(word)")
            .help("Remove \(word)")
          }
        }
      }
    }
  }

  private var vocabularyInputSection: some View {
    Section {
      HStack(spacing: 8) {
        TextField("Add a word — e.g. GraphQL", text: $newVocabularyWord)
          .textFieldStyle(.roundedBorder)
          .focused($vocabularyFieldFocused)
          .focusable()
          .defaultFocus($vocabularyFieldFocused, true)
          .onSubmit { addVocabulary() }
          .accessibilityLabel("New vocabulary word")
        Button {
          addVocabulary()
        } label: {
          Text("Add")
        }
        .buttonStyle(.glass)
        .disabled(addVocabularyDisabled)
      }

      HStack(spacing: 6) {
        Text(vocabularyCountLabel)
          .font(.caption)
          .foregroundStyle(.secondary)
        if settings.dictionary.vocabulary.count > UserDictionary.vocabularyBiasCap {
          Text("· first \(UserDictionary.vocabularyBiasCap) bias recognition")
            .font(.caption)
            .foregroundStyle(.secondary)
        }
      }

      Text("Fewer words work better — add only the ones AppleWispr gets wrong. Vocabulary biases live dictation; all words are kept for future use.")
        .font(.caption)
        .foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)
    }
  }

  // MARK: - Replacements

  private var replacementsRowsSection: some View {
    Section("Replacements") {
      if settings.dictionary.replacements.isEmpty {
        ContentUnavailableView(
          "No Replacements",
          systemImage: "arrow.left.arrow.right",
          description: Text("Fix a word AppleWispr always gets wrong — e.g. heard “Draught” → written “Draft”.")
        )
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isStaticText)
      } else {
        ForEach(settings.dictionary.replacements) { replacement in
          HStack(spacing: 8) {
            Text(replacement.heard)
              .lineLimit(1)
              .foregroundStyle(.secondary)
            Image(systemName: "arrow.right")
              .font(.caption2.weight(.medium))
              .foregroundStyle(.tertiary)
            Text(replacement.written)
              .lineLimit(1)
              .fontWeight(.medium)
            Spacer()
            Button {
              removeReplacement(id: replacement.id)
            } label: {
              Image(systemName: "trash")
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
                .frame(width: 22, height: 22)
                .background(Color.primary.opacity(0.06), in: Circle())
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .contentShape(Rectangle())
            .accessibilityLabel("Remove replacement \(replacement.heard)")
            .help("Remove replacement")
          }
        }
      }
    }
  }

  private var replacementsInputSection: some View {
    Section {
      HStack(spacing: 8) {
        TextField("Heard — what AppleWispr writes", text: $newHeard)
          .textFieldStyle(.roundedBorder)
          .focused($heardFieldFocused)
          .focusable()
          .accessibilityLabel("Heard text")
        TextField("Written — what you want", text: $newWritten)
          .textFieldStyle(.roundedBorder)
          .focusable()
          .onSubmit { addReplacement() }
          .accessibilityLabel("Written text")
        Button {
          addReplacement()
        } label: {
          Text("Add")
        }
        .buttonStyle(.glass)
        .disabled(addReplacementDisabled)
      }

      Text("\(settings.dictionary.replacements.count) replacements")
        .font(.caption)
        .foregroundStyle(.secondary)
    } footer: {
      Text("Replacements run everywhere — live dictation and file transcripts — before the Text Style rewrite.")
        .font(.caption)
    }
  }

  private var replacementsOptionsSection: some View {
    Section {
      Toggle(isOn: $settings.dictionary.replacementsWholeWords) {
        VStack(alignment: .leading, spacing: 2) {
          Text("Whole words only")
          Text("Only replace when the heard form stands alone — so “you” won’t change “your”")
            .font(.caption)
            .foregroundStyle(.secondary)
        }
      }
      .toggleStyle(.switch)
    }
  }

  // MARK: - Helpers (keep cap logic exactly as before)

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

// MARK: - macOS 26 Availability Helpers

private extension View {
  @ViewBuilder
  func scrollEdgeEffectStyleSoftIfAvailable() -> some View {
    if #available(macOS 26.0, *) {
      scrollEdgeEffectStyle(.soft, for: .all)
    } else {
      self
    }
  }
}
