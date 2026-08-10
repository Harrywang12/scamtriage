import AVFoundation
import AppKit
import CoreGraphics
import Security
import XCTest
@testable import ScamTriage

@MainActor
final class MicrophoneAnalysisTests: XCTestCase {
    func testMicrophoneIsOffByDefaultAndHistoryIsDisabled() {
        let (model, permission, capture) = makeModel()

        XCTAssertEqual(model.microphoneState, .idle)
        XCTAssertFalse(model.isMicrophoneActive)
        XCTAssertFalse(capture.isCapturing)
        XCTAssertEqual(capture.startCount, 0)
        XCTAssertEqual(permission.requestCount, 0)
        XCTAssertFalse(model.historyEnabled)
    }

    func testHostAppHasUsageDescriptionAndSandboxConditionalEntitlement() throws {
        XCTAssertFalse(
            (Bundle.main.object(forInfoDictionaryKey: "NSMicrophoneUsageDescription") as? String)?.isEmpty ?? true
        )

        let task = try XCTUnwrap(SecTaskCreateFromSelf(nil))
        let sandboxEntitlement = SecTaskCopyValueForEntitlement(
            task,
            "com.apple.security.app-sandbox" as CFString,
            nil
        ) as? Bool
        let microphoneEntitlement = SecTaskCopyValueForEntitlement(
            task,
            "com.apple.security.device.audio-input" as CFString,
            nil
        ) as? Bool
        // Hardened runtime gates microphone access on this entitlement even
        // without the sandbox, so it must always be present.
        XCTAssertEqual(microphoneEntitlement, true)
        XCTAssertNotEqual(sandboxEntitlement, true)
    }

    func testStreamingPCMConversionContinuesAcrossInputBuffers() throws {
        let sourceFormat = try XCTUnwrap(
            AVAudioFormat(
                commonFormat: .pcmFormatFloat32,
                sampleRate: 48_000,
                channels: 1,
                interleaved: false
            )
        )
        let converter = try XCTUnwrap(MicrophonePCMConverter(sourceFormat: sourceFormat))
        var converted: [Float] = []

        for _ in 0..<4 {
            let buffer = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: sourceFormat, frameCapacity: 2_048))
            buffer.frameLength = 2_048
            let samples = try XCTUnwrap(buffer.floatChannelData?.pointee)
            for index in 0..<Int(buffer.frameLength) {
                samples[index] = sin(Float(index) * 0.01)
            }
            converted.append(contentsOf: try converter.convert(buffer))
        }

        XCTAssertGreaterThan(converted.count, 2_500)
        XCTAssertLessThan(converted.count, 3_000)
        XCTAssertTrue(converted.allSatisfy(\.isFinite))
    }

    func testConfirmationDoesNotRequestPermissionOrStartMicrophone() {
        let (model, permission, capture) = makeModel()
        model.showAnalyzeCallConfirmation()
        XCTAssertTrue(model.showsCallConfirmation)
        XCTAssertEqual(permission.requestCount, 0)
        XCTAssertEqual(capture.startCount, 0)
        model.cancelMicrophoneConfirmation()
        XCTAssertEqual(model.microphoneState, .idle)
    }

    func testPermissionDeniedPreventsCapture() async {
        let (model, permission, capture) = makeModel()
        permission.status = .denied
        model.showAnalyzeCallConfirmation()
        await model.startMicrophoneAnalysis()
        XCTAssertEqual(model.microphoneState, .failed)
        XCTAssertEqual(model.microphoneLastError, .permissionDenied)
        XCTAssertEqual(permission.requestCount, 0)
        XCTAssertEqual(permission.openSystemSettingsCount, 1)
        XCTAssertEqual(capture.startCount, 0)
    }

    func testStartAnalysisAutomaticallyRequestsUndeterminedPermission() async {
        let (model, permission, capture) = makeModel()
        permission.status = .notDetermined
        permission.requestOutcome = true

        model.showAnalyzeCallConfirmation()
        XCTAssertEqual(permission.requestCount, 0)
        await model.startMicrophoneAnalysis()

        XCTAssertEqual(permission.requestCount, 1)
        XCTAssertEqual(permission.openSystemSettingsCount, 0)
        XCTAssertEqual(permission.status, .authorized)
        XCTAssertEqual(model.microphoneState, .active)
        XCTAssertEqual(capture.startCount, 1)
        model.stopMicrophoneAnalysis()
    }

    func testSuccessfulPermissionRequestStartsWhenStatusRefreshLags() async throws {
        let (model, permission, capture) = makeModel()
        permission.status = .notDetermined
        permission.requestOutcome = true
        permission.updatesStatusAfterRequest = false

        model.showAnalyzeCallConfirmation()
        await model.startMicrophoneAnalysis()

        XCTAssertEqual(permission.requestCount, 1)
        XCTAssertEqual(permission.status, .notDetermined)
        XCTAssertEqual(model.microphoneState, .active)
        XCTAssertEqual(capture.startCount, 1)
        try await Task.sleep(for: .milliseconds(350))
        XCTAssertEqual(model.microphoneState, .active)
        XCTAssertTrue(capture.isCapturing)
        model.stopMicrophoneAnalysis()
    }

    func testMicrophoneCaptureAndTimerStartWhileLocalInferencePrepares() async throws {
        let preparation = LocalInferencePreparationProbe()
        let (model, _, capture) = makeModel(localInferencePreparer: {
            await preparation.prepare()
        })

        model.showAnalyzeCallConfirmation()
        let startup = Task { await model.startMicrophoneAnalysis() }

        try await waitUntil { preparation.didBegin }
        XCTAssertEqual(capture.startCount, 1)
        XCTAssertTrue(capture.isCapturing)
        XCTAssertEqual(model.microphoneState, .active)
        XCTAssertEqual(model.microphoneTranscriptionState, "Preparing local speech recognition")

        try await Task.sleep(for: .milliseconds(1_100))
        XCTAssertGreaterThanOrEqual(model.microphoneElapsedSeconds, 0.75)

        capture.emit([Float](repeating: 0.2, count: AudioImportLimits.microphoneWindowSamples))
        preparation.finish()
        await startup.value
        try await waitUntil { !model.microphoneTranscript.isEmpty }

        XCTAssertEqual(model.microphoneTranscriptionState, "Partial transcript updated")
        model.stopMicrophoneAnalysis()
    }

    func testLocalInferenceFailureStopsMicrophoneCaptureAndClearsSession() async {
        let (model, _, capture) = makeModel(localInferencePreparer: {
            throw MicrophoneCaptureError.sidecarDisconnected
        })

        model.showAnalyzeCallConfirmation()
        await model.startMicrophoneAnalysis()

        XCTAssertEqual(capture.startCount, 1)
        XCTAssertEqual(capture.stopCount, 1)
        XCTAssertFalse(capture.isCapturing)
        XCTAssertEqual(model.microphoneState, .failed)
        XCTAssertEqual(
            model.audioErrorMessage,
            MicrophoneCaptureError.sidecarDisconnected.localizedDescription
        )
        XCTAssertTrue(model.microphoneTranscript.isEmpty)
    }

    func testPermissionRevokedDuringSessionStopsImmediately() async throws {
        let (model, permission, _) = makeModel()
        model.showAnalyzeCallConfirmation()
        await model.startMicrophoneAnalysis()
        permission.status = .denied
        try await Task.sleep(for: .milliseconds(350))
        XCTAssertEqual(model.microphoneState, .failed)
    }

    func testStartStopAndCleanup() async {
        let (model, _, capture) = makeModel()
        model.showAnalyzeCallConfirmation()
        await model.startMicrophoneAnalysis()
        XCTAssertEqual(model.microphoneState, .active)
        XCTAssertEqual(capture.startCount, 1)
        capture.emit([0.2, 0.1])
        XCTAssertGreaterThan(capture.receivedByTest.count, 0)
        model.stopMicrophoneAnalysis()
        XCTAssertEqual(model.microphoneState, .stopped)
        XCTAssertEqual(capture.stopCount, 1)
        XCTAssertTrue(model.microphoneTranscript.isEmpty)
        XCTAssertEqual(model.microphoneElapsedSeconds, 0)
    }

    func testInterruptionInputFailureAndAppTerminationStop() async throws {
        let (model, _, capture) = makeModel()
        model.showAnalyzeCallConfirmation()
        await model.startMicrophoneAnalysis()
        capture.fail(.interrupted)
        try await waitUntil { model.microphoneState == .failed }
        XCTAssertEqual(model.microphoneState, .failed)

        model.showAnalyzeCallConfirmation()
        await model.startMicrophoneAnalysis()
        NotificationCenter.default.post(name: NSApplication.willTerminateNotification, object: nil)
        try await waitUntil { model.microphoneState == .stopped }
        XCTAssertEqual(model.microphoneState, .stopped)
    }

    func testSidecarFailureAndDurationTimeoutClearSession() async {
        let (model, _, _) = makeModel(asr: FakeLiveASRClient(failure: true))
        model.showAnalyzeCallConfirmation()
        await model.startMicrophoneAnalysis()
        XCTAssertEqual(model.microphoneState, .active)
        model.stopMicrophoneAnalysis(error: .sidecarDisconnected)
        XCTAssertEqual(model.microphoneState, .failed)
        XCTAssertTrue(model.microphoneTranscript.isEmpty)

        model.showAnalyzeCallConfirmation()
        await model.startMicrophoneAnalysis()
        model.stopMicrophoneAnalysis(error: .durationLimitReached)
        XCTAssertEqual(model.microphoneState, .failed)
        XCTAssertEqual(model.audioErrorMessage, MicrophoneCaptureError.durationLimitReached.localizedDescription)
    }

    func testInputValidation() async {
        for description in [
            MicrophoneInputDescription(hasInputDevice: false, sampleRate: 16_000, channelCount: 1),
            MicrophoneInputDescription(hasInputDevice: true, sampleRate: 0, channelCount: 1),
            MicrophoneInputDescription(hasInputDevice: true, sampleRate: 48_000, channelCount: 0)
        ] {
            let (model, _, capture) = makeModel(description: description)
            model.showAnalyzeCallConfirmation()
            await model.startMicrophoneAnalysis()
            XCTAssertEqual(model.microphoneState, .failed)
            XCTAssertEqual(capture.startCount, 0)
        }
    }

    func testRingBufferCapacityAndCleanup() {
        let ring = PCM16KRingBuffer(capacity: 4, chunkSamples: 2, maximumQueuedChunks: 2)
        XCTAssertEqual(
            ring.append([1, 2, 3, 4, 5, 6]),
            .rejectedBackpressure(droppedSamples: 6)
        )
        XCTAssertEqual(ring.count, 0)
        XCTAssertEqual(ring.rejectedSampleCount, 6)
        XCTAssertEqual(ring.append([1, 2, 3, 4]), .accepted)
        XCTAssertEqual(ring.queuedChunkCount, 2)
        XCTAssertEqual(
            ring.append([5]),
            .rejectedBackpressure(droppedSamples: 1)
        )
        XCTAssertEqual(ring.drain(maxSamples: 10), [1, 2, 3, 4])
        ring.append([1, 2])
        ring.clear()
        XCTAssertEqual(ring.count, 0)
        XCTAssertEqual(ring.rejectedSampleCount, 0)
    }

    func testOverlappingPartialTranscriptSegmentsAreDeduplicated() {
        var deduplicator = TranscriptOverlapDeduplicator()
        let first = ASRTranscriptSegment(text: "The CRA needs payment", startSeconds: 0, endSeconds: 2, confidence: 1, detectedLanguage: "en")
        let second = ASRTranscriptSegment(text: "needs payment today", startSeconds: 3, endSeconds: 5, confidence: 1, detectedLanguage: "en")
        XCTAssertEqual(deduplicator.append([first]).count, 1)
        XCTAssertEqual(deduplicator.append([second]).first?.text, "today")
        XCTAssertEqual(deduplicator.segments.count, 2)
    }

    func testImportedAudioConflictAndScreenMonitoringNeverStartsMicrophone() async {
        let (model, _, capture) = makeModel()
        await model.startWatching()
        XCTAssertEqual(capture.startCount, 0)
        model.importAudio(from: URL(fileURLWithPath: "/fixture.wav"))
        model.showAnalyzeCallConfirmation()
        XCTAssertFalse(model.showsCallConfirmation)
        XCTAssertEqual(capture.startCount, 0)
    }

    func testIntegrationFakeMicrophoneASRVishingAndStopCleanup() async throws {
        let (model, _, capture) = makeModel(vishing: FakeVishingClient())
        model.showAnalyzeCallConfirmation()
        await model.startMicrophoneAnalysis()
        capture.emit([Float](repeating: 0.2, count: AudioImportLimits.microphoneWindowSamples))
        try await Task.sleep(for: .milliseconds(700))
        XCTAssertFalse(model.microphoneTranscript.isEmpty)
        try await Task.sleep(for: .milliseconds(50))
        XCTAssertEqual(model.microphoneRiskState, "payment")
        model.stopMicrophoneAnalysis()
        XCTAssertTrue(model.microphoneTranscript.isEmpty)
        XCTAssertEqual(model.microphoneState, .stopped)
    }

    func testLiveTranscriptSegmentsNeverOverlapAcrossCaptureWindows() async throws {
        // Overlapping capture windows report times that run backwards over each
        // other. The analyzer rejects an overlapping transcript as inconsistent
        // before reaching the model, so live speech returned "insufficient
        // evidence" for content that analyzed correctly when pasted.
        let (model, _, capture) = makeModel(
            vishing: VerdictVishingClient(),
            asr: OverlappingWindowASRClient()
        )
        model.showAnalyzeCallConfirmation()
        await model.startMicrophoneAnalysis()

        for _ in 0..<3 {
            capture.emit([Float](repeating: 0.2, count: AudioImportLimits.microphoneWindowSamples))
            try await Task.sleep(for: .milliseconds(400))
        }
        try await waitUntil { model.microphoneTranscript.count >= 2 }

        for (previous, current) in zip(model.microphoneTranscript, model.microphoneTranscript.dropFirst()) {
            XCTAssertGreaterThanOrEqual(
                current.startSeconds,
                previous.endSeconds,
                "segment starting at \(current.startSeconds) overlaps one ending at \(previous.endSeconds)"
            )
        }
        model.stopMicrophoneAnalysis()
    }

    func testStoppingKeepsTheVerdictReadableWhileStillWipingTheTranscript() async throws {
        let (model, _, capture) = makeModel(vishing: VerdictVishingClient())
        model.showAnalyzeCallConfirmation()
        await model.startMicrophoneAnalysis()
        capture.emit([Float](repeating: 0.2, count: AudioImportLimits.microphoneWindowSamples))
        try await waitUntil { model.microphoneAnalysisResult != nil }

        model.stopMicrophoneAnalysis()

        // The finding survives the session so it can still be read.
        XCTAssertEqual(model.lastCallAnalysisResult?.verdict, .scam)
        // The material it was derived from does not.
        XCTAssertTrue(model.microphoneTranscript.isEmpty)
        XCTAssertNil(model.microphoneAnalysisResult)

        model.clearLastCallAnalysis()
        XCTAssertNil(model.lastCallAnalysisResult)
    }

    func testStartingANewCallSessionDropsThePreviousVerdict() async throws {
        let (model, _, capture) = makeModel(vishing: VerdictVishingClient())
        model.showAnalyzeCallConfirmation()
        await model.startMicrophoneAnalysis()
        capture.emit([Float](repeating: 0.2, count: AudioImportLimits.microphoneWindowSamples))
        try await waitUntil { model.microphoneAnalysisResult != nil }
        model.stopMicrophoneAnalysis()
        XCTAssertNotNil(model.lastCallAnalysisResult)

        model.showAnalyzeCallConfirmation()
        await model.startMicrophoneAnalysis()

        XCTAssertNil(model.lastCallAnalysisResult)
        model.stopMicrophoneAnalysis()
    }

    func testLegitimateConversationKeepsRiskStateClear() async throws {
        let (model, _, capture) = makeModel(vishing: LegitimateVishingClient())
        model.showAnalyzeCallConfirmation()
        await model.startMicrophoneAnalysis()
        capture.emit([Float](repeating: 0.1, count: AudioImportLimits.microphoneWindowSamples))
        try await Task.sleep(for: .milliseconds(700))
        XCTAssertEqual(model.microphoneRiskState, "No risk signals yet")
        model.stopMicrophoneAnalysis()
    }

    func testPermissionRestorationDoesNotAutomaticallyRestartMicrophone() async throws {
        let (model, permission, capture) = makeModel()
        model.showAnalyzeCallConfirmation()
        await model.startMicrophoneAnalysis()
        permission.status = .denied
        try await Task.sleep(for: .milliseconds(350))
        XCTAssertEqual(model.microphoneState, .failed)
        XCTAssertFalse(capture.isCapturing)
        let startsBeforeRestoration = capture.startCount

        permission.status = .authorized
        try await Task.sleep(for: .milliseconds(350))

        XCTAssertEqual(capture.startCount, startsBeforeRestoration)
        XCTAssertFalse(capture.isCapturing)
    }

    func testSidecarRestartClearsSessionWithoutRestartingMicrophone() async {
        let (model, _, capture) = makeModel()
        model.showAnalyzeCallConfirmation()
        await model.startMicrophoneAnalysis()
        XCTAssertTrue(capture.isCapturing)

        model.handleAudioSidecarInterruption()

        XCTAssertEqual(model.microphoneState, .failed)
        XCTAssertFalse(capture.isCapturing)
        XCTAssertTrue(model.microphoneTranscript.isEmpty)
        XCTAssertEqual(capture.startCount, 1)
    }

    private func makeModel(
        description: MicrophoneInputDescription = MicrophoneInputDescription(hasInputDevice: true, sampleRate: 48_000, channelCount: 1),
        vishing: (any AudioVishingClient)? = nil,
        asr: any LiveAudioTranscriptionClient = FakeLiveASRClient(),
        localInferencePreparer: (() async throws -> Void)? = nil
    ) -> (AppModel, FakeMicrophonePermission, FakeMicrophoneCapture) {
        let permission = FakeMicrophonePermission()
        let capture = FakeMicrophoneCapture(description: description)
        let model = AppModel(
            client: FakeAnalysisClient(),
            liveAudioClient: asr,
            vishingClient: vishing,
            permission: FakeScreenPermission(),
            captureCoordinator: FakeCaptureCoordinator(),
            microphonePermission: permission,
            microphoneCapture: capture,
            localInferencePreparer: localInferencePreparer
        )
        return (model, permission, capture)
    }

    private func waitUntil(
        timeout: Duration = .seconds(1),
        _ condition: @escaping @MainActor () -> Bool
    ) async throws {
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: timeout)
        while !condition(), clock.now < deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertTrue(condition())
    }
}

@MainActor
private final class FakeMicrophonePermission: MicrophonePermissionProviding {
    var status: AVAuthorizationStatus = .authorized
    var requestOutcome = true
    var updatesStatusAfterRequest = true
    var requestCount = 0
    var openSystemSettingsCount = 0
    func authorizationStatus() -> AVAuthorizationStatus { status }
    func requestAccess() async -> Bool {
        requestCount += 1
        if requestOutcome, updatesStatusAfterRequest { status = .authorized }
        return requestOutcome
    }
    func openSystemSettings() { openSystemSettingsCount += 1 }
}

@MainActor
private final class FakeMicrophoneCapture: MicrophoneCapturing {
    let inputDescription: MicrophoneInputDescription
    var onPCMBuffer: (@Sendable ([Float]) -> Void)?
    var onFailure: (@Sendable (MicrophoneCaptureError) -> Void)?
    var startCount = 0
    var stopCount = 0
    var receivedByTest: [Float] = []
    var onStart: (() -> Void)?
    var isCapturing: Bool { startCount > stopCount }
    init(description: MicrophoneInputDescription) { inputDescription = description }
    func start() throws {
        onStart?()
        startCount += 1
    }
    func stop() { stopCount += 1 }
    func emit(_ samples: [Float]) { receivedByTest.append(contentsOf: samples); onPCMBuffer?(samples) }
    func fail(_ error: MicrophoneCaptureError) { onFailure?(error) }
}

@MainActor
private final class LocalInferencePreparationProbe {
    private(set) var didBegin = false
    private var continuation: CheckedContinuation<Void, Never>?

    func prepare() async {
        didBegin = true
        await withCheckedContinuation { continuation = $0 }
    }

    func finish() {
        continuation?.resume()
        continuation = nil
    }
}

private struct FakeLiveASRClient: LiveAudioTranscriptionClient {
    let failure: Bool
    init(failure: Bool = false) { self.failure = failure }
    func transcribeLiveWindow(_ samples: [Float], requestID: UUID, sessionID: UUID, startSeconds: Double) async throws -> [ASRTranscriptSegment] {
        if failure { throw MicrophoneCaptureError.sidecarDisconnected }
        return [ASRTranscriptSegment(text: "Pay the gift card now", startSeconds: startSeconds, endSeconds: startSeconds + 1, confidence: 0.9, detectedLanguage: "en")]
    }
    func cancel(requestID: UUID, sessionID: UUID) async {}
}

/// Mirrors real live capture: every window covers four seconds of audio but the
/// timeline advances only three, so consecutive windows report overlapping
/// ranges. The text differs per window so deduplication keeps them all.
private struct OverlappingWindowASRClient: LiveAudioTranscriptionClient {
    func transcribeLiveWindow(_ samples: [Float], requestID: UUID, sessionID: UUID, startSeconds: Double) async throws -> [ASRTranscriptSegment] {
        [
            ASRTranscriptSegment(
                text: "phrase at \(startSeconds)",
                startSeconds: startSeconds,
                endSeconds: startSeconds + AudioImportLimits.microphoneWindowSeconds,
                confidence: 0.9,
                detectedLanguage: "en"
            )
        ]
    }
    func cancel(requestID: UUID, sessionID: UUID) async {}
}

private struct LegitimateVishingClient: AudioVishingClient {
    func analyzeTranscript(_ request: VishingAnalysisRequest) async throws -> VishingAnalysisResponse {
        VishingAnalysisResponse(schemaVersion: 1, type: "vishing_analysis_result", requestID: request.requestID, sessionID: request.sessionID, gateResult: VishingGateResult(schemaVersion: 1, sessionID: request.sessionID, firedCategories: [], timestampedEvidence: [], score: 0, escalated: false, transcriptQuality: 1, lowInputConfidence: false), analysisResult: nil, uncertaintyReasons: [])
    }
}

private struct VerdictVishingClient: AudioVishingClient {
    func analyzeTranscript(_ request: VishingAnalysisRequest) async throws -> VishingAnalysisResponse {
        let result = ScamAnalysisResult(
            verdict: .scam,
            scamType: "Government impersonation",
            redFlags: [RedFlag(quote: "gift cards", reason: "Untraceable payment demand")],
            nextStep: "Hang up and call the agency on its official number.",
            language: "en",
            confidence: 0.9,
            source: .audioTranscriptReservedForFutureUse,
            gateCategories: ["payment"]
        )
        return VishingAnalysisResponse(schemaVersion: 1, type: "vishing_analysis_result", requestID: request.requestID, sessionID: request.sessionID, gateResult: VishingGateResult(schemaVersion: 1, sessionID: request.sessionID, firedCategories: [.payment], timestampedEvidence: [], score: 2, escalated: true, transcriptQuality: 1, lowInputConfidence: false), analysisResult: result, uncertaintyReasons: [])
    }
}

private struct FakeVishingClient: AudioVishingClient {
    func analyzeTranscript(_ request: VishingAnalysisRequest) async throws -> VishingAnalysisResponse {
        let segment = request.segments[0]
        return VishingAnalysisResponse(schemaVersion: 1, type: "vishing_analysis_result", requestID: request.requestID, sessionID: request.sessionID, gateResult: VishingGateResult(schemaVersion: 1, sessionID: request.sessionID, firedCategories: [.payment], timestampedEvidence: [], score: 1, escalated: false, transcriptQuality: 1, lowInputConfidence: false), analysisResult: nil, uncertaintyReasons: [segment.text])
    }
}

private struct FakeAnalysisClient: AnalysisClient {
    func analyze(_ event: InputEvent) async throws -> ScamAnalysisResult { fatalError("not used") }
}

private struct FakeScreenPermission: ScreenRecordingPermissionProviding {
    func hasAccess() -> Bool { true }
    func requestAccess() -> Bool { true }
    func openSettings() {}
}

@MainActor
private final class FakeCaptureCoordinator: ScreenCaptureCoordinating {
    var eventHandler: ((CaptureCoordinatorEvent) -> Void)?
    func configureApplicationPolicy(allowlist: Set<String>, denylist: Set<String>) {}
    func presentSystemPicker(for mode: CaptureMode) { eventHandler?(.started) }
    func availableDisplays() async throws -> [CaptureDisplayOption] { [] }
    func startDisplays(ids: Set<CGDirectDisplayID>) async throws { eventHandler?(.started) }
    func pause() async throws {}
    func resume() async throws {}
    func stop() async {}
}
