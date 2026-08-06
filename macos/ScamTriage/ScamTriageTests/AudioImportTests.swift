import AVFoundation
import AppKit
import XCTest
@testable import ScamTriage

final class AudioImportTests: XCTestCase {
    func testAudioPrivacyLimitsAreConfigurableWithoutPersistence() {
        let limits = AudioPrivacyLimits.fromEnvironment([
            "SCAM_TRIAGE_AUDIO_MAX_FILE_BYTES": "2048",
            "SCAM_TRIAGE_AUDIO_MAX_IMPORTED_SECONDS": "90",
            "SCAM_TRIAGE_AUDIO_MAX_MICROPHONE_SECONDS": "60",
            "SCAM_TRIAGE_AUDIO_RING_BUFFER_SAMPLES": "8000",
            "SCAM_TRIAGE_AUDIO_PCM_CHUNK_BYTES": "4096",
            "SCAM_TRIAGE_AUDIO_MAX_QUEUED_CHUNKS": "3",
            "SCAM_TRIAGE_AUDIO_TRANSCRIPT_WINDOW_SECONDS": "20",
            "SCAM_TRIAGE_AUDIO_MAX_PENDING_ASR": "1",
            "SCAM_TRIAGE_AUDIO_PROTOCOL_TTL_SECONDS": "10",
        ])

        XCTAssertEqual(limits.maximumImportedFileBytes, 2048)
        XCTAssertEqual(limits.maximumImportedDurationSeconds, 90)
        XCTAssertEqual(limits.maximumMicrophoneDurationSeconds, 60)
        XCTAssertEqual(limits.ringBufferSamples, 8000)
        XCTAssertEqual(limits.pcmChunkBytes, 4096)
        XCTAssertEqual(limits.maximumQueuedChunks, 3)
        XCTAssertEqual(limits.transcriptWindowSeconds, 20)
        XCTAssertEqual(limits.maximumPendingASRRequests, 1)
        XCTAssertEqual(limits.protocolMessageTTLSeconds, 10)
    }

    func testWAVDecodingProducesRequiredPCM() async throws {
        let fixture = try GeneratedAudioFixture(format: .wav, channels: 1, sampleRate: 44_100)
        defer { fixture.remove() }
        XCTAssertGreaterThan(
            try XCTUnwrap(fixture.url.resourceValues(forKeys: [.fileSizeKey]).fileSize),
            44
        )
        let source = try AVAudioFile(forReading: fixture.url)
        XCTAssertGreaterThan(source.length, 0)

        let decoded = try await AVAudioFileDecoder().decode(url: fixture.url) { _ in }

        XCTAssertEqual(decoded.sampleRate, 16_000)
        XCTAssertEqual(decoded.channelCount, 1)
        XCTAssertEqual(decoded.durationSeconds, 0.25, accuracy: 0.02)
        XCTAssertFalse(decoded.samples.isEmpty)
    }

    func testM4ADecodingProducesRequiredPCM() async throws {
        let fixture = try GeneratedAudioFixture(format: .m4a, channels: 1, sampleRate: 44_100)
        defer { fixture.remove() }

        let decoded = try await AVAudioFileDecoder().decode(url: fixture.url) { _ in }

        XCTAssertEqual(decoded.sampleRate, 16_000)
        XCTAssertEqual(decoded.channelCount, 1)
        XCTAssertFalse(decoded.samples.isEmpty)
    }

    func testMP3DecodingProducesRequiredPCM() async throws {
        let fixture = try GeneratedAudioFixture(format: .mp3, channels: 1, sampleRate: 44_100)
        defer { fixture.remove() }

        let decoded = try await AVAudioFileDecoder().decode(url: fixture.url) { _ in }

        XCTAssertEqual(decoded.sampleRate, 16_000)
        XCTAssertEqual(decoded.channelCount, 1)
        XCTAssertFalse(decoded.samples.isEmpty)
    }

    func testMonoConversionRemainsMono() async throws {
        let fixture = try GeneratedAudioFixture(format: .wav, channels: 1, sampleRate: 48_000)
        defer { fixture.remove() }

        let decoded = try await AVAudioFileDecoder().decode(url: fixture.url) { _ in }

        XCTAssertEqual(decoded.channelCount, 1)
        XCTAssertTrue(decoded.samples.contains { abs($0) > 0.01 })
    }

    func testStereoToMonoConversionAnd16KHzResampling() async throws {
        let fixture = try GeneratedAudioFixture(format: .wav, channels: 2, sampleRate: 48_000)
        defer { fixture.remove() }

        let decoded = try await AVAudioFileDecoder().decode(url: fixture.url) { _ in }

        XCTAssertEqual(decoded.channelCount, 1)
        XCTAssertEqual(decoded.sampleRate, 16_000)
        XCTAssertEqual(decoded.samples.count, 4_000, accuracy: 32)
        XCTAssertTrue(decoded.samples.contains { abs($0) > 0.01 })
    }

    func testCorruptFileIsRejected() async throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appending(path: "corrupt.wav")
        try Data("generated invalid fixture".utf8).write(to: url)

        await XCTAssertThrowsErrorAsync(
            try await AVAudioFileDecoder().decode(url: url) { _ in }
        ) { error in
            XCTAssertEqual(error as? AudioImportError, .corruptFile)
        }
    }

    func testUnsupportedFileIsRejected() async throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appending(path: "generated.aiff")
        try Data([0]).write(to: url)

        await XCTAssertThrowsErrorAsync(
            try await AVAudioFileDecoder().decode(url: url) { _ in }
        ) { error in
            XCTAssertEqual(error as? AudioImportError, .unsupportedFormat)
        }
    }

    func testOversizedImportedFileIsRejectedByConfiguredLimit() async throws {
        let fixture = try GeneratedAudioFixture(format: .wav, channels: 1, sampleRate: 44_100)
        defer { fixture.remove() }
        let limits = AudioPrivacyLimits(
            maximumImportedFileBytes: 32,
            maximumImportedDurationSeconds: 1_800,
            maximumMicrophoneDurationSeconds: 1_800,
            ringBufferSamples: 16_000,
            pcmChunkBytes: 4_096,
            maximumQueuedChunks: 2,
            transcriptWindowSeconds: 45,
            maximumPendingASRRequests: 1,
            protocolMessageTTLSeconds: 30
        )

        await XCTAssertThrowsErrorAsync(
            try await AVAudioFileDecoder(limits: limits).decode(url: fixture.url) { _ in }
        ) { error in
            XCTAssertEqual(error as? AudioImportError, .fileTooLarge)
        }
    }

    func testExcessiveImportedDurationIsRejectedByConfiguredLimit() async throws {
        let fixture = try GeneratedAudioFixture(format: .wav, channels: 1, sampleRate: 44_100)
        defer { fixture.remove() }
        let limits = AudioPrivacyLimits(
            maximumImportedFileBytes: 10 * 1_024 * 1_024,
            maximumImportedDurationSeconds: 0.1,
            maximumMicrophoneDurationSeconds: 1_800,
            ringBufferSamples: 16_000,
            pcmChunkBytes: 4_096,
            maximumQueuedChunks: 2,
            transcriptWindowSeconds: 45,
            maximumPendingASRRequests: 1,
            protocolMessageTTLSeconds: 30
        )

        await XCTAssertThrowsErrorAsync(
            try await AVAudioFileDecoder(limits: limits).decode(url: fixture.url) { _ in }
        ) { error in
            XCTAssertEqual(error as? AudioImportError, .audioTooLong)
        }
    }

    @MainActor
    func testSwiftClientUsesExistingSocketWithFakeASRAndBoundedChunks() async throws {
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
            .appending(path: "st-asr-\(UUID().uuidString.prefix(8))", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        let socketURL = directory.appending(path: "inference.sock")
        let sidecar = LocalInferenceSidecar(
            socketURL: socketURL,
            pythonURL: pythonURL,
            inferenceRoot: inferenceRoot,
            backend: .fake,
            asrBackend: .fake
        )
        defer {
            sidecar.stop()
            try? FileManager.default.removeItem(at: directory)
        }
        try await sidecar.start()
        let requestID = UUID()
        let sessionID = UUID()

        let result = try await UnixSocketClient(socketURL: socketURL).transcribe(
            DecodedAudio(
                samples: [Float](repeating: 0.2, count: 25_000),
                durationSeconds: 25_000.0 / 16_000.0,
                sampleRate: 16_000,
                channelCount: 1
            ),
            requestID: requestID,
            sessionID: sessionID
        ) { _ in }

        XCTAssertEqual(result.requestID, requestID)
        XCTAssertEqual(result.sessionID, sessionID)
        XCTAssertEqual(result.diagnostics.backend, "fake")
        XCTAssertEqual(result.diagnostics.chunkCount, 3)
        XCTAssertFalse(result.segments.isEmpty)
    }

    @MainActor
    func testCancelledImportClearsUnsavedSessionData() async throws {
        let model = makeModel(
            decoder: DelayedAudioDecoder(),
            audioClient: SuccessfulAudioClient()
        )
        model.importAudio(from: URL(fileURLWithPath: "/generated/voice.wav"))

        model.cancelAudioImport()
        try await Task.sleep(for: .milliseconds(30))

        XCTAssertEqual(model.audioLifecycleState, .cancelled)
        XCTAssertNil(model.importedAudioSession)
        XCTAssertEqual(model.latestASRDiagnostics?.cancelled, true)
    }

    @MainActor
    func testSidecarFailureClearsAudioAndTranscriptData() async throws {
        let model = makeModel(
            decoder: ImmediateAudioDecoder(),
            audioClient: FailingAudioClient()
        )
        model.importAudio(from: URL(fileURLWithPath: "/generated/voice.wav"))
        try await waitUntil { model.audioLifecycleState == .failed }

        XCTAssertNil(model.importedAudioSession)
        XCTAssertNotNil(model.audioErrorMessage)
        XCTAssertEqual(model.audioLifecycleState, .failed)
    }

    @MainActor
    func testSidecarRestartClearsCompletedImportedSession() async throws {
        let model = makeModel(
            decoder: ImmediateAudioDecoder(),
            audioClient: SuccessfulAudioClient()
        )
        model.importAudio(from: URL(fileURLWithPath: "/generated/voice.wav"))
        try await waitUntil { model.audioLifecycleState == .completed }

        model.handleAudioSidecarInterruption()

        XCTAssertNil(model.importedAudioSession)
        XCTAssertEqual(model.audioLifecycleState, .failed)
        XCTAssertFalse(model.isAudioSessionActive)
    }

    @MainActor
    func testCleanupAfterSuccessCloseAndLocalTranscriptEditing() async throws {
        let model = makeModel(
            decoder: ImmediateAudioDecoder(),
            audioClient: SuccessfulAudioClient()
        )
        model.importAudio(from: URL(fileURLWithPath: "/generated/voice.wav"))
        try await waitUntil { model.audioLifecycleState == .completed }

        let segment = try XCTUnwrap(model.importedAudioSession?.segments.first)
        model.updateTranscriptSegment(id: segment.id, text: "Locally corrected text")
        XCTAssertEqual(model.importedAudioSession?.segments.first?.text, "Locally corrected text")

        model.closeAudioSession()
        XCTAssertNil(model.importedAudioSession)
        XCTAssertNil(model.latestASRDiagnostics)
        XCTAssertEqual(model.audioLifecycleState, .unloaded)
    }

    @MainActor
    func testAppTerminationClearsImportedSession() async throws {
        let model = makeModel(
            decoder: ImmediateAudioDecoder(),
            audioClient: SuccessfulAudioClient()
        )
        model.importAudio(from: URL(fileURLWithPath: "/generated/voice.wav"))
        try await waitUntil { model.audioLifecycleState == .completed }
        XCTAssertNotNil(model.importedAudioSession)

        NotificationCenter.default.post(name: NSApplication.willTerminateNotification, object: nil)

        try await waitUntil { model.importedAudioSession == nil }
        XCTAssertFalse(model.isAudioSessionActive)
    }

    @MainActor
    func testApplicationCreatesNoTemporaryAudioFiles() async throws {
        let root = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let audit = DevelopmentAudioFileCreationAudit(roots: [root])
        let model = makeModel(
            decoder: ImmediateAudioDecoder(),
            audioClient: SuccessfulAudioClient(),
            audioFileCreationAudit: audit
        )

        model.importAudio(from: URL(fileURLWithPath: "/generated/voice.wav"))
        try await waitUntil { model.audioLifecycleState == .completed }
        model.closeAudioSession()

        let contents = try FileManager.default.contentsOfDirectory(
            at: root,
            includingPropertiesForKeys: nil
        )
        XCTAssertTrue(contents.isEmpty)
    }

    @MainActor
    func testTranscriptAnalysisPopulatesTimestampedSwiftUITimelineState() async throws {
        let model = makeModel(
            decoder: ImmediateAudioDecoder(),
            audioClient: SuccessfulAudioClient(),
            vishingClient: SuccessfulVishingClient()
        )
        model.importAudio(from: URL(fileURLWithPath: "/generated/vishing.wav"))
        try await waitUntil { model.audioLifecycleState == .completed }

        XCTAssertTrue(model.canAnalyzeTranscript)
        model.analyzeImportedTranscript()
        try await waitUntil { !model.isAnalyzingTranscript }

        let session = try XCTUnwrap(model.importedAudioSession)
        XCTAssertEqual(session.vishingGateResult?.firedCategories, [.impersonation, .payment])
        XCTAssertEqual(session.analysisResult?.verdict, .suspicious)
        XCTAssertEqual(session.analysisResult?.redFlags.count, 1)
        XCTAssertEqual(session.analysisResult?.redFlags.first?.startSeconds, 0)
        XCTAssertTrue(session.isSuspiciousSegment(at: 0))
        _ = ImportedAudioView(model: model)

        model.closeAudioSession()
        XCTAssertNil(model.importedAudioSession)
    }

    @MainActor
    private func makeModel(
        decoder: any AudioFileDecoding,
        audioClient: any AudioTranscriptionClient,
        vishingClient: (any AudioVishingClient)? = nil,
        audioFileCreationAudit: (any AudioFileCreationAuditing)? = nil
    ) -> AppModel {
        AppModel(
            client: AudioAnalysisStub(),
            audioClient: audioClient,
            vishingClient: vishingClient,
            audioDecoder: decoder,
            permission: AudioPermissionStub(),
            captureCoordinator: AudioCaptureCoordinatorStub(),
            audioFileCreationAudit: audioFileCreationAudit
        )
    }

    @MainActor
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

    private func temporaryDirectory() throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appending(path: "ScamTriageAudioTests-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: false)
        return url
    }
}

private struct GeneratedAudioFixture {
    enum Format: String {
        case wav
        case m4a
        case mp3

        var afconvertFileType: String {
            switch self {
            case .wav: "WAVE"
            case .m4a: "m4af"
            case .mp3: "MPG3"
            }
        }

        var afconvertDataFormat: String {
            switch self {
            case .wav: "LEI16"
            case .m4a: "aac"
            case .mp3: ".mp3"
            }
        }
    }

    let directory: URL
    let url: URL

    init(format: Format, channels: AVAudioChannelCount, sampleRate: Double) throws {
        directory = FileManager.default.temporaryDirectory
            .appending(path: "ScamTriageGeneratedAudio-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        let sourceURL = directory.appending(path: "source.wav")
        try Self.writeGeneratedWAV(to: sourceURL, channels: channels, sampleRate: sampleRate)
        if format == .wav {
            url = sourceURL
        } else if format == .mp3 {
            url = directory.appending(path: "fixture.mp3")
            try Self.writeGeneratedSilentMP3(to: url)
        } else {
            url = directory.appending(path: "fixture.\(format.rawValue)")
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/afconvert")
            process.arguments = [
                sourceURL.path,
                url.path,
                "-f", format.afconvertFileType,
                "-d", format.afconvertDataFormat,
                "-b", "64000",
            ]
            process.standardOutput = FileHandle.nullDevice
            process.standardError = FileHandle.nullDevice
            try process.run()
            process.waitUntilExit()
            guard process.terminationStatus == 0 else {
                throw XCTSkip("This macOS runtime cannot encode generated \(format.rawValue) fixtures")
            }
        }
    }

    func remove() {
        try? FileManager.default.removeItem(at: directory)
    }

    private static func writeGeneratedWAV(
        to url: URL,
        channels: AVAudioChannelCount,
        sampleRate: Double
    ) throws {
        let channelCount = Int(channels)
        let frameCount = Int(sampleRate * 0.25)
        let dataByteCount = frameCount * channelCount * MemoryLayout<Int16>.size
        var data = Data()
        data.append(contentsOf: "RIFF".utf8)
        data.appendLittleEndian(UInt32(36 + dataByteCount))
        data.append(contentsOf: "WAVEfmt ".utf8)
        data.appendLittleEndian(UInt32(16))
        data.appendLittleEndian(UInt16(1))
        data.appendLittleEndian(UInt16(channelCount))
        data.appendLittleEndian(UInt32(sampleRate))
        data.appendLittleEndian(UInt32(Int(sampleRate) * channelCount * 2))
        data.appendLittleEndian(UInt16(channelCount * 2))
        data.appendLittleEndian(UInt16(16))
        data.append(contentsOf: "data".utf8)
        data.appendLittleEndian(UInt32(dataByteCount))
        for frame in 0..<frameCount {
            for channelIndex in 0..<channelCount {
                let frequency = channelIndex == 0 ? 440.0 : 660.0
                let value = Int16(
                    (0.25 * sin(2 * .pi * frequency * Double(frame) / sampleRate))
                        * Double(Int16.max)
                )
                data.appendLittleEndian(value)
            }
        }
        try data.write(to: url)
    }

    private static func writeGeneratedSilentMP3(to url: URL) throws {
        // Self-created MPEG-1 Layer III 128 kbps/44.1 kHz silent frames.
        // The zeroed side information and main data decode to silence.
        var data = Data()
        let header: [UInt8] = [0xFF, 0xFB, 0x90, 0x64]
        for _ in 0..<12 {
            data.append(contentsOf: header)
            data.append(Data(repeating: 0, count: 413))
        }
        try data.write(to: url)
    }
}

private extension Data {
    mutating func appendLittleEndian<T: FixedWidthInteger>(_ value: T) {
        var littleEndian = value.littleEndian
        Swift.withUnsafeBytes(of: &littleEndian) { append(contentsOf: $0) }
    }
}

private struct ImmediateAudioDecoder: AudioFileDecoding {
    func decode(
        url: URL,
        progress: @escaping @Sendable (Double) -> Void
    ) async throws -> DecodedAudio {
        progress(1)
        return DecodedAudio(
            samples: [Float](repeating: 0.2, count: 1_600),
            durationSeconds: 0.1,
            sampleRate: 16_000,
            channelCount: 1
        )
    }
}

private struct DelayedAudioDecoder: AudioFileDecoding {
    func decode(
        url: URL,
        progress: @escaping @Sendable (Double) -> Void
    ) async throws -> DecodedAudio {
        try await Task.sleep(for: .seconds(1))
        return DecodedAudio(samples: [0.2], durationSeconds: 1.0 / 16_000, sampleRate: 16_000, channelCount: 1)
    }
}

private struct SuccessfulAudioClient: AudioTranscriptionClient {
    func transcribe(
        _ audio: DecodedAudio,
        requestID: UUID,
        sessionID: UUID,
        progress: @escaping @Sendable (Double) -> Void
    ) async throws -> TranscriptionResult {
        progress(1)
        return TranscriptionResult(
            schemaVersion: 1,
            type: "transcription_result",
            requestID: requestID,
            sessionID: sessionID,
            sessionToken: UUID(),
            lifecycleState: .completed,
            segments: [
                ASRTranscriptSegment(
                    text: "Generated transcript fixture",
                    startSeconds: 0,
                    endSeconds: audio.durationSeconds,
                    confidence: nil,
                    detectedLanguage: "en"
                ),
            ],
            detectedLanguage: "en",
            timestampAvailability: true,
            uncertain: false,
            uncertaintyReasons: [],
            diagnostics: ASRDiagnostics(
                backend: "fake",
                lifecycleState: .completed,
                modelLoadSeconds: 0,
                transcriptionSeconds: 0.01,
                audioDurationSeconds: audio.durationSeconds,
                chunkCount: 1,
                cancelled: false,
                timedOut: false
            )
        )
    }

    func cancel(requestID: UUID, sessionID: UUID) async {}
}

private struct FailingAudioClient: AudioTranscriptionClient {
    func transcribe(
        _ audio: DecodedAudio,
        requestID: UUID,
        sessionID: UUID,
        progress: @escaping @Sendable (Double) -> Void
    ) async throws -> TranscriptionResult {
        throw AudioImportError.sidecarFailure
    }

    func cancel(requestID: UUID, sessionID: UUID) async {}
}

private struct SuccessfulVishingClient: AudioVishingClient {
    func analyzeTranscript(_ request: VishingAnalysisRequest) async throws
        -> VishingAnalysisResponse {
        let segment = request.segments[0]
        return VishingAnalysisResponse(
            schemaVersion: 1,
            type: "vishing_analysis_result",
            requestID: request.requestID,
            sessionID: request.sessionID,
            gateResult: VishingGateResult(
                schemaVersion: 1,
                sessionID: request.sessionID,
                firedCategories: [.impersonation, .payment],
                timestampedEvidence: [
                    TimestampedVishingEvidence(
                        category: .impersonation,
                        quote: segment.text,
                        startSeconds: segment.startSeconds,
                        endSeconds: segment.endSeconds,
                        segmentStartIndex: 0,
                        segmentEndIndex: 0
                    ),
                ],
                score: 3,
                escalated: true,
                transcriptQuality: 1,
                lowInputConfidence: false
            ),
            analysisResult: ScamAnalysisResult(
                verdict: .suspicious,
                scamType: "government impersonation",
                redFlags: [
                    RedFlag(
                        quote: segment.text,
                        reason: "The transcript contains a suspicious request.",
                        startSeconds: segment.startSeconds,
                        endSeconds: segment.endSeconds
                    ),
                ],
                nextStep: "Contact the organization using an official number.",
                language: "en",
                confidence: 0.8,
                source: .audioTranscriptReservedForFutureUse,
                gateCategories: ["impersonation", "payment"]
            ),
            uncertaintyReasons: []
        )
    }
}

private struct AudioAnalysisStub: AnalysisClient {
    func analyze(_ event: InputEvent) async throws -> ScamAnalysisResult {
        fatalError("text inference is not used by audio tests")
    }
}

private struct AudioPermissionStub: ScreenRecordingPermissionProviding {
    func hasAccess() -> Bool { true }
    func requestAccess() -> Bool { true }
    func openSettings() {}
}

@MainActor
private final class AudioCaptureCoordinatorStub: ScreenCaptureCoordinating {
    var eventHandler: ((CaptureCoordinatorEvent) -> Void)?
    func presentSystemPicker(for mode: CaptureMode) {}
    func availableDisplays() async throws -> [CaptureDisplayOption] { [] }
    func startDisplays(ids: Set<CGDirectDisplayID>) async throws {}
    func pause() async throws {}
    func resume() async throws {}
    func stop() async {}
}

private func XCTAssertThrowsErrorAsync<T>(
    _ expression: @autoclosure () async throws -> T,
    _ errorHandler: (Error) -> Void = { _ in }
) async {
    do {
        _ = try await expression()
        XCTFail("Expected expression to throw")
    } catch {
        errorHandler(error)
    }
}
