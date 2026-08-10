import XCTest
import SwiftUI
@testable import ScamTriage

@MainActor
final class ScamTriageTests: XCTestCase {
    func testAllPhaseOneStatesAreDefined() {
        XCTAssertEqual(
            Set(AppStatus.allCases.map(\.rawValue)),
            Set([
                "stopped",
                "requestingPermission",
                "watching",
                "paused",
                "loadingModel",
                "processing",
                "warning",
                "error",
            ])
        )
    }

    func testInputEventUsesSnakeCaseProtocolKeys() throws {
        let event = InputEvent(
            requestID: UUID(uuidString: "00000000-0000-0000-0000-000000000001")!,
            source: .pastedText,
            capturedAt: Date(timeIntervalSince1970: 0),
            text: "Test message"
        )
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601

        let data = try encoder.encode(event)
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])

        XCTAssertEqual(object["schema_version"] as? Int, 1)
        XCTAssertEqual(object["request_id"] as? String, event.requestID.uuidString)
        XCTAssertEqual(object["source"] as? String, "pasted_text")
        XCTAssertEqual(object["text"] as? String, "Test message")
        XCTAssertEqual(object["normalized_text"] as? String, "Test message")
        XCTAssertNotNil(object["captured_at"])
    }

    func testInputEventRoundTripPreservesUnifiedSourceContextAndMetadata() throws {
        let event = InputEvent(
            requestID: UUID(uuidString: "00000000-0000-0000-0000-000000000002")!,
            source: .manualScan,
            capturedAt: Date(timeIntervalSince1970: 123),
            applicationBundleID: "com.apple.mail",
            windowID: "42",
            windowTitle: "Inbox",
            browserTabID: "tab-7",
            displayID: "1",
            url: "https://example.ca/a?b=1",
            text: "  Pay\tCA$25.00 now  ",
            language: "en",
            metadata: InputMetadata(
                ocrConfidence: 0.91,
                browserContentKind: .extensionRestrictedPage,
                browserExtensionConnection: .disconnected,
                sourceSpecific: ["selection": "manual-region"]
            )
        )
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        let decoded = try decoder.decode(InputEvent.self, from: encoder.encode(event))

        XCTAssertEqual(decoded, event)
        XCTAssertEqual(decoded.normalizedText, "Pay CA$25.00 now")
        XCTAssertEqual(decoded.metadata.browserContentKind, .extensionRestrictedPage)
        XCTAssertEqual(decoded.metadata.browserExtensionConnection, .disconnected)
        XCTAssertEqual(decoded.metadata.sourceSpecific["selection"], "manual-region")
    }

    func testResultDecodesPythonProtocolShape() throws {
        let json = """
        {
          "verdict": "SUSPICIOUS",
          "scam_type": "Authority impersonation",
          "red_flags": [{"quote": "CRA", "reason": "Authority claim"}],
          "next_step": "Call an official number.",
          "language": "en",
          "confidence": 0.79,
          "source": "pasted_text",
          "gate_categories": ["authority", "urgency"]
        }
        """

        let result = try JSONDecoder().decode(ScamAnalysisResult.self, from: Data(json.utf8))

        XCTAssertEqual(result.verdict, .suspicious)
        XCTAssertEqual(result.redFlags.first?.quote, "CRA")
        XCTAssertEqual(result.source, .pastedText)
    }

    func testWatchingRequiresPermissionAndCanPauseAndStop() async {
        let permission = StubPermission(hasAccess: false)
        let coordinator = StubCaptureCoordinator()
        let model = AppModel(
            client: StubClient(result: .safeFixture),
            permission: permission,
            captureCoordinator: coordinator
        )

        await model.startWatching()
        XCTAssertEqual(model.status, .requestingPermission)
        XCTAssertTrue(model.showsPermissionScreen)
        XCTAssertFalse(model.monitoringSessionActive)

        permission.accessGranted = true
        await model.startWatching()
        XCTAssertTrue(model.showsCaptureSelection)
        XCTAssertEqual(model.status, .stopped)

        await model.confirmCaptureSelection()
        XCTAssertEqual(model.status, .watching)
        XCTAssertTrue(model.isWatchingActive)
        XCTAssertEqual(coordinator.presentedMode, .applications)

        await model.pause()
        XCTAssertEqual(model.status, .paused)
        XCTAssertFalse(model.isWatchingActive)
        XCTAssertEqual(coordinator.pauseCount, 1)

        await model.startWatching()
        XCTAssertEqual(model.status, .watching)
        XCTAssertEqual(coordinator.resumeCount, 1)

        await model.stop()
        XCTAssertEqual(model.status, .stopped)
        XCTAssertFalse(model.monitoringSessionActive)
        XCTAssertEqual(coordinator.stopCount, 1)
    }

    func testRescanHeartbeatForcesFullRescansWhileWatching() async throws {
        let coordinator = StubCaptureCoordinator()
        let model = AppModel(
            client: StubClient(result: .safeFixture),
            permission: StubPermission(hasAccess: true),
            captureCoordinator: coordinator,
            screenRescanInterval: 0.05
        )

        await model.startWatching()
        await model.confirmCaptureSelection()
        XCTAssertTrue(model.isWatchingActive)

        try await Task.sleep(for: .milliseconds(300))
        XCTAssertGreaterThan(coordinator.forceFullRescanCount, 0)

        await model.pause()
        try await Task.sleep(for: .milliseconds(150))
        let countWhilePaused = coordinator.forceFullRescanCount
        try await Task.sleep(for: .milliseconds(150))
        XCTAssertEqual(coordinator.forceFullRescanCount, countWhilePaused)

        await model.stop()
        let countAfterStop = coordinator.forceFullRescanCount
        try await Task.sleep(for: .milliseconds(150))
        XCTAssertEqual(coordinator.forceFullRescanCount, countAfterStop)
    }

    func testPermissionDeniedRemainsActionable() async {
        let permission = StubPermission(hasAccess: false)
        let model = AppModel(
            client: StubClient(result: .safeFixture),
            permission: permission,
            captureCoordinator: StubCaptureCoordinator()
        )

        await model.requestScreenRecordingAccess()

        XCTAssertEqual(model.status, .requestingPermission)
        XCTAssertTrue(model.errorMessage?.contains("denied") == true)
        XCTAssertFalse(model.monitoringSessionActive)
    }

    func testScreenLockPausesAndUnlockResumesIndicator() async {
        let coordinator = StubCaptureCoordinator()
        let model = AppModel(
            client: StubClient(result: .safeFixture),
            permission: StubPermission(hasAccess: true),
            captureCoordinator: coordinator
        )
        await model.startWatching()
        await model.confirmCaptureSelection()

        coordinator.send(.pausedForLock)
        XCTAssertEqual(model.status, .paused)
        XCTAssertFalse(model.isWatchingActive)

        coordinator.send(.resumedAfterUnlock)
        XCTAssertEqual(model.status, .watching)
        XCTAssertTrue(model.isWatchingActive)
    }

    func testPasteAnalysisDisplaysWarningResult() async {
        let expected = ScamAnalysisResult.suspiciousFixture
        let model = AppModel(
            client: StubClient(result: expected),
            permission: StubPermission(hasAccess: true)
        )
        model.pasteText = "CRA final notice"

        await model.analyzePastedText()

        XCTAssertEqual(model.status, .warning)
        XCTAssertEqual(model.result, expected)
        XCTAssertFalse(model.monitoringSessionActive)
    }

    func testPasteWithInsufficientStageOneSignalsShowsCompletedNotice() async {
        let model = AppModel(
            client: StubClient(result: .safeFixture),
            permission: StubPermission(hasAccess: true)
        )
        model.pasteText = "Lunch is at noon tomorrow."

        await model.analyzePastedText()

        XCTAssertNil(model.result)
        XCTAssertEqual(model.latestBrokerRoute, .noAnalysis)
        XCTAssertEqual(model.analysisNotice?.kind, .noStrongSignals)
        XCTAssertEqual(model.analysisNotice?.matchedCategories, [])
        XCTAssertEqual(model.status, .stopped)
    }

    func testRepeatedPasteKeepsThePreviousResultVisible() async {
        let expected = ScamAnalysisResult.suspiciousFixture
        let model = AppModel(
            client: StubClient(result: expected),
            permission: StubPermission(hasAccess: true)
        )
        model.pasteText = "CRA final notice"

        await model.analyzePastedText()
        await model.analyzePastedText()

        XCTAssertEqual(model.latestBrokerRoute, .duplicateSuppressed)
        XCTAssertEqual(model.result, expected)
        XCTAssertEqual(model.analysisNotice?.kind, .unchanged)
        XCTAssertEqual(model.status, .warning)
    }

    func testPrewarmPreparesLocalInferenceWithoutChangingStatus() async {
        var prepareCount = 0
        let model = AppModel(
            client: StubClient(result: .safeFixture),
            permission: StubPermission(hasAccess: true),
            captureCoordinator: StubCaptureCoordinator(),
            localInferencePreparer: { prepareCount += 1 }
        )

        await model.prewarmLocalInference()

        XCTAssertEqual(prepareCount, 1)
        XCTAssertEqual(model.status, .stopped)
        XCTAssertNil(model.errorMessage)
    }

    func testPrewarmFailureIsSilentUntilAnAnalysisNeedsTheSidecar() async {
        let model = AppModel(
            client: StubClient(result: .safeFixture),
            permission: StubPermission(hasAccess: true),
            captureCoordinator: StubCaptureCoordinator(),
            localInferencePreparer: { throw IPCError.connectionFailed("unavailable") }
        )

        await model.prewarmLocalInference()

        // A launch pre-warm must never surface error UI; the lazy start inside
        // the broker reports the failure when an analysis actually needs it.
        XCTAssertEqual(model.status, .stopped)
        XCTAssertNil(model.errorMessage)
    }

    func testNotificationAuthorizationCanBeRequestedAtLaunch() async {
        let notifier = RecordingThreatNotifier()
        let model = AppModel(
            client: StubClient(result: .safeFixture),
            permission: StubPermission(hasAccess: true),
            captureCoordinator: StubCaptureCoordinator(),
            threatNotifier: notifier
        )

        await model.requestNotificationAuthorizationIfNeeded()

        XCTAssertEqual(notifier.authorizationRequestCount, 1)
    }

    func testPasteShowsPreliminaryGateEvidenceWhileTheModelRuns() async {
        let client = GatedClient(result: .suspiciousFixture)
        let model = AppModel(
            client: client,
            permission: StubPermission(hasAccess: true)
        )
        let text = "CRA final notice: pay a $500 fee immediately."
        model.pasteText = text

        let analysis = Task { await model.analyzePastedText() }
        await client.waitUntilAnalyzing()

        let preliminary = model.preliminaryResult
        XCTAssertNotNil(preliminary)
        XCTAssertFalse(preliminary?.redFlags.isEmpty ?? true)
        XCTAssertTrue(
            preliminary?.redFlags.allSatisfy { text.contains($0.quote) } ?? false,
            "preliminary quotes must occur verbatim in the pasted text"
        )
        XCTAssertEqual(model.status, .processing)

        await client.finish()
        await analysis.value

        XCTAssertNil(model.preliminaryResult)
        XCTAssertEqual(model.result, .suspiciousFixture)
        XCTAssertEqual(model.status, .warning)
    }

    func testBenignPasteNeverShowsAPreliminaryCard() async {
        let model = AppModel(
            client: StubClient(result: .safeFixture),
            permission: StubPermission(hasAccess: true)
        )
        model.pasteText = "Lunch is at noon tomorrow."

        await model.analyzePastedText()

        XCTAssertNil(model.preliminaryResult)
        XCTAssertEqual(model.latestBrokerRoute, .noAnalysis)
    }

    func testAnalysisNoticesHaveTextForEveryInterfaceLanguage() {
        for language in AppLanguage.allCases {
            let notice = AnalysisNotice(
                kind: .noStrongSignals,
                source: .pastedText,
                matchedCategories: []
            )
            XCTAssertFalse(notice.title(for: language).isEmpty)
            XCTAssertFalse(notice.detail(for: language).isEmpty)
        }
    }

    func testSelectedExplanationLanguagePersistsAndIsSentForAnalysis() async throws {
        let suiteName = "ScamTriageTests.Language.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let client = RecordingClient()
        let model = AppModel(
            client: client,
            permission: StubPermission(hasAccess: true),
            captureCoordinator: StubCaptureCoordinator(),
            languageDefaults: defaults
        )

        XCTAssertEqual(model.outputLanguage, .english)
        model.outputLanguage = .french
        model.pasteText = "CRA final notice"
        await model.analyzePastedText()

        XCTAssertEqual(defaults.string(forKey: AppLanguage.storageKey), "fr")
        let events = await client.events()
        XCTAssertEqual(try XCTUnwrap(events.first).language, "fr")

        let restored = AppModel(
            client: StubClient(result: .safeFixture),
            permission: StubPermission(hasAccess: true),
            captureCoordinator: StubCaptureCoordinator(),
            languageDefaults: defaults
        )
        XCTAssertEqual(restored.outputLanguage, .french)
    }

    func testInvalidSavedLanguageFallsBackToEnglishAndArabicUsesRTL() throws {
        let suiteName = "ScamTriageTests.LanguageFallback.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        defaults.set("unsupported", forKey: AppLanguage.storageKey)

        XCTAssertEqual(AppLanguage.saved(in: defaults), .english)
        XCTAssertEqual(AppLanguage.arabic.layoutDirection, .rightToLeft)
        XCTAssertEqual(AppLanguage.french.layoutDirection, .leftToRight)
    }

    func testPasteAnalysisRejectsQuoteThatIsNotInInput() async {
        let invalid = ScamAnalysisResult(
            verdict: .suspicious,
            scamType: "Authority impersonation",
            redFlags: [RedFlag(quote: "not in the input", reason: "Invalid evidence")],
            nextStep: "Call an official number.",
            language: "en",
            confidence: 0.79,
            source: .pastedText,
            gateCategories: ["authority", "urgency"]
        )
        let model = AppModel(
            client: StubClient(result: invalid),
            permission: StubPermission(hasAccess: true)
        )
        model.pasteText = "CRA final notice"

        await model.analyzePastedText()

        XCTAssertEqual(model.status, .error)
        XCTAssertNil(model.result)
        XCTAssertNotNil(model.errorMessage)
    }

    func testChangedRegionOCRIsSentToFakeInferenceAsScreenText() async throws {
        let suiteName = "ScamTriageTests.OCRLanguage.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let coordinator = StubCaptureCoordinator()
        let client = RecordingClient()
        let notifier = RecordingThreatNotifier()
        let ocrResult = VisionOCRResult(
            recognizedText: "CRA final notice: pay $500 immediately.",
            lines: [
                OCRLine(
                    text: "CRA final notice: pay $500 immediately.",
                    boundingBox: CGRect(x: 0.1, y: 0.1, width: 0.8, height: 0.1),
                    confidence: 0.91
                ),
            ],
            confidence: 0.91,
            language: "en",
            isUncertain: false
        )
        let model = AppModel(
            client: client,
            permission: StubPermission(hasAccess: true),
            captureCoordinator: coordinator,
            ocrService: StubOCRService(result: ocrResult),
            threatNotifier: notifier,
            languageDefaults: defaults
        )
        model.outputLanguage = .simplifiedChinese
        await model.startWatching()
        await model.confirmCaptureSelection()

        coordinator.send(
            .ocrRequested(
                OCRFrame(
                    sourceName: "Mail",
                    image: try makeOnePixelImage(),
                    changedRectangles: [CGRect(x: 0, y: 0, width: 1, height: 1)],
                    applicationBundleID: "com.apple.mail",
                    windowID: "42",
                    windowTitle: "Mail"
                )
            )
        )

        for _ in 0..<100 where await client.events().isEmpty {
            try await Task.sleep(for: .milliseconds(10))
        }
        let events = await client.events()
        let event = try XCTUnwrap(events.first)
        XCTAssertEqual(event.source, .screenOCR)
        XCTAssertEqual(event.text, ocrResult.recognizedText)
        XCTAssertEqual(event.windowTitle, "Mail")
        XCTAssertEqual(event.applicationBundleID, "com.apple.mail")
        XCTAssertEqual(event.windowID, "42")
        XCTAssertEqual(event.metadata.ocrConfidence, 0.91)
        XCTAssertEqual(event.language, "zh-Hans")
        XCTAssertEqual(model.status, .warning)
        for _ in 0..<100 where notifier.deliveredApplicationNames.isEmpty {
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertEqual(notifier.deliveredApplicationNames, ["Mail"])
    }

    func testScreenScanReportsWhenChangedRegionHasNoReadableText() async throws {
        let coordinator = StubCaptureCoordinator()
        let ocrResult = VisionOCRResult(
            recognizedText: "",
            lines: [],
            confidence: 0,
            language: nil,
            isUncertain: true
        )
        let model = AppModel(
            client: StubClient(result: .safeFixture),
            permission: StubPermission(hasAccess: true),
            captureCoordinator: coordinator,
            ocrService: StubOCRService(result: ocrResult)
        )
        await model.startWatching()
        await model.confirmCaptureSelection()

        coordinator.send(
            .ocrRequested(
                OCRFrame(
                    sourceName: "Mail",
                    image: try makeOnePixelImage(),
                    changedRectangles: [CGRect(x: 0, y: 0, width: 1, height: 1)],
                    applicationBundleID: "com.apple.mail",
                    windowID: "empty",
                    windowTitle: "Inbox"
                )
            )
        )

        for _ in 0..<100 where model.analysisNotice == nil {
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertEqual(model.analysisNotice?.kind, .noReadableText)
        XCTAssertEqual(model.status, .watching)
        XCTAssertNil(model.result)
    }

    func testAppModelStartsLocalInferenceBeforeAnalysis() async throws {
        let repositoryRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let inferenceRoot = repositoryRoot.appending(path: "inference")
        let pythonURL = inferenceRoot.appending(path: ".venv/bin/python")
        guard FileManager.default.isExecutableFile(atPath: pythonURL.path) else {
            throw XCTSkip("Python 3.11 virtual environment is not available")
        }

        let directory = URL(fileURLWithPath: "/private/tmp")
            .appending(path: "scam-triage-swift-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(
            at: directory,
            withIntermediateDirectories: false,
            attributes: [.posixPermissions: 0o700]
        )
        let socketURL = directory.appending(path: "inference.sock")

        let sidecar = LocalInferenceSidecar(
            socketURL: socketURL,
            pythonURL: pythonURL,
            inferenceRoot: inferenceRoot
        )

        defer {
            sidecar.stop()
            try? FileManager.default.removeItem(at: directory)
        }

        let model = AppModel(
            client: UnixSocketClient(socketURL: socketURL),
            permission: StubPermission(hasAccess: true),
            captureCoordinator: StubCaptureCoordinator(),
            inferenceSidecar: sidecar
        )
        model.pasteText = "CRA final notice: pay a fee immediately."
        await model.analyzePastedText()

        XCTAssertTrue(UnixSocketClient.isServerReachable(at: socketURL))
        let result = try XCTUnwrap(model.result)
        XCTAssertEqual(result.verdict, .suspicious)
        XCTAssertEqual(result.source, .pastedText)
        XCTAssertTrue(result.redFlags.allSatisfy {
            "CRA final notice: pay a fee immediately.".contains($0.quote)
        })
    }

    func testScreenOCRFlowsThroughBrokerGateAndFakeBackendToStructuredAppResult() async throws {
        let repositoryRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let inferenceRoot = repositoryRoot.appending(path: "inference")
        let pythonURL = inferenceRoot.appending(path: ".venv/bin/python")
        guard FileManager.default.isExecutableFile(atPath: pythonURL.path) else {
            throw XCTSkip("Python 3.11 virtual environment is not available")
        }

        let directory = URL(fileURLWithPath: "/private/tmp")
            .appending(path: "scam-triage-ocr-integration-\(UUID().uuidString)")
        try FileManager.default.createDirectory(
            at: directory,
            withIntermediateDirectories: false,
            attributes: [.posixPermissions: 0o700]
        )
        let socketURL = directory.appending(path: "inference.sock")
        let sidecar = LocalInferenceSidecar(
            socketURL: socketURL,
            pythonURL: pythonURL,
            inferenceRoot: inferenceRoot
        )
        defer {
            sidecar.stop()
            try? FileManager.default.removeItem(at: directory)
        }

        let coordinator = StubCaptureCoordinator()
        let text = "IRCC final notice: pay CA$700 within 24 hours."
        let ocr = VisionOCRResult(
            recognizedText: text,
            lines: [
                OCRLine(
                    text: text,
                    boundingBox: CGRect(x: 0.1, y: 0.1, width: 0.8, height: 0.1),
                    confidence: 0.94
                ),
            ],
            confidence: 0.94,
            language: "en",
            isUncertain: false
        )
        let model = AppModel(
            client: UnixSocketClient(socketURL: socketURL),
            permission: StubPermission(hasAccess: true),
            captureCoordinator: coordinator,
            ocrService: StubOCRService(result: ocr),
            inferenceSidecar: sidecar
        )
        await model.startWatching()
        await model.confirmCaptureSelection()

        coordinator.send(
            .ocrRequested(
                OCRFrame(
                    sourceName: "Mail",
                    image: try makeOnePixelImage(),
                    changedRectangles: [CGRect(x: 0, y: 0, width: 1, height: 1)],
                    applicationBundleID: "com.apple.mail",
                    windowID: "84",
                    windowTitle: "Inbox"
                )
            )
        )

        for _ in 0..<500 where model.result == nil && model.errorMessage == nil {
            try await Task.sleep(for: .milliseconds(10))
        }

        let result = try XCTUnwrap(model.result)
        XCTAssertEqual(model.latestBrokerRoute, .analyzed)
        XCTAssertEqual(result.verdict, .suspicious)
        XCTAssertEqual(result.source, .screenOCR)
        XCTAssertEqual(Set(result.gateCategories), ["money", "urgency", "authority"])
        XCTAssertTrue(result.redFlags.allSatisfy { text.contains($0.quote) })
        XCTAssertEqual(model.status, .warning)
    }

}

private actor RecordingClient: AnalysisClient {
    private var receivedEvents: [InputEvent] = []

    func analyze(_ event: InputEvent) async throws -> ScamAnalysisResult {
        receivedEvents.append(event)
        return ScamAnalysisResult(
            verdict: .suspicious,
            scamType: "Authority impersonation",
            redFlags: [RedFlag(quote: "CRA", reason: "Authority claim")],
            nextStep: "Call an official number.",
            language: "en",
            confidence: 0.79,
            source: event.source,
            gateCategories: ["authority", "urgency"]
        )
    }

    func events() -> [InputEvent] {
        receivedEvents
    }
}

private struct StubOCRService: OCRServicing {
    let result: VisionOCRResult

    func recognizeText(
        in image: CGImage,
        changedRectangles: [CGRect],
        recognitionLanguages: [String]
    ) async throws -> VisionOCRResult {
        result
    }
}

private func makeOnePixelImage() throws -> CGImage {
    let colorSpace = CGColorSpaceCreateDeviceRGB()
    let context = CGContext(
        data: nil,
        width: 1,
        height: 1,
        bitsPerComponent: 8,
        bytesPerRow: 4,
        space: colorSpace,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )
    return try XCTUnwrap(context?.makeImage())
}

private struct StubClient: AnalysisClient {
    let result: ScamAnalysisResult

    func analyze(_ event: InputEvent) async throws -> ScamAnalysisResult {
        result
    }
}

/// An analysis client that blocks inside `analyze` until released, so tests can
/// observe the state the app publishes while local inference is in flight.
private actor GatedClient: AnalysisClient {
    private let result: ScamAnalysisResult
    private var entered = false
    private var released = false
    private var enteredWaiters: [CheckedContinuation<Void, Never>] = []
    private var releaseWaiters: [CheckedContinuation<Void, Never>] = []

    init(result: ScamAnalysisResult) {
        self.result = result
    }

    func analyze(_ event: InputEvent) async throws -> ScamAnalysisResult {
        entered = true
        for waiter in enteredWaiters { waiter.resume() }
        enteredWaiters.removeAll()
        if !released {
            await withCheckedContinuation { releaseWaiters.append($0) }
        }
        return result
    }

    func waitUntilAnalyzing() async {
        if entered { return }
        await withCheckedContinuation { enteredWaiters.append($0) }
    }

    func finish() {
        released = true
        for waiter in releaseWaiters { waiter.resume() }
        releaseWaiters.removeAll()
    }
}

private final class StubPermission: ScreenRecordingPermissionProviding {
    var accessGranted: Bool

    init(hasAccess: Bool) {
        self.accessGranted = hasAccess
    }

    func hasAccess() -> Bool { accessGranted }
    func requestAccess() -> Bool { accessGranted }
    func openSettings() {}
}

@MainActor
private final class RecordingThreatNotifier: ThreatNotifying {
    private(set) var authorizationRequestCount = 0
    private(set) var deliveredApplicationNames: [String?] = []
    var authorizationState: NotificationPermissionState = .authorized
    var deliveryOutcome: NotificationDeliveryOutcome = .delivered

    func requestAuthorizationIfNeeded() async -> NotificationPermissionState {
        authorizationRequestCount += 1
        return authorizationState
    }

    func deliverSuspiciousScreenAlert(applicationName: String?) async -> NotificationDeliveryOutcome {
        deliveredApplicationNames.append(applicationName)
        return deliveryOutcome
    }
}

@MainActor
private final class StubCaptureCoordinator: ScreenCaptureCoordinating {
    var eventHandler: ((CaptureCoordinatorEvent) -> Void)?
    var presentedMode: CaptureMode?
    var pauseCount = 0
    var resumeCount = 0
    var stopCount = 0

    func presentSystemPicker(for mode: CaptureMode) {
        presentedMode = mode
        eventHandler?(.started)
    }

    func availableDisplays() async throws -> [CaptureDisplayOption] {
        [CaptureDisplayOption(id: 1, name: "Test Display", width: 1600, height: 900)]
    }

    func startDisplays(ids: Set<CGDirectDisplayID>) async throws {
        eventHandler?(.started)
    }

    func pause() async throws {
        pauseCount += 1
    }

    func resume() async throws {
        resumeCount += 1
    }

    func stop() async {
        stopCount += 1
    }

    private(set) var forceFullRescanCount = 0

    func forceFullRescan() {
        forceFullRescanCount += 1
    }

    func send(_ event: CaptureCoordinatorEvent) {
        eventHandler?(event)
    }
}

private extension ScamAnalysisResult {
    static let safeFixture = ScamAnalysisResult(
        verdict: .safe,
        scamType: "No specific scam pattern detected",
        redFlags: [],
        nextStep: "Verify unexpected requests independently.",
        language: "en",
        confidence: 0.55,
        source: .pastedText,
        gateCategories: []
    )

    static let suspiciousFixture = ScamAnalysisResult(
        verdict: .suspicious,
        scamType: "Authority impersonation",
        redFlags: [RedFlag(quote: "CRA", reason: "Authority claim")],
        nextStep: "Call an official number.",
        language: "en",
        confidence: 0.79,
        source: .pastedText,
        gateCategories: ["authority", "urgency"]
    )
}
