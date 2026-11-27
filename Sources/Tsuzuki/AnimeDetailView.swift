import AVKit
import SwiftUI
import TsuzukiCore

struct AnimeDetailView: View {
    @Environment(AppModel.self) private var model
    let anime: Anime

    var body: some View {
        Loading(load: { [provider = model.provider, anime] in try await provider.load(anime) }) { loaded in
            AnimeDetailContent(anime: loaded)
                .task { model.update(oldRef: anime.ref, loaded) }
        }
        .navigationTitle(anime.name)
    }
}

struct AnimeDetailContent: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openWindow) private var openWindow
    let anime: Anime

    var body: some View {
        let entry = model.entry(anime.ref)
        let current = entry?.currentEpisode ?? "0"
        // the overview may point at an episode the site hides: fall back to the next one it lists
        let nextNum = anime.overview(current: current).next
        let next = anime.episode(nextNum) ?? anime.episodes.first { episodeValue($0.num) > episodeValue(current) } ?? anime.episodes.last

        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                HStack(alignment: .top, spacing: 24) {
                    Poster(title: "", imageURL: anime.coverURL).frame(width: 150)
                    VStack(alignment: .leading, spacing: 12) {
                        Text(anime.name).font(.largeTitle.bold()).textSelection(.enabled)
                        Text(anime.status.rawValue).foregroundStyle(.secondary)
                        HStack {
                            if let ep = next {
                                Button(current == "0" ? "Guarda ep. \(ep.num)" : "Riprendi ep. \(ep.num)", systemImage: "play.fill") {
                                    openWindow(value: PlayRequest(anime: anime, episode: ep.num))
                                }
                                .buttonStyle(.borderedProminent)
                            }
                            Toggle("Watchlist", systemImage: "bookmark", isOn: Binding(
                                get: { entry?.inWatchlist ?? false }, set: { _ in model.toggle(.watchlist, anime) }))
                            Toggle("Preferiti", systemImage: "heart", isOn: Binding(
                                get: { entry?.isFavorite ?? false }, set: { _ in model.toggle(.favorites, anime) }))
                        }
                        .toggleStyle(.button)
                        Grid(alignment: .leading, verticalSpacing: 4) {
                            ForEach(anime.info.filter { $0.label != "Trama" }, id: \.label) { item in
                                GridRow {
                                    Text(item.label).foregroundStyle(.secondary)
                                    Text(item.value)
                                }
                            }
                        }
                        .font(.callout)
                    }
                }
                if !anime.info("Trama").isEmpty {
                    Text(anime.info("Trama")).textSelection(.enabled).frame(maxWidth: 720, alignment: .leading)
                }
                Text("Episodi").font(.title2.bold())
                if anime.episodes.isEmpty {
                    Text("Nessun episodio disponibile.").foregroundStyle(.secondary)
                }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 64), spacing: 8)], alignment: .leading, spacing: 8) {
                    ForEach(anime.episodes) { ep in
                        let watched = episodeValue(ep.num) <= episodeValue(current)
                        Button {
                            openWindow(value: PlayRequest(anime: anime, episode: ep.num))
                        } label: {
                            Text(ep.num).frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                        .tint(ep == next ? .accentColor : nil)
                        .opacity(watched ? 0.5 : 1)
                        .accessibilityLabel("Episodio \(ep.num)\(watched ? ", visto" : "")")
                    }
                }
            }
            .padding(24)
        }
    }
}

struct PlayerView: View {
    @Environment(AppModel.self) private var model
    @State var request: PlayRequest
    @State private var player: AVPlayer?
    @State private var error: String?

    var body: some View {
        let episodes = request.anime.episodes
        let index = episodes.firstIndex { $0.num == request.episode }

        ZStack {
            Color.black
            if let player {
                VideoPlayer(player: player)
            } else if let error {
                ContentUnavailableView("Impossibile riprodurre", systemImage: "play.slash", description: Text(error))
                    .foregroundStyle(.white)
            } else {
                ProgressView().controlSize(.large).tint(.white)
            }
        }
        .navigationTitle("\(request.anime.name) · Ep. \(request.episode)")
        .toolbar {
            Button("Episodio precedente", systemImage: "backward.end.fill") {
                if let index { request.episode = episodes[index - 1].num }
            }
            .disabled((index ?? 0) <= 0)
            Button("Episodio successivo", systemImage: "forward.end.fill") {
                if let index { request.episode = episodes[index + 1].num }
            }
            .disabled(index.map { $0 >= episodes.count - 1 } ?? true)
        }
        .task(id: request.episode) { await play() }
        .onDisappear { player?.pause() }
    }

    private func play() async {
        player?.pause()
        player = nil
        error = nil
        guard let episode = request.anime.episode(request.episode) else {
            error = "Episodio \(request.episode) non trovato"
            return
        }
        do {
            let urls = try await model.provider.streamURLs(request.anime, episode: episode)
            var lastError = "nessun link trovato"
            for url in urls {
                let item = AVPlayerItem(url: url)
                let player = AVPlayer(playerItem: item)
                player.play() // starts loading; the status below says whether the source works
                // shortcut: polls the status (the KVO async publisher never delivered here)
                for _ in 0..<100 where item.status == .unknown && !Task.isCancelled {
                    try? await Task.sleep(for: .milliseconds(200))
                }
                guard !Task.isCancelled else { player.pause(); return }
                if item.status == .readyToPlay {
                    self.player = player
                    model.saveProgress(request.anime, episode: episode.num)
                    // keep watching: a source can still fail mid-episode
                    while !Task.isCancelled {
                        try? await Task.sleep(for: .seconds(1))
                        if item.status == .failed {
                            self.player = nil
                            error = "Riproduzione interrotta: \(item.error?.localizedDescription ?? "errore sconosciuto")"
                            return
                        }
                    }
                    return
                }
                player.pause()
                lastError = item.error?.localizedDescription ?? "la sorgente non risponde"
            }
            error = "Nessuna sorgente video funziona: \(lastError)"
        } catch {
            self.error = error.localizedDescription
        }
    }
}
