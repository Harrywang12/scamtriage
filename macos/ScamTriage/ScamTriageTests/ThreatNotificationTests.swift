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
}
