import Foundation

nonisolated let safariBridgeSchemaVersion = 1
nonisolated let safariBrowserSource = "browser_dom_reserved_for_future_use"

nonisolated enum SafariNativeMessageType: String, Codable, Sendable {
    case analyzePage = "analyze_page"
    case openApp = "open_app"
}

nonisolated enum SafariConnectionStatePayload: String, Codable, Sendable {
    case connected
    case appNotRunning = "app_not_running"
    case invalidMessage = "invalid_message"
    case unavailable
}

nonisolated struct SafariPageLinkPayload: Codable, Equatable, Sendable {
    let text: String
    let destination: String
}

nonisolated struct SafariFormFieldPayload: Codable, Equatable, Sendable {
    let type: String
    let present: Bool
}

nonisolated struct SafariPageStatePayload: Codable, Equatable, Sendable {
    let schemaVersion: Int
    let source: String
    let capturedAt: String
    let trigger: String
    let normalizedContentHash: String
    let url: String
    let title: String
    let visibleText: String
    let links: [SafariPageLinkPayload]
    let formFields: [SafariFormFieldPayload]
    let submitButtonLabels: [String]
    let truncated: Bool

    var analysisText: String {
        var components = [title, visibleText, url]
        components.append(contentsOf: links.flatMap { [$0.text, $0.destination] })
        components.append(contentsOf: submitButtonLabels)
        return components.filter { !$0.isEmpty }.joined(separator: "\n")
    }
}

nonisolated struct SafariNativeRequestEnvelope: Codable, Equatable, Sendable {
    let schemaVersion: Int
    let type: SafariNativeMessageType
    let requestId: String
    let tabId: String?
    let state: SafariPageStatePayload?
}

nonisolated struct SafariBridgeRequest: Codable, Equatable, Sendable {
    let schemaVersion: Int
    let requestId: String
    let tabId: String
    let pageState: SafariPageStatePayload
}

nonisolated struct SafariAnalysisRedFlagPayload: Codable, Equatable, Sendable {
    let quote: String
    let reason: String
    let startSeconds: Double?
    let endSeconds: Double?

    enum CodingKeys: String, CodingKey {
        case quote
        case reason
        case startSeconds = "start_seconds"
        case endSeconds = "end_seconds"
    }
}

nonisolated struct SafariAnalysisResultPayload: Codable, Equatable, Sendable {
    let verdict: String
    let scamType: String
    let redFlags: [SafariAnalysisRedFlagPayload]
    let nextStep: String
    let language: String
    let confidence: Double
    let source: String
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

nonisolated struct SafariBridgeResponse: Codable, Equatable, Sendable {
    let schemaVersion: Int
    let connectionState: SafariConnectionStatePayload
    let accepted: Bool
    let duplicate: Bool
    let route: String?
    let requestId: String?
    let analysisResult: SafariAnalysisResultPayload?
    let errorCode: String?

    static func failure(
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

nonisolated enum SafariNativeValidationError: String, Error, Equatable, Sendable {
    case notJSONObject = "not_json_object"
    case payloadTooLarge = "payload_too_large"
    case invalidEncoding = "invalid_encoding"
    case unsupportedSchema = "unsupported_schema"
    case invalidRequestID = "invalid_request_id"
    case missingPageState = "missing_page_state"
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

nonisolated enum SafariNativeMessageValidator {
    private static let maximumPayloadBytes = 512 * 1024
    private static let allowedTriggers = Set([
        "initial_load",
        "active_tab",
        "visibility_change",
        "history_state",
        "meaningful_dom_change",
        "manual_scan",
    ])

    static func decodeAndValidate(_ message: Any) throws -> SafariNativeRequestEnvelope {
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

    static func validate(_ request: SafariNativeRequestEnvelope) throws {
        guard request.schemaVersion == safariBridgeSchemaVersion else {
            throw SafariNativeValidationError.unsupportedSchema
        }
        guard UUID(uuidString: request.requestId) != nil else {
            throw SafariNativeValidationError.invalidRequestID
        }
        if request.type == .openApp {
            guard request.tabId == nil, request.state == nil else {
                throw SafariNativeValidationError.invalidMetadata
            }
            return
        }
        guard let state = request.state else {
            throw SafariNativeValidationError.missingPageState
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

    static func parseTimestamp(_ value: String) -> Date? {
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
                "schemaVersion", "type", "requestId", "tabId", "state",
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

nonisolated enum SafariBridgeSocketLocation {
    static let appGroupIdentifier = "group.harrisonwang.ScamTriage"

    static func socketURL() -> URL? {
        FileManager.default
            .containerURL(forSecurityApplicationGroupIdentifier: appGroupIdentifier)?
            .appendingPathComponent("safari-app-bridge.sock", isDirectory: false)
    }
}
