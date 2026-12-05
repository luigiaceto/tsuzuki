import Foundation

public struct ProviderError: LocalizedError {
    public let message: String
    public var errorDescription: String? { message }
    public init(_ message: String) { self.message = message }
}

/// Client for AnimeUnity, the only video provider.
public struct AnimeUnity: Sendable {
    public static let originalLanguage = "jpn"
    public static let defaultBaseURL = "https://animeunity.cx"
    public static let userAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/130.0 Safari/537.36"

    /// AnimeUnity changes domain often, so it lives in the app settings.
    public var baseURL: String
    let session: URLSession

    public init(baseURL: String = defaultBaseURL, session: URLSession = .shared) {
        self.baseURL = baseURL.trimmingCharacters(in: CharacterSet(charactersIn: "/ "))
        self.session = session
    }

    // MARK: public API

    public func search(_ query: String) async throws -> [Anime] {
        let results = try await getJSON("/api/search", ["q": query])["data"] as? [[String: Any]] ?? []
        return results.flatMap { data in Self.languages(data).map { Self.anime(data, language: $0) } }
    }

    /// Latest releases: entries of the same show share their episodes.
    public func latest() async throws -> [Anime] {
        let videos = try await getJSON("/api/home/latest-episodes")["data"] as? [[String: Any]] ?? []
        var animes: [Anime] = videos.compactMap { video in
            guard let ep = video["episode"] as? [String: Any], let data = ep["anime"] as? [String: Any] else { return nil }
            var anime = Self.anime(data, language: str(video["language"]))
            anime.updateEpisodes([Episode(num: str(ep["number"]), videoID: str(video["id"]))])
            return anime
        }
        let merged = Dictionary(grouping: animes.flatMap { a in a.episodes.map { (a.ref, $0) } }, by: \.0)
        for i in animes.indices { animes[i].updateEpisodes(merged[animes[i].ref]?.map(\.1) ?? []) }
        var seen = Set<String>()
        return animes.filter { seen.insert($0.ref).inserted } // one card per show, newest release first
    }

    /// Fills info and episodes. If the ref is no longer valid, finds the show again by name.
    public func load(_ anime: Anime) async throws -> Anime {
        do {
            return try await loadExact(anime)
        } catch {
            guard let match = try await search(anime.name).first(where: { $0.name.lowercased() == anime.name.lowercased() }),
                  match.ref != anime.ref
            else { throw error }
            var relinked = anime
            relinked.ref = match.ref
            return try await loadExact(relinked)
        }
    }

    /// Playable URLs for the episode, best first: the HLS stream, then the direct download as a fallback.
    public func streamURLs(_ anime: Anime, episode: Episode) async throws -> [URL] {
        do {
            return try await streamURLExact(anime, videoID: episode.videoID)
        } catch {
            // the video id may have changed: reload the episode list once
            let fresh = try await episodes(anime)
            guard let ep = fresh.first(where: { $0.num == episode.num }), ep.videoID != episode.videoID else { throw error }
            return try await streamURLExact(anime, videoID: ep.videoID)
        }
    }

    /// The episode as a single mp4 file, for downloading.
    public func downloadURL(_ anime: Anime, episode: Episode) async throws -> URL {
        guard let url = try await streamURLs(anime, episode: episode).first(where: { !$0.path().hasPrefix("/playlist/") }) else {
            throw ProviderError("Download non disponibile per questo episodio")
        }
        return url
    }

    // MARK: requests

    func loadExact(_ anime: Anime) async throws -> Anime {
        guard Int(anime.animeUnityID) != nil else { throw ProviderError("Anime non trovato su AnimeUnity") }
        let props = try await pageProps("/anime/\(anime.animeUnityID)-anime")
        guard let data = props["anime"] as? [String: Any] else { throw ProviderError("Scheda AnimeUnity non valida") }
        var loaded = anime
        Self.fill(&loaded, data, language: anime.language)
        loaded.updateEpisodes(try await episodes(anime))
        return loaded
    }

    /// Episodes in the anime's language, fetched in pages of 120.
    func episodes(_ anime: Anime) async throws -> [Episode] {
        var result: [Episode] = []
        var start = 1
        while true {
            let page = try await getJSON("/api/anime/\(anime.animeUnityID)/episodes", ["start": String(start)])
            let eps = page["episodes"] as? [[String: Any]] ?? []
            for ep in eps {
                for video in ep["videos"] as? [[String: Any]] ?? []
                where str(video["language"]) == anime.language && (video["is_hidden"] as? Bool) != true {
                    result.append(Episode(num: str(ep["number"]), videoID: str(video["id"])))
                }
            }
            start += eps.count
            if eps.isEmpty || start > (page["total"] as? Int ?? 0) { return result }
        }
    }

    func streamURLExact(_ anime: Anime, videoID: String) async throws -> [URL] {
        // the slug in the URL is free text: the site redirects to the right one
        let props = try await pageProps("/anime/\(anime.animeUnityID)-anime/\(videoID)")
        guard let embed = URL(string: str(props["embedUrl"])), !str(props["embedUrl"]).isEmpty else {
            throw ProviderError("Episodio non disponibile")
        }
        var request = URLRequest(url: embed)
        request.setValue("\(baseURL)/", forHTTPHeaderField: "Referer") // vixcloud answers 403 without it
        let html = try await fetchText(request)
        let urls = [Self.hlsURL(html), Self.downloadURL(html)].compactMap { $0.flatMap(URL.init(string:)) }
        guard !urls.isEmpty else { throw ProviderError("Link video non trovato nella pagina") }
        return urls
    }

    func getJSON(_ path: String, _ query: [String: String] = [:]) async throws -> [String: Any] {
        // the base address is typed by the user in Settings: a typo must give an error, not a crash
        guard var components = URLComponents(string: baseURL + path) else { throw Self.invalidBaseURL }
        if !query.isEmpty { components.queryItems = query.map { URLQueryItem(name: $0.key, value: $0.value) } }
        guard let url = components.url else { throw Self.invalidBaseURL }
        var request = URLRequest(url: url)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let text = try await fetchText(request)
        guard let json = try JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any] else {
            throw ProviderError("Risposta AnimeUnity non valida")
        }
        return json
    }

    /// Site pages are Inertia: the data lives in the data-page attribute.
    func pageProps(_ path: String) async throws -> [String: Any] {
        guard let url = URL(string: baseURL + path) else { throw Self.invalidBaseURL }
        var request = URLRequest(url: url)
        request.setValue("text/html", forHTTPHeaderField: "Accept")
        let html = try await fetchText(request)
        guard let match = html.firstMatch(of: /data-page="([^"]*)"/),
              let page = try JSONSerialization.jsonObject(with: Data(unescapeHTML(String(match.1)).utf8)) as? [String: Any],
              let props = page["props"] as? [String: Any]
        else { throw ProviderError("Dati della pagina AnimeUnity non trovati") }
        return props
    }

    func fetchText(_ request: URLRequest) async throws -> String {
        var request = request
        request.timeoutInterval = 15
        request.setValue(Self.userAgent, forHTTPHeaderField: "User-Agent")
        let (data, response) = try await session.data(for: request)
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw ProviderError("AnimeUnity ha risposto \(http.statusCode) per \(request.url?.path ?? "")")
        }
        return String(decoding: data, as: UTF8.self)
    }

    static let invalidBaseURL = ProviderError("Indirizzo AnimeUnity non valido: controllalo in Tsuzuki → Impostazioni")

    // MARK: parsing

    static let seasons = ["winter": "Inverno", "spring": "Primavera", "summer": "Estate", "fall": "Autunno"]
    static let statuses: [String: AnimeStatus] = ["ongoing": .ongoing, "completed": .finished, "upcoming": .notReleased]

    /// Available languages, original first so the sub comes before the dub.
    static func languages(_ data: [String: Any]) -> [String] {
        var langs: [String] = []
        for v in data["variants"] as? [[String: Any]] ?? [] where !langs.contains(str(v["language"])) {
            langs.append(str(v["language"]))
        }
        if langs.isEmpty { langs = [originalLanguage] }
        return langs.filter { $0 == originalLanguage } + langs.filter { $0 != originalLanguage }
    }

    static func anime(_ data: [String: Any], language: String) -> Anime {
        let title = str(data["title"])
        let isOriginal = language == originalLanguage || language.isEmpty
        var anime = Anime(
            ref: isOriginal ? str(data["id"]) : "\(str(data["id"]))-\(language)",
            name: isOriginal ? title : "\(title) (\(language.uppercased()))"
        )
        fill(&anime, data, language: anime.language)
        return anime
    }

    static func fill(_ anime: inout Anime, _ data: [String: Any], language: String) {
        let variant = (data["variants"] as? [[String: Any]] ?? []).first { str($0["language"]) == language } ?? [:]
        let count = str(variant["episodes_count"]).isEmpty ? str(data["total_episodes"]) : str(variant["episodes_count"])
        if !count.isEmpty { anime.lastEpisode = count }
        let status = str(variant["status"]).isEmpty ? str(data["default_status"]) : str(variant["status"])
        anime.status = statuses[status] ?? .unknown
        let runtime = str(data["episode_runtime"])
        let names = { (key: String) in (data[key] as? [[String: Any]] ?? []).map { str($0["name"]) }.joined(separator: ", ") }
        anime.info = [
            InfoItem(label: "Categoria", value: str(data["type"]).uppercased()),
            InfoItem(label: "Stagione", value: "\(seasons[str(data["season"])] ?? "") \(str(data["year"]))".trimmingCharacters(in: .whitespaces)),
            InfoItem(label: "Studio", value: names("studios")),
            InfoItem(label: "Genere", value: names("genres")),
            InfoItem(label: "Voto", value: str(data["score"])),
            InfoItem(label: "Durata", value: runtime.isEmpty ? "" : "\(runtime) min"),
            // AnimeUnity says 0 when the total is not known yet
            InfoItem(label: "Episodi", value: ["", "0"].contains(str(data["total_episodes"])) ? "" : str(data["total_episodes"])),
            InfoItem(label: "Trama", value: str(data["plot"])),
        ].filter { !$0.value.isEmpty }
        let images = data["images"] as? [String: Any] ?? [:]
        anime.coverURL = str(images["poster"]).isEmpty ? str(images["cover"]) : str(images["poster"])
        anime.bannerURL = str(images["banner"])
    }

    /// The HLS master playlist the site's own player uses. The download server behind
    /// `downloadUrl` is often overloaded (503) and its token lasts a day; HLS has neither problem.
    static func hlsURL(_ html: String) -> String? {
        guard let start = html.range(of: "window.masterPlaylist") else { return nil }
        let block = html[start.upperBound...].prefix { $0 != ";" && $0 != "<" }.prefix(1000)
        guard let url = block.firstMatch(of: /url:\s*['"]([^'"]+)['"]/)?.1,
              let token = block.firstMatch(of: /['"]token['"]\s*:\s*['"]([^'"]+)['"]/)?.1,
              let expires = block.firstMatch(of: /['"]expires['"]\s*:\s*['"]([^'"]+)['"]/)?.1,
              var components = URLComponents(string: String(url))
        else { return nil }
        components.queryItems = (components.queryItems ?? []) + [
            URLQueryItem(name: "token", value: String(token)),
            URLQueryItem(name: "expires", value: String(expires)),
        ] + (html.contains("window.canPlayFHD = true") ? [URLQueryItem(name: "h", value: "1")] : [])
        return components.string
    }

    /// The direct mp4 link, fallback when HLS is missing. Other links on the page are ads and analytics.
    static func downloadURL(_ html: String) -> String? {
        guard let match = html.firstMatch(of: /window\.downloadUrl\s*=\s*["'](https?:[^"']+)["']/) else { return nil }
        return unescapeHTML(String(match.1)).replacingOccurrences(of: "\\/", with: "/").trimmingCharacters(in: .whitespaces)
    }
}

/// JSON values come as numbers or strings depending on the field: read them all as text.
func str(_ value: Any?) -> String {
    switch value {
    case let s as String: s
    case let n as NSNumber: n.stringValue
    default: ""
    }
}

func unescapeHTML(_ text: String) -> String {
    guard text.contains("&") else { return text }
    let named = ["quot": "\"", "amp": "&", "lt": "<", "gt": ">", "apos": "'", "#039": "'", "#39": "'"]
    return text.replacing(/&(#?[0-9a-zA-Z]+);/) { match in
        let entity = String(match.1)
        if let value = named[entity] { return value }
        if entity.hasPrefix("#"), let code = UInt32(entity.dropFirst()), let scalar = Unicode.Scalar(code) {
            return String(Character(scalar))
        }
        return String(match.0)
    }
}
