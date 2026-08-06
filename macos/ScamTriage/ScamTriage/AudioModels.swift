import Foundation

nonisolated enum ASRLifecycleState: String, Codable, CaseIterable, Sendable {
    case unloaded
    case loading
    case ready
    case decoding
    case transferring
    case transcribing
    case completed
    case cancelled
    case failed

    var displayName: LocalizedStringResource {
        switch self {
        case .unloaded: "Not loaded"
        case .loading: "Loading speech model"
        case .ready: "Ready"
        case .decoding: "Decoding audio"
        case .transferring: "Transferring audio locally"
        case .transcribing: "Transcribing locally"
        case .completed: "Transcription completed"
        case .cancelled: "Cancelled"
        case .failed: "Transcription failed"
        }
    }
}

nonisolated enum AudioImportLimits {
    static let schemaVersion = 1
    static let sampleRate = 16_000
    static let channelCount = 1
    static let sampleFormat = "float32_le"
    static let maximumFileBytes: Int64 = 100 * 1_024 * 1_024
    static let maximumDurationSeconds: Double = 1_800
    static let maximumSamples = sampleRate * Int(maximumDurationSeconds)
    static let maximumDecodedChunkBytes = 49_152
    static let maximumMessageBytes = 131_072
    static let socketTimeoutSeconds = 1_800
    static let supportedExtensions: Set<String> = ["wav", "m4a", "mp3"]
    static let microphoneRingBufferSeconds = 12
    static let microphoneRingBufferSamples = sampleRate * microphoneRingBufferSeconds
    static let microphoneWindowSeconds: Double = 4
    static let microphoneWindowSamples = sampleRate * Int(microphoneWindowSeconds)
    static let microphoneWindowOverlapSeconds: Double = 1
    static let microphoneMaximumDurationSeconds: Double = 1_800
}

nonisolated struct DecodedAudio: Sendable {
    let samples: [Float]
    let durationSeconds: Double
    let sampleRate: Int
    let channelCount: Int
}

nonisolated struct ASRTranscriptSegment: Codable, Equatable, Sendable {
    let text: String
    let startSeconds: Double
    let endSeconds: Double
    let confidence: Double?
    let detectedLanguage: String?

    enum CodingKeys: String, CodingKey {
        case text
        case startSeconds = "start_seconds"
        case endSeconds = "end_seconds"
        case confidence
        case detectedLanguage = "detected_language"
    }
}

nonisolated enum VishingCategory: String, Codable, CaseIterable, Sendable {
    case impersonation
    case threat
    case urgency
    case payment
    case secrecy
    case credential
    case remoteAccess = "remote_access"
    case callbackAvoidance = "callback_avoidance"

    var displayName: LocalizedStringResource {
        switch self {
        case .impersonation: "Impersonation"
        case .threat: "Threat"
        case .urgency: "Urgency"
        case .payment: "Payment"
        case .secrecy: "Secrecy"
        case .credential: "Credential request"
        case .remoteAccess: "Remote access"
        case .callbackAvoidance: "Callback avoidance"
        }
    }
}

nonisolated struct TimestampedVishingEvidence: Codable, Equatable, Sendable {
    let category: VishingCategory
    let quote: String
    let startSeconds: Double
    let endSeconds: Double
    let segmentStartIndex: Int
    let segmentEndIndex: Int

    enum CodingKeys: String, CodingKey {
        case category, quote
        case startSeconds = "start_seconds"
        case endSeconds = "end_seconds"
        case segmentStartIndex = "segment_start_index"
        case segmentEndIndex = "segment_end_index"
    }
}

nonisolated struct VishingGateResult: Codable, Equatable, Sendable {
    let schemaVersion: Int
    let sessionID: UUID
    let firedCategories: [VishingCategory]
    let timestampedEvidence: [TimestampedVishingEvidence]
    let score: Int
    let escalated: Bool
    let transcriptQuality: Double
    let lowInputConfidence: Bool

    enum CodingKeys: String, CodingKey {
        case schemaVersion = "schema_version"
        case sessionID = "session_id"
        case firedCategories = "fired_categories"
        case timestampedEvidence = "timestamped_evidence"
        case score, escalated
        case transcriptQuality = "transcript_quality"
        case lowInputConfidence = "low_input_confidence"
    }
}

struct EditableTranscriptSegment: Identifiable, Equatable, Sendable {
    let id = UUID()
    var text: String
    let startSeconds: Double
    let endSeconds: Double
    let confidence: Double?
    let detectedLanguage: String?

    init(_ segment: ASRTranscriptSegment) {
        text = segment.text
        startSeconds = segment.startSeconds
        endSeconds = segment.endSeconds
        confidence = segment.confidence
        detectedLanguage = segment.detectedLanguage
    }
}

nonisolated struct ASRDiagnostics: Codable, Equatable, Sendable {
    let backend: String
    let lifecycleState: ASRLifecycleState
    let modelLoadSeconds: Double?
    let transcriptionSeconds: Double?
    let audioDurationSeconds: Double
    let chunkCount: Int
    let cancelled: Bool
    let timedOut: Bool

    enum CodingKeys: String, CodingKey {
        case backend
        case lifecycleState = "lifecycle_state"
        case modelLoadSeconds = "model_load_seconds"
        case transcriptionSeconds = "transcription_seconds"
        case audioDurationSeconds = "audio_duration_seconds"
        case chunkCount = "chunk_count"
        case cancelled
        case timedOut = "timed_out"
    }
}

nonisolated struct TranscriptionResult: Codable, Equatable, Sendable {
    let schemaVersion: Int
    let type: String
    let requestID: UUID
    let sessionID: UUID
    let lifecycleState: ASRLifecycleState
    let segments: [ASRTranscriptSegment]
    let detectedLanguage: String?
    let timestampAvailability: Bool
    let uncertain: Bool
    let uncertaintyReasons: [String]
    let diagnostics: ASRDiagnostics

    enum CodingKeys: String, CodingKey {
        case schemaVersion = "schema_version"
        case type
        case requestID = "request_id"
        case sessionID = "session_id"
        case lifecycleState = "lifecycle_state"
        case segments
        case detectedLanguage = "detected_language"
        case timestampAvailability = "timestamp_availability"
        case uncertain
        case uncertaintyReasons = "uncertainty_reasons"
        case diagnostics
    }
}

nonisolated struct TranscriptionErrorResponse: Codable, Equatable, Sendable {
    let schemaVersion: Int
    let type: String
    let requestID: UUID
    let sessionID: UUID
    let lifecycleState: ASRLifecycleState
    let errorCode: String
    let message: String
    let uncertain: Bool
    let diagnostics: ASRDiagnostics

    enum CodingKeys: String, CodingKey {
        case schemaVersion = "schema_version"
        case type
        case requestID = "request_id"
        case sessionID = "session_id"
        case lifecycleState = "lifecycle_state"
        case errorCode = "error_code"
        case message
        case uncertain
        case diagnostics
    }
}

struct ImportedAudioSession: Equatable, Sendable {
    let id: UUID
    let requestID: UUID
    let sourceFileName: String
    let durationSeconds: Double
    var segments: [EditableTranscriptSegment]
    let detectedLanguage: String?
    let timestampAvailability: Bool
    let uncertain: Bool
    let uncertaintyReasons: [String]
    var vishingGateResult: VishingGateResult?
    var analysisResult: ScamAnalysisResult?
    var analysisUncertaintyReasons: [String]

    func isSuspiciousSegment(at index: Int) -> Bool {
        vishingGateResult?.timestampedEvidence.contains {
            index >= $0.segmentStartIndex && index <= $0.segmentEndIndex
        } == true
    }
}

nonisolated protocol AudioFileDecoding: Sendable {
    func decode(
        url: URL,
        progress: @escaping @Sendable (Double) -> Void
    ) async throws -> DecodedAudio
}

nonisolated protocol AudioTranscriptionClient: Sendable {
    func transcribe(
        _ audio: DecodedAudio,
        requestID: UUID,
        sessionID: UUID,
        progress: @escaping @Sendable (Double) -> Void
    ) async throws -> TranscriptionResult

    func cancel(requestID: UUID, sessionID: UUID) async
}

nonisolated protocol LiveAudioTranscriptionClient: Sendable {
    func transcribeLiveWindow(
        _ samples: [Float],
        requestID: UUID,
        sessionID: UUID,
        startSeconds: Double
    ) async throws -> [ASRTranscriptSegment]

    func cancel(requestID: UUID, sessionID: UUID) async
}

nonisolated struct TranscriptOverlapDeduplicator: Sendable {
    private(set) var segments: [ASRTranscriptSegment] = []

    mutating func append(_ incoming: [ASRTranscriptSegment]) -> [ASRTranscriptSegment] {
        var additions: [ASRTranscriptSegment] = []
        for segment in incoming {
            let text = segment.text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { continue }
            let normalized = Self.words(text)
            if segments.contains(where: {
                abs($0.startSeconds - segment.startSeconds) < 0.15
                    && Self.words($0.text) == normalized
            }) { continue }
            var candidate = segment
            if let previous = segments.last {
                let overlap = Self.longestSuffixPrefixOverlap(
                    Self.words(previous.text), normalized
                )
                if overlap > 0 {
                    let remaining = normalized.dropFirst(overlap).joined(separator: " ")
                    guard !remaining.isEmpty else { continue }
                    candidate = ASRTranscriptSegment(
                        text: remaining,
                        startSeconds: max(previous.endSeconds, segment.startSeconds),
                        endSeconds: segment.endSeconds,
                        confidence: segment.confidence,
                        detectedLanguage: segment.detectedLanguage
                    )
                }
            }
            segments.append(candidate)
            additions.append(candidate)
        }
        return additions
    }

    mutating func clear() { segments.removeAll(keepingCapacity: false) }

    private static func words(_ text: String) -> [String] {
        text.split(whereSeparator: { $0.isWhitespace }).map(String.init)
    }

    private static func longestSuffixPrefixOverlap(_ left: [String], _ right: [String]) -> Int {
        guard !left.isEmpty, !right.isEmpty else { return 0 }
        for size in stride(from: min(left.count, right.count), through: 1, by: -1)
            where left.suffix(size).map({ $0.lowercased() }) == right.prefix(size).map({ $0.lowercased() }) {
            return size
        }
        return 0
    }
}

nonisolated protocol AudioVishingClient: Sendable {
    func analyzeTranscript(_ request: VishingAnalysisRequest) async throws
        -> VishingAnalysisResponse
}

nonisolated struct VishingAnalysisRequest: Encodable, Sendable {
    let schemaVersion = AudioImportLimits.schemaVersion
    let type = "vishing_analyze"
    let requestID: UUID
    let sessionID: UUID
    let segments: [ASRTranscriptSegment]
    let language: String
    let timestampAvailability: Bool
    let transcriptComplete: Bool
    let transcriptQuality: Double?

    enum CodingKeys: String, CodingKey {
        case schemaVersion = "schema_version"
        case type
        case requestID = "request_id"
        case sessionID = "session_id"
        case segments, language
        case timestampAvailability = "timestamp_availability"
        case transcriptComplete = "transcript_complete"
        case transcriptQuality = "transcript_quality"
    }
}

nonisolated struct VishingAnalysisResponse: Decodable, Equatable, Sendable {
    let schemaVersion: Int
    let type: String
    let requestID: UUID
    let sessionID: UUID
    let gateResult: VishingGateResult
    let analysisResult: ScamAnalysisResult?
    let uncertaintyReasons: [String]

    enum CodingKeys: String, CodingKey {
        case schemaVersion = "schema_version"
        case type
        case requestID = "request_id"
        case sessionID = "session_id"
        case gateResult = "gate_result"
        case analysisResult = "analysis_result"
        case uncertaintyReasons = "uncertainty_reasons"
    }
}

enum AudioImportError: LocalizedError, Equatable {
    case unsupportedFormat
    case fileTooLarge
    case emptyFile
    case corruptFile
    case audioTooLong
    case conversionFailed
    case invalidConvertedAudio
    case invalidServerResponse
    case sidecarFailure
    case server(code: String, message: String, diagnostics: ASRDiagnostics)

    var errorDescription: String? {
        switch self {
        case .unsupportedFormat: String(localized: "Choose a WAV, M4A, or MP3 audio file.")
        case .fileTooLarge: String(localized: "The audio file exceeds the 100 MB limit.")
        case .emptyFile: String(localized: "The audio file is empty.")
        case .corruptFile: String(localized: "The audio file is corrupt or cannot be decoded.")
        case .audioTooLong: String(localized: "The audio exceeds the 30 minute limit.")
        case .conversionFailed: String(localized: "The audio could not be converted locally.")
        case .invalidConvertedAudio: String(localized: "The converted audio is invalid.")
        case .invalidServerResponse: String(localized: "Local speech recognition returned an invalid response.")
        case .sidecarFailure: String(localized: "The local speech recognition service disconnected.")
        case .server(_, let message, _): message
        }
    }
}

nonisolated struct AudioSessionStartMessage: Encodable, Sendable {
    let schemaVersion = AudioImportLimits.schemaVersion
    let type = "audio_session_start"
    let requestID: UUID
    let sessionID: UUID
    let sampleRate: Int
    let channelCount: Int
    let sampleFormat: String
    let totalSamples: Int
    let durationSeconds: Double

    enum CodingKeys: String, CodingKey {
        case schemaVersion = "schema_version"
        case type
        case requestID = "request_id"
        case sessionID = "session_id"
        case sampleRate = "sample_rate"
        case channelCount = "channel_count"
        case sampleFormat = "sample_format"
        case totalSamples = "total_samples"
        case durationSeconds = "duration_seconds"
    }
}

nonisolated struct AudioChunkMessage: Encodable, Sendable {
    let schemaVersion = AudioImportLimits.schemaVersion
    let type = "audio_chunk"
    let requestID: UUID
    let sessionID: UUID
    let chunkIndex: Int
    let sampleRate: Int
    let channelCount: Int
    let sampleFormat: String
    let decodedByteCount: Int
    let finalChunk: Bool
    let payload: String

    enum CodingKeys: String, CodingKey {
        case schemaVersion = "schema_version"
        case type
        case requestID = "request_id"
        case sessionID = "session_id"
        case chunkIndex = "chunk_index"
        case sampleRate = "sample_rate"
        case channelCount = "channel_count"
        case sampleFormat = "sample_format"
        case decodedByteCount = "decoded_byte_count"
        case finalChunk = "final_chunk"
        case payload
    }
}

nonisolated struct AudioSessionFinishMessage: Encodable, Sendable {
    let schemaVersion = AudioImportLimits.schemaVersion
    let type = "audio_session_finish"
    let requestID: UUID
    let sessionID: UUID

    enum CodingKeys: String, CodingKey {
        case schemaVersion = "schema_version"
        case type
        case requestID = "request_id"
        case sessionID = "session_id"
    }
}

nonisolated struct AudioSessionCancelMessage: Encodable, Sendable {
    let schemaVersion = AudioImportLimits.schemaVersion
    let type = "audio_session_cancel"
    let requestID: UUID
    let sessionID: UUID

    enum CodingKeys: String, CodingKey {
        case schemaVersion = "schema_version"
        case type
        case requestID = "request_id"
        case sessionID = "session_id"
    }
}

nonisolated struct AudioSessionAck: Decodable, Sendable {
    let schemaVersion: Int
    let type: String
    let requestID: UUID
    let sessionID: UUID
    let lifecycleState: ASRLifecycleState
    let nextChunkIndex: Int

    enum CodingKeys: String, CodingKey {
        case schemaVersion = "schema_version"
        case type
        case requestID = "request_id"
        case sessionID = "session_id"
        case lifecycleState = "lifecycle_state"
        case nextChunkIndex = "next_chunk_index"
    }
}
