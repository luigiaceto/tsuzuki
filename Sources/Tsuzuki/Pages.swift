import SwiftUI
import TsuzukiCore

extension Anime {
    var heroImage: String { bannerURL.isEmpty ? coverURL : bannerURL }
}

struct HomeView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let watching = model.watchlist.filter { $0.isWatching(latest: model.latest) }
        ScrollView {
            VStack(alignment: .leading, spacing: 36) {
                if let entry = watching.first {
                    HeroView(anime: entry.anime, current: entry.currentEpisode,
                             caption: "Continua da dove eri rimasto: \(entry.progressLabel(latest: model.latest).text.lowercased())")
                } else if let anime = model.latest.first {
                    HeroView(anime: anime, current: "0", caption: "Appena uscito: episodio \(anime.lastEpisode)")
                } else {
                    Color.clear.frame(height: 24) // no banner yet: keep the first title off the window's edge
                }
                VStack(alignment: .leading, spacing: 36) {
                    if !watching.isEmpty {
                        VStack(alignment: .leading, spacing: 14) {
                            SectionHeader(title: "Continua a guardare", detail: "\(watching.count) in corso")
                            ScrollView(.horizontal, showsIndicators: false) {
                                LazyHStack(spacing: 18) {
                                    ForEach(watching) { entry in
                                        NavigationLink(value: entry.anime) { ContinueCard(entry: entry) }.buttonStyle(.plain)
                                    }
                                }
                                .padding(.vertical, 14) // room for the hover shadow
                            }
                            .scrollClipDisabled()
                        }
                    }
                    VStack(alignment: .leading, spacing: 18) {
                        SectionHeader(title: "Ultime uscite", detail: "da AnimeUnity")
                        if model.latest.isEmpty, let error = model.latestError {
                            LoadFailed(error: "\(error)\nSe AnimeUnity ha cambiato dominio, aggiorna l'indirizzo in Tsuzuki → Impostazioni.") {
                                model.latestError = nil
                                Task { await model.loadHome() }
                            }
                        } else if model.latest.isEmpty {
                            ProgressView().frame(maxWidth: .infinity).padding(40)
                        } else {
                            PosterGrid(items: model.latest) { anime in
                                Poster(title: anime.name, imageURL: anime.coverURL, subtitle: anime.info("Genere"),
                                       corner: "Ep. \(anime.lastEpisode)")
                            }
                        }
                    }
                }
                .padding(.horizontal, 32)
            }
            .padding(.bottom, 32)
        }
        .ignoresSafeArea(edges: .top)
        .navigationTitle("Home")
        .task { await model.loadHome() }
    }
}

/// The anime you're following, full width: the first thing Home shows.
struct HeroView: View {
    @Environment(AppModel.self) private var model
    let anime: Anime
    let current: String
    let caption: String

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            RemoteImage(url: anime.heroImage)
                .frame(height: 420)
                .frame(maxWidth: .infinity)
                .clipped()
                .backgroundExtensionEffect() // the banner continues, mirrored, under the glass sidebar
                .overlay {
                    LinearGradient(stops: [
                        .init(color: Theme.background.opacity(0.1), location: 0),
                        .init(color: Theme.background.opacity(0.55), location: 0.55),
                        .init(color: Theme.background, location: 1),
                    ], startPoint: .top, endPoint: .bottom)
                }
                .overlay {
                    LinearGradient(colors: [Theme.background.opacity(0.85), .clear], startPoint: .leading, endPoint: .trailing)
                }

            VStack(alignment: .leading, spacing: 14) {
                Text(caption).font(.callout.weight(.medium)).foregroundStyle(Theme.lavender)
                Text(anime.name).font(Theme.display(44, .heavy)).lineLimit(2).frame(maxWidth: 620, alignment: .leading)
                    .shadow(color: .black.opacity(0.4), radius: 12)
                if !anime.info("Trama").isEmpty {
                    Text(anime.info("Trama")).lineLimit(2).foregroundStyle(.white.opacity(0.8)).frame(maxWidth: 560, alignment: .leading)
                }
                HStack(spacing: 10) {
                    if let ep = anime.nextPlayable(after: current, latest: model.latest) {
                        PlayButton(anime: anime, episode: ep.num, current: current)
                    }
                    NavigationLink(value: anime) {
                        Label("Apri scheda", systemImage: "info.circle")
                    }
                    .buttonStyle(PillButtonStyle())
                }
                .padding(.top, 4)
            }
            .padding(.horizontal, 32)
            .padding(.bottom, 8)
        }
    }
}

/// Wide card with the episode reached and a progress bar.
struct ContinueCard: View {
    @Environment(AppModel.self) private var model
    let entry: LibraryEntry

    var body: some View {
        let label = entry.progressLabel(latest: model.latest)
        VStack(alignment: .leading, spacing: 10) {
            RemoteImage(url: entry.anime.heroImage)
                .frame(width: 300, height: 168)
                .overlay(LinearGradient(colors: [.clear, .black.opacity(0.7)], startPoint: .center, endPoint: .bottom))
                .overlay(alignment: .bottomLeading) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(label.text).font(Theme.display(13, .semibold))
                        ProgressBar(value: entry.progress(latest: model.latest), height: 4)
                    }
                    .padding(12)
                }
                .overlay(alignment: .topTrailing) {
                    if let badge = label.badge {
                        Text(badge).font(.caption2.weight(.bold)).padding(.horizontal, 8).padding(.vertical, 4)
                            .background(Theme.accent, in: Capsule()).padding(10)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(.white.opacity(0.06)))
                .hoverLift()
            Text(entry.anime.name).font(.system(size: 13, weight: .semibold)).lineLimit(1)
        }
        .frame(width: 300, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

struct LibraryGrid: View {
    @Environment(AppModel.self) private var model
    let entries: [LibraryEntry]

    var body: some View {
        PosterGrid(items: entries.map(\.anime)) { anime in
            let entry = model.entry(anime.ref)
            let label = entry?.progressLabel(latest: model.latest)
            Poster(title: anime.name, imageURL: anime.coverURL, subtitle: anime.status.rawValue,
                   badge: label?.badge, corner: label?.text,
                   progress: entry.map { $0.currentEpisode == "0" ? 0 : $0.progress(latest: model.latest) })
        }
    }
}

struct LibraryView: View {
    let title: String
    let emptyTitle: String
    let entries: [LibraryEntry]

    var body: some View {
        Group {
            if entries.isEmpty {
                ContentUnavailableView(emptyTitle, systemImage: "sparkles",
                                       description: Text("Apri un anime e usa i pulsanti in alto nella sua scheda per aggiungerlo."))
            } else {
                Page(title: title, subtitle: entries.count == 1 ? "1 anime" : "\(entries.count) anime") {
                    LibraryGrid(entries: entries)
                }
            }
        }
        .navigationTitle(title)
    }
}

struct SearchView: View {
    @Environment(AppModel.self) private var model
    @State private var query = ""
    @State private var submitted = ""
    /// Goes up at every Return, so the same text can be searched again after an error.
    @State private var attempt = 0
    @State private var results: [Anime]?
    @State private var error: String?
    @FocusState private var focused: Bool

    var body: some View {
        Page(title: "Cerca") {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass").foregroundStyle(Theme.secondaryText)
                TextField("Titolo dell'anime, per esempio Frieren", text: $query)
                    .textFieldStyle(.plain)
                    .font(.system(size: 16))
                    .focused($focused)
                    .onSubmit {
                        submitted = query
                        results = nil
                        attempt += 1
                    }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(focused ? Theme.accent : .white.opacity(0.08)))
            .frame(maxWidth: 560)

            if let results, results.isEmpty {
                ContentUnavailableView.search(text: submitted)
            } else if let results {
                PosterGrid(items: results) { anime in
                    Poster(title: anime.name, imageURL: anime.coverURL, subtitle: anime.info("Stagione"),
                           corner: anime.info("Voto").isEmpty ? nil : "★ \(anime.info("Voto"))")
                }
            } else if let error {
                ContentUnavailableView("Ricerca non riuscita", systemImage: "wifi.exclamationmark", description: Text(error))
            } else if !submitted.isEmpty {
                ProgressView().controlSize(.large).frame(maxWidth: .infinity).padding(40)
            }
        }
        .navigationTitle("Cerca")
        .onAppear { focused = true }
        // a new search cancels the previous one, so a slow old answer can't overwrite the new results
        .task(id: attempt) {
            guard !submitted.isEmpty else { return }
            error = nil
            do { results = try await model.provider.search(submitted) } catch {
                if !Task.isCancelled { self.error = error.localizedDescription }
            }
        }
    }
}

struct SeasonalView: View {
    @Environment(AppModel.self) private var model
    @State private var current = Season.current()

    var body: some View {
        AniListGrid(title: "\(current.season.label) \(String(current.year))", subtitle: "Gli anime della stagione, dai più seguiti",
                    load: { [model, current] in
                        try await model.aniList("\(current.year)-\(current.season)") {
                            try await AniList.seasonal(year: current.year, season: current.season)
                        }
                    }) {
            GlassEffectContainer {
                HStack(spacing: 8) {
                    Button { current = Season.adjacent(year: current.year, season: current.season, offset: -1) } label: {
                        Label("Stagione precedente", systemImage: "chevron.left").labelStyle(.iconOnly)
                    }
                    Button { current = Season.adjacent(year: current.year, season: current.season, offset: 1) } label: {
                        Label("Stagione successiva", systemImage: "chevron.right").labelStyle(.iconOnly)
                    }
                }
                .buttonStyle(PillButtonStyle())
            }
        }
        .id("\(current.year)-\(current.season)")
        .navigationTitle("Stagionali")
    }
}

extension AniListGrid where Actions == EmptyView {
    init(title: String, subtitle: String, load: @escaping () async throws -> [ListedAnime]) {
        self.init(title: title, subtitle: subtitle, load: load, actions: { EmptyView() })
    }
}

struct RankingView: View {
    @Environment(AppModel.self) private var model
    let ranking: Ranking

    var body: some View {
        AniListGrid(title: ranking.label,
                    subtitle: ranking == .popular ? "Gli anime di cui si parla di più adesso" : "I cento anime con il voto più alto su AniList",
                    load: { [model, ranking] in try await model.aniList(ranking.rawValue) { try await AniList.ranked(ranking) } })
            .navigationTitle(ranking.label)
    }
}

struct AniListGrid<Actions: View>: View {
    let title: String
    let subtitle: String
    let load: () async throws -> [ListedAnime]
    @ViewBuilder var actions: () -> Actions

    var body: some View {
        Loading(load: load) { items in
            Page(title: title, subtitle: subtitle, actions: actions) {
                PosterGrid(items: items) { item in
                    Poster(title: item.title, imageURL: item.coverURL, subtitle: item.genres.joined(separator: ", "),
                           corner: item.averageScore > 0 ? "★ \(item.averageScore)%" : nil)
                }
            }
        }
    }
}

/// An AniList entry opened: find it on AnimeUnity, or let the user pick among close candidates.
struct MatchView: View {
    @Environment(AppModel.self) private var model
    let listed: ListedAnime

    var body: some View {
        Loading(load: { [provider = model.provider, listed] in try await Matching.match(listed, provider: provider) }) { result in
            if let best = result.best {
                AnimeDetailView(anime: best)
            } else if result.candidates.isEmpty {
                ContentUnavailableView("Non disponibile su AnimeUnity", systemImage: "questionmark.video",
                                       description: Text("\(listed.title) non c'è ancora sul sito. Riprova quando escono i primi episodi."))
            } else {
                Page(title: listed.title, subtitle: "Più risultati simili: scegli quello giusto.") {
                    PosterGrid(items: result.candidates) { anime in
                        Poster(title: anime.name, imageURL: anime.coverURL, subtitle: anime.info("Stagione"))
                    }
                }
            }
        }
        .navigationTitle(listed.title)
    }
}

/// Episodes saved in Movies/Tsuzuki. They open in the Mac's video player: the app keeps streaming.
struct DownloadsView: View {
    @Environment(AppModel.self) private var model
    @State private var groups: [(anime: String, files: [URL])] = []

    var body: some View {
        Group {
            if groups.isEmpty {
                ContentUnavailableView("Nessun episodio scaricato", systemImage: "arrow.down.circle",
                                       description: Text("Nella scheda di un anime, passa sopra un episodio e premi la freccia per scaricarlo."))
            } else {
                Page(title: "Episodi scaricati", subtitle: "Nella cartella Filmati › Tsuzuki", actions: {
                    Button { NSWorkspace.shared.open(Downloads.folder) } label: {
                        Label("Apri nel Finder", systemImage: "folder")
                    }
                    .buttonStyle(PillButtonStyle())
                }) {
                    ForEach(groups, id: \.anime) { group in
                        VStack(alignment: .leading, spacing: 14) {
                            SectionHeader(title: group.anime, detail: group.files.count == 1 ? "1 episodio" : "\(group.files.count) episodi")
                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 76), spacing: 10)], alignment: .leading, spacing: 10) {
                                ForEach(group.files, id: \.self) { file in
                                    if let progress = model.downloads[file] {
                                        // still downloading: the same progress bar as on the anime page
                                        Text(Downloads.number(file)).font(Theme.display(15, .semibold)).monospacedDigit()
                                            .foregroundStyle(Theme.secondaryText)
                                            .frame(maxWidth: .infinity, minHeight: 44)
                                            .background(Theme.surface.opacity(0.5), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                            .overlay(alignment: .bottom) {
                                                ProgressBar(value: progress, height: 4).padding(.horizontal, 8).padding(.bottom, 5)
                                            }
                                            .help("Download: \(Int(progress * 100))%")
                                            .accessibilityElement()
                                            .accessibilityLabel("\(group.anime), episodio \(Downloads.number(file)), download al \(Int(progress * 100)) per cento")
                                    } else {
                                        Button { NSWorkspace.shared.open(file) } label: {
                                            Text(Downloads.number(file)).font(Theme.display(15, .semibold)).monospacedDigit()
                                                .frame(maxWidth: .infinity, minHeight: 44)
                                                .background(Theme.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                                .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                        }
                                        .buttonStyle(.plain)
                                        .help("Apri l'episodio \(Downloads.number(file))")
                                        .contextMenu {
                                            Button("Mostra nel Finder") { NSWorkspace.shared.activateFileViewerSelecting([file]) }
                                            Button("Sposta nel Cestino", role: .destructive) {
                                                try? FileManager.default.trashItem(at: file, resultingItemURL: nil)
                                                groups = Downloads.all(pending: Array(model.downloads.keys))
                                            }
                                        }
                                        .accessibilityLabel("\(group.anime), episodio \(Downloads.number(file))")
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle("Episodi scaricati")
        // reread the folder when a download starts or finishes
        .task(id: model.downloads.keys.map { $0.path(percentEncoded: false) }.sorted()) {
            groups = Downloads.all(pending: Array(model.downloads.keys))
        }
    }
}
