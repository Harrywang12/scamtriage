import AppKit
import SwiftUI

struct MenuBarView: View {
    @ObservedObject var model: AppModel
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(model.status.title, systemImage: model.isWatchingActive ? "eye.fill" : "eye.slash")
                .font(.headline)

            Divider()

            Button(action: model.startWatching) {
                Label(
                    model.status == .paused ? "Resume" : "Start Watching",
                    systemImage: model.status == .paused ? "play.fill" : "eye.fill"
                )
            }
            .disabled(!model.canStart)

            Button(action: model.pause) {
                Label("Pause", systemImage: "pause.fill")
            }
            .disabled(!model.canPause)

            Button(role: .destructive, action: model.stop) {
                Label("Stop", systemImage: "stop.fill")
            }
            .disabled(!model.canStop)

            Divider()

            Button(action: pasteText) {
                Label("Paste Text", systemImage: "doc.on.clipboard")
            }

            Button(action: showMainWindow) {
                Label("Open Scam Triage", systemImage: "macwindow")
            }

            SettingsLink {
                Label("Settings", systemImage: "gearshape")
            }

            Divider()

            Button("Quit Scam Triage") {
                NSApplication.shared.terminate(nil)
            }
        }
        .padding(4)
    }

    private func pasteText() {
        model.useClipboardText(NSPasteboard.general.string(forType: .string))
        showMainWindow()
    }

    private func showMainWindow() {
        openWindow(id: "main")
        NSApplication.shared.activate(ignoringOtherApps: true)
    }
}
