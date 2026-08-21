import SwiftUI

/// The History pane: whether finished transcriptions are saved at all, and a
/// searchable list of what has been. Search runs against the store, not in
/// memory, so the pane stays flat no matter how large history grows.
struct HistorySettingsView: View {
  @Bindable var settings: AppSettings
  let store: TranscriptStore

  @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
  @Environment(\.colorSchemeContrast) private var contrast

  @State private var rows: [StoredTranscript] = []
  @State private var query = ""
  @State private var total = Int64(0)
  @State private var isConfirmingClear = false

  /// One page of rows is plenty for a browsing pane; search narrows instead
  /// of paging.
  private static let pageSize = 200

  var body: some View {
    VStack(alignment: .leading, spacing: 16) {
      captureCard
      searchField
      transcriptList
    }
    .task(id: query) {
      if !query.isEmpty {
        // Debounce so mid-word keystrokes do not hammer the database.
        try? await Task.sleep(for: .milliseconds(250))
      }
      await reload()
    }
    .confirmationDialog(
      "Clear transcript history?",
      isPresented: $isConfirmingClear
    ) {
      Button("Delete \(total) transcripts", role: .destructive) {
        Task {
          await store.deleteAll()
          await reload()
        }
      }
      Button("Cancel", role: .cancel) {}
    } message: {
      Text(
        "Every stored transcription is removed from this Mac. Text files that "
          + "Drop Transcription already saved elsewhere are not touched."
      )
    }
  }

  private func reload() async {
    total = await store.count
    rows = query.isEmpty
      ? await store.recent(limit: Self.pageSize)
      : await store.search(query, limit: Self.pageSize)
  }

  // MARK: - Capture

  private var captureCard: some View {
    SettingsCard(title: "CAPTURE") {
      Toggle("Save transcript history", isOn: $settings.savesTranscriptHistory)
        .toggleStyle(.switch)
        .padding(.vertical, 8)
      HStack(alignment: .firstTextBaseline) {
        Text("Everything AppleWispr transcribes stays on this Mac until you clear it.")
          .font(.caption)
          .foregroundStyle(.secondary)
        Spacer()
        Button("Clear History…", role: .destructive) {
          isConfirmingClear = true
        }
        .disabled(total == 0)
      }
      .padding(.bottom, 8)
    }
  }

  // MARK: - Search

  private var searchField: some View {
    HStack(spacing: 8) {
      Image(systemName: "magnifyingglass")
        .foregroundStyle(.secondary)
      TextField("Search transcripts", text: $query)
        .textFieldStyle(.plain)
      if !query.isEmpty {
        Button {
          query = ""
        } label: {
          Image(systemName: "xmark.circle.fill")
            .foregroundStyle(.secondary)
        }
        .buttonStyle(.plain)
      }
      Text("\(total)")
        .font(.caption.monospacedDigit())
        .foregroundStyle(.secondary)
        .help("Transcripts stored")
    }
    .padding(.horizontal, 10)
    .padding(.vertical, 7)
    .background {
      let shape = RoundedRectangle(cornerRadius: 9, style: .continuous)
      if #available(macOS 26.0, *), !reduceTransparency {
        shape
          .fill(.clear)
          .glassEffect(.regular, in: shape)
      } else if reduceTransparency {
        shape.fill(Color(nsColor: .controlBackgroundColor))
      } else {
        shape.fill(SettingsTheme.cardMaterial)
      }
    }
    .overlay {
      RoundedRectangle(cornerRadius: 9, style: .continuous)
        .stroke(
          Color.primary.opacity(contrast == .increased ? 0.18 : 0.08),
          lineWidth: 1
        )
    }
  }

  // MARK: - List

  @ViewBuilder
  private var transcriptList: some View {
    if rows.isEmpty {
      emptyState
    } else {
      LazyVStack(alignment: .leading, spacing: 0) {
        ForEach(rows) { row in
          HistoryRowView(row: row, query: query)
          Divider()
        }
      }
      .background {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        if #available(macOS 26.0, *), !reduceTransparency {
          shape
            .fill(.clear)
            .glassEffect(.regular, in: shape)
        } else if reduceTransparency {
          shape.fill(Color(nsColor: .controlBackgroundColor))
        } else {
          shape.fill(SettingsTheme.cardMaterial)
        }
      }
      .overlay {
        RoundedRectangle(cornerRadius: 12, style: .continuous)
          .stroke(
            Color.primary.opacity(contrast == .increased ? 0.18 : 0.08),
            lineWidth: 1
          )
      }
      .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
  }

  @ViewBuilder
  private var emptyState: some View {
    VStack(spacing: 6) {
      Image(systemName: "text.badge.clock")
        .font(.title2)
        .foregroundStyle(.secondary)
      Text(emptyTitle)
        .font(.headline)
      Text(emptyDetail)
        .font(.caption)
        .foregroundStyle(.secondary)
        .multilineTextAlignment(.center)
    }
    .frame(maxWidth: .infinity)
    .padding(.vertical, 40)
  }

  private var emptyTitle: String {
    query.isEmpty ? "No transcripts yet" : "No matches"
  }

  private var emptyDetail: String {
    if query.isEmpty {
      return "Dictate something or drop a media file, and it will appear here."
    }
    return "Nothing in your history contains \"\(query)\"."
  }
}

/// One transcript row: source glyph, snippet, metadata, and the actions.
private struct HistoryRowView: View {
  let row: StoredTranscript
  let query: String

  private static let relativeDate = RelativeDateTimeFormatter()

  var body: some View {
    HStack(spacing: 12) {
      Image(systemName: row.source.symbol)
        .foregroundStyle(.secondary)
        .frame(width: 18)

      VStack(alignment: .leading, spacing: 2) {
        Text(row.snippet(around: query, limit: 120))
          .font(.callout)
          .lineLimit(2)
        Text(metadata)
          .font(.caption)
          .monospacedDigit()
          .foregroundStyle(.secondary)
      }

      Spacer(minLength: 0)

      Menu {
        Button("Copy Text") {
          NSPasteboard.general.clearContents()
          NSPasteboard.general.setString(row.text, forType: .string)
        }
        if let file = row.sourceFileURL,
          FileManager.default.fileExists(atPath: file.path(percentEncoded: false)) {
          Button("Reveal Media in Finder") {
            NSWorkspace.shared.activateFileViewerSelecting([file])
          }
        }
      } label: {
        Image(systemName: "ellipsis.circle")
          .foregroundStyle(.secondary)
      }
      .menuStyle(.borderlessButton)
      .menuIndicator(.hidden)
      .frame(width: 24)
    }
    .padding(.horizontal, 14)
    .padding(.vertical, 9)
    .contentShape(Rectangle())
  }

  private var metadata: String {
    var parts = [Self.relativeDate.localizedString(for: row.createdAt, relativeTo: .now)]
    if let tag = row.languageTag, !tag.isEmpty {
      parts.append(tag)
    }
    let words = row.wordCount
    parts.append("\(words) word\(words == 1 ? "" : "s")")
    return parts.joined(separator: " · ")
  }
}
