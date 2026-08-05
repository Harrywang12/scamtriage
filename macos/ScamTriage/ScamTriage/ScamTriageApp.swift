import SwiftUI

@main
struct ScamTriageApp: App {
    @StateObject private var model = AppModel()

    var body: some Scene {
        WindowGroup("Scam Triage", id: "main") {
            ContentView(model: model)
                .environment(\.locale, model.outputLanguage.locale)
                .environment(\.layoutDirection, model.outputLanguage.layoutDirection)
        }
        .defaultSize(width: 820, height: 680)

        MenuBarExtra {
            MenuBarView(model: model)
                .environment(\.locale, model.outputLanguage.locale)
                .environment(\.layoutDirection, model.outputLanguage.layoutDirection)
        } label: {
            Label("Scam Triage", systemImage: menuBarIcon)
        }

        Settings {
            SettingsView(model: model)
                .environment(\.locale, model.outputLanguage.locale)
                .environment(\.layoutDirection, model.outputLanguage.layoutDirection)
        }
    }

    private var menuBarIcon: String {
        if model.isWatchingActive {
            return "eye.circle.fill"
        }
        if model.capturePaused {
            return "pause.circle.fill"
        }
        return "checkmark.shield"
    }
}
