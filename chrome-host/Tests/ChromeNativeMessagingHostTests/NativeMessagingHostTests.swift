import BrowserBridgeProtocol
@testable import ChromeNativeMessagingHostCore
import Foundation
import XCTest

final class NativeMessagingHostTests: XCTestCase {
    func testFramedStdinRequestProducesFramedStdoutResponse() throws {
        let transport = RecordingTransport(response: analyzedResponse())
        let host = NativeMessagingHost(transport: transport)
        let input = Pipe()
        let output = Pipe()
        let request = try requestData(browser: .chrome, visibleText: "Pay $500 immédiatement.")

        try input.fileHandleForWriting.write(contentsOf: frame(request))
        try input.fileHandleForWriting.close()
        host.run(
            input: input.fileHandleForReading,
            output: output.fileHandleForWriting,
            callerOrigin: chromeDevelopmentOrigin
        )
        try output.fileHandleForWriting.close()

        let response = try decodeSingleResponse(output.fileHandleForReading.readDataToEndOfFile())
        XCTAssertEqual(response.connectionState, .connected)
        XCTAssertEqual(response.analysisResult?.verdict, "SUSPICIOUS")
        let forwarded = try XCTUnwrap(transport.request)
        XCTAssertEqual(forwarded.browser, .chrome)
        XCTAssertEqual(forwarded.windowId, "4")
        XCTAssertEqual(forwarded.tabId, "71:0")
        XCTAssertEqual(forwarded.pageState.visibleText, "Pay $500 immédiatement.")
    }

    func testChromiumRequestIsAccepted() throws {
        let transport = RecordingTransport(response: analyzedResponse())
        let response = NativeMessagingHost(transport: transport).process(
            try requestData(browser: .chromium)
        )

        XCTAssertEqual(response.connectionState, .connected)
        XCTAssertEqual(transport.request?.browser, .chromium)
    }

    func testUnknownFieldsAndExecutableCommandsAreRejected() throws {
        let transport = RecordingTransport(response: analyzedResponse())
        let host = NativeMessagingHost(transport: transport)
        var object = try XCTUnwrap(
            JSONSerialization.jsonObject(with: requestData(browser: .chrome))
                as? [String: Any]
        )
        object["executable"] = "/bin/sh"
        object["path"] = "/tmp/untrusted"

        let response = host.process(try JSONSerialization.data(withJSONObject: object))

        XCTAssertEqual(response.connectionState, .invalidMessage)
        XCTAssertEqual(response.errorCode, SafariNativeValidationError.invalidMetadata.rawValue)
        XCTAssertNil(transport.request)
    }

    func testInvalidSchemaIsRejectedBeforeSocketForwarding() throws {
        let transport = RecordingTransport(response: analyzedResponse())
        var object = try XCTUnwrap(
            JSONSerialization.jsonObject(with: requestData(browser: .chrome))
                as? [String: Any]
        )
        object["schemaVersion"] = 99

        let response = NativeMessagingHost(transport: transport).process(
            try JSONSerialization.data(withJSONObject: object)
        )

        XCTAssertEqual(response.errorCode, SafariNativeValidationError.unsupportedSchema.rawValue)
        XCTAssertNil(transport.request)
    }

    func testOversizedFrameIsRejectedWithoutReadingOrForwardingPayload() throws {
        let transport = RecordingTransport(response: analyzedResponse())
        let host = NativeMessagingHost(transport: transport)
        let input = Pipe()
        let output = Pipe()
        var oversized = UInt32(NativeMessagingHost.maximumRequestBytes + 1)

        try input.fileHandleForWriting.write(contentsOf: withUnsafeBytes(of: &oversized) { Data($0) })
        try input.fileHandleForWriting.close()
        host.run(
            input: input.fileHandleForReading,
            output: output.fileHandleForWriting,
            callerOrigin: chromeDevelopmentOrigin
        )
        try output.fileHandleForWriting.close()

        let response = try decodeSingleResponse(output.fileHandleForReading.readDataToEndOfFile())
        XCTAssertEqual(response.errorCode, "payload_too_large")
        XCTAssertNil(transport.request)
    }

    func testUnexpectedCallerOriginIsRejected() throws {
        let transport = RecordingTransport(response: analyzedResponse())
        let input = Pipe()
        let output = Pipe()
        try input.fileHandleForWriting.close()

        NativeMessagingHost(transport: transport).run(
            input: input.fileHandleForReading,
            output: output.fileHandleForWriting,
            callerOrigin: "chrome-extension://aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa/"
        )
        try output.fileHandleForWriting.close()

        let response = try decodeSingleResponse(output.fileHandleForReading.readDataToEndOfFile())
        XCTAssertEqual(response.errorCode, "caller_origin_not_allowed")
        XCTAssertNil(transport.request)
    }

    func testMissingAppSocketReturnsDisconnectedResponse() throws {
        let missingSocket = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
            .appendingPathComponent("missing.sock")
        let host = NativeMessagingHost(
            transport: UnixSocketBrowserBridgeTransport(socketURL: missingSocket, timeout: 1)
        )

        let response = host.process(try requestData(browser: .chrome))

        XCTAssertEqual(response.connectionState, .appNotRunning)
        XCTAssertFalse(response.accepted)
        XCTAssertEqual(response.errorCode, "app_bridge_unreachable")
    }

    private func requestData(
        browser: SafariBrowserPayload,
        visibleText: String = "CRA final notice: pay $500 immediately."
    ) throws -> Data {
        try JSONEncoder().encode(
            SafariNativeRequestEnvelope(
                schemaVersion: safariBridgeSchemaVersion,
                type: .analyzePage,
                requestId: "00000000-0000-0000-0000-000000000007",
                browser: browser,
                windowId: "4",
                tabId: "71:0",
                state: SafariPageStatePayload(
                    schemaVersion: safariBridgeSchemaVersion,
                    source: safariBrowserSource,
                    capturedAt: "2026-08-04T12:00:00.000Z",
                    trigger: "initial_load",
                    normalizedContentHash: String(repeating: "b", count: 64),
                    url: "https://fixture.example.test/message",
                    title: "Offline fixture",
                    visibleText: visibleText,
                    links: [],
                    formFields: [SafariFormFieldPayload(type: "password", present: true)],
                    submitButtonLabels: ["Continue"],
                    truncated: false
                )
            )
        )
    }

    private func analyzedResponse() -> SafariBridgeResponse {
        SafariBridgeResponse(
            schemaVersion: safariBridgeSchemaVersion,
            connectionState: .connected,
            accepted: true,
            duplicate: false,
            route: "analyzed",
            requestId: "00000000-0000-0000-0000-000000000007",
            analysisResult: SafariAnalysisResultPayload(
                verdict: "SUSPICIOUS",
                scamType: "Authority impersonation",
                redFlags: [],
                nextStep: "Verify independently.",
                language: "en",
                confidence: 0.79,
                source: safariBrowserSource,
                gateCategories: ["authority", "urgency"]
            ),
            errorCode: nil
        )
    }

    private func frame(_ payload: Data) -> Data {
        var length = UInt32(payload.count)
        var result = withUnsafeBytes(of: &length) { Data($0) }
        result.append(payload)
        return result
    }

    private func decodeSingleResponse(_ framed: Data) throws -> SafariBridgeResponse {
        XCTAssertGreaterThanOrEqual(framed.count, 4)
        let length = Int(framed.prefix(4).withUnsafeBytes { bytes in
            bytes.loadUnaligned(as: UInt32.self)
        })
        XCTAssertEqual(framed.count, 4 + length)
        return try JSONDecoder().decode(SafariBridgeResponse.self, from: framed.dropFirst(4))
    }
}

private final class RecordingTransport: BrowserBridgeTransport {
    private(set) var request: SafariBridgeRequest?
    private let response: SafariBridgeResponse

    init(response: SafariBridgeResponse) {
        self.response = response
    }

    func analyze(_ request: SafariBridgeRequest) -> SafariBridgeResponse {
        self.request = request
        return response
    }
}
