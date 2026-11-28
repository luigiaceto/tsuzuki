import Foundation

public struct ListedAnime: Hashable, Sendable, Identifiable {
    public var anilistID: Int
    public var title: String
    public var titles: [String]
    public var coverURL: String
    public var genres: [String]
    public var averageScore: Int
    public var id: Int { anilistID }

    /// Titles to try on AnimeUnity, best first, with "Season 2"-style suffixes rewritten.
    public var searchTitles: [String] { unique(titles.flatMap { titleVariants($0) }) }

    /// Like searchTitles but without the bare base title, so "X Season 3" does not match "X" perfectly.
    var scoringTitles: [String] { unique(titles.flatMap { titleVariants($0, includeBase: false) }) }
}

public enum Season: String, CaseIterable, Sendable {
    case winter = "WINTER", spring = "SPRING", summer = "SUMMER", fall = "FALL"

    public var label: String { ["WINTER": "Inverno", "SPRING": "Primavera", "SUMMER": "Estate", "FALL": "Autunno"][rawValue]! }

    public static func current(_ date: Date = .now) -> (year: Int, season: Season) {
        let c = Calendar(identifier: .gregorian).dateComponents([.year, .month], from: date)
        return (c.year!, allCases[(c.month! - 1) / 3])
    }

    public static func adjacent(year: Int, season: Season, offset: Int) -> (year: Int, season: Season) {
        let index = allCases.firstIndex(of: season)! + offset
        let years = index >= 0 ? index / 4 : (index - 3) / 4 // floor division
        return (year + years, allCases[index - years * 4])
    }
}

public enum Ranking: String, Sendable {
    case popular = "TRENDING_DESC", top = "SCORE_DESC"
    public var label: String { self == .popular ? "Popolari" : "Top 100" }
}

public enum AniList {
    static let fields = "id title { romaji english native } synonyms coverImage { large extraLarge } genres averageScore isAdult"

    public static func seasonal(year: Int, season: Season) async throws -> [ListedAnime] {
        let query = """
        query ($year: Int, $season: MediaSeason, $page: Int) { Page(page: $page, perPage: 50) { pageInfo { hasNextPage }
          media(type: ANIME, seasonYear: $year, season: $season, sort: [POPULARITY_DESC, TRENDING_DESC]) { \(fields) } } }
        """
        return try await fetch(query, ["year": year, "season": season.rawValue], maxPages: 10)
    }

    public static func ranked(_ ranking: Ranking) async throws -> [ListedAnime] {
        let query = """
        query ($page: Int, $sort: [MediaSort]) { Page(page: $page, perPage: 50) { pageInfo { hasNextPage }
          media(type: ANIME, sort: $sort) { \(fields) } } }
        """
        return Array(try await fetch(query, ["sort": [ranking.rawValue]], maxPages: 2).prefix(100))
    }

    static func fetch(_ query: String, _ variables: [String: Any], maxPages: Int) async throws -> [ListedAnime] {
        var items: [ListedAnime] = []
        for page in 1...maxPages {
            var request = URLRequest(url: URL(string: "https://graphql.anilist.co")!, timeoutInterval: 15)
            request.httpMethod = "POST"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            var vars = variables
            vars["page"] = page
            request.httpBody = try JSONSerialization.data(withJSONObject: ["query": query, "variables": vars])
            let (data, response) = try await URLSession.shared.data(for: request)
            if let http = response as? HTTPURLResponse, http.statusCode != 200 {
                throw ProviderError("AniList ha risposto \(http.statusCode): il servizio potrebbe essere sospeso")
            }
            let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]
            let pageData = (json?["data"] as? [String: Any])?["Page"] as? [String: Any] ?? [:]
            items += (pageData["media"] as? [[String: Any]] ?? []).compactMap(parse)
            if (pageData["pageInfo"] as? [String: Any])?["hasNextPage"] as? Bool != true { break }
        }
        return items
    }

    static func parse(_ m: [String: Any]) -> ListedAnime? {
        let genres = (m["genres"] as? [String]) ?? []
        if m["isAdult"] as? Bool == true || genres.contains(where: { $0.lowercased() == "hentai" }) { return nil }
        let t = m["title"] as? [String: Any] ?? [:]
        let (romaji, english, native) = (str(t["romaji"]), str(t["english"]), str(t["native"]))
        let cover = m["coverImage"] as? [String: Any] ?? [:]
        return ListedAnime(
            anilistID: Int(str(m["id"])) ?? 0,
            title: [english, romaji, native].first { !$0.isEmpty } ?? "",
            titles: [english, romaji] + ((m["synonyms"] as? [String]) ?? []) + [native],
            coverURL: str(cover["extraLarge"]).isEmpty ? str(cover["large"]) : str(cover["extraLarge"]),
            genres: Array(genres.prefix(3)),
            averageScore: Int(str(m["averageScore"])) ?? 0
        )
    }
}

func unique(_ values: [String]) -> [String] {
    var out: [String] = []
    for v in values where !out.contains(v) { out.append(v) }
    return out
}

func titleVariants(_ title: String, includeBase: Bool = true) -> [String] {
    let clean = title.trimmingCharacters(in: .whitespaces)
    guard !clean.isEmpty else { return [] }
    var variants = [clean]
    let pattern = /(?i)(?:[-:]\s*)?(?:(?:season|s)\s*(\d+)|(\d+)(?:st|nd|rd|th)\s+season)\s*$/
    if let m = clean.firstMatch(of: pattern) {
        let base = clean[..<m.range.lowerBound].trimmingCharacters(in: CharacterSet(charactersIn: " -:"))
        if !base.isEmpty, let number = m.1 ?? m.2 {
            variants += ["\(base)- \(number)", "\(base) \(number)"] + (includeBase ? [base] : [])
        }
    }
    return unique(variants)
}

// MARK: matching AniList entries with AnimeUnity

public enum Matching {
    /// Best AnimeUnity candidates for an AniList entry, and the confident match if there is one.
    /// Throws only when every search failed: then AnimeUnity is down or moved, not missing this anime.
    public static func match(_ listed: ListedAnime, provider: AnimeUnity) async throws -> (best: Anime?, candidates: [Anime]) {
        var found: [Anime] = []
        var failure: Error?, anySucceeded = false
        for title in listed.searchTitles.prefix(5) {
            let results: [Anime]
            do { results = try await provider.search(title); anySucceeded = true } catch { failure = error; continue }
            for anime in results where !found.contains(where: { $0.animeUnityID == anime.animeUnityID }) {
                found.append(anime) // sub and dub are the same show: the sub comes first and stays
            }
            if found.contains(where: { score($0, listed) >= 1 }) { break }
        }
        if !anySucceeded, let failure { throw failure }
        let ranked = Array(found.sorted { score($0, listed) > score($1, listed) }.prefix(6))
        guard let best = ranked.first else { return (nil, []) }
        let bestScore = score(best, listed), second = ranked.count > 1 ? score(ranked[1], listed) : 0
        return (bestScore >= 1 || (bestScore >= 0.82 && bestScore - second >= 0.08)) ? (best, ranked) : (nil, ranked)
    }

    static func score(_ anime: Anime, _ listed: ListedAnime) -> Double {
        let name = normalize(anime.name)
        return listed.scoringTitles.map { similarity(name, normalize($0)) }.max() ?? 0
    }

    static func normalize(_ value: String) -> String {
        let kept = value.replacingOccurrences(of: "(ITA)", with: "").map { $0.isLetter || $0.isNumber ? Character($0.lowercased()) : " " }
        return String(kept).split(separator: " ").joined(separator: " ")
    }

    /// Ratio 2*LCS/(len a + len b): close to Python's SequenceMatcher for titles.
    static func similarity(_ a: String, _ b: String) -> Double {
        let x = Array(a), y = Array(b)
        guard !x.isEmpty, !y.isEmpty else { return x.isEmpty && y.isEmpty ? 1 : 0 }
        var prev = [Int](repeating: 0, count: y.count + 1)
        for i in 1...x.count {
            var row = [Int](repeating: 0, count: y.count + 1)
            for j in 1...y.count {
                row[j] = x[i - 1] == y[j - 1] ? prev[j - 1] + 1 : max(prev[j], row[j - 1])
            }
            prev = row
        }
        return Double(2 * (prev.last ?? 0)) / Double(x.count + y.count)
    }
}
