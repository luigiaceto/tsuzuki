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
        #expect(anime.anilistID > 0)
        #expect(!anime.episodes.isEmpty)
        let urls = try await provider.streamURLs(anime, episode: anime.episodes[0])
        #expect(urls.first?.path().hasPrefix("/playlist/") == true) // HLS first
        #expect(urls.allSatisfy { $0.scheme == "https" })
        print("stream:", urls.map { $0.host() ?? "" }, anime.name, anime.episodes.count, "episodi")
    }

    @Test func latestAndAniList() async throws {
        #expect(try await !provider.latest().isEmpty)
        let now = Season.current()
        let seasonal = try await AniList.seasonal(year: now.year, season: now.season)
        #expect(!seasonal.isEmpty)
        let match = await Matching.match(seasonal[0], provider: provider)
        print("match:", seasonal[0].title, "->", match.best?.name ?? "nessuno", match.candidates.count)
    }
}
