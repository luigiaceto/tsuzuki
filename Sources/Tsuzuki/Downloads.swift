import AppKit
import Foundation
import TsuzukiCore

/// Downloaded episodes live in the Movies folder, one folder per anime.
enum Downloads {
    static let folder = URL.moviesDirectory.appending(path: "Tsuzuki", directoryHint: .isDirectory)

    static func file(_ anime: Anime, _ episode: String) -> URL {
        anime.downloadFile(episode: episode, in: folder)
    }

    static func exists(_ file: URL) -> Bool { FileManager.default.fileExists(atPath: file.path) }

    /// Episodes by anime folder, in order: the ones on disk plus `pending`, the ones still downloading.
    static func all(pending: [URL] = []) -> [(anime: String, files: [URL])] {
        let fm = FileManager.default
        let dirs = (try? fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil, options: .skipsHiddenFiles)) ?? []
        let saved = dirs.flatMap { dir in
            ((try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil, options: .skipsHiddenFiles)) ?? [])
                .filter { $0.pathExtension == "mp4" }
        }
        let unique = Dictionary((saved + pending).map { ($0.path(percentEncoded: false), $0) }, uniquingKeysWith: { a, _ in a })
        return Dictionary(grouping: unique.values) { $0.deletingLastPathComponent().lastPathComponent }
            .map { ($0.key, $0.value.sorted { episodeValue(number($0)) < episodeValue(number($1)) }) }
            .sorted { $0.anime.localizedStandardCompare($1.anime) == .orderedAscending }
    }

    /// "Ep. 12.mp4" -> "12"
    static func number(_ file: URL) -> String {
        String(file.deletingPathExtension().lastPathComponent.trimmingPrefix("Ep. "))
    }

    /// Downloads to a temporary file and moves it in place only when complete, so a half file never looks downloaded.
    static func fetch(_ url: URL, to file: URL, progress: @escaping @MainActor (Double) -> Void) async throws {
        var request = URLRequest(url: url)
        request.setValue(AnimeUnity.userAgent, forHTTPHeaderField: "User-Agent")
        let (temp, response) = try await URLSession.shared.download(for: request, delegate: ProgressDelegate(progress))
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            try? FileManager.default.removeItem(at: temp)
            throw ProviderError("Il server dei download ha risposto \(http.statusCode)")
        }
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? FileManager.default.removeItem(at: file)
        try FileManager.default.moveItem(at: temp, to: file)
    }
}

/// Reports the download task's progress, at most once per percent.
private final class ProgressDelegate: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    let report: @MainActor (Double) -> Void
    var observation: NSKeyValueObservation?
    var last = -1

    init(_ report: @escaping @MainActor (Double) -> Void) { self.report = report }

    func urlSession(_ session: URLSession, didCreateTask task: URLSessionTask) {
        observation = task.progress.observe(\.fractionCompleted) { [weak self] progress, _ in
            guard let self else { return }
            let percent = Int(progress.fractionCompleted * 100)
            guard percent != last else { return }
            last = percent
            let report = self.report
            Task { @MainActor in report(Double(percent) / 100) }
        }
    }
}
