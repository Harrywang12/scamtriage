import XCTest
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
                "processing",
                "warning",
                "error",
            ])
        )
    }

    func testInputEventUsesSnakeCaseProtocolKeys() throws {
        let event = InputEvent(
            requestID: UUID(uuidString: "00000000-0000-0000-0000-000000000001")!,
            source: .paste,
            capturedAt: Date(timeIntervalSince1970: 0),
            text: "Test message"
        )
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601

        let data = try encoder.encode(event)
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])

        XCTAssertEqual(object["schema_version"] as? Int, 1)
        XCTAssertEqual(object["request_id"] as? String, event.requestID.uuidString)
        XCTAssertEqual(object["source"] as? String, "paste")
        XCTAssertEqual(object["text"] as? String, "Test message")
        XCTAssertNotNil(object["captured_at"])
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
          "source": "paste",
          "gate_categories": ["authority", "urgency"]
        }
        """

        let result = try JSONDecoder().decode(ScamAnalysisResult.self, from: Data(json.utf8))

        XCTAssertEqual(result.verdict, .suspicious)
        XCTAssertEqual(result.redFlags.first?.quote, "CRA")
        XCTAssertEqual(result.source, .paste)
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

    func testPasteAnalysisRejectsQuoteThatIsNotInInput() async {
        let invalid = ScamAnalysisResult(
            verdict: .suspicious,
            scamType: "Authority impersonation",
            redFlags: [RedFlag(quote: "not in the input", reason: "Invalid evidence")],
            nextStep: "Call an official number.",
            language: "en",
            confidence: 0.79,
            source: .paste,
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
        let coordinator = StubCaptureCoordinator()
        let client = RecordingClient()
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
            ocrService: StubOCRService(result: ocrResult)
        )
        await model.startWatching()
        await model.confirmCaptureSelection()

        coordinator.send(
            .ocrRequested(
                OCRFrame(
                    sourceName: "Mail",
                    image: try makeOnePixelImage(),
                    changedRectangles: [CGRect(x: 0, y: 0, width: 1, height: 1)]
                )
            )
        )

        for _ in 0..<100 where await client.events().isEmpty {
            try await Task.sleep(for: .milliseconds(10))
        }
        let events = await client.events()
        let event = try XCTUnwrap(events.first)
        XCTAssertEqual(event.source, .screen)
        XCTAssertEqual(event.text, ocrResult.recognizedText)
        XCTAssertEqual(event.windowTitle, "Mail")
        XCTAssertEqual(event.metadata.ocrConfidence, 0.91)
        XCTAssertEqual(model.status, .warning)
    }

    func testUnixSocketClientInteroperatesWithPythonServer() async throws {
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

        let process = Process()
        process.executableURL = pythonURL
        process.arguments = ["-m", "scam_triage_inference.server", "--socket", socketURL.path]
        process.currentDirectoryURL = inferenceRoot
        var environment = ProcessInfo.processInfo.environment
        environment["PYTHONPATH"] = inferenceRoot.appending(path: "src").path
        process.environment = environment
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()

        defer {
            if process.isRunning {
                process.terminate()
                process.waitUntilExit()
            }
            try? FileManager.default.removeItem(at: directory)
        }

        for _ in 0..<100 where !FileManager.default.fileExists(atPath: socketURL.path) {
            try await Task.sleep(for: .milliseconds(20))
        }
        XCTAssertTrue(FileManager.default.fileExists(atPath: socketURL.path))

        let result = try await UnixSocketClient(socketURL: socketURL).analyze(
            InputEvent(source: .paste, text: "CRA final notice: pay a fee immediately.")
        )

        XCTAssertEqual(result.verdict, .suspicious)
        XCTAssertEqual(result.source, .paste)
        XCTAssertTrue(result.redFlags.allSatisfy {
            "CRA final notice: pay a fee immediately.".contains($0.quote)
        })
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
        source: .paste,
        gateCategories: []
    )

    static let suspiciousFixture = ScamAnalysisResult(
        verdict: .suspicious,
        scamType: "Authority impersonation",
        redFlags: [RedFlag(quote: "CRA", reason: "Authority claim")],
        nextStep: "Call an official number.",
        language: "en",
        confidence: 0.79,
        source: .paste,
        gateCategories: ["authority", "urgency"]
    )
}
