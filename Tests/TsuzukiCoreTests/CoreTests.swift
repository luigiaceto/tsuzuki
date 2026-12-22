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

@Test func downloadURLFromEmbedPage() {
    let html = #"""
    <script>window.downloadUrl = 'https:\/\/vix-content.net\/download\/1?token=a&amp;expires=2';</script>
    <video src="https://cdn.example/x.mp4"></video>
    """#
    #expect(AnimeUnity.downloadURL(html) == "https://vix-content.net/download/1?token=a&expires=2")
    // ads, analytics and other links on the page are never used as a video source
    #expect(AnimeUnity.downloadURL(#"<video src="https://cdn.example/x.mp4"></video>"#) == nil)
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
                             genres: [], averageScore: 90)
    #expect(Matching.score(Anime(ref: "1", name: "Frieren: Beyond Journey's End"), listed) == 1)

    // a later season must prefer "X 3" over the first season "X"
    let season3 = ListedAnime(anilistID: 2, title: "The Apothecary Diaries Season 3", titles: ["The Apothecary Diaries Season 3"],
                              coverURL: "", genres: [], averageScore: 0)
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

@MainActor @Test func progressOnlyMovesForward() throws {
    let url = FileManager.default.temporaryDirectory.appending(path: "tsuzuki-\(UUID()).sqlite3")
    defer { try? FileManager.default.removeItem(at: url) }
    let store = try Store(url: url)
    let anime = makeAnime(episodes: ["1", "2", "3", "10", "12"])

    try store.saveProgress(anime, episode: "12")
    try store.saveProgress(anime, episode: "3") // rewatching an older scene
    #expect(try store.entry("4851")?.currentEpisode == "12")
    try store.saveProgress(anime, episode: "10") // "10" > "3" as text would be wrong, as numbers it is still behind 12
    #expect(try store.entry("4851")?.currentEpisode == "12")
}

@Test func invalidBaseURLThrowsInsteadOfCrashing() async {
    // typed in Settings: a space or a stray character must give an error, not crash the app
    let provider = AnimeUnity(baseURL: "https://anime unity.cx")
    await #expect(throws: ProviderError.self) { try await provider.search("frieren") }
    await #expect(throws: ProviderError.self) { try await provider.load(Anime(ref: "4851", name: "Frieren")) }
}

@Test func nextPlayableSkipsHiddenEpisodes() {
    // the site lists only 1 and 12 (2-11 hidden): after 1 the next playable is 12, not the missing 2
    let anime = makeAnime(episodes: ["1", "12"])
    #expect(anime.nextPlayable(after: "0")?.num == "1")
    #expect(anime.nextPlayable(after: "1")?.num == "12")
    #expect(anime.nextPlayable(after: "12")?.num == "12") // finished: the last one, to rewatch
    #expect(makeAnime(episodes: []).nextPlayable(after: "0") == nil)
}

@Test func remainingCountsListedEpisodesAfterCurrent() {
    let anime = makeAnime(episodes: ["1", "2", "12"])
    #expect(anime.remaining(after: "1") == 2)
    #expect(anime.remaining(after: "12") == 0)
    // a release the home page already shows counts too
    #expect(anime.remaining(after: "12", latest: [makeAnime(episodes: ["13"])]) == 1)
}

@Test func downloadFileNamesAreSafe() {
    let folder = URL(fileURLWithPath: "/Movies/Tsuzuki")
    #expect(Anime(ref: "1", name: "Re:Zero 1/2").downloadFile(episode: "3", in: folder).path
            == "/Movies/Tsuzuki/Re -Zero 1-2/Ep. 3.mp4")
    #expect(Anime(ref: "1", name: ".hack//SIGN").downloadFile(episode: "3", in: folder).path // a leading dot would hide it
            == "/Movies/Tsuzuki/hack--SIGN/Ep. 3.mp4")
}

/// A row written by version 0.2.0. If this fails, saved libraries would show up empty after the update:
/// give the new field a fallback when decoding, don't edit the JSON.
@Test func savedAnimeStillDecodes() throws {
    let json = #"""
    {"ref":"4851","name":"Frieren","status":"In corso","info":[{"label":"Voto","value":"9.1"}],"coverURL":"c","bannerURL":"b",
     "lastEpisode":"2","episodes":[{"num":"1","videoID":"v1"},{"num":"2","videoID":"v2"}]}
    """#
    let anime = try JSONDecoder().decode(Anime.self, from: Data(json.utf8))
    #expect(anime.episodes.count == 2 && anime.status == .ongoing && anime.info("Voto") == "9.1")
}
