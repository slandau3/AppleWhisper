import Foundation
import SQLite3
import os

/// The local transcript database: one SQLite file, one connection, owned by
/// this actor so every statement runs serially without locks.
///
/// History must never be able to break dictation, including by failing: a
/// store that cannot open or write logs and answers empty instead of throwing.
/// Callers fire-and-forget inserts from a session's tail; nothing here is on
/// the insertion path.
actor TranscriptStore {
  private static let logger = Logger(
    subsystem: "com.slandau.AppleWispr",
    category: "history"
  )

  static func defaultDatabaseURL() -> URL {
    let support = FileManager.default.urls(
      for: .applicationSupportDirectory,
      in: .userDomainMask
    )[0]
    return support
      .appending(component: "AppleWispr", directoryHint: .isDirectory)
      .appending(path: "transcripts.sqlite")
  }

  /// Nil when the database is unusable; every method then no-ops quietly.
  private var db: OpaquePointer?
  private let url: URL

  nonisolated var databaseURL: URL { url }

  init(url: URL = TranscriptStore.defaultDatabaseURL()) {
    self.url = url
    db = Self.open(url: url)
  }

  // MARK: - Reading

  func recent(limit: Int, offset: Int = 0) async -> [StoredTranscript] {
    guard let db else { return [] }
    let sql = """
      SELECT id, created_at, source, text, language_tag, duration, source_file
      FROM transcripts
      ORDER BY created_at DESC, id DESC
      LIMIT ? OFFSET ?
      """
    var statement: OpaquePointer?
    defer { sqlite3_finalize(statement) }
    guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK,
      sqlite3_bind_int(statement, 1, Int32(limit)) == SQLITE_OK,
      sqlite3_bind_int(statement, 2, Int32(offset)) == SQLITE_OK
    else {
      Self.logFailure("read recent", code: sqlite3_errcode(db))
      return []
    }
    return Self.rows(from: statement)
  }

  /// Case-insensitive full-text search with `%`/`_` treated literally, not
  /// as wildcards the query author never typed.
  func search(_ query: String, limit: Int) async -> [StoredTranscript] {
    let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
    guard let db, !trimmed.isEmpty else { return [] }
    let sql = """
      SELECT id, created_at, source, text, language_tag, duration, source_file
      FROM transcripts
      WHERE text LIKE ? ESCAPE '\\'
      ORDER BY created_at DESC, id DESC
      LIMIT ?
      """
    var statement: OpaquePointer?
    defer { sqlite3_finalize(statement) }
    guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK,
      sqlite3_bind_text(
        statement, 1, Self.escapedLikePattern(for: trimmed), -1, sqliteTransient
      ) == SQLITE_OK,
      sqlite3_bind_int(statement, 2, Int32(limit)) == SQLITE_OK
    else {
      Self.logFailure("search", code: sqlite3_errcode(db))
      return []
    }
    return Self.rows(from: statement)
  }

  var count: Int64 {
    guard let db else { return 0 }
    var statement: OpaquePointer?
    defer { sqlite3_finalize(statement) }
    guard sqlite3_prepare_v2(db, "SELECT count(*) FROM transcripts", -1, &statement, nil) == SQLITE_OK,
      sqlite3_step(statement) == SQLITE_ROW
    else {
      Self.logFailure("count", code: sqlite3_errcode(db))
      return 0
    }
    return sqlite3_column_int64(statement, 0)
  }

  // MARK: - Writing

  func insert(_ draft: StoredTranscript.Draft) async {
    guard let db else { return }
    let sql = """
      INSERT INTO transcripts
        (created_at, source, text, language_tag, duration, source_file)
      VALUES (?, ?, ?, ?, ?, ?)
      """
    var statement: OpaquePointer?
    defer { sqlite3_finalize(statement) }
    guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK else {
      Self.logFailure("prepare insert", code: sqlite3_errcode(db))
      return
    }

    sqlite3_bind_double(statement, 1, draft.createdAt.timeIntervalSinceReferenceDate)
    sqlite3_bind_text(statement, 2, draft.source.rawValue, -1, sqliteTransient)
    sqlite3_bind_text(statement, 3, draft.text, -1, sqliteTransient)
    if let tag = draft.languageTag {
      sqlite3_bind_text(statement, 4, tag, -1, sqliteTransient)
    } else {
      sqlite3_bind_null(statement, 4)
    }
    if let duration = draft.duration {
      sqlite3_bind_double(statement, 5, duration)
    } else {
      sqlite3_bind_null(statement, 5)
    }
    if let file = draft.sourceFileURL {
      sqlite3_bind_text(statement, 6, file.path(percentEncoded: false), -1, sqliteTransient)
    } else {
      sqlite3_bind_null(statement, 6)
    }

    guard sqlite3_step(statement) == SQLITE_DONE else {
      Self.logFailure("insert", code: sqlite3_errcode(db))
      return
    }
  }

  func delete(ids: [Int64]) async {
    guard let db, !ids.isEmpty else { return }
    let sql = "DELETE FROM transcripts WHERE id IN (\(ids.map { String($0) }.joined(separator: ",")))"
    execute(sql, named: "delete")
  }

  func deleteAll() async {
    execute("DELETE FROM transcripts", named: "delete all")
  }

  private func execute(_ sql: String, named name: String) {
    guard let db else { return }
    var error: UnsafeMutablePointer<CChar>?
    defer { sqlite3_free(error) }
    guard sqlite3_exec(db, sql, nil, nil, &error) == SQLITE_OK else {
      let detail = error.map { String(cString: $0) } ?? "unknown error"
      Self.logger.fault("history: \(name, privacy: .public) failed: \(detail, privacy: .public)")
      return
    }
  }

  // MARK: - Opening

  /// Opens (creating if needed) the schema at `url`. A file that cannot be
  /// opened is quarantined beside itself once and recreated; a second
  /// failure leaves the store inert rather than throwing at callers.
  private static func open(url: URL) -> OpaquePointer? {
    let directory = url.deletingLastPathComponent()
    do {
      try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    } catch {
      logger.fault(
        "history: cannot create \(directory.path, privacy: .public): \(error.localizedDescription, privacy: .public)"
      )
      return nil
    }

    var db: OpaquePointer?
    let flags = SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE
    guard sqlite3_open_v2(url.path(percentEncoded: false), &db, flags, nil) == SQLITE_OK else {
      logger.fault("history: cannot open \(url.path, privacy: .public)")
      sqlite3_close(db)
      return nil
    }
    // A reader in Settings must never block the writer mid-session.
    if sqlite3_exec(db, "PRAGMA journal_mode=WAL;", nil, nil, nil) != SQLITE_OK {
      // WAL is an optimization, not a requirement; keep going without it.
      logger.notice("history: WAL unavailable; continuing with the default journal")
    }
    guard createSchema(db) else {
      sqlite3_close(db)
      // The usual cause is a corrupt or foreign file where the database
      // should be. Quarantine it and start over once; history loss beats a
      // wedged app.
      quarantine(url)
      var retry: OpaquePointer?
      let reopened = sqlite3_open_v2(url.path(percentEncoded: false), &retry, flags, nil) == SQLITE_OK
        && createSchema(retry)
      if !reopened {
        logger.fault("history: database unusable even after recreation")
        sqlite3_close(retry)
        return nil
      }
      return retry
    }
    return db
  }

  private static func createSchema(_ db: OpaquePointer?) -> Bool {
    let sql = """
      CREATE TABLE IF NOT EXISTS transcripts (
        id            INTEGER PRIMARY KEY,
        created_at    REAL    NOT NULL,
        source        TEXT    NOT NULL,
        text          TEXT    NOT NULL,
        language_tag  TEXT,
        duration      REAL,
        source_file   TEXT
      );
      """
    return sqlite3_exec(db, sql, nil, nil, nil) == SQLITE_OK
  }

  private static func quarantine(_ url: URL) {
    let moved = url.deletingLastPathComponent().appending(
      path: "transcripts.corrupt-\(Int(Date.now.timeIntervalSinceReferenceDate)).sqlite"
    )
    try? FileManager.default.moveItem(at: url, to: moved)
    logger.fault("history: unreadable database moved to \(moved.path, privacy: .public)")
  }

  // MARK: - Helpers

  private static func logFailure(_ what: String, code: Int32) {
    logger.fault("history: \(what, privacy: .public) failed with sqlite code \(code)")
  }

  /// Wraps the needle in `%…%` and escapes the characters LIKE treats
  /// specially, so a search for `100%` finds `100%`, not every row.
  static func escapedLikePattern(for query: String) -> String {
    let escaped = query
      .replacingOccurrences(of: "\\", with: "\\\\")
      .replacingOccurrences(of: "%", with: "\\%")
      .replacingOccurrences(of: "_", with: "\\_")
    return "%\(escaped)%"
  }

  private static func rows(from statement: OpaquePointer?) -> [StoredTranscript] {
    var rows: [StoredTranscript] = []
    while sqlite3_step(statement) == SQLITE_ROW {
      let id = sqlite3_column_int64(statement, 0)
      let createdAt = Date(timeIntervalSinceReferenceDate: sqlite3_column_double(statement, 1))
      let source = StoredTranscript.Source(
        rawValue: String(cString: sqlite3_column_text(statement, 2))
      ) ?? .dictation
      let text = String(cString: sqlite3_column_text(statement, 3))
      let languageTag = sqlite3_column_type(statement, 4) == SQLITE_NULL
        ? nil : String(cString: sqlite3_column_text(statement, 4))
      let duration = sqlite3_column_type(statement, 5) == SQLITE_NULL
        ? nil : TimeInterval(sqlite3_column_double(statement, 5))
      let sourceFile = sqlite3_column_type(statement, 6) == SQLITE_NULL
        ? nil : URL(filePath: String(cString: sqlite3_column_text(statement, 6)))

      rows.append(
        StoredTranscript(
          id: id,
          createdAt: createdAt,
          source: source,
          text: text,
          languageTag: languageTag,
          duration: duration,
          sourceFileURL: sourceFile
        )
      )
    }
    return rows
  }
}

/// `SQLITE_TRANSIENT` tells SQLite to copy bound strings before the call
/// returns; the constant is a raw pointer value, not a symbol, so it is
/// rebuilt here.
private let sqliteTransient = unsafeBitCast(
  OpaquePointer(bitPattern: -1),
  to: sqlite3_destructor_type.self
)
