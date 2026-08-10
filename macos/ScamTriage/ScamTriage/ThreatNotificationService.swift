import AppKit
import Foundation
import UserNotifications

nonisolated enum NotificationPermissionState: Equatable, Sendable {
    case unknown
    case authorized
    case denied
    case failed(String)
}

nonisolated enum NotificationDeliveryOutcome: Equatable, Sendable {
    case delivered
    case throttled
    case notAuthorized
    case failed(String)
}

nonisolated enum ThreatNotificationPolicy {
    static let screenAlertCategory = "SCAM_TRIAGE_SCREEN_ALERT"

    /// Backstop against banner bursts from rapid successive detections. Kept
    /// below the periodic rescan interval so every heartbeat re-detection of a
    /// persistent threat still produces a fresh notification.
    static let minimumAlertInterval: TimeInterval = 5

    static func shouldThrottle(now: Date, lastDelivered: Date?) -> Bool {
        guard let lastDelivered else { return false }
        return now.timeIntervalSince(lastDelivered) < minimumAlertInterval
    }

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
    @discardableResult
    func requestAuthorizationIfNeeded() async -> NotificationPermissionState
    @discardableResult
    func deliverSuspiciousScreenAlert(applicationName: String?) async -> NotificationDeliveryOutcome
    /// Hides any alert still on screen, so stopping a session clears it.
    func dismissActiveAlert()
}

extension ThreatNotifying {
    func dismissActiveAlert() {}
}

@MainActor
final class NoopThreatNotifier: ThreatNotifying {
    func requestAuthorizationIfNeeded() async -> NotificationPermissionState { .authorized }
    func deliverSuspiciousScreenAlert(applicationName: String?) async -> NotificationDeliveryOutcome {
        .delivered
    }
}

/// Delivers privacy-safe alerts for screen-monitoring findings.
///
/// Captured text, OCR output, prompt content, URLs, and quoted evidence are
/// deliberately excluded from the notification payload. The full explanation
/// remains available only inside the native application.
@MainActor
final class SystemThreatNotifier: NSObject, ThreatNotifying, UNUserNotificationCenterDelegate {
    private let center: UNUserNotificationCenter
    private var authorizationRequest: Task<NotificationPermissionState, Never>?
    private var lastDeliveredAt: Date?
    private let overlay = ThreatAlertOverlay()

    override init() {
        center = .current()
        super.init()
        center.delegate = self
    }

    @discardableResult
    func requestAuthorizationIfNeeded() async -> NotificationPermissionState {
        if let authorizationRequest {
            return await authorizationRequest.value
        }
        let settings = await center.notificationSettings()
        switch settings.authorizationStatus {
        case .authorized, .provisional:
            return .authorized
        case .denied:
            return .denied
        case .notDetermined:
            break
        @unknown default:
            return .unknown
        }

        let center = center
        let request = Task { () -> NotificationPermissionState in
            do {
                let granted = try await center.requestAuthorization(options: [.alert, .sound])
                return granted ? .authorized : .denied
            } catch {
                // Surfaced to the UI: ad-hoc-signed development builds commonly
                // fail here and previously did so invisibly.
                return .failed(error.localizedDescription)
            }
        }
        authorizationRequest = request
        let state = await request.value
        authorizationRequest = nil
        return state
    }

    @discardableResult
    func deliverSuspiciousScreenAlert(applicationName: String?) async -> NotificationDeliveryOutcome {
        let now = Date()
        if ThreatNotificationPolicy.shouldThrottle(now: now, lastDelivered: lastDeliveredAt) {
            return .throttled
        }
        lastDeliveredAt = now

        // Shown before, and independently of, the system notification. macOS
        // suppresses banners while the display is being shared — which a
        // watching session always is — so the app-owned alert is the one that
        // is guaranteed to reach the user.
        overlay.present(applicationName: applicationName)

        var settings = await center.notificationSettings()
        if settings.authorizationStatus == .notDetermined {
            await requestAuthorizationIfNeeded()
            settings = await center.notificationSettings()
        }
        guard settings.authorizationStatus == .authorized
                || settings.authorizationStatus == .provisional else { return .notAuthorized }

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
        do {
            try await center.add(request)
            return .delivered
        } catch {
            return .failed(error.localizedDescription)
        }
    }

    func dismissActiveAlert() {
        overlay.dismiss()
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
