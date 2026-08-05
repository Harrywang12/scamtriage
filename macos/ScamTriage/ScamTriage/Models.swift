import Foundation

enum AppStatus: String, CaseIterable, Sendable {
    case stopped
    case requestingPermission
    case watching
    case paused
    case loadingModel
    case processing
    case warning
    case error

    var title: LocalizedStringResource {
        switch self {
        case .stopped: "Stopped"
        case .requestingPermission: "Screen Recording permission needed"
        case .watching: "Watching"
        case .paused: "Paused"
        case .loadingModel: "Loading local model"
        case .processing: "Analyzing locally"
        case .warning: "Review this result"
        case .error: "Action needed"
        }
    }
}

nonisolated enum InputSource: String, Codable, Sendable {
    case pastedText = "pasted_text"
    case accessibilityText = "accessibility_text"
    case screenOCR = "screen_ocr"
    case manualScan = "manual_scan"
    case browserDOMReservedForFutureUse = "browser_dom_reserved_for_future_use"
    case audioTranscriptReservedForFutureUse = "audio_transcript_reserved_for_future_use"

    var displayName: LocalizedStringResource {
        switch self {
        case .pastedText: "Pasted text"
        case .accessibilityText: "Accessibility text"
        case .screenOCR: "Screen OCR"
        case .manualScan: "Manual scan"
        case .browserDOMReservedForFutureUse: "Browser DOM"
        case .audioTranscriptReservedForFutureUse: "Audio transcript (reserved)"
        }
    }
}

nonisolated enum BrowserContentKind: String, Codable, Equatable, Sendable {
    case visiblePage = "visible_page"
    case pdf
    case permissionDialog = "permission_dialog"
    case image
    case extensionRestrictedPage = "extension_restricted_page"
}

nonisolated enum BrowserExtensionConnection: String, Codable, Equatable, Sendable {
    case connected
    case disconnected
}

nonisolated struct InputMetadata: Codable, Equatable, Sendable {
    let ocrConfidence: Double?
    let asrConfidence: Double?
    let categoriesFromGate: [String]
    let audioStartSeconds: Double?
    let audioEndSeconds: Double?
    let isLowConfidence: Bool
    let gateEvidence: [String: [String]]
    let browserContentKind: BrowserContentKind?
    let browserExtensionConnection: BrowserExtensionConnection?
    let sourceSpecific: [String: String]

    init(
        ocrConfidence: Double? = nil,
        asrConfidence: Double? = nil,
        categoriesFromGate: [String] = [],
        audioStartSeconds: Double? = nil,
        audioEndSeconds: Double? = nil,
        isLowConfidence: Bool = false,
        gateEvidence: [String: [String]] = [:],
        browserContentKind: BrowserContentKind? = nil,
        browserExtensionConnection: BrowserExtensionConnection? = nil,
        sourceSpecific: [String: String] = [:]
    ) {
        self.ocrConfidence = ocrConfidence
        self.asrConfidence = asrConfidence
        self.categoriesFromGate = categoriesFromGate
        self.audioStartSeconds = audioStartSeconds
        self.audioEndSeconds = audioEndSeconds
        self.isLowConfidence = isLowConfidence
        self.gateEvidence = gateEvidence
        self.browserContentKind = browserContentKind
        self.browserExtensionConnection = browserExtensionConnection
        self.sourceSpecific = sourceSpecific
    }

    enum CodingKeys: String, CodingKey {
        case ocrConfidence = "ocr_confidence"
        case asrConfidence = "asr_confidence"
        case categoriesFromGate = "categories_from_gate"
        case audioStartSeconds = "audio_start_seconds"
        case audioEndSeconds = "audio_end_seconds"
        case isLowConfidence = "is_low_confidence"
        case gateEvidence = "gate_evidence"
        case browserContentKind = "browser_content_kind"
        case browserExtensionConnection = "browser_extension_connection"
        case sourceSpecific = "source_specific"
    }
}

nonisolated struct InputEvent: Codable, Equatable, Sendable {
    let schemaVersion: Int
    let requestID: UUID
    let source: InputSource
    let capturedAt: Date
    let applicationBundleID: String?
    let windowID: String?
    let windowTitle: String?
    let browserTabID: String?
    let displayID: String?
    let url: String?
    /// Original in-memory content used for evidence and display.
    let text: String
    /// Unicode-normalized, whitespace-collapsed content with original case preserved.
    let normalizedText: String
    let language: String
    let metadata: InputMetadata

    init(
        schemaVersion: Int = 1,
        requestID: UUID = UUID(),
        source: InputSource,
        capturedAt: Date = Date(),
        applicationBundleID: String? = nil,
        windowID: String? = nil,
        windowTitle: String? = nil,
        browserTabID: String? = nil,
        displayID: String? = nil,
        url: String? = nil,
        text: String,
        normalizedText: String? = nil,
        language: String = "auto",
        metadata: InputMetadata = InputMetadata()
    ) {
        self.schemaVersion = schemaVersion
        self.requestID = requestID
        self.source = source
        self.capturedAt = capturedAt
        self.applicationBundleID = applicationBundleID
        self.windowID = windowID
        self.windowTitle = windowTitle
        self.browserTabID = browserTabID
        self.displayID = displayID
        self.url = url
        self.text = text
        self.normalizedText = normalizedText ?? TextNormalizer.normalize(text)
        self.language = language
        self.metadata = metadata
    }

    enum CodingKeys: String, CodingKey {
        case schemaVersion = "schema_version"
        case requestID = "request_id"
        case source
        case capturedAt = "captured_at"
        case applicationBundleID = "application_bundle_id"
        case windowID = "window_id"
        case windowTitle = "window_title"
        case browserTabID = "browser_tab_id"
        case displayID = "display_id"
        case url
        case text
        case normalizedText = "normalized_text"
        case language
        case metadata
    }

    func normalizedForBroker() -> InputEvent {
        InputEvent(
            schemaVersion: schemaVersion,
            requestID: requestID,
            source: source,
            capturedAt: capturedAt,
            applicationBundleID: applicationBundleID,
            windowID: windowID,
            windowTitle: windowTitle,
            browserTabID: browserTabID,
            displayID: displayID,
            url: url,
            text: text,
            normalizedText: TextNormalizer.normalize(text),
            language: language,
            metadata: metadata
        )
    }

    func withGateResult(_ gateResult: GateResult, lowConfidence: Bool) -> InputEvent {
        InputEvent(
            schemaVersion: schemaVersion,
            requestID: requestID,
            source: source,
            capturedAt: capturedAt,
            applicationBundleID: applicationBundleID,
            windowID: windowID,
            windowTitle: windowTitle,
            browserTabID: browserTabID,
            displayID: displayID,
            url: url,
            text: text,
            normalizedText: normalizedText,
            language: language,
            metadata: InputMetadata(
                ocrConfidence: metadata.ocrConfidence,
                asrConfidence: metadata.asrConfidence,
                categoriesFromGate: gateResult.firedCategories.map(\.rawValue),
                audioStartSeconds: metadata.audioStartSeconds,
                audioEndSeconds: metadata.audioEndSeconds,
                isLowConfidence: lowConfidence,
                gateEvidence: gateResult.categoryEvidence.reduce(into: [:]) { result, item in
                    result[item.key.rawValue] = item.value.map(\.quote)
                },
                browserContentKind: metadata.browserContentKind,
                browserExtensionConnection: metadata.browserExtensionConnection,
                sourceSpecific: metadata.sourceSpecific
            )
        )
    }

    func withURL(_ mergedURL: String?) -> InputEvent {
        guard url == nil, let mergedURL else { return self }
        return InputEvent(
            schemaVersion: schemaVersion,
            requestID: requestID,
            source: source,
            capturedAt: capturedAt,
            applicationBundleID: applicationBundleID,
            windowID: windowID,
            windowTitle: windowTitle,
            browserTabID: browserTabID,
            displayID: displayID,
            url: mergedURL,
            text: text,
            normalizedText: normalizedText,
            language: language,
            metadata: metadata
        )
    }
}

nonisolated enum Verdict: String, Codable, Sendable {
    case scam = "SCAM"
    case suspicious = "SUSPICIOUS"
    case safe = "SAFE"
    case uncertain = "UNCERTAIN"

    var displayName: LocalizedStringResource {
        switch self {
        case .scam: "Scam"
        case .suspicious: "Suspicious"
        case .safe: "Safe"
        case .uncertain: "Uncertain"
        }
    }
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

    var localizedScamType: LocalizedStringResource? {
        switch scamType.lowercased() {
        case "government impersonation", "authority impersonation":
            "Government impersonation"
        case "immigration fraud":
            "Immigration fraud"
        case "banking fraud":
            "Banking fraud"
        case "job fraud":
            "Job fraud"
        case "rental fraud":
            "Rental fraud"
        case "phishing or credential theft", "credential theft":
            "Phishing or credential theft"
        case "payment scam":
            "Payment scam"
        case "other scam":
            "Other scam"
        case "suspicious message":
            "Suspicious message"
        case "no strong scam indicators", "no specific scam pattern detected":
            "No strong scam indicators"
        case "insufficient evidence":
            "Insufficient evidence"
        case "low-confidence ocr":
            "Low-confidence OCR"
        case "limited warning context":
            "Limited warning context"
        default:
            nil
        }
    }
}
