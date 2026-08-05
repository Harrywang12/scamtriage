import Foundation

public nonisolated let safariBridgeSchemaVersion = 1
public nonisolated let safariBrowserSource = "browser_dom_reserved_for_future_use"
public nonisolated let chromeDevelopmentExtensionID = "odjlembgkkdahelpkifjkjejpnioicna"
public nonisolated let chromeNativeHostName = "com.scamtriage.nativehost"
public nonisolated let chromeDevelopmentOrigin =
    "chrome-extension://\(chromeDevelopmentExtensionID)/"

public nonisolated enum SafariNativeMessageType: String, Codable, Sendable {
    case analyzePage = "analyze_page"
    case openApp = "open_app"
}

public nonisolated enum SafariBrowserPayload: String, Codable, Sendable {
    case safari
    case chrome
    case chromium

    public var applicationBundleIdentifier: String {
        switch self {
        case .safari: "com.apple.Safari"
        case .chrome: "com.google.Chrome"
        case .chromium: "org.chromium.Chromium"
        }
    }
}

public nonisolated enum SafariConnectionStatePayload: String, Codable, Sendable {
    case connected
    case appNotRunning = "app_not_running"
    case invalidMessage = "invalid_message"
    case unavailable
}

public nonisolated struct SafariPageLinkPayload: Codable, Equatable, Sendable {
    public let text: String
    public let destination: String

    public init(text: String, destination: String) {
        self.text = text
        self.destination = destination
    }
}

public nonisolated struct SafariFormFieldPayload: Codable, Equatable, Sendable {
    public let type: String
    public let present: Bool

    public init(type: String, present: Bool) {
        self.type = type
        self.present = present
    }
}

public nonisolated struct SafariPageStatePayload: Codable, Equatable, Sendable {
    public let schemaVersion: Int
    public let source: String
    public let capturedAt: String
    public let trigger: String
    public let normalizedContentHash: String
    public let url: String
    public let title: String
    public let visibleText: String
    public let links: [SafariPageLinkPayload]
    public let formFields: [SafariFormFieldPayload]
    public let submitButtonLabels: [String]
    public let truncated: Bool

    public var analysisText: String {
        var components = [title, visibleText, url]
        components.append(contentsOf: links.flatMap { [$0.text, $0.destination] })
        components.append(contentsOf: submitButtonLabels)
        return components.filter { !$0.isEmpty }.joined(separator: "\n")
    }

    public init(
        schemaVersion: Int,
        source: String,
        capturedAt: String,
        trigger: String,
        normalizedContentHash: String,
        url: String,
        title: String,
        visibleText: String,
        links: [SafariPageLinkPayload],
        formFields: [SafariFormFieldPayload],
        submitButtonLabels: [String],
        truncated: Bool
    ) {
        self.schemaVersion = schemaVersion
        self.source = source
        self.capturedAt = capturedAt
        self.trigger = trigger
        self.normalizedContentHash = normalizedContentHash
        self.url = url
        self.title = title
        self.visibleText = visibleText
        self.links = links
        self.formFields = formFields
        self.submitButtonLabels = submitButtonLabels
        self.truncated = truncated
    }
}

public nonisolated struct SafariNativeRequestEnvelope: Codable, Equatable, Sendable {
    public let schemaVersion: Int
    public let type: SafariNativeMessageType
    public let requestId: String
    public let browser: SafariBrowserPayload
    public let windowId: String?
    public let tabId: String?
    public let state: SafariPageStatePayload?

    public init(
        schemaVersion: Int,
        type: SafariNativeMessageType,
        requestId: String,
        browser: SafariBrowserPayload,
        windowId: String?,
        tabId: String?,
        state: SafariPageStatePayload?
    ) {
        self.schemaVersion = schemaVersion
        self.type = type
        self.requestId = requestId
        self.browser = browser
        self.windowId = windowId
        self.tabId = tabId
        self.state = state
    }
}

public nonisolated struct SafariBridgeRequest: Codable, Equatable, Sendable {
    public let schemaVersion: Int
    public let requestId: String
    public let browser: SafariBrowserPayload
    public let windowId: String
    public let tabId: String
    public let pageState: SafariPageStatePayload

    public init(
        schemaVersion: Int,
        requestId: String,
        browser: SafariBrowserPayload,
        windowId: String,
        tabId: String,
        pageState: SafariPageStatePayload
    ) {
        self.schemaVersion = schemaVersion
        self.requestId = requestId
        self.browser = browser
        self.windowId = windowId
        self.tabId = tabId
        self.pageState = pageState
    }
}

public nonisolated struct SafariAnalysisRedFlagPayload: Codable, Equatable, Sendable {
    public let quote: String
    public let reason: String
    public let startSeconds: Double?
    public let endSeconds: Double?

    public init(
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

public nonisolated struct SafariAnalysisResultPayload: Codable, Equatable, Sendable {
    public let verdict: String
    public let scamType: String
    public let redFlags: [SafariAnalysisRedFlagPayload]
    public let nextStep: String
    public let language: String
    public let confidence: Double
    public let source: String
    public let gateCategories: [String]

    public init(
        verdict: String,
        scamType: String,
        redFlags: [SafariAnalysisRedFlagPayload],
        nextStep: String,
        language: String,
        confidence: Double,
        source: String,
        gateCategories: [String]
    ) {
        self.verdict = verdict
        self.scamType = scamType
        self.redFlags = redFlags
        self.nextStep = nextStep
        self.language = language
        self.confidence = confidence
        self.source = source
        self.gateCategories = gateCategories
    }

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

public nonisolated struct SafariBridgeResponse: Codable, Equatable, Sendable {
    public let schemaVersion: Int
    public let connectionState: SafariConnectionStatePayload
    public let accepted: Bool
    public let duplicate: Bool
    public let route: String?
    public let requestId: String?
    public let analysisResult: SafariAnalysisResultPayload?
    public let errorCode: String?

    public init(
        schemaVersion: Int,
        connectionState: SafariConnectionStatePayload,
        accepted: Bool,
        duplicate: Bool,
        route: String?,
        requestId: String?,
        analysisResult: SafariAnalysisResultPayload?,
        errorCode: String?
    ) {
        self.schemaVersion = schemaVersion
        self.connectionState = connectionState
        self.accepted = accepted
        self.duplicate = duplicate
        self.route = route
        self.requestId = requestId
        self.analysisResult = analysisResult
        self.errorCode = errorCode
    }

    public static func failure(
        _ state: SafariConnectionStatePayload,
        requestId: String? = nil,
        errorCode: String
    ) -> SafariBridgeResponse {
        SafariBridgeResponse(
            schemaVersion: safariBridgeSchemaVersion,
            connectionState: state,
            accepted: false,
            duplicate: false,
            route: nil,
            requestId: requestId,
            analysisResult: nil,
            errorCode: errorCode
        )
    }
}

public nonisolated enum SafariNativeValidationError: String, Error, Equatable, Sendable {
    case notJSONObject = "not_json_object"
    case payloadTooLarge = "payload_too_large"
    case invalidEncoding = "invalid_encoding"
    case unsupportedSchema = "unsupported_schema"
    case invalidRequestID = "invalid_request_id"
    case missingPageState = "missing_page_state"
    case invalidWindowID = "invalid_window_id"
    case invalidTabID = "invalid_tab_id"
    case invalidSource = "invalid_source"
    case invalidTimestamp = "invalid_timestamp"
    case invalidTrigger = "invalid_trigger"
    case invalidHash = "invalid_hash"
    case invalidURL = "invalid_url"
    case invalidText = "invalid_text"
    case tooManyItems = "too_many_items"
    case invalidMetadata = "invalid_metadata"
}

public nonisolated enum SafariNativeMessageValidator {
    public static let maximumPayloadBytes = 512 * 1024
    private static let allowedTriggers = Set([
        "initial_load",
        "active_tab",
        "visibility_change",
        "history_state",
        "meaningful_dom_change",
        "manual_scan",
    ])

    public static func decodeAndValidate(_ message: Any) throws -> SafariNativeRequestEnvelope {
        guard JSONSerialization.isValidJSONObject(message) else {
            throw SafariNativeValidationError.notJSONObject
        }
        guard hasAllowedObjectShape(message) else {
            throw SafariNativeValidationError.invalidMetadata
        }
        let data = try JSONSerialization.data(withJSONObject: message)
        guard data.count <= maximumPayloadBytes else {
            throw SafariNativeValidationError.payloadTooLarge
        }
        let request: SafariNativeRequestEnvelope
        do {
            request = try JSONDecoder().decode(SafariNativeRequestEnvelope.self, from: data)
        } catch {
            throw SafariNativeValidationError.invalidEncoding
        }
        try validate(request)
        return request
    }

    public static func validate(_ request: SafariNativeRequestEnvelope) throws {
        guard request.schemaVersion == safariBridgeSchemaVersion else {
            throw SafariNativeValidationError.unsupportedSchema
        }
        guard UUID(uuidString: request.requestId) != nil else {
            throw SafariNativeValidationError.invalidRequestID
        }
        if request.type == .openApp {
            guard request.windowId == nil, request.tabId == nil, request.state == nil else {
                throw SafariNativeValidationError.invalidMetadata
            }
            return
        }
        guard let state = request.state else {
            throw SafariNativeValidationError.missingPageState
        }
        guard let windowID = request.windowId,
              !windowID.isEmpty,
              windowID.count <= 128 else {
            throw SafariNativeValidationError.invalidWindowID
        }
        guard let tabID = request.tabId, !tabID.isEmpty, tabID.count <= 128 else {
            throw SafariNativeValidationError.invalidTabID
        }
        guard state.schemaVersion == safariBridgeSchemaVersion,
              state.source == safariBrowserSource else {
            throw SafariNativeValidationError.invalidSource
        }
        guard parseTimestamp(state.capturedAt) != nil else {
            throw SafariNativeValidationError.invalidTimestamp
        }
        guard allowedTriggers.contains(state.trigger) else {
            throw SafariNativeValidationError.invalidTrigger
        }
        guard state.normalizedContentHash.range(
            of: "^[a-f0-9]{64}$|^fnv1a64:[a-f0-9]{16}$",
            options: .regularExpression
        ) != nil else {
            throw SafariNativeValidationError.invalidHash
        }
        guard let url = URL(string: state.url),
              let scheme = url.scheme?.lowercased(),
              ["http", "https", "file"].contains(scheme),
              state.url.count <= 8_192 else {
            throw SafariNativeValidationError.invalidURL
        }
        guard state.title.count <= 512,
              state.visibleText.count <= 50_000,
              !containsDisallowedControlCharacter(state.title),
              !containsDisallowedControlCharacter(state.visibleText) else {
            throw SafariNativeValidationError.invalidText
        }
        guard state.links.count <= 250,
              state.formFields.count <= 100,
              state.submitButtonLabels.count <= 100 else {
            throw SafariNativeValidationError.tooManyItems
        }
        guard state.links.allSatisfy({ link in
            link.text.count <= 500
                && link.destination.count <= 8_192
                && !containsDisallowedControlCharacter(link.text)
                && isAllowedURL(link.destination)
        }), state.submitButtonLabels.allSatisfy({ label in
            label.count <= 200 && !containsDisallowedControlCharacter(label)
        }) else {
            throw SafariNativeValidationError.invalidText
        }
        guard state.formFields.allSatisfy({ field in
            field.present
                && !field.type.isEmpty
                && field.type.count <= 64
                && field.type.range(of: "^[a-z0-9_-]+$", options: .regularExpression) != nil
        }) else {
            throw SafariNativeValidationError.invalidMetadata
        }
    }

    public static func parseTimestamp(_ value: String) -> Date? {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = formatter.date(from: value) { return date }
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.date(from: value)
    }

    private static func isAllowedURL(_ value: String) -> Bool {
        if value == "javascript:[redacted]" || value == "data:[redacted]" {
            return true
        }
        guard value.count <= 8_192, let scheme = URL(string: value)?.scheme?.lowercased() else {
            return false
        }
        return ["http", "https", "file", "mailto", "tel"].contains(scheme)
    }

    private static func containsDisallowedControlCharacter(_ value: String) -> Bool {
        value.unicodeScalars.contains { scalar in
            scalar.value < 0x20 && ![0x09, 0x0A, 0x0D].contains(scalar.value)
        }
    }

    private static func hasAllowedObjectShape(_ message: Any) -> Bool {
        guard let root = message as? [String: Any],
              Set(root.keys).isSubset(of: [
                "schemaVersion", "type", "requestId", "browser", "windowId", "tabId", "state",
              ]) else {
            return false
        }
        guard let state = root["state"] else { return true }
        guard let stateObject = state as? [String: Any],
              Set(stateObject.keys).isSubset(of: [
                "schemaVersion", "source", "capturedAt", "trigger",
                "normalizedContentHash", "url", "title", "visibleText", "links",
                "formFields", "submitButtonLabels", "truncated",
              ]) else {
            return false
        }
        let links = stateObject["links"] as? [[String: Any]] ?? []
        let fields = stateObject["formFields"] as? [[String: Any]] ?? []
        return links.allSatisfy { Set($0.keys).isSubset(of: ["text", "destination"]) }
            && fields.allSatisfy { Set($0.keys).isSubset(of: ["type", "present"]) }
    }
}

public nonisolated enum SafariBridgeSocketLocation {
    public static let appGroupIdentifier = "group.harrisonwang.ScamTriage"

    public static func socketURL() -> URL? {
        FileManager.default
            .containerURL(forSecurityApplicationGroupIdentifier: appGroupIdentifier)?
            .appendingPathComponent("safari-app-bridge.sock", isDirectory: false)
    }
}

public nonisolated enum ChromeBridgeSocketLocation {
    public static func socketURL(
        homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser
    ) -> URL {
        homeDirectory
            .appendingPathComponent("Library/Application Support/ScamTriage", isDirectory: true)
            .appendingPathComponent("chrome-app-bridge.sock", isDirectory: false)
    }
}
