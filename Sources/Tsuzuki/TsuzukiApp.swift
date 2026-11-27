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
                .frame(minWidth: 900, minHeight: 600)
        }
        WindowGroup("Player", for: PlayRequest.self) { $request in
            if let request {
                PlayerView(request: request).environment(model)
            }
        }
        .defaultSize(width: 1280, height: 720)
        Settings {
            SettingsView()
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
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
