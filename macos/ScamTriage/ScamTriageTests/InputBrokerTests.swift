import XCTest
@testable import ScamTriage

@MainActor
final class InputBrokerTests: XCTestCase {
    private let gate = DeterministicHeuristicGate()

    func testAllPhaseFourSourcesAreDefined() {
        XCTAssertEqual(
            Set([
                InputSource.pastedText.rawValue,
                InputSource.screenOCR.rawValue,
                InputSource.manualScan.rawValue,
                InputSource.browserDOMReservedForFutureUse.rawValue,
                InputSource.audioTranscriptReservedForFutureUse.rawValue,
            ]),
            Set([
                "pasted_text",
                "screen_ocr",
                "manual_scan",
                "browser_dom_reserved_for_future_use",
                "audio_transcript_reserved_for_future_use",
            ])
        )
    }

    func testFakeCRAGiftCardMessage() {
        let result = evaluate("CRA final notice: pay $500 by gift card immediately.")

        XCTAssertEqual(Set(result.firedCategories), [.money, .urgency, .authority])
        XCTAssertTrue(result.escalated)
        XCTAssertEqual(result.score, 3)
    }

    func testFakeIRCCUrgentPaymentMessage() {
        let result = evaluate("IRCC requires an e-transfer within 24 hours to avoid delay.")

        XCTAssertEqual(Set(result.firedCategories), [.money, .urgency, .authority])
        XCTAssertTrue(result.escalated)
    }

    func testCredentialPhishingMessage() {
        let result = evaluate("Confirm your password at https://account-check.example.com now.")

        XCTAssertTrue(result.firedCategories.contains(.credential))
        XCTAssertTrue(result.firedCategories.contains(.link))
        XCTAssertTrue(result.escalated)
    }

    func testSuspiciousURL() {
        let result = evaluate("Claim your refund at http://cra-refund.verify-account.xyz")

        XCTAssertTrue(result.firedCategories.contains(.money))
        XCTAssertTrue(result.firedCategories.contains(.link))
        XCTAssertTrue(result.escalated)
    }

    func testLegitimateCRANoticeMayEscalate() {
        let result = evaluate(
            "Canada Revenue Agency notice of assessment: your refund is CA$200.00."
        )

        XCTAssertEqual(Set(result.firedCategories), [.money, .authority])
        XCTAssertTrue(result.escalated, "Stage 1 triage is not a final scam verdict")
    }

    func testNormalPersonalMessageDoesNotEscalate() {
        let result = evaluate("Dinner at my place on Saturday? I can bring dessert.")

        XCTAssertTrue(result.firedCategories.isEmpty)
        XCTAssertFalse(result.escalated)
    }

    func testMeetingReminderDoesNotEscalate() {
        let result = evaluate("Reminder: team meeting tomorrow at 10 in the usual room.")

        XCTAssertTrue(result.firedCategories.isEmpty)
        XCTAssertFalse(result.escalated)
    }

    func testPythonSourceCodeDoesNotEscalate() {
        let result = evaluate(
            """
            def calculate_total(items):
                return sum(item.price for item in items)
            """
        )

        XCTAssertTrue(result.firedCategories.isEmpty)
        XCTAssertFalse(result.escalated)
    }

    func testOneCategoryOnlyDoesNotEscalate() {
        let result = evaluate("Please pay the $25 lunch share when convenient.")

        XCTAssertEqual(result.firedCategories, [.money])
        XCTAssertEqual(result.score, 1)
        XCTAssertFalse(result.escalated)
    }

    func testOneCategoryOnlyRoutesToNoAnalysis() async throws {
        let client = RecordingStage2Client()
        let broker = InputBroker(stage2Client: client)

        let outcome = try await broker.submit(
            InputEvent(source: .pastedText, text: "Please pay the $25 lunch share.")
        )

        XCTAssertEqual(outcome.route, .noAnalysis)
        XCTAssertNil(outcome.analysisResult)
        let callCount = await client.callCount()
        XCTAssertEqual(callCount, 0)
    }

    func testRepeatedSameScreenOCREventIsSuppressed() async throws {
        let client = RecordingStage2Client()
        let broker = InputBroker(stage2Client: client)
        let first = screenEvent(
            text: "CRA final notice: pay $500 immediately.",
            applicationBundleID: "com.apple.mail"
        )
        let second = screenEvent(
            text: "CRA final notice: pay $500 immediately.",
            applicationBundleID: "com.apple.mail"
        )
        let now = Date(timeIntervalSince1970: 1_000)

        let firstOutcome = try await broker.submit(first, receivedAt: now)
        let secondOutcome = try await broker.submit(
            second,
            receivedAt: now.addingTimeInterval(2)
        )

        XCTAssertEqual(firstOutcome.route, .analyzed)
        XCTAssertEqual(secondOutcome.route, .duplicateSuppressed)
        XCTAssertTrue(secondOutcome.diagnostics.suppressedAsDuplicate)
        let callCount = await client.callCount()
        XCTAssertEqual(callCount, 1)
    }

    func testDuplicateWindowIsConfigurableAndDefaultsToThirtySeconds() async throws {
        XCTAssertEqual(InputBroker.Configuration().duplicateWindow, 30)
        let client = RecordingStage2Client()
        let broker = InputBroker(
            stage2Client: client,
            configuration: InputBroker.Configuration(
                duplicateWindow: 3,
                stage2Cooldown: 0
            )
        )
        let event = screenEvent(
            text: "CRA final notice: pay $500 immediately.",
            applicationBundleID: "com.apple.mail"
        )
        let now = Date(timeIntervalSince1970: 1_500)

        _ = try await broker.submit(event, receivedAt: now)
        let afterWindow = try await broker.submit(
            event,
            receivedAt: now.addingTimeInterval(3)
        )

        XCTAssertEqual(afterWindow.route, .analyzed)
        let callCount = await client.callCount()
        XCTAssertEqual(callCount, 2)
    }

    func testIdenticalTextInTwoApplicationsIsNotMerged() async throws {
        let client = RecordingStage2Client()
        let broker = InputBroker(stage2Client: client)
        let text = "CRA final notice: pay $500 immediately."
        let now = Date(timeIntervalSince1970: 2_000)

        let mail = try await broker.submit(
            screenEvent(text: text, applicationBundleID: "com.apple.mail"),
            receivedAt: now
        )
        let messages = try await broker.submit(
            screenEvent(text: text, applicationBundleID: "com.apple.MobileSMS"),
            receivedAt: now
        )

        XCTAssertEqual(mail.route, .analyzed)
        XCTAssertEqual(messages.route, .analyzed)
        let callCount = await client.callCount()
        XCTAssertEqual(callCount, 2)
    }

    func testCooldownIsIsolatedBetweenApplications() async throws {
        let client = RecordingStage2Client()
        let broker = InputBroker(stage2Client: client)
        let now = Date(timeIntervalSince1970: 3_000)

        _ = try await broker.submit(
            screenEvent(
                text: "CRA final notice: pay $500 immediately.",
                applicationBundleID: "com.apple.mail"
            ),
            receivedAt: now
        )
        let sameApplication = try await broker.submit(
            screenEvent(
                text: "IRCC urgent payment of $700 is required.",
                applicationBundleID: "com.apple.mail"
            ),
            receivedAt: now.addingTimeInterval(1)
        )
        let otherApplication = try await broker.submit(
            screenEvent(
                text: "IRCC urgent payment of $700 is required.",
                applicationBundleID: "com.apple.MobileSMS"
            ),
            receivedAt: now.addingTimeInterval(1)
        )

        XCTAssertEqual(sameApplication.route, .cooldownPreventedStage2)
        XCTAssertTrue(sameApplication.diagnostics.cooldownPreventedStage2)
        XCTAssertEqual(otherApplication.route, .analyzed)
        let callCount = await client.callCount()
        XCTAssertEqual(callCount, 2)
    }

    func testStageTwoCooldownDefaultsToEightSeconds() {
        XCTAssertEqual(InputBroker.Configuration().stage2Cooldown, 8)
    }

    func testSafariDOMSuppressesMatchingOCRFromSameSafariWindow() async throws {
        let client = RecordingStage2Client()
        let broker = InputBroker(stage2Client: client)
        let text = "IRCC final notice: pay CA$975 within 24 hours."
        let now = Date(timeIntervalSince1970: 4_000)
        let dom = InputEvent(
            source: .browserDOMReservedForFutureUse,
            applicationBundleID: "com.apple.Safari",
            windowTitle: "Immigration notice",
            browserTabID: "12:0",
            url: "https://notice.example.test",
            text: text,
            metadata: InputMetadata(
                sourceSpecific: ["dom_visible_text_hash": TextNormalizer.normalizedHash(text)]
            )
        )
        let ocr = InputEvent(
            source: .screenOCR,
            applicationBundleID: "com.apple.Safari",
            windowTitle: "Immigration notice",
            text: text,
            metadata: InputMetadata(ocrConfidence: 0.95)
        )

        let domOutcome = try await broker.submit(dom, receivedAt: now)
        let ocrOutcome = try await broker.submit(ocr, receivedAt: now.addingTimeInterval(1))

        XCTAssertEqual(domOutcome.route, .analyzed)
        XCTAssertEqual(ocrOutcome.route, .lowerPrioritySuppressed)
        XCTAssertTrue(ocrOutcome.diagnostics.suppressedAsDuplicate)
        let callCount = await client.callCount()
        XCTAssertEqual(callCount, 1)
    }

    func testSafariOCRRemainsAvailableForDifferentWindowOrUnmatchedContent() async throws {
        let client = RecordingStage2Client()
        let broker = InputBroker(
            stage2Client: client,
            configuration: InputBroker.Configuration(stage2Cooldown: 0)
        )
        let now = Date(timeIntervalSince1970: 5_000)
        let domText = "IRCC final notice: pay CA$975 within 24 hours."
        let dom = InputEvent(
            source: .browserDOMReservedForFutureUse,
            applicationBundleID: "com.apple.Safari",
            windowTitle: "Web page",
            browserTabID: "12:0",
            text: domText,
            metadata: InputMetadata(
                sourceSpecific: ["dom_visible_text_hash": TextNormalizer.normalizedHash(domText)]
            )
        )
        _ = try await broker.submit(dom, receivedAt: now)

        let pdfOCR = InputEvent(
            source: .screenOCR,
            applicationBundleID: "com.apple.Safari",
            windowTitle: "Document.pdf",
            text: "CRA final notice: pay $500 immediately.",
            metadata: InputMetadata(ocrConfidence: 0.95)
        )
        let dialogOCR = InputEvent(
            source: .screenOCR,
            applicationBundleID: "com.apple.Safari",
            windowTitle: "Web page",
            text: "Police warning: pay $300 immediately.",
            metadata: InputMetadata(ocrConfidence: 0.95)
        )

        let pdfOutcome = try await broker.submit(pdfOCR, receivedAt: now.addingTimeInterval(1))
        let dialogOutcome = try await broker.submit(
            dialogOCR,
            receivedAt: now.addingTimeInterval(2)
        )

        XCTAssertEqual(pdfOutcome.route, .analyzed)
        XCTAssertEqual(dialogOutcome.route, .analyzed)
        let callCount = await client.callCount()
        XCTAssertEqual(callCount, 3)
    }

    func testLowConfidenceOCRReturnsUncertainWithoutCallingStage2() async throws {
        let client = RecordingStage2Client()
        let broker = InputBroker(stage2Client: client)
        let event = screenEvent(
            text: "CRA final notice: pay $500 immediately.",
            applicationBundleID: "com.apple.mail",
            confidence: 0.20
        )

        let outcome = try await broker.submit(event)

        XCTAssertEqual(outcome.route, .lowConfidenceUncertain)
        XCTAssertEqual(outcome.analysisResult?.verdict, .uncertain)
        XCTAssertEqual(outcome.analysisResult?.confidence, 0.20)
        XCTAssertTrue(outcome.event.metadata.isLowConfidence)
        let callCount = await client.callCount()
        XCTAssertEqual(callCount, 0)
    }

    func testUnicodeAndWhitespaceNormalizationPreservesSafetyFormatting() {
        let decomposed = "  CAFE\u{301}\tPay CA$1,250.00\nhttps://ExAmple.ca/a?b=1 +1 (416) 555-0123! "
        let precomposed = "café Pay CA$1,250.00 https://example.ca/a?b=1 +1 (416) 555-0123!"

        XCTAssertEqual(
            TextNormalizer.normalize(decomposed),
            "CAFÉ Pay CA$1,250.00 https://ExAmple.ca/a?b=1 +1 (416) 555-0123!"
        )
        XCTAssertEqual(
            TextNormalizer.normalizedHash(decomposed),
            TextNormalizer.normalizedHash(precomposed)
        )
    }

    func testEveryEvidenceQuoteExistsInOriginalInput() {
        let original = "CRA FINAL NOTICE:\nPay CA$1,250.00 at https://verify-cra.example.com immediately."
        let result = evaluate(original)

        XCTAssertFalse(result.categoryEvidence.isEmpty)
        for evidence in result.categoryEvidence.values.flatMap({ $0 }) {
            XCTAssertTrue(original.contains(evidence.quote), "Missing exact quote: \(evidence.quote)")
            XCTAssertLessThanOrEqual(evidence.quote.count, 80)
        }
    }

    private func evaluate(_ text: String) -> GateResult {
        gate.evaluate(InputEvent(source: .pastedText, text: text))
    }

    private func screenEvent(
        text: String,
        applicationBundleID: String,
        confidence: Double = 0.90
    ) -> InputEvent {
        InputEvent(
            source: .screenOCR,
            applicationBundleID: applicationBundleID,
            windowID: "window-1",
            text: text,
            metadata: InputMetadata(ocrConfidence: confidence)
        )
    }
}

private actor RecordingStage2Client: AnalysisClient {
    private var events: [InputEvent] = []

    func analyze(_ event: InputEvent) async throws -> ScamAnalysisResult {
        events.append(event)
        let quote = event.metadata.gateEvidence.values.compactMap(\.first).first
        return ScamAnalysisResult(
            verdict: .suspicious,
            scamType: "Deterministic fake result",
            redFlags: quote.map { [RedFlag(quote: $0, reason: "Gate evidence" )] } ?? [],
            nextStep: "Verify independently.",
            language: "en",
            confidence: 0.75,
            source: event.source,
            gateCategories: event.metadata.categoriesFromGate
        )
    }

    func callCount() -> Int {
        events.count
    }
}
