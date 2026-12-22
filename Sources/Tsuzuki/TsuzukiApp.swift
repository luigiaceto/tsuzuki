import AppKit
import AVFoundation
import SwiftUI
import TsuzukiCore

@main
struct TsuzukiApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate
    @State private var model = AppModel()

    init() {
        AVPlayer.isObservationEnabled = true // PlayerControls follows play and pause; must be set before any player exists
    }

    var body: some Scene {
        WindowGroup("Tsuzuki", id: "main") {
            ContentView()
                .environment(model)
                .frame(minWidth: 960, minHeight: 640)
                .tint(Theme.accent)
                .preferredColorScheme(.dark)
                .containerBackground(Theme.background, for: .window)
        }
        .defaultSize(width: 1010, height: 700) // 225 sidebar + 4 posters a row (4×160 + 3×22 + 2×32 = 770) + a little air
        .windowStyle(.hiddenTitleBar)
        // a WindowGroup (a `Window` scene can't go full screen) opened always with the same value:
        // SwiftUI brings that window back instead of opening a second video, and a new episode replaces the one playing
        WindowGroup("Player", id: PlayerWindow.id, for: PlayerWindow.self) { _ in
            if let request = model.nowPlaying {
                PlayerView(request: request).environment(model).tint(Theme.accent).preferredColorScheme(.dark)
            }
        }
        .defaultSize(width: 1280, height: 720)
        .restorationBehavior(.disabled) // after a relaunch there is nothing to play
        Settings {
            SettingsView().tint(Theme.accent)
        }
    }
}

/// The value the player window is opened with: always the same, so there is only one.
enum PlayerWindow: String, Codable, Hashable {
    case only
    static let id = "player"
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // covers are browsed over and over: keep them on disk instead of refetching on every scroll
        URLCache.shared = URLCache(memoryCapacity: 64 << 20, diskCapacity: 512 << 20)
        // needed when launched as a bare executable (swift run) instead of a .app bundle
        NSApp.setActivationPolicy(.regular)
        NSApp.activate()
    }
}

struct SettingsView: View {
    @AppStorage("baseURL") private var baseURL = AnimeUnity.defaultBaseURL

    var body: some View {
        Form {
            TextField("Indirizzo AnimeUnity", text: $baseURL)
            Text("AnimeUnity cambia dominio spesso: se l'app smette di caricare, aggiorna qui l'indirizzo.")
                .font(.caption)
                .foregroundStyle(.secondary)
            Button("Ripristina predefinito") { baseURL = AnimeUnity.defaultBaseURL }
        }
        .padding()
        .frame(width: 460)
    }
}
