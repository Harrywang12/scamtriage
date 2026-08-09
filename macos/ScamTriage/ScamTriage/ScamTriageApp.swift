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
        .defaultSize(width: 1180, height: 780)
        .defaultLaunchBehavior(.presented)

        MenuBarExtra {
            MenuBarView(model: model)
                .environment(\.locale, model.outputLanguage.locale)
                .environment(\.layoutDirection, model.outputLanguage.layoutDirection)
        } label: {
            Label {
                Text(menuBarTitle)
            } icon: {
                Image(systemName: menuBarIcon)
            }
        }

        Settings {
            SettingsView(model: model)
                .environment(\.locale, model.outputLanguage.locale)
                .environment(\.layoutDirection, model.outputLanguage.layoutDirection)
        }
    }

    private var menuBarIcon: String {
        if model.isMicrophoneActive {
            return "mic.circle.fill"
        }
        if model.isAudioSessionActive {
            return "waveform.circle.fill"
        }
        if model.isWatchingActive {
            return "eye.circle.fill"
        }
        if model.capturePaused {
            return "pause.circle.fill"
        }
        return "checkmark.shield"
    }

    private var menuBarTitle: LocalizedStringResource {
        if model.isMicrophoneActive { return "MICROPHONE ACTIVE" }
        if model.isAudioSessionActive { return "AUDIO ANALYSIS ACTIVE" }
        if model.isWatchingActive { return "WATCHING" }
        if model.capturePaused { return "WATCHING PAUSED" }
        return "Scam Triage"
    }
}
