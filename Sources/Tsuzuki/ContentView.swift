import SwiftUI
import TsuzukiCore

enum SidebarItem: Hashable {
    case home, search, watchlist, favorites, downloads, seasonal, ranking(Ranking)
}

struct ContentView: View {
    @Environment(AppModel.self) private var model
    @State private var section: SidebarItem = .home

    var body: some View {
        NavigationSplitView {
            List {
                SidebarRow(title: "Home", icon: "house.fill", item: .home, selection: $section, top: 16) // space below the window buttons
                SidebarRow(title: "Cerca", icon: "magnifyingglass", item: .search, selection: $section)
                Section {
                    SidebarRow(title: "Watchlist", icon: "bookmark.fill", item: .watchlist, selection: $section,
                               count: model.watchlist.count)
                    SidebarRow(title: "Preferiti", icon: "heart.fill", item: .favorites, selection: $section)
                    SidebarRow(title: "Episodi scaricati", icon: "arrow.down.circle.fill", item: .downloads, selection: $section,
                               count: model.downloads.count)
                } header: { SidebarHeader(title: "La tua libreria") }
                Section {
                    SidebarRow(title: "Stagionali", icon: "calendar", item: .seasonal, selection: $section)
                    SidebarRow(title: "Popolari", icon: "flame.fill", item: .ranking(.popular), selection: $section)
                    SidebarRow(title: "Top 100", icon: "trophy.fill", item: .ranking(.top), selection: $section)
                } header: { SidebarHeader(title: "Scopri") }
            }
            .navigationSplitViewColumnWidth(min: 220, ideal: 225) // fits "Episodi scaricati" in bold
            .safeAreaInset(edge: .bottom) {
                HStack(spacing: 8) {
                    Text("Tsuzuki").font(Theme.display(15))
                    Text("続き").font(.callout).foregroundStyle(Theme.secondaryText)
                    Spacer()
                }
                .padding(16)
            }
        } detail: {
            NavigationStack {
                page
                    .navigationDestination(for: Anime.self) { AnimeDetailView(anime: $0).withBackButton().chromeless() }
                    .navigationDestination(for: ListedAnime.self) { MatchView(listed: $0).withBackButton().chromeless() }
                    // every page fills the window, so the backdrop never shows as a box around short content
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Theme.backdrop)
                    .chromeless()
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
        case .watchlist: LibraryView(title: "Watchlist", emptyTitle: "La watchlist è vuota", entries: model.watchlist)
        case .favorites: LibraryView(title: "Preferiti", emptyTitle: "Nessun preferito", entries: model.favorites)
        case .downloads: DownloadsView()
        case .seasonal: SeasonalView()
        case .ranking(let ranking): RankingView(ranking: ranking)
        }
    }
}

/// Sidebar row with its own purple selection: a native List selection would follow the system accent color.
struct SidebarRow: View {
    let title: String
    let icon: String
    let item: SidebarItem
    @Binding var selection: SidebarItem
    var count = 0
    /// Space above the row: the sidebar ignores content margins on its list.
    var top: CGFloat = 0

    var body: some View {
        let selected = selection == item
        Button { selection = item } label: {
            HStack(spacing: 10) {
                Image(systemName: icon).frame(width: 20).foregroundStyle(selected ? .white : Theme.lavender)
                Text(title).foregroundStyle(selected ? .white : .primary)
                Spacer()
                if count > 0 {
                    Text("\(count)").font(.caption.monospacedDigit()).foregroundStyle(selected ? .white.opacity(0.8) : Theme.secondaryText)
                }
            }
            .font(.system(size: 13, weight: selected ? .semibold : .regular))
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(selected ? Theme.accent : .clear, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.top, top) // outside the button: a row inset would also add the space below it
        .listRowInsets(EdgeInsets(top: 1, leading: 8, bottom: 1, trailing: 8))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// Section title lined up with the left edge of the rows' purple highlight.
struct SidebarHeader: View {
    let title: String

    var body: some View {
        Text(title).padding(.leading, 10)
    }
}

// MARK: shared pieces

struct Poster: View {
    let title: String
    let imageURL: String
    var subtitle: String = ""
    var badge: String? = nil
    /// Shown on the image, bottom left: score or episode.
    var corner: String? = nil
    /// 0...1, drawn as a thin bar under the image.
    var progress: Double? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            RemoteImage(url: imageURL)
                .frame(width: 160, height: 232)
                .overlay(alignment: .bottom) {
                    if corner != nil || progress != nil {
                        LinearGradient(colors: [.clear, .black.opacity(0.75)], startPoint: .center, endPoint: .bottom)
                    }
                }
                .overlay(alignment: .bottomLeading) {
                    VStack(alignment: .leading, spacing: 6) {
                        if let corner {
                            Text(corner).font(Theme.display(12, .semibold)).foregroundStyle(.white)
                        }
                        if let progress { ProgressBar(value: progress, height: 3) }
                    }
                    .padding(12)
                }
                .overlay(alignment: .topLeading) {
                    if let badge {
                        Text(badge).font(.caption2.weight(.bold)).padding(.horizontal, 8).padding(.vertical, 4)
                            .background(Theme.accent, in: Capsule()).foregroundStyle(.white).padding(10)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(.white.opacity(0.06)))
                .hoverLift()
            if !title.isEmpty {
                Text(title).font(.system(size: 13, weight: .semibold)).lineLimit(2)
            }
            if !subtitle.isEmpty {
                Text(subtitle).font(.caption).foregroundStyle(Theme.secondaryText).lineLimit(1)
            }
        }
        .frame(width: 160, alignment: .topLeading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

struct PosterGrid<Item: Identifiable & Hashable, Cell: View>: View {
    let items: [Item]
    @ViewBuilder let cell: (Item) -> Cell

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 160, maximum: 160), spacing: 22, alignment: .top)], alignment: .leading, spacing: 28) {
            ForEach(items) { item in
                NavigationLink(value: item) { cell(item) }.buttonStyle(.plain)
            }
        }
    }
}

/// Page with a large rounded title, the way every section opens.
struct Page<Content: View, Actions: View>: View {
    let title: String
    var subtitle: String = ""
    @ViewBuilder var actions: () -> Actions
    @ViewBuilder let content: () -> Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                HStack(alignment: .bottom) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(title).font(Theme.display(34))
                        if !subtitle.isEmpty {
                            Text(subtitle).foregroundStyle(Theme.secondaryText)
                        }
                    }
                    Spacer()
                    actions()
                }
                content()
            }
            .padding(.horizontal, 32)
            .padding(.top, 36)
            .padding(.bottom, 24)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

extension Page where Actions == EmptyView {
    init(title: String, subtitle: String = "", @ViewBuilder content: @escaping () -> Content) {
        self.init(title: title, subtitle: subtitle, actions: { EmptyView() }, content: content)
    }
}

struct LoadFailed: View {
    let error: String
    let retry: () -> Void

    var body: some View {
        ContentUnavailableView {
            Label("Impossibile caricare", systemImage: "wifi.exclamationmark")
        } description: {
            Text(error)
        } actions: {
            Button("Riprova", action: retry).buttonStyle(PillButtonStyle(prominent: true))
        }
        .frame(maxWidth: .infinity)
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
                LoadFailed(error: error) { self.error = nil; attempt += 1 }
            } else {
                ProgressView().controlSize(.large).frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .task(id: attempt) {
            do { value = try await load() } catch { self.error = error.localizedDescription }
        }
    }
}

extension LibraryEntry {
    /// `badge` counts the episodes still to watch: "nuovo" would be wrong for a show that ended years ago.
    func progressLabel(latest: [Anime]) -> (text: String, badge: String?) {
        let last = anime.overview(current: currentEpisode, latest: latest).last
        if currentEpisode == "0" { return ("Da iniziare, \(last == "1" ? "1 episodio" : "\(last) episodi")", nil) }
        let remaining = anime.remaining(after: currentEpisode, latest: latest)
        return ("Ep. \(currentEpisode) di \(last)", remaining > 0 ? "\(remaining) da vedere" : nil)
    }

    /// Still something to watch, or a show still airing: finished shows leave "Continua a guardare".
    func isWatching(latest: [Anime]) -> Bool {
        currentEpisode != "0" && (anime.status == .ongoing || anime.remaining(after: currentEpisode, latest: latest) > 0)
    }

    func progress(latest: [Anime]) -> Double {
        let last = episodeValue(anime.overview(current: currentEpisode, latest: latest).last)
        return last > 0 ? episodeValue(currentEpisode) / last : 0
    }
}
