import AVKit
import SwiftUI
import TsuzukiCore

/// "Guarda" or "Riprendi": the main action of Home and of the anime page.
struct PlayButton: View {
    @Environment(\.openWindow) private var openWindow
    @Environment(AppModel.self) private var model
    let anime: Anime
    let episode: String
    /// The last episode watched, "0" when not started.
    let current: String

    var body: some View {
        Button {
            model.nowPlaying = PlayRequest(anime: anime, episode: episode)
            openWindow(id: PlayerWindow.id, value: PlayerWindow.only)
        } label: {
            Label(current == "0" ? "Guarda ep. \(episode)" : "Riprendi ep. \(episode)", systemImage: "play.fill")
        }
        .buttonStyle(PillButtonStyle(prominent: true))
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
                PlayerSurface(player: player)
                PlayerControls(player: player)
            } else if let error {
                ContentUnavailableView("Impossibile riprodurre", systemImage: "play.slash", description: Text(error))
                    .foregroundStyle(.white)
            } else {
                ProgressView().controlSize(.large).tint(.white)
            }
        }
        .background {
            // invisible: they only carry the arrow keys, which so work whatever has the keyboard focus
            Group {
                Button("Indietro di 15 secondi") { seek(by: -15) }.keyboardShortcut(.leftArrow, modifiers: [])
                Button("Avanti di 15 secondi") { seek(by: 15) }.keyboardShortcut(.rightArrow, modifiers: [])
            }
            .opacity(0)
            .disabled(player == nil)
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

/// The video alone: on macOS 27.3 Apple's own controls stay on screen during playback, so `PlayerControls` replaces them.
struct PlayerSurface: NSViewRepresentable {
    let player: AVPlayer

    func makeNSView(context: Context) -> AVPlayerView {
        let view = AVPlayerView()
        view.controlsStyle = .none
        return view
    }

    func updateNSView(_ view: AVPlayerView, context: Context) {
        if view.player !== player { view.player = player }
    }
}

/// Icon with a comfortable click area: a plain button only reacts on the glyph.
private struct BarButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.frame(width: 28, height: 28).contentShape(Rectangle()).opacity(configuration.isPressed ? 0.6 : 1)
    }
}

/// Glass bar at the bottom of the video. It fades out, with the pointer, after 2 seconds without moving the mouse;
/// it stays while paused, while dragging a slider and with VoiceOver.
struct PlayerControls: View {
    let player: AVPlayer
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @AppStorage("volume") private var volume = 1.0
    @State private var visible = true
    @State private var pointer: CGPoint?
    @State private var dragging = false
    /// Where the time slider was dragged to, until the player gets there.
    @State private var scrub: Double?

    private struct Activity: Equatable {
        var pointer: CGPoint?
        var playing, dragging, voiceOver: Bool
    }

    var body: some View {
        let playing = player.timeControlStatus != .paused

        ZStack(alignment: .bottom) {
            Color.clear.contentShape(Rectangle())
            bar(playing: playing)
                .padding(.horizontal, 24).padding(.bottom, 18)
                .opacity(visible ? 1 : 0)
                .allowsHitTesting(visible)
                .animation(.easeOut(duration: 0.25), value: visible)
        }
        .onContinuousHover { phase in
            if case .active(let point) = phase { pointer = point } else { pointer = nil }
        }
        .task(id: Activity(pointer: pointer, playing: playing, dragging: dragging, voiceOver: voiceOver)) {
            visible = true
            guard playing, !dragging, !voiceOver else { return }
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            visible = false
            if pointer != nil { NSCursor.setHiddenUntilMouseMoves(true) }
        }
        .onChange(of: volume, initial: true) { player.volume = Float(volume) }
    }

    private func bar(playing: Bool) -> some View {
        HStack(spacing: 14) {
            Button(playing ? "Pausa" : "Riproduci", systemImage: playing ? "pause.fill" : "play.fill") { toggle() }
                .font(.system(size: 18))
                .opacity(player.timeControlStatus == .waitingToPlayAtSpecifiedRate ? 0 : 1)
                .overlay {
                    if player.timeControlStatus == .waitingToPlayAtSpecifiedRate { ProgressView().controlSize(.small) }
                }
                .keyboardShortcut(.space, modifiers: [])

            // the current time is not observable: read it a few times a second
            TimelineView(.periodic(from: .now, by: 0.25)) { _ in
                let duration = player.currentItem?.duration.seconds ?? 0
                let total = duration.isFinite ? max(duration, 1) : 1
                let now = min(max(scrub ?? player.currentTime().seconds, 0), total)
                HStack(spacing: 10) {
                    Text(time(now))
                    Slider(value: Binding(get: { now }, set: { scrub = $0 }), in: 0...total) {
                        Text("Posizione")
                    } onEditingChanged: { editing in
                        dragging = editing
                        if !editing { seekToScrub() }
                    }
                    .labelsHidden()
                    .accessibilityValue(time(now))
                    Text(time(total))
                }
                .monospacedDigit()
            }

            Image(systemName: volume == 0 ? "speaker.slash.fill" : "speaker.wave.2.fill").frame(width: 20).accessibilityHidden(true)
            Slider(value: $volume, in: 0...1) { Text("Volume") } onEditingChanged: { dragging = $0 }
                .labelsHidden()
                .frame(width: 90)

            Button("Schermo intero", systemImage: "arrow.up.left.and.arrow.down.right") { NSApp.keyWindow?.toggleFullScreen(nil) }
                .keyboardShortcut("f", modifiers: [])
        }
        .labelStyle(.iconOnly)
        .buttonStyle(BarButtonStyle())
        .font(.system(size: 13, weight: .medium))
        .foregroundStyle(.white)
        .padding(.horizontal, 16).padding(.vertical, 7)
        .glassEffect(.regular, in: Capsule())
    }

    /// Asks the player: SwiftUI keeps the space key bound to the button's first action, so a captured value goes stale.
    private func toggle() {
        guard player.timeControlStatus == .paused else { return player.pause() }
        if let item = player.currentItem, item.currentTime() >= item.duration { player.seek(to: .zero) } // ended: start over
        player.play()
    }

    private func seekToScrub() {
        guard let target = scrub else { return }
        Task {
            await player.seek(to: CMTime(seconds: target, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
            if scrub == target { scrub = nil } // unless it was dragged again meanwhile
        }
    }

    private func time(_ seconds: Double) -> String {
        Duration.seconds(seconds).formatted(.time(pattern: .minuteSecond))
    }
}
