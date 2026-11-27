import Foundation
import Observation
import TsuzukiCore

@MainActor @Observable
final class AppModel {
    static let refreshInterval: TimeInterval = 6 * 3600

    let store: Store?
    var entries: [LibraryEntry] = []
    var latest: [Anime] = []
    var error: String?

    var provider: AnimeUnity {
        AnimeUnity(baseURL: UserDefaults.standard.string(forKey: "baseURL") ?? AnimeUnity.defaultBaseURL)
    }

    init(store: Store? = nil) {
        do {
            // TSUZUKI_DB lets development runs keep away from the real library
            let url = ProcessInfo.processInfo.environment["TSUZUKI_DB"].map { URL(fileURLWithPath: $0) } ?? Store.defaultURL
            self.store = try store ?? Store(url: url)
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
        if let fresh = try? await provider.latest() { latest = fresh }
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
                try? store?.markChecked(item.anime.ref)
            }
        }
        if !stale.isEmpty { reload() }
    }

    private func attempt(_ body: () throws -> Void) {
        do { try body() } catch { self.error = error.localizedDescription }
    }
}

/// What the player window is opened with.
struct PlayRequest: Codable, Hashable {
    var anime: Anime
    var episode: String
}
