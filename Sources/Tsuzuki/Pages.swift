import SwiftUI
import TsuzukiCore

struct HomeView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                let watching = model.watchlist.filter { $0.currentEpisode != "0" }
                if !watching.isEmpty {
                    Text("Continua a guardare").font(.title2.bold())
                    LibraryGrid(entries: watching)
                }
                Text("Ultime uscite").font(.title2.bold())
                if model.latest.isEmpty {
                    ProgressView().frame(maxWidth: .infinity)
                } else {
                    PosterGrid(items: model.latest) { anime in
                        Poster(title: anime.name, imageURL: anime.coverURL, subtitle: "Ep. \(anime.lastEpisode)")
                    }
                }
            }
            .padding(24)
        }
        .navigationTitle("Home")
        .task { await model.loadHome() }
        .refreshable { await model.loadHome() }
    }
}

struct LibraryGrid: View {
    @Environment(AppModel.self) private var model
    let entries: [LibraryEntry]

    var body: some View {
        PosterGrid(items: entries.map(\.anime)) { anime in
            let progress = model.entry(anime.ref)?.progressLabel(latest: model.latest)
            Poster(title: anime.name, imageURL: anime.coverURL, subtitle: progress?.text ?? "",
                   badge: progress?.isNew == true ? "Nuovo episodio" : nil)
        }
    }
}

struct LibraryView: View {
    let title: String
    let entries: [LibraryEntry]

    var body: some View {
        Group {
            if entries.isEmpty {
                ContentUnavailableView("Ancora niente qui", systemImage: "tray",
                                       description: Text("Aggiungi un anime dalla sua pagina."))
            } else {
                ScrollView { LibraryGrid(entries: entries).padding(24) }
            }
        }
        .navigationTitle(title)
    }
}

struct SearchView: View {
    @Environment(AppModel.self) private var model
    @State private var query = ""
    @State private var results: [Anime]?
    @State private var error: String?

    var body: some View {
        ScrollView {
            Group {
                if let error {
                    ContentUnavailableView("Ricerca non riuscita", systemImage: "wifi.exclamationmark", description: Text(error))
                } else if let results, results.isEmpty {
                    ContentUnavailableView.search(text: query)
                } else if let results {
                    PosterGrid(items: results) { anime in
                        Poster(title: anime.name, imageURL: anime.coverURL, subtitle: anime.info("Stagione"))
                    }
                }
            }
            .padding(24)
        }
        .navigationTitle("Cerca")
        .searchable(text: $query, placement: .toolbar, prompt: "Titolo dell'anime")
        .onSubmit(of: .search) {
            Task {
                error = nil
                do { results = try await model.provider.search(query) } catch { self.error = error.localizedDescription }
            }
        }
    }
}

struct SeasonalView: View {
    @State private var current = Season.current()

    var body: some View {
        AniListGrid(load: { [current] in try await AniList.seasonal(year: current.year, season: current.season) })
            .id("\(current.year)-\(current.season)")
            .navigationTitle("\(current.season.label) \(String(current.year))")
            .toolbar {
                Button("Stagione precedente", systemImage: "chevron.left") {
                    current = Season.adjacent(year: current.year, season: current.season, offset: -1)
                }
                Button("Stagione successiva", systemImage: "chevron.right") {
                    current = Season.adjacent(year: current.year, season: current.season, offset: 1)
                }
            }
    }
}

struct RankingView: View {
    let ranking: Ranking

    var body: some View {
        AniListGrid(load: { [ranking] in try await AniList.ranked(ranking) })
            .navigationTitle(ranking.label)
    }
}

struct AniListGrid: View {
    let load: () async throws -> [ListedAnime]

    var body: some View {
        Loading(load: load) { items in
            ScrollView {
                PosterGrid(items: items) { item in
                    Poster(title: item.title, imageURL: item.coverURL,
                           subtitle: [item.averageScore > 0 ? "★ \(item.averageScore)" : "", item.genres.joined(separator: ", ")]
                               .filter { !$0.isEmpty }.joined(separator: " · "))
                }
                .padding(24)
            }
        }
    }
}

/// An AniList entry opened: find it on AnimeUnity, or let the user pick among close candidates.
struct MatchView: View {
    @Environment(AppModel.self) private var model
    let listed: ListedAnime

    var body: some View {
        Loading(load: { [provider = model.provider, listed] in await Matching.match(listed, provider: provider) }) { result in
            if let best = result.best {
                AnimeDetailView(anime: best)
            } else if result.candidates.isEmpty {
                ContentUnavailableView("Non disponibile su AnimeUnity", systemImage: "questionmark.video",
                                       description: Text(listed.title))
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        Text("Non sono sicuro di quale sia: scegli tu.").foregroundStyle(.secondary)
                        PosterGrid(items: result.candidates) { anime in
                            Poster(title: anime.name, imageURL: anime.coverURL, subtitle: anime.info("Stagione"))
                        }
                    }
                    .padding(24)
                }
            }
        }
        .navigationTitle(listed.title)
    }
}
