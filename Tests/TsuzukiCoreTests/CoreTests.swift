import Foundation
import Testing
@testable import TsuzukiCore

func makeAnime(_ ref: String = "4851", episodes: [String] = ["1", "2", "3"]) -> Anime {
    var anime = Anime(ref: ref, name: "Frieren")
    anime.updateEpisodes(episodes.map { Episode(num: $0, videoID: "v\($0)") })
    return anime
}

@Test func episodeValues() {
    #expect(episodeValue("12") == 12)
    #expect(episodeValue("1-12") == 12)
    #expect(episodeValue("abc") == 0)
}

@Test func updateEpisodesSortsSkipsSpecialsAndBumpsLast() {
    var anime = makeAnime(episodes: ["10", "2", "1", "0", "7.5"])
    #expect(anime.episodes.map(\.num) == ["1", "2", "10"])
    #expect(anime.lastEpisode == "10")
    anime.updateEpisodes([Episode(num: "2", videoID: "new")])
    #expect(anime.episode("2")?.videoID == "new")
    #expect(anime.episodes.count == 3)
}

@Test func overviewFindsNextEpisode() {
    let anime = makeAnime()
    #expect(anime.overview(current: "0") == ("3", "1"))
    #expect(anime.overview(current: "2") == ("3", "3"))
    #expect(anime.overview(current: "3") == ("3", "3"))
    // the home page knows about episode 4 before the saved copy does
    #expect(anime.overview(current: "3", latest: [makeAnime(episodes: ["4"])]) == ("4", "4"))
}

@Test func refsAndLanguages() {
    #expect(makeAnime("4851").language == "jpn")
    #expect(makeAnime("4851-ita").language == "ita")
    #expect(makeAnime("4851-ita").animeUnityID == "4851")
    let data: [String: Any] = ["id": 4851, "title": "Frieren", "variants": [["language": "ita"], ["language": "jpn"]]]
    #expect(AnimeUnity.languages(data) == ["jpn", "ita"])
    #expect(AnimeUnity.anime(data, language: "ita").name == "Frieren (ITA)")
    #expect(AnimeUnity.anime(data, language: "ita").ref == "4851-ita")
}

@Test func streamURLsFromEmbedPage() {
    let html = #"""
    <script>window.downloadUrl = 'https:\/\/vix-content.net\/download\/1?token=a&amp;expires=2';</script>
    <video src="https://cdn.example/x.mp4"></video>
    """#
    #expect(AnimeUnity.streamURLs(html) == ["https://vix-content.net/download/1?token=a&expires=2", "https://cdn.example/x.mp4"])
}

@Test func hlsURLFromEmbedPage() {
    let html = """
    <script>
        window.masterPlaylist = {
            params: {
                'token': 'abc123',
                'expires': '1800959722',
                'asn': '',
            },
            url: 'https://vixcloud.cc/playlist/330185',
        }
        window.canPlayFHD = true
        window.downloadUrl = 'https://au-d1-02.vix-content.net/download/1080p.mp4?token=x'
    </script>
    """
    #expect(AnimeUnity.hlsURL(html) == "https://vixcloud.cc/playlist/330185?token=abc123&expires=1800959722&h=1")
    #expect(AnimeUnity.hlsURL("<script>window.downloadUrl = 'x'</script>") == nil)
}

@Test func htmlUnescape() {
    #expect(unescapeHTML("{&quot;a&quot;:&#039;b&#39; &amp; &#233;}") == "{\"a\":'b' & é}")
}

@Test func titleVariantsRewriteSeasons() {
    #expect(titleVariants("Frieren Season 2") == ["Frieren Season 2", "Frieren- 2", "Frieren 2", "Frieren"])
    #expect(titleVariants("Dr. Stone: 3rd Season").contains("Dr. Stone 3"))
    #expect(titleVariants("  ") == [])
}

@Test func seasonMath() {
    #expect(Season.adjacent(year: 2026, season: .winter, offset: -1) == (2025, .fall))
    #expect(Season.adjacent(year: 2026, season: .fall, offset: 1) == (2027, .winter))
    #expect(Season.current(Date(timeIntervalSince1970: 1_790_000_000)).season == .summer) // Sept 2026: AniList summer is Jul-Sep
}

@Test func matchingScore() {
    #expect(Matching.similarity("frieren", "frieren") == 1)
    #expect(Matching.similarity("abc", "") == 0)
    #expect(Matching.normalize("Frieren: Beyond (ITA)") == "frieren beyond")
    let listed = ListedAnime(anilistID: 1, title: "Frieren", titles: ["Frieren: Beyond Journey's End"], coverURL: "",
                             episodes: 28, genres: [], averageScore: 90)
    #expect(Matching.score(Anime(ref: "1", name: "Frieren: Beyond Journey's End"), listed) == 1)

    // a later season must prefer "X 3" over the first season "X"
    let season3 = ListedAnime(anilistID: 2, title: "The Apothecary Diaries Season 3", titles: ["The Apothecary Diaries Season 3"],
                              coverURL: "", episodes: 0, genres: [], averageScore: 0)
    #expect(Matching.score(Anime(ref: "7770", name: "The Apothecary Diaries 3"), season3) == 1)
    #expect(Matching.score(Anime(ref: "4934", name: "The Apothecary Diaries"), season3) < 1)
    #expect(season3.searchTitles.contains("The Apothecary Diaries"))
}

@MainActor @Test func storeKeepsProgressAcrossToggles() throws {
    let url = FileManager.default.temporaryDirectory.appending(path: "tsuzuki-\(UUID()).sqlite3")
    defer { try? FileManager.default.removeItem(at: url) }
    let store = try Store(url: url)
    let anime = makeAnime()

    try store.saveProgress(anime, episode: "2")
    try store.toggle(.watchlist, anime)
    #expect(try store.entry("4851")?.inWatchlist == true)
    #expect(try store.entry("4851")?.currentEpisode == "2")

    try store.toggle(.watchlist, anime)
    try store.toggle(.favorites, anime)
    let entry = try #require(try store.entry("4851"))
    #expect(!entry.inWatchlist && entry.isFavorite && entry.currentEpisode == "2")
    #expect(entry.anime == anime)

    // relink: the row follows the new ref
    var moved = anime
    moved.ref = "9999"
    try store.refreshed(oldRef: "4851", moved)
    #expect(try store.entry("4851") == nil)
    #expect(try store.entry("9999")?.currentEpisode == "2")

    // reopening the same file keeps everything
    #expect(try Store(url: url).entries().count == 1)
}
