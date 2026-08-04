import Foundation

enum AppStatus: String, CaseIterable, Sendable {
    case stopped
    case requestingPermission
    case watching
    case paused
    case processing
    case warning
    case error

    var title: String {
        switch self {
        case .stopped: "Stopped"
        case .requestingPermission: "Screen Recording permission needed"
        case .watching: "Watching"
        case .paused: "Paused"
        case .processing: "Analyzing locally"
        case .warning: "Review this result"
        case .error: "Action needed"
        }
    }
}

nonisolated enum InputSource: String, Codable, Sendable {
    case screen
    case safari
    case chrome
    case paste
    case audioFile = "audio_file"
    case microphone

    var displayName: String {
        switch self {
        case .screen: "Screen"
        case .safari: "Safari"
        case .chrome: "Chrome"
        case .paste: "Pasted text"
        case .audioFile: "Audio file"
        case .microphone: "Microphone"
        }
    }
}

nonisolated struct InputMetadata: Codable, Equatable, Sendable {
    let ocrConfidence: Double?
    let asrConfidence: Double?
    let categoriesFromGate: [String]
    let audioStartSeconds: Double?
    let audioEndSeconds: Double?

    init(
        ocrConfidence: Double? = nil,
        asrConfidence: Double? = nil,
        categoriesFromGate: [String] = [],
        audioStartSeconds: Double? = nil,
        audioEndSeconds: Double? = nil
    ) {
        self.ocrConfidence = ocrConfidence
        self.asrConfidence = asrConfidence
        self.categoriesFromGate = categoriesFromGate
        self.audioStartSeconds = audioStartSeconds
        self.audioEndSeconds = audioEndSeconds
    }

    enum CodingKeys: String, CodingKey {
        case ocrConfidence = "ocr_confidence"
        case asrConfidence = "asr_confidence"
        case categoriesFromGate = "categories_from_gate"
        case audioStartSeconds = "audio_start_seconds"
        case audioEndSeconds = "audio_end_seconds"
    }
}

nonisolated struct InputEvent: Codable, Equatable, Sendable {
    let schemaVersion: Int
    let requestID: UUID
    let source: InputSource
    let capturedAt: Date
    let applicationBundleID: String?
    let windowTitle: String?
    let browserTabID: String?
    let url: String?
    let text: String
    let language: String
    let metadata: InputMetadata

    init(
        schemaVersion: Int = 1,
        requestID: UUID = UUID(),
        source: InputSource,
        capturedAt: Date = Date(),
        applicationBundleID: String? = nil,
        windowTitle: String? = nil,
        browserTabID: String? = nil,
        url: String? = nil,
        text: String,
        language: String = "auto",
        metadata: InputMetadata = InputMetadata()
    ) {
        self.schemaVersion = schemaVersion
        self.requestID = requestID
        self.source = source
        self.capturedAt = capturedAt
        self.applicationBundleID = applicationBundleID
        self.windowTitle = windowTitle
        self.browserTabID = browserTabID
        self.url = url
        self.text = text
        self.language = language
        self.metadata = metadata
    }

    enum CodingKeys: String, CodingKey {
        case schemaVersion = "schema_version"
        case requestID = "request_id"
        case source
        case capturedAt = "captured_at"
        case applicationBundleID = "application_bundle_id"
        case windowTitle = "window_title"
        case browserTabID = "browser_tab_id"
        case url
        case text
        case language
        case metadata
    }
}

nonisolated enum Verdict: String, Codable, Sendable {
    case scam = "SCAM"
    case suspicious = "SUSPICIOUS"
    case safe = "SAFE"
    case uncertain = "UNCERTAIN"

    var displayName: String { rawValue.capitalized }
}

nonisolated struct RedFlag: Codable, Equatable, Identifiable, Sendable {
    let quote: String
    let reason: String
    let startSeconds: Double?
    let endSeconds: Double?

    var id: String { "\(quote)|\(reason)" }

    init(
        quote: String,
        reason: String,
        startSeconds: Double? = nil,
        endSeconds: Double? = nil
    ) {
        self.quote = quote
        self.reason = reason
        self.startSeconds = startSeconds
        self.endSeconds = endSeconds
    }

    enum CodingKeys: String, CodingKey {
        case quote
        case reason
        case startSeconds = "start_seconds"
        case endSeconds = "end_seconds"
    }
}

nonisolated struct ScamAnalysisResult: Codable, Equatable, Sendable {
    let verdict: Verdict
    let scamType: String
    let redFlags: [RedFlag]
    let nextStep: String
    let language: String
    let confidence: Double
    let source: InputSource
    let gateCategories: [String]

    enum CodingKeys: String, CodingKey {
        case verdict
        case scamType = "scam_type"
        case redFlags = "red_flags"
        case nextStep = "next_step"
        case language
        case confidence
        case source
        case gateCategories = "gate_categories"
    }
}
