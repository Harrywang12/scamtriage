import XCTest
@testable import ScamTriage

final class ThreatNotificationTests: XCTestCase {
    func testActiveScreenThreatsProduceNotifications() {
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
    }

    func testSafePausedAndNonScreenResultsDoNotProduceNotifications() {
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
}
