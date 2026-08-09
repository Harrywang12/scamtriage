import Foundation
import UserNotifications

nonisolated enum ThreatNotificationPolicy {
    static func shouldNotify(
        verdict: Verdict,
        source: InputSource,
        monitoringActive: Bool,
        capturePaused: Bool
    ) -> Bool {
        monitoringActive
            && !capturePaused
            && source == .screenOCR
            && (verdict == .scam || verdict == .suspicious)
    }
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

    override init() {
        center = .current()
        super.init()
        center.delegate = self
    }

    func requestAuthorizationIfNeeded() async {
        let settings = await center.notificationSettings()
        guard settings.authorizationStatus == .notDetermined else { return }
        _ = try? await center.requestAuthorization(options: [.alert, .sound])
    }

    func deliverSuspiciousScreenAlert(applicationName: String?) async {
        let settings = await center.notificationSettings()
        guard settings.authorizationStatus == .authorized
                || settings.authorizationStatus == .provisional else { return }

        let content = UNMutableNotificationContent()
        content.title = String(localized: "Suspicious content detected")
        content.body = Self.body(applicationName: applicationName)
        content.sound = .default
        content.categoryIdentifier = "SCAM_TRIAGE_SCREEN_ALERT"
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
}
