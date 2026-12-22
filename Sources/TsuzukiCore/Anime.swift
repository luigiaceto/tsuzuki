import Foundation

/// Episode number used for sorting and comparing: "1-12" is 12, an invalid number is 0.
public func episodeValue(_ num: String) -> Double {
    Double(num.split(separator: "-").last.map(String.init) ?? "") ?? 0
}

public enum AnimeStatus: String, Codable, Sendable {
    case ongoing = "In corso"
    case finished = "Finito"
    case notReleased = "Non rilasciato"
    case unknown = "Sconosciuto"
}

public struct Episode: Codable, Hashable, Sendable, Identifiable {
    public var num: String
    /// AnimeUnity video id.
    public var videoID: String
    public var id: String { num }

    public init(num: String, videoID: String) {
        self.num = num
        self.videoID = videoID
    }
}

public struct InfoItem: Codable, Hashable, Sendable {
    public var label: String
    public var value: String
}

public struct Anime: Codable, Hashable, Sendable, Identifiable {
    /// "4851" is the Japanese audio with Italian subs, "4851-ita" the Italian dub.
    public var ref: String
    public var name: String
    public var status: AnimeStatus = .unknown
    public var info: [InfoItem] = []
    public var coverURL: String = ""
    public var bannerURL: String = ""
    public var lastEpisode: String = "0"
    public private(set) var episodes: [Episode] = []

    public var id: String { ref }

    public init(ref: String, name: String) {
        self.ref = ref
        self.name = name
    }

    /// Where a downloaded episode goes: `<folder>/<anime name>/Ep. N.mp4`.
    public func downloadFile(episode num: String, in folder: URL) -> URL {
        // "/" can't be in a file name, ":" shows as "/" in Finder and a leading "." (".hack//SIGN") hides the folder
        let dir = name.replacingOccurrences(of: ":", with: " -").replacingOccurrences(of: "/", with: "-").drop { $0 == "." }
        return folder.appending(path: String(dir), directoryHint: .isDirectory).appending(path: "Ep. \(num).mp4")
    }

    public func episode(_ num: String) -> Episode? {
        episodes.first { $0.num == num }
    }

    public func info(_ label: String) -> String {
        info.first { $0.label == label }?.value ?? ""
    }

    /// Merges episodes (number -> video id). Specials (.5 and 0) stay out of the list.
    public mutating func updateEpisodes(_ new: [Episode]) {
        var byNum = Dictionary(episodes.map { ($0.num, $0) }, uniquingKeysWith: { $1 })
        for ep in new where !ep.num.contains(".") && ep.num != "0" {
            byNum[ep.num] = ep
        }
        episodes = byNum.values.sorted { episodeValue($0.num) < episodeValue($1.num) }
        if let last = episodes.last, episodeValue(last.num) > episodeValue(lastEpisode) {
            lastEpisode = last.num
        }
    }

    /// Same show regardless of audio language.
    public var animeUnityID: String { String(ref.split(separator: "-").first ?? "") }
    public var language: String { ref.contains("-") ? String(ref.split(separator: "-")[1]) : AnimeUnity.originalLanguage }

    /// Latest available episode and the next one to watch after `current`.
    /// `latest` (home page releases) can know about episodes newer than our saved list.
    public func overview(current: String, latest: [Anime] = []) -> (last: String, next: String) {
        var candidates = [lastEpisode] + episodes.map(\.num)
        for other in latest where other.ref == ref {
            candidates += [other.lastEpisode] + other.episodes.map(\.num)
        }
        let last = candidates.max { episodeValue($0) < episodeValue($1) } ?? "0"
        let cur = episodeValue(current)
        if let c = Int(current), let l = Int(last), c + 1 <= l { candidates.append(String(c + 1)) }
        let next = candidates.filter { episodeValue($0) > cur }.min { episodeValue($0) < episodeValue($1) } ?? current
        return (last, next)
    }

    /// The episode to play after `current`, skipping numbers the site hides.
    public func nextPlayable(after current: String, latest: [Anime] = []) -> Episode? {
        episode(overview(current: current, latest: latest).next)
            ?? episodes.first { episodeValue($0.num) > episodeValue(current) }
            ?? episodes.last
    }

    /// How many listed episodes come after `current`, including releases only the home page knows about yet.
    public func remaining(after current: String, latest: [Anime] = []) -> Int {
        var nums = Set(episodes.map(\.num))
        for other in latest where other.ref == ref { nums.formUnion(other.episodes.map(\.num)) }
        return nums.filter { episodeValue($0) > episodeValue(current) }.count
    }
}
