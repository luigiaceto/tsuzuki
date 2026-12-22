import Foundation
import Observation
import TsuzukiCore

@MainActor @Observable
final class AppModel {
    static let refreshInterval: TimeInterval = 6 * 3600

    let store: Store?
    var entries: [LibraryEntry] = []
    var latest: [Anime] = []
    /// Why the latest releases could not be loaded, nil when they were.
    var latestError: String?
    var error: String?
    /// What the single player window shows: setting it replaces the episode already playing.
    var nowPlaying: PlayRequest?

    var provider: AnimeUnity {
        AnimeUnity(baseURL: UserDefaults.standard.string(forKey: "baseURL") ?? AnimeUnity.defaultBaseURL)
    }

    init() {
        do {
            // TSUZUKI_DB lets development runs keep away from the real library
            let url = ProcessInfo.processInfo.environment["TSUZUKI_DB"].map { URL(fileURLWithPath: $0) } ?? Store.defaultURL
            self.store = try Store(url: url)
        } catch {
            self.store = nil
            self.error = error.localizedDescription
        }
        reload()
    }

    func entry(_ ref: String) -> LibraryEntry? { entries.first { $0.anime.ref == ref } }
    var watchlist: [LibraryEntry] { entries.filter(\.inWatchlist) }
    var favorites: [LibraryEntry] { entries.filter(\.isFavorite) }

    func reload() {
        guard let store else { return }
        attempt { entries = try store.entries() }
    }

    func toggle(_ list: LibraryList, _ anime: Anime) {
        attempt { try store?.toggle(list, anime) }
        reload()
    }

    func saveProgress(_ anime: Anime, episode: String) {
        attempt { try store?.saveProgress(anime, episode: episode) }
        reload()
    }

    /// The data on the detail page is fresher than the saved copy: keep it.
    func update(oldRef: String, _ anime: Anime) {
        guard entry(oldRef) != nil else { return }
        attempt { try store?.refreshed(oldRef: oldRef, anime) }
        reload()
    }

    func loadHome() async {
        do {
            latest = try await provider.latest()
            latestError = nil
        } catch {
            if !Task.isCancelled { latestError = error.localizedDescription }
            return // AnimeUnity can't be reached: checking the watchlist would fail too and mark it as checked
        }
        await refreshWatchlist()
    }

    /// Checks AnimeUnity for new episodes of the watchlist, at most every few hours per anime.
    func refreshWatchlist() async {
        let stale = watchlist.filter { Date.now.timeIntervalSince($0.episodesCheckedAt) >= Self.refreshInterval }
        for item in stale {
            do {
                let fresh = try await provider.load(item.anime)
                try store?.refreshed(oldRef: item.anime.ref, fresh)
            } catch {
                // leaving Home cancels the refresh: those anime were not checked, so don't mark them
                if Task.isCancelled { break }
                try? store?.markChecked(item.anime.ref)
            }
        }
        if !stale.isEmpty { reload() }
    }

    /// Episodes downloading now, file -> progress (0...1).
    var downloads: [URL: Double] = [:]

    func download(_ anime: Anime, _ episode: Episode) {
        let file = Downloads.file(anime, episode.num)
        guard downloads[file] == nil else { return }
        downloads[file] = 0
        Task {
            do {
                let url = try await provider.downloadURL(anime, episode: episode)
                try await Downloads.fetch(url, to: file) { self.downloads[file] = $0 } // the model lives as long as the app
            } catch {
                self.error = "Download dell'ep. \(episode.num) non riuscito: \(error.localizedDescription)"
            }
            downloads[file] = nil
        }
    }

    /// AniList lists don't change while the app is open: each is fetched once per session,
    /// so browsing seasons is instant and stays under AniList's requests-per-minute limit.
    private var aniListLists: [String: [ListedAnime]] = [:]

    func aniList(_ key: String, fetch: () async throws -> [ListedAnime]) async throws -> [ListedAnime] {
        if let cached = aniListLists[key] { return cached }
        let fresh = try await fetch()
        aniListLists[key] = fresh
        return fresh
    }

    private func attempt(_ body: () throws -> Void) {
        do { try body() } catch { self.error = error.localizedDescription }
    }
}

/// An episode to play in the player window.
struct PlayRequest: Hashable {
    var anime: Anime
    var episode: String
}
