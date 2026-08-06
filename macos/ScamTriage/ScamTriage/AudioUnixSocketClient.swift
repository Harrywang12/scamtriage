import Darwin
import Foundation

extension UnixSocketClient: AudioTranscriptionClient, LiveAudioTranscriptionClient, AudioVishingClient {
    var isBackendReachable: Bool {
        Self.isServerReachable(at: socketURL)
    }

    func clearSessionCredentials() {
        audioCredentialStore.removeAll()
    }

    func transcribeLiveWindow(
        _ samples: [Float],
        requestID: UUID,
        sessionID: UUID,
        startSeconds: Double
    ) async throws -> [ASRTranscriptSegment] {
        let result = try await transcribe(
            DecodedAudio(
                samples: samples,
                durationSeconds: Double(samples.count) / Double(AudioImportLimits.sampleRate),
                sampleRate: AudioImportLimits.sampleRate,
                channelCount: AudioImportLimits.channelCount
            ),
            requestID: requestID,
            sessionID: sessionID,
            progress: { _ in }
        )
        return result.segments.map {
            ASRTranscriptSegment(
                text: $0.text,
                startSeconds: $0.startSeconds + startSeconds,
                endSeconds: $0.endSeconds + startSeconds,
                confidence: $0.confidence,
                detectedLanguage: $0.detectedLanguage
            )
        }
    }

    func analyzeTranscript(_ request: VishingAnalysisRequest) async throws
        -> VishingAnalysisResponse {
        let socketURL = socketURL
        let credentialStore = audioCredentialStore
        return try await Task.detached(priority: .userInitiated) {
            try Self.analyzeTranscriptSynchronously(
                request,
                socketURL: socketURL,
                credentialStore: credentialStore
            )
        }.value
    }

    func transcribe(
        _ audio: DecodedAudio,
        requestID: UUID,
        sessionID: UUID,
        progress: @escaping @Sendable (Double) -> Void
    ) async throws -> TranscriptionResult {
        let limits = audioLimits
        let credentialStore = audioCredentialStore
        let operation = Task.detached(priority: .userInitiated) {
            try Self.transcribeSynchronously(
                audio,
                requestID: requestID,
                sessionID: sessionID,
                socketURL: socketURL,
                limits: limits,
                credentialStore: credentialStore,
                progress: progress
            )
        }
        return try await withTaskCancellationHandler {
            try await operation.value
        } onCancel: {
            operation.cancel()
            Task.detached {
                try? Self.cancelSynchronously(
                    requestID: requestID,
                    sessionID: sessionID,
                    socketURL: socketURL,
                    credentialStore: credentialStore
                )
            }
        }
    }

    func cancel(requestID: UUID, sessionID: UUID) async {
        let socketURL = socketURL
        let credentialStore = audioCredentialStore
        await Task.detached {
            try? Self.cancelSynchronously(
                requestID: requestID,
                sessionID: sessionID,
                socketURL: socketURL,
                credentialStore: credentialStore
            )
        }.value
    }

    nonisolated private static func transcribeSynchronously(
        _ audio: DecodedAudio,
        requestID: UUID,
        sessionID: UUID,
        socketURL: URL,
        limits: AudioPrivacyLimits,
        credentialStore: AudioSessionCredentialStore,
        progress: @escaping @Sendable (Double) -> Void
    ) throws -> TranscriptionResult {
        var audio = audio
        defer { audio.clear() }
        var completed = false
        defer {
            if !completed {
                credentialStore.remove(requestID: requestID, sessionID: sessionID)
            }
        }
        guard audio.sampleRate == AudioImportLimits.sampleRate,
              audio.channelCount == AudioImportLimits.channelCount,
              !audio.samples.isEmpty,
              audio.samples.count <= limits.maximumImportedSamples else {
            throw AudioImportError.invalidConvertedAudio
        }

        let descriptor = Darwin.socket(AF_UNIX, SOCK_STREAM, 0)
        guard descriptor >= 0 else {
            throw IPCError.connectionFailed(currentError())
        }
        defer { Darwin.close(descriptor) }
        try configureTimeouts(
            descriptor: descriptor,
            seconds: AudioImportLimits.socketTimeoutSeconds
        )
        try connect(descriptor: descriptor, path: socketURL.path)

        let start = AudioSessionStartMessage(
            requestID: requestID,
            sessionID: sessionID,
            issuedAtUnixMilliseconds: nowUnixMilliseconds(),
            sampleRate: audio.sampleRate,
            channelCount: audio.channelCount,
            sampleFormat: AudioImportLimits.sampleFormat,
            totalSamples: audio.samples.count,
            durationSeconds: audio.durationSeconds
        )
        try sendMessage(start, descriptor: descriptor)
        let startAck = try requireAck(
            try readMessage(descriptor: descriptor),
            requestID: requestID,
            sessionID: sessionID,
            nextChunkIndex: 0
        )
        credentialStore.set(startAck.sessionToken, requestID: requestID, sessionID: sessionID)

        let samplesPerChunk = limits.pcmChunkSamples
        let totalChunks = Int(ceil(Double(audio.samples.count) / Double(samplesPerChunk)))
        for index in 0..<totalChunks {
            try Task.checkCancellation()
            let lowerBound = index * samplesPerChunk
            let upperBound = min(audio.samples.count, lowerBound + samplesPerChunk)
            var payloadData = audio.samples.withUnsafeBytes { bytes in
                Data(bytes: bytes.baseAddress!.advanced(by: lowerBound * MemoryLayout<Float>.size),
                     count: (upperBound - lowerBound) * MemoryLayout<Float>.size)
            }
            let message = AudioChunkMessage(
                requestID: requestID,
                sessionID: sessionID,
                sessionToken: startAck.sessionToken,
                issuedAtUnixMilliseconds: nowUnixMilliseconds(),
                chunkIndex: index,
                sampleRate: audio.sampleRate,
                channelCount: audio.channelCount,
                sampleFormat: AudioImportLimits.sampleFormat,
                decodedByteCount: payloadData.count,
                finalChunk: index == totalChunks - 1,
                payload: payloadData.base64EncodedString()
            )
            try sendMessage(message, descriptor: descriptor)
            _ = try requireAck(
                try readMessage(descriptor: descriptor),
                requestID: requestID,
                sessionID: sessionID,
                nextChunkIndex: index + 1
            )
            progress(Double(index + 1) / Double(totalChunks))
            payloadData.resetBytes(in: payloadData.startIndex..<payloadData.endIndex)
        }

        try Task.checkCancellation()
        try sendMessage(
            AudioSessionFinishMessage(
                requestID: requestID,
                sessionID: sessionID,
                sessionToken: startAck.sessionToken,
                issuedAtUnixMilliseconds: nowUnixMilliseconds()
            ),
            descriptor: descriptor
        )
        let response = try readMessage(descriptor: descriptor)
        let result = try decodeResult(
            response,
            requestID: requestID,
            sessionID: sessionID
        )
        credentialStore.set(result.sessionToken, requestID: requestID, sessionID: sessionID)
        completed = true
        return result
    }

    nonisolated private static func analyzeTranscriptSynchronously(
        _ request: VishingAnalysisRequest,
        socketURL: URL,
        credentialStore: AudioSessionCredentialStore
    ) throws -> VishingAnalysisResponse {
        guard !request.segments.isEmpty else { throw AudioImportError.invalidServerResponse }
        var securedRequest = request
        securedRequest.sessionToken = request.sessionToken
            ?? credentialStore.credential(
                requestID: request.requestID,
                sessionID: request.sessionID
            )?.token
        guard securedRequest.sessionToken != nil else {
            throw AudioImportError.invalidServerResponse
        }
        let descriptor = Darwin.socket(AF_UNIX, SOCK_STREAM, 0)
        guard descriptor >= 0 else {
            throw IPCError.connectionFailed(currentError())
        }
        defer { Darwin.close(descriptor) }
        try configureTimeouts(
            descriptor: descriptor,
            seconds: AudioImportLimits.socketTimeoutSeconds
        )
        try connect(descriptor: descriptor, path: socketURL.path)
        try sendMessage(securedRequest, descriptor: descriptor)
        let data = try readMessage(descriptor: descriptor)
        guard let response = try? JSONDecoder().decode(VishingAnalysisResponse.self, from: data),
              response.schemaVersion == AudioImportLimits.schemaVersion,
              response.type == "vishing_analysis_result",
              response.requestID == request.requestID,
              response.sessionID == request.sessionID,
              response.gateResult.schemaVersion == AudioImportLimits.schemaVersion,
              response.gateResult.sessionID == request.sessionID,
              response.gateResult.timestampedEvidence.allSatisfy({
                  valid($0, in: request.segments)
              }),
              response.analysisResult.map({ valid($0, in: request.segments) }) ?? true else {
            throw AudioImportError.invalidServerResponse
        }
        return response
    }

    nonisolated private static func valid(
        _ evidence: TimestampedVishingEvidence,
        in segments: [ASRTranscriptSegment]
    ) -> Bool {
        guard evidence.segmentStartIndex >= 0,
              evidence.segmentEndIndex >= evidence.segmentStartIndex,
              evidence.segmentEndIndex < segments.count else { return false }
        let selected = segments[evidence.segmentStartIndex...evidence.segmentEndIndex]
        guard let first = selected.first,
              let last = selected.last,
              abs(first.startSeconds - evidence.startSeconds) <= 0.001,
              abs(last.endSeconds - evidence.endSeconds) <= 0.001 else { return false }
        return selected.map(\.text).joined(separator: " ").contains(evidence.quote)
    }

    nonisolated private static func valid(
        _ result: ScamAnalysisResult,
        in segments: [ASRTranscriptSegment]
    ) -> Bool {
        guard result.redFlags.count <= 3 else { return false }
        let transcript = segments.map(\.text).joined(separator: "\n")
        return result.redFlags.allSatisfy { flag in
            guard transcript.contains(flag.quote),
                  let start = flag.startSeconds,
                  let end = flag.endSeconds else { return false }
            for startIndex in segments.indices
                where abs(segments[startIndex].startSeconds - start) <= 0.001 {
                for endIndex in startIndex..<segments.count
                    where abs(segments[endIndex].endSeconds - end) <= 0.001 {
                    let selected = segments[startIndex...endIndex]
                        .map(\.text)
                        .joined(separator: " ")
                    if selected.contains(flag.quote) { return true }
                }
            }
            return false
        }
    }

    nonisolated private static func cancelSynchronously(
        requestID: UUID,
        sessionID: UUID,
        socketURL: URL,
        credentialStore: AudioSessionCredentialStore
    ) throws {
        guard let credential = credentialStore.credential(
            requestID: requestID,
            sessionID: sessionID
        ) else {
            return
        }
        defer {
            credentialStore.remove(requestID: credential.requestID, sessionID: sessionID)
        }
        let descriptor = Darwin.socket(AF_UNIX, SOCK_STREAM, 0)
        guard descriptor >= 0 else { return }
        defer { Darwin.close(descriptor) }
        try configureTimeouts(descriptor: descriptor)
        try connect(descriptor: descriptor, path: socketURL.path)
        try sendMessage(
            AudioSessionCancelMessage(
                requestID: credential.requestID,
                sessionID: sessionID,
                sessionToken: credential.token,
                issuedAtUnixMilliseconds: nowUnixMilliseconds()
            ),
            descriptor: descriptor
        )
        _ = try? readMessage(descriptor: descriptor)
    }

    nonisolated private static func sendMessage<T: Encodable>(
        _ value: T,
        descriptor: Int32
    ) throws {
        var data = try JSONEncoder().encode(value)
        data.append(0x0A)
        guard data.count <= AudioImportLimits.maximumMessageBytes else {
            throw IPCError.requestTooLarge
        }
        try sendAll(data, descriptor: descriptor)
    }

    nonisolated private static func readMessage(descriptor: Int32) throws -> Data {
        var response = Data()
        var byte: UInt8 = 0
        while response.count <= AudioImportLimits.maximumMessageBytes {
            let count = Darwin.recv(descriptor, &byte, 1, 0)
            if count < 0 {
                if errno == EINTR { continue }
                if errno == EAGAIN || errno == EWOULDBLOCK {
                    throw IPCError.connectionFailed("timed out")
                }
                throw IPCError.connectionFailed(currentError())
            }
            if count == 0 {
                throw response.isEmpty ? IPCError.emptyResponse : IPCError.incompleteResponse
            }
            if byte == 0x0A { return response }
            response.append(byte)
        }
        throw IPCError.responseTooLarge
    }

    nonisolated private static func requireAck(
        _ data: Data,
        requestID: UUID,
        sessionID: UUID,
        nextChunkIndex: Int
    ) throws -> AudioSessionAck {
        if let error = try? JSONDecoder().decode(TranscriptionErrorResponse.self, from: data) {
            throw AudioImportError.server(
                code: error.errorCode,
                message: error.message,
                diagnostics: error.diagnostics
            )
        }
        guard let ack = try? JSONDecoder().decode(AudioSessionAck.self, from: data),
              ack.schemaVersion == AudioImportLimits.schemaVersion,
              ack.type == "audio_session_ack",
              ack.requestID == requestID,
              ack.sessionID == sessionID,
              ack.nextChunkIndex == nextChunkIndex else {
            throw AudioImportError.invalidServerResponse
        }
        return ack
    }

    nonisolated private static func decodeResult(
        _ data: Data,
        requestID: UUID,
        sessionID: UUID
    ) throws -> TranscriptionResult {
        if let error = try? JSONDecoder().decode(TranscriptionErrorResponse.self, from: data) {
            throw AudioImportError.server(
                code: error.errorCode,
                message: error.message,
                diagnostics: error.diagnostics
            )
        }
        guard let result = try? JSONDecoder().decode(TranscriptionResult.self, from: data),
              result.schemaVersion == AudioImportLimits.schemaVersion,
              result.type == "transcription_result",
              result.requestID == requestID,
              result.sessionID == sessionID,
              result.lifecycleState == .completed,
              result.segments.allSatisfy({ segment in
                  !segment.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                      && segment.startSeconds >= 0
                      && segment.endSeconds >= segment.startSeconds
                      && segment.endSeconds <= result.diagnostics.audioDurationSeconds + 0.5
              }) else {
            throw AudioImportError.invalidServerResponse
        }
        return result
    }

    nonisolated private static func nowUnixMilliseconds() -> Int64 {
        Int64(Date().timeIntervalSince1970 * 1_000)
    }
}
