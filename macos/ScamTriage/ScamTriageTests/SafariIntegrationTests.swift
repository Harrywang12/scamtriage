import CoreGraphics
import XCTest
@testable import ScamTriage

@MainActor
final class SafariIntegrationTests: XCTestCase {
    func testSwiftValidatorAcceptsAValidSafariPageMessage() throws {
        let message = try nativeJSONObject(envelope: validEnvelope())

        let request = try SafariNativeMessageValidator.decodeAndValidate(message)

        XCTAssertEqual(request.type, .analyzePage)
        XCTAssertEqual(request.tabId, "42:0")
        XCTAssertEqual(request.state?.visibleText, "CRA final notice: pay $500 immediately.")
    }

    func testSwiftValidatorRejectsUnknownSensitiveFieldValues() throws {
        var message = try XCTUnwrap(
            try nativeJSONObject(envelope: validEnvelope()) as? [String: Any]
        )
        var state = try XCTUnwrap(message["state"] as? [String: Any])
        state["formFields"] = [[
            "type": "password",
            "present": true,
            "value": "must-never-cross-the-bridge",
        ]]
        message["state"] = state

        XCTAssertThrowsError(try SafariNativeMessageValidator.decodeAndValidate(message)) {
            XCTAssertEqual($0 as? SafariNativeValidationError, .invalidMetadata)
        }
    }

    func testSwiftValidatorRejectsWrongSourceAndOversizedText() throws {
        let valid = validEnvelope()
        let wrongSource = SafariNativeRequestEnvelope(
            schemaVersion: valid.schemaVersion,
            type: valid.type,
            requestId: valid.requestId,
            browser: valid.browser,
            windowId: valid.windowId,
            tabId: valid.tabId,
            state: pageState(source: "screen_ocr")
        )
        XCTAssertThrowsError(try SafariNativeMessageValidator.validate(wrongSource)) {
            XCTAssertEqual($0 as? SafariNativeValidationError, .invalidSource)
        }

        let oversized = SafariNativeRequestEnvelope(
            schemaVersion: valid.schemaVersion,
            type: valid.type,
            requestId: valid.requestId,
            browser: valid.browser,
            windowId: valid.windowId,
            tabId: valid.tabId,
            state: pageState(visibleText: String(repeating: "x", count: 50_001))
        )
        XCTAssertThrowsError(try SafariNativeMessageValidator.validate(oversized)) {
            XCTAssertEqual($0 as? SafariNativeValidationError, .invalidText)
        }
    }

    func testValidSafariEventFlowsThroughInputBrokerAndReturnsStructuredResult() async throws {
        let suiteName = "SafariIntegrationTests.Language.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let client = SafariRecordingClient()
        let broker = InputBroker(stage2Client: client)
        let model = AppModel(
            client: client,
            permission: SafariStubPermission(),
            captureCoordinator: SafariStubCaptureCoordinator(),
            inputBroker: broker,
            languageDefaults: defaults
        )
        model.outputLanguage = .arabic
        await model.startWatching()
        await model.confirmCaptureSelection()
        let envelope = validEnvelope()
        let request = SafariBridgeRequest(
            schemaVersion: envelope.schemaVersion,
            requestId: envelope.requestId,
            browser: envelope.browser,
            windowId: envelope.windowId!,
            tabId: envelope.tabId!,
            pageState: envelope.state!
        )

        let response = await model.handleSafariBridgeRequest(request)

        XCTAssertEqual(response.connectionState, .connected)
        XCTAssertTrue(response.accepted)
        XCTAssertEqual(response.route, InputBrokerRoute.analyzed.rawValue)
        XCTAssertEqual(response.analysisResult?.verdict, "SUSPICIOUS")
        XCTAssertEqual(response.analysisResult?.source, safariBrowserSource)
        let recordedEvent = await client.lastEvent()
        let event = try XCTUnwrap(recordedEvent)
        XCTAssertEqual(event.source, .browserDOMReservedForFutureUse)
        XCTAssertEqual(event.applicationBundleID, "com.apple.Safari")
        XCTAssertEqual(event.windowID, "9")
        XCTAssertEqual(event.browserTabID, "42:0")
        XCTAssertEqual(event.url, "https://fixture.example.test/message")
        XCTAssertEqual(event.metadata.browserContentKind, .visiblePage)
        XCTAssertEqual(event.metadata.browserExtensionConnection, .connected)
        XCTAssertEqual(event.language, "ar")
    }

    func testChromeEventPreservesChromeApplicationIdentity() async throws {
        let client = SafariRecordingClient()
        let model = AppModel(
            client: client,
            permission: SafariStubPermission(),
            captureCoordinator: SafariStubCaptureCoordinator(),
            inputBroker: InputBroker(stage2Client: client)
        )
        await model.startWatching()
        await model.confirmCaptureSelection()
        let envelope = validEnvelope(browser: .chrome)
        let response = await model.handleSafariBridgeRequest(
            SafariBridgeRequest(
                schemaVersion: envelope.schemaVersion,
                requestId: envelope.requestId,
                browser: envelope.browser,
                windowId: envelope.windowId!,
                tabId: envelope.tabId!,
                pageState: envelope.state!
            )
        )

        XCTAssertTrue(response.accepted)
        let recordedEvent = await client.lastEvent()
        let event = try XCTUnwrap(recordedEvent)
        XCTAssertEqual(event.applicationBundleID, "com.google.Chrome")
        XCTAssertEqual(event.metadata.sourceSpecific["browser"], "chrome")
    }

    func testBrowserExtensionCannotAnalyzeWhileWatchingIsOff() async {
        let client = SafariRecordingClient()
        let model = AppModel(
            client: client,
            permission: SafariStubPermission(),
            captureCoordinator: SafariStubCaptureCoordinator(),
            inputBroker: InputBroker(stage2Client: client)
        )
        let envelope = validEnvelope()

        let response = await model.handleSafariBridgeRequest(
            SafariBridgeRequest(
                schemaVersion: envelope.schemaVersion,
                requestId: envelope.requestId,
                browser: envelope.browser,
                windowId: envelope.windowId!,
                tabId: envelope.tabId!,
                pageState: envelope.state!
            )
        )

        XCTAssertFalse(response.accepted)
        XCTAssertEqual(response.connectionState, .connected)
        XCTAssertEqual(response.errorCode, "watching_stopped")
        let event = await client.lastEvent()
        XCTAssertNil(event)
    }

    func testPausedWebsiteRejectsLaterExtensionContentWithoutRetainingPageText() async {
        let client = SafariRecordingClient()
        let model = AppModel(
            client: client,
            permission: SafariStubPermission(),
            captureCoordinator: SafariStubCaptureCoordinator(),
            inputBroker: InputBroker(stage2Client: client)
        )
        await model.startWatching()
        await model.confirmCaptureSelection()
        let envelope = validEnvelope()
        let request = SafariBridgeRequest(
            schemaVersion: envelope.schemaVersion,
            requestId: envelope.requestId,
            browser: envelope.browser,
            windowId: envelope.windowId!,
            tabId: envelope.tabId!,
            pageState: envelope.state!
        )
        _ = await model.handleSafariBridgeRequest(request)
        model.pauseThisWebsite()

        let response = await model.handleSafariBridgeRequest(request)

        XCTAssertFalse(response.accepted)
        XCTAssertEqual(response.errorCode, "website_paused")
        XCTAssertEqual(model.pausedWebsiteOrigins, ["https://fixture.example.test"])
    }

    func testConnectedExtensionDiagnosticExpiresAfterDisconnectionWindow() async throws {
        let client = SafariRecordingClient()
        let model = AppModel(
            client: client,
            permission: SafariStubPermission(),
            captureCoordinator: SafariStubCaptureCoordinator(),
            inputBroker: InputBroker(stage2Client: client),
            browserConnectionLifetime: 0.02
        )
        await model.startWatching()
        await model.confirmCaptureSelection()
        let envelope = validEnvelope()
        _ = await model.handleSafariBridgeRequest(
            SafariBridgeRequest(
                schemaVersion: envelope.schemaVersion,
                requestId: envelope.requestId,
                browser: envelope.browser,
                windowId: envelope.windowId!,
                tabId: envelope.tabId!,
                pageState: envelope.state!
            )
        )

        XCTAssertEqual(model.connectedBrowserExtensions, ["safari"])
        try await Task.sleep(for: .milliseconds(80))
        XCTAssertTrue(model.connectedBrowserExtensions.isEmpty)
    }

    func testPauseThisApplicationRejectsLaterExtensionContentFromThatBrowser() async {
        let client = SafariRecordingClient()
        let model = AppModel(
            client: client,
            permission: SafariStubPermission(),
            captureCoordinator: SafariStubCaptureCoordinator(),
            inputBroker: InputBroker(stage2Client: client)
        )
        await model.startWatching()
        await model.confirmCaptureSelection()
        let envelope = validEnvelope(browser: .chrome)
        let request = SafariBridgeRequest(
            schemaVersion: envelope.schemaVersion,
            requestId: envelope.requestId,
            browser: envelope.browser,
            windowId: envelope.windowId!,
            tabId: envelope.tabId!,
            pageState: envelope.state!
        )
        _ = await model.handleSafariBridgeRequest(request)
        model.pauseThisApplication()

        let response = await model.handleSafariBridgeRequest(request)

        XCTAssertFalse(response.accepted)
        XCTAssertEqual(response.errorCode, "application_paused")
        XCTAssertEqual(model.pausedApplicationBundleIDs, ["com.google.Chrome"])
    }

    private func validEnvelope(
        browser: SafariBrowserPayload = .safari
    ) -> SafariNativeRequestEnvelope {
        SafariNativeRequestEnvelope(
            schemaVersion: safariBridgeSchemaVersion,
            type: .analyzePage,
            requestId: "00000000-0000-0000-0000-000000000006",
            browser: browser,
            windowId: "9",
            tabId: "42:0",
            state: pageState()
        )
    }

    private func pageState(
        source: String = safariBrowserSource,
        visibleText: String = "CRA final notice: pay $500 immediately."
    ) -> SafariPageStatePayload {
        SafariPageStatePayload(
            schemaVersion: safariBridgeSchemaVersion,
            source: source,
            capturedAt: "2026-08-04T12:00:00.000Z",
            trigger: "initial_load",
            normalizedContentHash: String(repeating: "a", count: 64),
            url: "https://fixture.example.test/message",
            title: "Offline fixture",
            visibleText: visibleText,
            links: [
                SafariPageLinkPayload(
                    text: "Verify",
                    destination: "https://fixture.example.test/verify"
                ),
            ],
            formFields: [SafariFormFieldPayload(type: "password", present: true)],
            submitButtonLabels: ["Continue"],
            truncated: false
        )
    }

    private func nativeJSONObject(envelope: SafariNativeRequestEnvelope) throws -> Any {
        try JSONSerialization.jsonObject(with: JSONEncoder().encode(envelope))
    }
}

private final class SafariStubPermission: ScreenRecordingPermissionProviding {
    func hasAccess() -> Bool { true }
    func requestAccess() -> Bool { true }
    func openSettings() {}
}

@MainActor
private final class SafariStubCaptureCoordinator: ScreenCaptureCoordinating {
    var eventHandler: ((CaptureCoordinatorEvent) -> Void)?

    func presentSystemPicker(for mode: CaptureMode) { eventHandler?(.started) }
    func availableDisplays() async throws -> [CaptureDisplayOption] { [] }
    func startDisplays(ids: Set<CGDirectDisplayID>) async throws {}
    func pause() async throws {}
    func resume() async throws {}
    func stop() async {}
}

private actor SafariRecordingClient: AnalysisClient {
    private var events: [InputEvent] = []

    func analyze(_ event: InputEvent) async throws -> ScamAnalysisResult {
        events.append(event)
        return ScamAnalysisResult(
            verdict: .suspicious,
            scamType: "Authority impersonation",
            redFlags: [RedFlag(quote: "CRA", reason: "Authority claim")],
            nextStep: "Verify independently.",
            language: "en",
            confidence: 0.79,
            source: event.source,
            gateCategories: event.metadata.categoriesFromGate
        )
    }

    func lastEvent() -> InputEvent? {
        events.last
    }
}
