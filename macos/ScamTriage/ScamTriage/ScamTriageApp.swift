import SwiftUI

@main
struct ScamTriageApp: App {
    @StateObject private var model = AppModel()

    var body: some Scene {
        WindowGroup("Scam Triage", id: "main") {
            ContentView(model: model)
        }
        .defaultSize(width: 820, height: 680)

        MenuBarExtra {
            MenuBarView(model: model)
        } label: {
            Label("Scam Triage", systemImage: menuBarIcon)
        }

        Settings {
            SettingsView()
        }
    }

    private var menuBarIcon: String {
        if model.isWatchingActive {
            return "eye.circle.fill"
        }
        if model.status == .paused {
            return "pause.circle.fill"
        }
        return "checkmark.shield"
    }
}
