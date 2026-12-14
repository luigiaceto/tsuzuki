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
        let next = anime.nextPlayable(after: current, latest: model.latest)
        let stats = ["Voto", "Episodi", "Stagione", "Durata", "Studio"].map { ($0, anime.info($0)) }.filter { !$0.1.isEmpty }

        ScrollView {
            VStack(alignment: .leading, spacing: 32) {
                // banner behind, poster and title overlapping its lower edge
                ZStack(alignment: .bottomLeading) {
                    RemoteImage(url: anime.heroImage)
                        .frame(height: 300)
                        .frame(maxWidth: .infinity)
                        .blur(radius: anime.bannerURL.isEmpty ? 30 : 0)
                        .clipped()
                .backgroundExtensionEffect() // the banner continues, mirrored, under the glass sidebar
                        .overlay(LinearGradient(colors: [Theme.background.opacity(0.2), Theme.background], startPoint: .top, endPoint: .bottom))
                    HStack(alignment: .bottom, spacing: 28) {
                        RemoteImage(url: anime.coverURL)
                            .frame(width: 190, height: 276)
                            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(.white.opacity(0.1)))
                            .shadow(color: .black.opacity(0.5), radius: 24, y: 12)
                        VStack(alignment: .leading, spacing: 12) {
                            HStack(spacing: 8) {
                                Tag(text: anime.status.rawValue, highlighted: anime.status == .ongoing)
                                if !anime.info("Categoria").isEmpty { Tag(text: anime.info("Categoria")) }
                                if anime.language != AnimeUnity.originalLanguage { Tag(text: "Doppiato") }
                            }
                            Text(anime.name).font(Theme.display(38, .heavy)).lineLimit(3).textSelection(.enabled)
                                .shadow(color: .black.opacity(0.5), radius: 12)
                            if !anime.info("Genere").isEmpty {
                                Text(anime.info("Genere")).foregroundStyle(Theme.secondaryText)
                            }
                            HStack(spacing: 10) {
                                if let ep = next {
                                    Button {
                                        model.nowPlaying = PlayRequest(anime: anime, episode: ep.num)
                                        openWindow(id: PlayerWindow.id, value: PlayerWindow.only)
                                    } label: {
                                        Label(current == "0" ? "Guarda ep. \(ep.num)" : "Riprendi ep. \(ep.num)", systemImage: "play.fill")
                                    }
                                    .buttonStyle(PillButtonStyle(prominent: true))
                                }
                                let inWatchlist = entry?.inWatchlist ?? false
                                Button { model.toggle(.watchlist, anime) } label: {
                                    Label(inWatchlist ? "In watchlist" : "Aggiungi alla watchlist",
                                          systemImage: inWatchlist ? "bookmark.fill" : "bookmark")
                                }
                                .buttonStyle(PillButtonStyle())
                                let isFavorite = entry?.isFavorite ?? false
                                Button { model.toggle(.favorites, anime) } label: {
                                    Image(systemName: isFavorite ? "heart.fill" : "heart")
                                        .foregroundStyle(isFavorite ? Theme.lavender : .white)
                                }
                                .buttonStyle(PillButtonStyle())
                                .help(isFavorite ? "Togli dai preferiti" : "Aggiungi ai preferiti")
                                .accessibilityLabel(isFavorite ? "Togli dai preferiti" : "Aggiungi ai preferiti")
                            }
                            .padding(.top, 4)
                        }
                        .padding(.bottom, 6)
                    }
                    .padding(.horizontal, 32)
                    .offset(y: 110)
                }
                .padding(.bottom, 110)

                VStack(alignment: .leading, spacing: 32) {
                    if !stats.isEmpty {
                        HStack(spacing: 0) {
                            ForEach(stats, id: \.0) { label, value in
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(value).font(Theme.display(17, .semibold)).lineLimit(1).minimumScaleFactor(0.7)
                                    Text(label).font(.caption).foregroundStyle(Theme.secondaryText)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 18)
                                .padding(.vertical, 14)
                                if label != stats.last?.0 {
                                    Divider().frame(height: 32).overlay(.white.opacity(0.08))
                                }
                            }
                        }
                        .background(Theme.surface.opacity(0.7), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }

                    if !anime.info("Trama").isEmpty {
                        Text(anime.info("Trama")).font(.system(size: 14)).lineSpacing(4).foregroundStyle(.white.opacity(0.85))
                            .textSelection(.enabled).frame(maxWidth: 760, alignment: .leading)
                    }

                    VStack(alignment: .leading, spacing: 14) {
                        SectionHeader(title: "Episodi")
                        if anime.episodes.isEmpty {
                            Text("AnimeUnity non ha ancora episodi per questo anime.").foregroundStyle(Theme.secondaryText)
                        }
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 76), spacing: 10)], alignment: .leading, spacing: 10) {
                            ForEach(anime.episodes) { ep in
                                let file = Downloads.file(anime, ep.num)
                                EpisodeTile(num: ep.num, watched: episodeValue(ep.num) <= episodeValue(current), isNext: ep == next,
                                            downloading: model.downloads[file], downloaded: Downloads.exists(file),
                                            download: { model.download(anime, ep) },
                                            reveal: { NSWorkspace.shared.activateFileViewerSelecting([file]) }) {
                                    model.nowPlaying = PlayRequest(anime: anime, episode: ep.num)
                                    openWindow(id: PlayerWindow.id, value: PlayerWindow.only)
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 32)
            }
            .padding(.bottom, 32)
        }
        .ignoresSafeArea(edges: .top)
        .toolbar(removing: .title)
    }
}

struct Tag: View {
    let text: String
    var highlighted = false

    var body: some View {
        Text(text).font(.caption.weight(.semibold))
            .padding(.horizontal, 10).padding(.vertical, 4)
            .background(highlighted ? AnyShapeStyle(Theme.accent.opacity(0.35)) : AnyShapeStyle(.white.opacity(0.1)), in: Capsule())
            .foregroundStyle(highlighted ? Theme.lavender : .white)
    }
}

/// Watched episodes recede, the next one to watch is filled purple.
/// The download button turns into a progress bar while the episode downloads.
struct EpisodeTile: View {
    let num: String
    let watched: Bool
    let isNext: Bool
    /// Progress 0...1 while downloading, nil otherwise.
    let downloading: Double?
    let downloaded: Bool
    let download: () -> Void
    let reveal: () -> Void
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if watched { Image(systemName: "checkmark").font(.caption2.weight(.bold)) }
                if isNext { Image(systemName: "play.fill").font(.caption2) }
                Text(num).font(Theme.display(15, .semibold)).monospacedDigit()
            }
            .frame(maxWidth: .infinity, minHeight: 44)
            .foregroundStyle(isNext ? .white : watched ? Theme.secondaryText : .white)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(isNext ? Theme.accent : hovering ? Theme.surfaceHigh : Theme.surface.opacity(watched ? 0.5 : 1))
            )
            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
        .overlay(alignment: .bottom) {
            if let downloading {
                ProgressBar(value: downloading, height: 4, color: isNext ? .white : Theme.accent)
                    .padding(.horizontal, 8).padding(.bottom, 5)
                    .help("Download: \(Int(downloading * 100))%")
                    .transition(.scale(scale: 0.2, anchor: .bottomTrailing).combined(with: .opacity))
            }
        }
        .overlay(alignment: .topTrailing) {
            if downloading == nil {
                Button(action: downloaded ? reveal : download) {
                    Image(systemName: downloaded ? "arrow.down.circle.fill" : "arrow.down.circle")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(isNext ? .white : Theme.lavender)
                        .opacity(downloaded || hovering ? 1 : 0.45)
                        .padding(4)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(downloaded ? "Scaricato: mostra nel Finder" : "Scarica l'episodio \(num)")
                .accessibilityLabel(downloaded ? "Episodio \(num) scaricato, mostra nel Finder" : "Scarica l'episodio \(num)")
                .transition(.opacity)
            }
        }
        .animation(.snappy, value: downloading == nil)
        .onHover { hovering = $0 }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Episodio \(num)\(watched ? ", visto" : "")\(isNext ? ", il prossimo" : "")\(downloaded ? ", scaricato" : "")")
    }
}

struct PlayerView: View {
    @Environment(AppModel.self) private var model
    let request: PlayRequest
    @State private var player: AVPlayer?
    @State private var error: String?
    /// The last skip, shown briefly over the video; the id restarts the timer on every press.
    @State private var skip: (seconds: Int, id: Int)?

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
        .overlay(alignment: skip.map { $0.seconds < 0 ? .leading : .trailing } ?? .center) {
            if let skip {
                Label(skip.seconds < 0 ? "\(skip.seconds) s" : "+\(skip.seconds) s",
                      systemImage: skip.seconds < 0 ? "gobackward.15" : "goforward.15")
                    .font(Theme.display(22, .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 22).padding(.vertical, 14)
                    .glassEffect(.regular, in: Capsule())
                    .padding(.horizontal, 60)
                    .allowsHitTesting(false)
                    .transition(.scale(scale: 0.8).combined(with: .opacity))
                    .id(skip.id) // each press pops again
            }
        }
        .animation(.snappy(duration: 0.2), value: skip?.id)
        .navigationTitle("\(request.anime.name) · Ep. \(request.episode)")
        .toolbar {
            // window-wide shortcuts: they work even when the video view has the keyboard focus
            Button("Indietro di 15 secondi", systemImage: "gobackward.15") { seek(by: -15) }
                .keyboardShortcut(.leftArrow, modifiers: [])
                .disabled(player == nil)
            Button("Avanti di 15 secondi", systemImage: "goforward.15") { seek(by: 15) }
                .keyboardShortcut(.rightArrow, modifiers: [])
                .disabled(player == nil)
            Button("Episodio precedente", systemImage: "backward.end.fill") {
                if let index { model.nowPlaying?.episode = episodes[index - 1].num }
            }
            .disabled((index ?? 0) <= 0)
            Button("Episodio successivo", systemImage: "forward.end.fill") {
                if let index { model.nowPlaying?.episode = episodes[index + 1].num }
            }
            .disabled(index.map { $0 >= episodes.count - 1 } ?? true)
        }
        // in full screen the toolbar would sit over the top of the video: show it only when the pointer goes up there
        .windowToolbarFullScreenVisibility(.onHover)
        .task(id: request) { await play() }
        .onDisappear { player?.pause() }
    }

    private func seek(by seconds: Double) {
        guard let player else { return }
        let target = max(player.currentTime().seconds + seconds, 0)
        player.seek(to: CMTime(seconds: target, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
        let id = (skip?.id ?? 0) + 1
        skip = (Int(seconds), id)
        Task {
            try? await Task.sleep(for: .seconds(0.9))
            if skip?.id == id { skip = nil }
        }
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
                    // keep watching: a source can still fail mid-episode, and progress is saved
                    // only once most of the episode is seen, so a misclick doesn't move the mark
                    var saved = false
                    while !Task.isCancelled {
                        try? await Task.sleep(for: .seconds(1))
                        let duration = item.duration.seconds
                        if !saved, duration.isFinite, duration > 0, player.currentTime().seconds / duration >= 0.85 {
                            model.saveProgress(request.anime, episode: episode.num)
                            saved = true
                        }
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
