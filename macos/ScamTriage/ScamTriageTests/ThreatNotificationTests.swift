import XCTest
import UserNotifications
@testable import ScamTriage

final class ThreatNotificationTests: XCTestCase {
    func testActiveProtectionThreatsProduceNotifications() {
        XCTAssertTrue(
            ThreatNotificationPolicy.shouldNotify(
                verdict: .scam,
                source: .screenOCR,
                monitoringActive: true,
                capturePaused: false
            )
        )
        XCTAssertTrue(
            ThreatNotificationPolicy.shouldNotify(
                verdict: .suspicious,
                source: .screenOCR,
                monitoringActive: true,
                capturePaused: false
            )
        )
        XCTAssertTrue(
            ThreatNotificationPolicy.shouldNotify(
                verdict: .suspicious,
                source: .browserDOMReservedForFutureUse,
                monitoringActive: true,
                capturePaused: false
            )
        )
    }

    func testSafePausedAndManualResultsDoNotProduceNotifications() {
        XCTAssertFalse(
            ThreatNotificationPolicy.shouldNotify(
                verdict: .safe,
                source: .screenOCR,
                monitoringActive: true,
                capturePaused: false
            )
        )
        XCTAssertFalse(
            ThreatNotificationPolicy.shouldNotify(
                verdict: .scam,
                source: .screenOCR,
                monitoringActive: true,
                capturePaused: true
            )
        )
        XCTAssertFalse(
            ThreatNotificationPolicy.shouldNotify(
                verdict: .suspicious,
                source: .pastedText,
                monitoringActive: true,
                capturePaused: false
            )
        )
    }

    func testNotificationBodyNeverContainsCapturedEvidence() {
        let body = SystemThreatNotifier.body(applicationName: "Mail")

        XCTAssertEqual(
            body,
            "Scam Triage found warning signs in Mail. Open the app to review them safely."
        )
        XCTAssertFalse(body.contains("gift card"))
        XCTAssertFalse(body.contains("verification code"))
    }

    func testAlertsWithinMinimumIntervalAreThrottled() {
        let now = Date()

        XCTAssertFalse(ThreatNotificationPolicy.shouldThrottle(now: now, lastDelivered: nil))
        XCTAssertTrue(
            ThreatNotificationPolicy.shouldThrottle(
                now: now,
                lastDelivered: now.addingTimeInterval(-ThreatNotificationPolicy.minimumAlertInterval + 1)
            )
        )
        XCTAssertFalse(
            ThreatNotificationPolicy.shouldThrottle(
                now: now,
                lastDelivered: now.addingTimeInterval(-ThreatNotificationPolicy.minimumAlertInterval)
            )
        )
        XCTAssertFalse(
            ThreatNotificationPolicy.shouldThrottle(
                now: now,
                lastDelivered: now.addingTimeInterval(-60)
            )
        )
    }

    func testThrottleIntervalStaysBelowRescanHeartbeat() {
        // Every heartbeat-driven re-detection of a persistent threat must be
        // able to notify again; the throttle only guards against frame bursts.
        XCTAssertLessThan(ThreatNotificationPolicy.minimumAlertInterval, 12)
    }

    func testClickingScreenAlertRoutesToAnalysis() {
        XCTAssertTrue(
            ThreatNotificationPolicy.shouldOpenAnalysis(
                categoryIdentifier: ThreatNotificationPolicy.screenAlertCategory,
                actionIdentifier: UNNotificationDefaultActionIdentifier
            )
        )
        XCTAssertFalse(
            ThreatNotificationPolicy.shouldOpenAnalysis(
                categoryIdentifier: ThreatNotificationPolicy.screenAlertCategory,
                actionIdentifier: UNNotificationDismissActionIdentifier
            )
        )
        XCTAssertFalse(
            ThreatNotificationPolicy.shouldOpenAnalysis(
                categoryIdentifier: "OTHER_NOTIFICATION",
                actionIdentifier: UNNotificationDefaultActionIdentifier
            )
        )
    }

    @MainActor
    func testAlertOverlayPresentsAndExcludesItselfFromScreenSharing() throws {
        let overlay = ThreatAlertOverlay()
        XCTAssertNil(overlay.panel)

        overlay.present(applicationName: "Messages")
        let panel = try XCTUnwrap(overlay.panel)
        // Without this the alert's own warning text would be captured by the
        // watching session and analyzed as a fresh finding.
        XCTAssertEqual(panel.sharingType, NSWindow.SharingType.none)
        XCTAssertTrue(panel.isVisible)
        XCTAssertTrue(panel.canBecomeKey)

        overlay.dismiss()
        XCTAssertNil(overlay.panel)
    }
}
