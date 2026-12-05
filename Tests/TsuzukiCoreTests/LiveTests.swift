import Foundation
import Testing
@testable import TsuzukiCore

/// Hits the real sites: run with `TSUZUKI_LIVE=1 swift test --filter Live`.
@Suite(.enabled(if: ProcessInfo.processInfo.environment["TSUZUKI_LIVE"] != nil))
struct LiveTests {
    let provider = AnimeUnity()

    @Test func searchLoadAndStream() async throws {
        let found = try #require(try await provider.search("frieren").first)
        let anime = try await provider.load(found)
        #expect(!anime.episodes.isEmpty)
        let urls = try await provider.streamURLs(anime, episode: anime.episodes[0])
        #expect(urls.first?.path().hasPrefix("/playlist/") == true) // HLS first
        #expect(urls.allSatisfy { $0.scheme == "https" })
        print("stream:", urls.map { $0.host() ?? "" }, anime.name, anime.episodes.count, "episodi")
    }

    @Test func downloadLinkServesVideo() async throws {
        let found = try #require(try await provider.search("frieren").first)
        let anime = try await provider.load(found)
        let url = try await provider.downloadURL(anime, episode: anime.episodes[0])
        var request = URLRequest(url: url)
        request.setValue("bytes=0-1048575", forHTTPHeaderField: "Range")
        request.setValue(AnimeUnity.userAgent, forHTTPHeaderField: "User-Agent")
        let start = Date()
        let (data, response) = try await URLSession.shared.data(for: request)
        let http = try #require(response as? HTTPURLResponse)
        print("download:", http.statusCode, http.value(forHTTPHeaderField: "Content-Type") ?? "",
              http.value(forHTTPHeaderField: "Content-Range") ?? "", data.count, "B in", Date().timeIntervalSince(start), "s")
        #expect([200, 206].contains(http.statusCode))
    }

    @Test func latestAndAniList() async throws {
        #expect(try await !provider.latest().isEmpty)
        let now = Season.current()
        let seasonal = try await AniList.seasonal(year: now.year, season: now.season)
        #expect(!seasonal.isEmpty)
        let match = try await Matching.match(seasonal[0], provider: provider)
        print("match:", seasonal[0].title, "->", match.best?.name ?? "nessuno", match.candidates.count)
    }
}
