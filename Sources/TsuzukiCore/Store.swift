import Foundation
import SQLite3

public struct LibraryEntry: Hashable, Sendable, Identifiable {
    public var anime: Anime
    public var currentEpisode: String
    public var inWatchlist: Bool
    public var isFavorite: Bool
    public var episodesCheckedAt: Date
    public var id: String { anime.ref }
}

public enum LibraryList: String, Sendable { case watchlist = "in_watchlist", favorites = "is_favorite" }

/// Tsuzuki's own SQLite database: one row per anime ever saved or watched.
@MainActor
public final class Store {
    public static let schemaVersion: Int32 = 1
    nonisolated(unsafe) private var db: OpaquePointer?

    public static var defaultURL: URL {
        let dir = URL.applicationSupportDirectory.appending(path: "Tsuzuki", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appending(path: "tsuzuki.sqlite3")
    }

    public init(url: URL = Store.defaultURL) throws {
        guard sqlite3_open(url.path, &db) == SQLITE_OK else { throw storeError() }
        try exec("""
            CREATE TABLE IF NOT EXISTS library (
                ref TEXT NOT NULL PRIMARY KEY,
                anime_json TEXT NOT NULL,
                current_episode TEXT NOT NULL DEFAULT '0',
                in_watchlist INTEGER NOT NULL DEFAULT 0,
                is_favorite INTEGER NOT NULL DEFAULT 0,
                episodes_checked_at REAL NOT NULL DEFAULT 0,
                updated_at REAL NOT NULL
            )
            """)
        let version = try query("PRAGMA user_version") { sqlite3_column_int($0, 0) }.first ?? 0
        if version == 0 { try exec("PRAGMA user_version = \(Self.schemaVersion)") }
        // a schema change bumps schemaVersion and migrates here, instead of asking the user to reset
        guard version <= Self.schemaVersion else { throw ProviderError("Database creato da una versione più recente di Tsuzuki") }
    }

    deinit { sqlite3_close(db) }

    // MARK: reads

    /// Most recently updated first.
    public func entries() throws -> [LibraryEntry] {
        try query("SELECT ref, anime_json, current_episode, in_watchlist, is_favorite, episodes_checked_at FROM library ORDER BY updated_at DESC", row: entry)
            .compactMap { $0 }
    }

    public func entry(_ ref: String) throws -> LibraryEntry? {
        try query("SELECT ref, anime_json, current_episode, in_watchlist, is_favorite, episodes_checked_at FROM library WHERE ref = ?", [ref], row: entry)
            .first ?? nil
    }

    // MARK: writes

    /// Adds or removes the anime; progress already watched is kept either way.
    public func toggle(_ list: LibraryList, _ anime: Anime) throws {
        let isOn = try entry(anime.ref).map { list == .watchlist ? $0.inWatchlist : $0.isFavorite } ?? false
        try upsert(anime)
        try run("UPDATE library SET \(list.rawValue) = ?, updated_at = ? WHERE ref = ?", [isOn ? 0 : 1, Date.now.timeIntervalSince1970, anime.ref])
    }

    /// Progress only moves forward: rewatching an older episode keeps the mark where it was.
    public func saveProgress(_ anime: Anime, episode: String) throws {
        let current = try entry(anime.ref)?.currentEpisode ?? "0"
        try upsert(anime)
        try run("UPDATE library SET current_episode = ?, updated_at = ? WHERE ref = ?",
                [episodeValue(episode) > episodeValue(current) ? episode : current, Date.now.timeIntervalSince1970, anime.ref])
    }

    /// Fresh data from AnimeUnity; the ref may have changed (relink), so the row follows it.
    public func refreshed(oldRef: String, _ anime: Anime) throws {
        if oldRef != anime.ref, try entry(anime.ref) != nil {
            try run("DELETE FROM library WHERE ref = ?", [anime.ref]) // shortcut: keeps the old row's progress, drops the duplicate
        }
        try run("UPDATE library SET ref = ?, anime_json = ?, episodes_checked_at = ? WHERE ref = ?",
                [anime.ref, try json(anime), Date.now.timeIntervalSince1970, oldRef])
    }

    public func markChecked(_ ref: String) throws {
        try run("UPDATE library SET episodes_checked_at = ? WHERE ref = ?", [Date.now.timeIntervalSince1970, ref])
    }

    private func upsert(_ anime: Anime) throws {
        try run("""
            INSERT INTO library (ref, anime_json, updated_at) VALUES (?, ?, ?)
            ON CONFLICT(ref) DO UPDATE SET anime_json = excluded.anime_json
            """, [anime.ref, try json(anime), Date.now.timeIntervalSince1970])
    }

    // MARK: SQLite plumbing

    private func json(_ anime: Anime) throws -> String {
        String(decoding: try JSONEncoder().encode(anime), as: UTF8.self)
    }

    private func entry(_ s: OpaquePointer) -> LibraryEntry? {
        guard let anime = try? JSONDecoder().decode(Anime.self, from: Data(text(s, 1).utf8)) else { return nil }
        return LibraryEntry(
            anime: anime,
            currentEpisode: text(s, 2),
            inWatchlist: sqlite3_column_int(s, 3) != 0,
            isFavorite: sqlite3_column_int(s, 4) != 0,
            episodesCheckedAt: Date(timeIntervalSince1970: sqlite3_column_double(s, 5))
        )
    }

    private func text(_ s: OpaquePointer, _ i: Int32) -> String {
        sqlite3_column_text(s, i).map { String(cString: $0) } ?? ""
    }

    private func exec(_ sql: String) throws {
        guard sqlite3_exec(db, sql, nil, nil, nil) == SQLITE_OK else { throw storeError() }
    }

    private func run(_ sql: String, _ params: [Any]) throws {
        _ = try query(sql, params) { _ in () }
    }

    private func query<T>(_ sql: String, _ params: [Any] = [], row: (OpaquePointer) -> T) throws -> [T] {
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let stmt else { throw storeError() }
        defer { sqlite3_finalize(stmt) }
        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        for (i, param) in params.enumerated() {
            let index = Int32(i + 1)
            switch param {
            case let v as String: sqlite3_bind_text(stmt, index, v, -1, transient)
            case let v as Int: sqlite3_bind_int64(stmt, index, Int64(v))
            case let v as Double: sqlite3_bind_double(stmt, index, v)
            default: preconditionFailure("unsupported SQLite parameter \(param)")
            }
        }
        var rows: [T] = []
        while true {
            switch sqlite3_step(stmt) {
            case SQLITE_ROW: rows.append(row(stmt))
            case SQLITE_DONE: return rows
            default: throw storeError()
            }
        }
    }

    private func storeError() -> ProviderError {
        ProviderError("Errore database: \(String(cString: sqlite3_errmsg(db)))")
    }
}
