import SwiftUI
import TsuzukiCore

enum SidebarItem: Hashable {
    case home, search, watchlist, favorites, seasonal, ranking(Ranking)
}

struct ContentView: View {
    @Environment(AppModel.self) private var model
    @State private var section: SidebarItem = .home

    var body: some View {
        NavigationSplitView {
            List(selection: $section) {
                Label("Home", systemImage: "house").tag(SidebarItem.home)
                Label("Cerca", systemImage: "magnifyingglass").tag(SidebarItem.search)
                Section("Libreria") {
                    Label("Watchlist", systemImage: "bookmark").tag(SidebarItem.watchlist)
                    Label("Preferiti", systemImage: "heart").tag(SidebarItem.favorites)
                }
                Section("AniList") {
                    Label("Stagionali", systemImage: "calendar").tag(SidebarItem.seasonal)
                    Label("Popolari", systemImage: "flame").tag(SidebarItem.ranking(.popular))
                    Label("Top 100", systemImage: "trophy").tag(SidebarItem.ranking(.top))
                }
            }
            .navigationSplitViewColumnWidth(190)
        } detail: {
            NavigationStack {
                page
                    .navigationDestination(for: Anime.self) { AnimeDetailView(anime: $0) }
                    .navigationDestination(for: ListedAnime.self) { MatchView(listed: $0) }
            }
            .id(section) // a new section starts a fresh navigation stack
        }
        .alert("Errore", isPresented: Binding(get: { model.error != nil }, set: { if !$0 { model.error = nil } })) {
            Button("OK") {}
        } message: {
            Text(model.error ?? "")
        }
    }

    @ViewBuilder private var page: some View {
        switch section {
        case .home: HomeView()
        case .search: SearchView()
        case .watchlist: LibraryView(title: "Watchlist", entries: model.watchlist)
        case .favorites: LibraryView(title: "Preferiti", entries: model.favorites)
        case .seasonal: SeasonalView()
        case .ranking(let ranking): RankingView(ranking: ranking)
        }
    }
}

// MARK: shared pieces

struct Poster: View {
    let title: String
    let imageURL: String
    var subtitle: String = ""
    var badge: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            AsyncImage(url: URL(string: imageURL)) { image in
                image.resizable().aspectRatio(contentMode: .fill)
            } placeholder: {
                Rectangle().fill(.quaternary)
            }
            .frame(width: 150, height: 212)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(alignment: .topLeading) {
                if let badge {
                    Text(badge).font(.caption2.bold()).padding(.horizontal, 6).padding(.vertical, 3)
                        .background(.tint, in: Capsule()).foregroundStyle(.white).padding(6)
                }
            }
            Text(title).font(.callout.weight(.medium)).lineLimit(2)
            if !subtitle.isEmpty {
                Text(subtitle).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
        }
        .frame(width: 150, alignment: .topLeading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

struct PosterGrid<Item: Identifiable & Hashable, Cell: View>: View {
    let items: [Item]
    @ViewBuilder let cell: (Item) -> Cell

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 150, maximum: 170), spacing: 18, alignment: .top)], alignment: .leading, spacing: 22) {
            ForEach(items) { item in
                NavigationLink(value: item) { cell(item) }.buttonStyle(.plain)
            }
        }
    }
}

/// Runs an async load and shows a spinner, the error with a retry button, or the content.
struct Loading<Value, Content: View>: View {
    let load: () async throws -> Value
    @ViewBuilder let content: (Value) -> Content
    @State private var value: Value?
    @State private var error: String?
    @State private var attempt = 0

    var body: some View {
        Group {
            if let value {
                content(value)
            } else if let error {
                ContentUnavailableView {
                    Label("Impossibile caricare", systemImage: "wifi.exclamationmark")
                } description: {
                    Text(error)
                } actions: {
                    Button("Riprova") { self.error = nil; attempt += 1 }
                }
            } else {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .task(id: attempt) {
            do { value = try await load() } catch { self.error = error.localizedDescription }
        }
    }
}

extension LibraryEntry {
    func progressLabel(latest: [Anime] = []) -> (text: String, isNew: Bool) {
        let (last, next) = anime.overview(current: currentEpisode, latest: latest)
        if currentEpisode == "0" { return ("Da iniziare · \(last) ep.", false) }
        let isNew = episodeValue(next) > episodeValue(currentEpisode)
        return ("Visto ep. \(currentEpisode) di \(last)", isNew)
    }
}
