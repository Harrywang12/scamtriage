import AppKit
import Foundation
import UserNotifications

nonisolated enum ThreatNotificationPolicy {
    static let screenAlertCategory = "SCAM_TRIAGE_SCREEN_ALERT"

    static func shouldNotify(
        verdict: Verdict,
        source: InputSource,
        monitoringActive: Bool,
        capturePaused: Bool
    ) -> Bool {
        monitoringActive
            && !capturePaused
            && (source == .screenOCR || source == .browserDOMReservedForFutureUse)
            && (verdict == .scam || verdict == .suspicious)
    }

    static func shouldOpenAnalysis(
        categoryIdentifier: String,
        actionIdentifier: String
    ) -> Bool {
        categoryIdentifier == screenAlertCategory
            && actionIdentifier == UNNotificationDefaultActionIdentifier
    }
}

extension Notification.Name {
    static let openScamTriageAnalysis = Notification.Name("openScamTriageAnalysis")
}

@MainActor
protocol ThreatNotifying: AnyObject {
    func requestAuthorizationIfNeeded() async
    func deliverSuspiciousScreenAlert(applicationName: String?) async
}

@MainActor
final class NoopThreatNotifier: ThreatNotifying {
    func requestAuthorizationIfNeeded() async {}
    func deliverSuspiciousScreenAlert(applicationName: String?) async {}
}

/// Delivers privacy-safe alerts for screen-monitoring findings.
///
/// Captured text, OCR output, prompt content, URLs, and quoted evidence are
/// deliberately excluded from the notification payload. The full explanation
/// remains available only inside the native application.
@MainActor
final class SystemThreatNotifier: NSObject, ThreatNotifying, UNUserNotificationCenterDelegate {
    private let center: UNUserNotificationCenter
    private var authorizationRequest: Task<Void, Never>?

    override init() {
        center = .current()
        super.init()
        center.delegate = self
    }

    func requestAuthorizationIfNeeded() async {
        if let authorizationRequest {
            await authorizationRequest.value
            return
        }
        let settings = await center.notificationSettings()
        guard settings.authorizationStatus == .notDetermined else { return }

        let center = center
        let request = Task {
            _ = try? await center.requestAuthorization(options: [.alert, .sound])
        }
        authorizationRequest = request
        await request.value
        authorizationRequest = nil
    }

    func deliverSuspiciousScreenAlert(applicationName: String?) async {
        var settings = await center.notificationSettings()
        if settings.authorizationStatus == .notDetermined {
            await requestAuthorizationIfNeeded()
            settings = await center.notificationSettings()
        }
        guard settings.authorizationStatus == .authorized
                || settings.authorizationStatus == .provisional else { return }

        let content = UNMutableNotificationContent()
        content.title = String(localized: "Suspicious content detected")
        content.body = Self.body(applicationName: applicationName)
        content.sound = .default
        content.categoryIdentifier = ThreatNotificationPolicy.screenAlertCategory
        content.threadIdentifier = "screen-threats"

        let request = UNNotificationRequest(
            identifier: "screen-threat-\(UUID().uuidString)",
            content: content,
            trigger: nil
        )
        try? await center.add(request)
    }

    nonisolated static func body(applicationName: String?) -> String {
        if let applicationName, !applicationName.isEmpty {
            return "Scam Triage found warning signs in \(applicationName). Open the app to review them safely."
        }
        return "Scam Triage found warning signs on your screen. Open the app to review them safely."
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound])
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let shouldOpenAnalysis = ThreatNotificationPolicy.shouldOpenAnalysis(
            categoryIdentifier: response.notification.request.content.categoryIdentifier,
            actionIdentifier: response.actionIdentifier
        )
        completionHandler()
        guard shouldOpenAnalysis else { return }

        Task { @MainActor in
            Self.revealApplication()
            NotificationCenter.default.post(name: .openScamTriageAnalysis, object: nil)
        }
    }

    private static func revealApplication() {
        let application = NSApplication.shared
        application.activate(ignoringOtherApps: true)

        let mainWindow = application.windows.first { $0.title == "Scam Triage" }
            ?? application.windows.first { $0.canBecomeMain }
        mainWindow?.deminiaturize(nil)
        mainWindow?.makeKeyAndOrderFront(nil)
    }
}
