import AppKit
import SwiftUI
import TsuzukiCore

@main
struct TsuzukiApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate
    @State private var model = AppModel()

    var body: some Scene {
        WindowGroup("Tsuzuki", id: "main") {
            ContentView()
                .environment(model)
                .frame(minWidth: 960, minHeight: 640)
                .tint(Theme.accent)
                .preferredColorScheme(.dark)
                .containerBackground(Theme.background, for: .window)
        }
        .defaultSize(width: 1280, height: 820)
        .windowStyle(.hiddenTitleBar)
        // one player window: a new episode replaces the one playing instead of opening a second video
        Window("Player", id: "player") {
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
