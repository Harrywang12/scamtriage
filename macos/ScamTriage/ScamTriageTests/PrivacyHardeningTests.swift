import CoreGraphics
import XCTest
@testable import ScamTriage

@MainActor
final class PrivacyHardeningTests: XCTestCase {
    func testMonitoringAndHistoryAreOffByDefault() throws {
        let (defaults, suiteName) = try isolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let coordinator = PrivacyCaptureCoordinator()
        let model = AppModel(
            client: PrivacyStubClient(),
            permission: PrivacyPermission(hasAccess: true),
            captureCoordinator: coordinator,
            languageDefaults: defaults,
            ownBundleIdentifier: "harrisonwang.ScamTriage"
        )

        XCTAssertFalse(model.monitoringSessionActive)
        XCTAssertFalse(model.isWatchingActive)
        XCTAssertEqual(model.status, .stopped)
        XCTAssertFalse(model.historyEnabled)
        XCTAssertEqual(model.retentionState, .cleared)
        XCTAssertTrue(coordinator.configuredDenylist.contains("com.apple.keychainaccess"))
        XCTAssertTrue(coordinator.configuredDenylist.contains("harrisonwang.ScamTriage"))
    }

    func testAppEntitlementsGrantMicrophoneAccess() throws {
        // Hardened runtime blocks the microphone without this entitlement even
        // when the user has granted permission in System Settings.
        let entitlementsURL = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent() // ScamTriageTests/
            .deletingLastPathComponent() // ScamTriage/
            .appendingPathComponent("ScamTriageApp.entitlements")
        let data = try Data(contentsOf: entitlementsURL)
        let plist = try PropertyListSerialization.propertyList(from: data, format: nil)
        let entitlements = try XCTUnwrap(plist as? [String: Any])

        XCTAssertEqual(
            entitlements["com.apple.security.device.audio-input"] as? Bool,
            true
        )
    }

    func testDefaultApplicationExclusionsAndPersistedPolicy() throws {
        let (defaults, suiteName) = try isolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }
        var policy = ApplicationPrivacyPolicy(
            defaults: defaults,
            ownBundleIdentifier: "harrisonwang.ScamTriage"
        )

        XCTAssertTrue(policy.denylist.contains("harrisonwang.ScamTriage"))
        XCTAssertTrue(policy.denylist.contains("com.apple.keychainaccess"))
        XCTAssertTrue(policy.denylist.contains("com.1password.1password"))
        XCTAssertTrue(policy.denylist.contains("com.bitwarden.desktop"))
        XCTAssertFalse(policy.permits("com.apple.keychainaccess"))

        policy.addAllowed("com.apple.mail", defaults: defaults)
        policy.addDenied("com.example.private", defaults: defaults)
        XCTAssertTrue(policy.permits("com.apple.mail"))
        XCTAssertFalse(policy.permits("com.apple.Safari"))
        XCTAssertFalse(policy.permits("com.example.private"))

        policy.removeDenied("com.apple.keychainaccess", defaults: defaults)
        let restored = ApplicationPrivacyPolicy(
            defaults: defaults,
            ownBundleIdentifier: "harrisonwang.ScamTriage"
        )
        XCTAssertTrue(restored.denylist.contains("com.apple.keychainaccess"))
        XCTAssertEqual(restored.allowlist, ["com.apple.mail"])
        XCTAssertTrue(restored.denylist.contains("com.example.private"))
    }

    func testFiveMinutePauseUsesTimedStateAndResumes() async throws {
        let coordinator = PrivacyCaptureCoordinator()
        let model = AppModel(
            client: PrivacyStubClient(),
            permission: PrivacyPermission(hasAccess: true),
            captureCoordinator: coordinator
        )
        await model.startWatching()
        await model.confirmCaptureSelection()

        await model.pause(for: 0.02)

        XCTAssertTrue(model.capturePaused)
        if case .timed = model.pauseReason {
            // Expected timed pause state.
        } else {
            XCTFail("Expected a timed pause")
        }
        try await Task.sleep(for: .milliseconds(80))
        XCTAssertFalse(model.capturePaused)
        XCTAssertTrue(model.isWatchingActive)
        XCTAssertEqual(coordinator.pauseCount, 1)
        XCTAssertEqual(coordinator.resumeCount, 1)
    }

    func testRevokedPermissionStopsCaptureAndClearsTransientState() async {
        let permission = PrivacyPermission(hasAccess: true)
        let coordinator = PrivacyCaptureCoordinator()
        let broker = PrivacyRecordingBroker()
        let model = AppModel(
            client: PrivacyStubClient(),
            permission: permission,
            captureCoordinator: coordinator,
            inputBroker: broker
        )
        await model.startWatching()
        await model.confirmCaptureSelection()
        permission.accessGranted = false

        await model.revalidateScreenRecordingPermission()

        XCTAssertFalse(model.monitoringSessionActive)
        XCTAssertFalse(model.isWatchingActive)
        XCTAssertEqual(model.status, .requestingPermission)
        XCTAssertTrue(model.showsPermissionScreen)
        XCTAssertEqual(model.retentionState, .cleared)
        XCTAssertEqual(coordinator.stopCount, 1)
        let clearCount = await broker.clearCount()
        XCTAssertEqual(clearCount, 1)
    }

    func testSelectionMetadataAndSessionExclusionsContainNoCapturedText() async {
        let coordinator = PrivacyCaptureCoordinator()
        let model = AppModel(
            client: PrivacyStubClient(),
            permission: PrivacyPermission(hasAccess: true),
            captureCoordinator: coordinator
        )
        await model.startWatching()
        await model.confirmCaptureSelection()
        coordinator.send(
            .selectionChanged(
                CaptureSelectionSnapshot(
                    displayNames: ["Studio Display"],
                    applicationBundleIDs: ["com.apple.mail"],
                    applicationNames: ["Mail"],
                    windowTitles: []
                )
            )
        )

        XCTAssertEqual(model.captureSelection.displayNames, ["Studio Display"])
        XCTAssertEqual(model.captureSelection.applicationNames, ["Mail"])
        XCTAssertEqual(model.retentionState, .transientMemoryOnly)

        await model.stop()
        XCTAssertEqual(model.retentionState, .cleared)
        XCTAssertNil(model.latestDiagnostics)
        XCTAssertNil(model.result)
    }

    func testWebsiteOriginDropsPathsQueriesAndFragments() {
        XCTAssertEqual(
            WebsitePrivacyPolicy.origin(
                for: "https://Bank.Example:8443/account?password=secret#card=4111"
            ),
            "https://bank.example:8443"
        )
        XCTAssertNil(WebsitePrivacyPolicy.origin(for: "file:///private/message.html"))
    }

    private func isolatedDefaults() throws -> (UserDefaults, String) {
        let suiteName = "PrivacyHardeningTests.\(UUID().uuidString)"
        return (try XCTUnwrap(UserDefaults(suiteName: suiteName)), suiteName)
    }
}

private final class PrivacyPermission: ScreenRecordingPermissionProviding {
    var accessGranted: Bool

    init(hasAccess: Bool) {
        accessGranted = hasAccess
    }

    func hasAccess() -> Bool { accessGranted }
    func requestAccess() -> Bool { accessGranted }
    func openSettings() {}
}

@MainActor
private final class PrivacyCaptureCoordinator: ScreenCaptureCoordinating {
    var eventHandler: ((CaptureCoordinatorEvent) -> Void)?
    var pauseCount = 0
    var resumeCount = 0
    var stopCount = 0
    var configuredAllowlist: Set<String> = []
    var configuredDenylist: Set<String> = []

    func configureApplicationPolicy(allowlist: Set<String>, denylist: Set<String>) {
        configuredAllowlist = allowlist
        configuredDenylist = denylist
    }
    func presentSystemPicker(for mode: CaptureMode) { eventHandler?(.started) }
    func availableDisplays() async throws -> [CaptureDisplayOption] { [] }
    func startDisplays(ids: Set<CGDirectDisplayID>) async throws { eventHandler?(.started) }
    func pause() async throws { pauseCount += 1 }
    func resume() async throws { resumeCount += 1 }
    func stop() async { stopCount += 1 }
    func send(_ event: CaptureCoordinatorEvent) { eventHandler?(event) }
}

private actor PrivacyRecordingBroker: InputBrokering {
    private var clears = 0

    func submit(_ event: InputEvent, receivedAt: Date) async throws -> InputBrokerOutcome {
        fatalError("No content should be submitted in this test")
    }

    func clearTransientState() {
        clears += 1
    }

    func clearCount() -> Int { clears }
}

private struct PrivacyStubClient: AnalysisClient {
    func analyze(_ event: InputEvent) async throws -> ScamAnalysisResult {
        fatalError("No inference should run in this test")
    }
}
