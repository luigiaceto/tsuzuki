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
                                if let next { PlayButton(anime: anime, episode: next.num, current: current) }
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
