import AppKit
import SwiftUI

/// A floating, app-owned alert for screen-monitoring findings.
///
/// A watching session puts macOS into "sharing the display" state, and macOS
/// suppresses notification banners in that state unless the user has opted in
/// under Notifications settings. The feature would therefore silence its own
/// alerts on a default system, so every finding is also presented here, in a
/// window no notification policy can hide.
///
/// The panel excludes itself from screen sharing, so its own text is never
/// captured and fed back into the analysis pipeline.
@MainActor
final class ThreatAlertOverlay {
    static let displayDuration: TimeInterval = 10

    private(set) var panel: NSPanel?
    private var dismissTask: Task<Void, Never>?

    func present(applicationName: String?) {
        dismissTask?.cancel()

        let panel = panel ?? makePanel()
        self.panel = panel
        let hosting = NSHostingView(
            rootView: ThreatAlertView(
                applicationName: applicationName,
                onReview: { [weak self] in self?.review() },
                onDismiss: { [weak self] in self?.dismiss() }
            )
        )
        hosting.layout()
        panel.contentView = hosting
        panel.setContentSize(hosting.fittingSize)
        position(panel)
        panel.orderFrontRegardless()

        dismissTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(Self.displayDuration))
            guard !Task.isCancelled else { return }
            self?.dismiss()
        }
    }

    func dismiss() {
        dismissTask?.cancel()
        dismissTask = nil
        panel?.orderOut(nil)
        panel = nil
    }

    private func review() {
        dismiss()
        let application = NSApplication.shared
        application.activate(ignoringOtherApps: true)
        let mainWindow = application.windows.first { $0.title == "Scam Triage" }
            ?? application.windows.first { $0.canBecomeMain }
        mainWindow?.deminiaturize(nil)
        mainWindow?.makeKeyAndOrderFront(nil)
        NotificationCenter.default.post(name: .openScamTriageAnalysis, object: nil)
    }

    private func makePanel() -> NSPanel {
        let panel = FloatingAlertPanel(
            contentRect: NSRect(x: 0, y: 0, width: 380, height: 140),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isFloatingPanel = true
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        // Keeps the alert out of every capture stream, including this app's own,
        // so the warning text can never be OCR'd back in as a new finding.
        panel.sharingType = .none
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        return panel
    }

    private func position(_ panel: NSPanel) {
        guard let screen = NSScreen.main else { return }
        let visible = screen.visibleFrame
        let size = panel.frame.size
        panel.setFrameOrigin(
            NSPoint(
                x: visible.maxX - size.width - 20,
                y: visible.maxY - size.height - 20
            )
        )
    }
}

/// A borderless panel does not become key by default, which would swallow the
/// clicks on the alert's buttons.
private final class FloatingAlertPanel: NSPanel {
    override var canBecomeKey: Bool { true }
}

private struct ThreatAlertView: View {
    let applicationName: String?
    let onReview: () -> Void
    let onDismiss: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.title2)
                .foregroundStyle(ScamTriagePalette.danger)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 6) {
                Text("Suspicious content detected")
                    .font(.headline)
                Text(SystemThreatNotifier.body(applicationName: applicationName))
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Button("Review in Scam Triage", action: onReview)
                    .buttonStyle(.borderedProminent)
                    .padding(.top, 2)
                    .accessibilityIdentifier("threatAlertReviewButton")
            }

            Button(action: onDismiss) {
                Image(systemName: "xmark")
                    .font(.callout.weight(.semibold))
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .accessibilityLabel("Dismiss")
            .accessibilityIdentifier("threatAlertDismissButton")
        }
        .padding(16)
        .frame(width: 380, alignment: .leading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .strokeBorder(ScamTriagePalette.hairline)
        )
        .accessibilityIdentifier("threatAlertOverlay")
    }
}
