import XCTest
@testable import ScamTriage

@MainActor
final class InputBrokerTests: XCTestCase {
    private let gate = DeterministicHeuristicGate()

    func testAllPhaseFourSourcesAreDefined() {
        XCTAssertEqual(
            Set([
                InputSource.pastedText.rawValue,
                InputSource.accessibilityText.rawValue,
                InputSource.screenOCR.rawValue,
                InputSource.manualScan.rawValue,
                InputSource.browserDOMReservedForFutureUse.rawValue,
                InputSource.audioTranscriptReservedForFutureUse.rawValue,
            ]),
            Set([
                "pasted_text",
                "accessibility_text",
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

    func testFrenchCRAGiftCardMessageEscalatesToStageTwo() async throws {
        let text = "AVIS FINAL DE L’ARC Vous devez payer 1 250,00 $ dans les 24 heures. Achetez une carte-cadeau immédiatement."
        let gateResult = evaluate(text)

        XCTAssertEqual(Set(gateResult.firedCategories), [.money, .urgency, .authority])
        XCTAssertTrue(gateResult.escalated)

        let client = RecordingStage2Client()
        let broker = InputBroker(stage2Client: client)
        let outcome = try await broker.submit(
            InputEvent(source: .pastedText, text: text, language: "fr")
        )

        XCTAssertEqual(outcome.route, .analyzed)
        XCTAssertNotNil(outcome.analysisResult)
        let callCount = await client.callCount()
        XCTAssertEqual(callCount, 1)
    }

    func testEverySupportedInputLanguageCanEscalate() {
        let examples = [
            "加拿大税务局最后通知：您必须在24小时内支付费用，并立即购买礼品卡。",
            "إشعار نهائي من وكالة الإيرادات الكندية: ادفع الرسوم خلال 24 ساعة باستخدام بطاقة هدايا.",
            "ਕੈਨੇਡਾ ਰੈਵਨਿਊ ਏਜੰਸੀ ਦਾ ਅੰਤਿਮ ਨੋਟਿਸ: 24 ਘੰਟਿਆਂ ਵਿੱਚ ਗਿਫਟ ਕਾਰਡ ਨਾਲ ਭੁਗਤਾਨ ਕਰੋ।",
        ]

        for text in examples {
            let result = evaluate(text)
            XCTAssertTrue(result.firedCategories.contains(.money), text)
            XCTAssertTrue(result.firedCategories.contains(.urgency), text)
            XCTAssertTrue(result.firedCategories.contains(.authority), text)
            XCTAssertTrue(result.escalated, text)
        }
    }

    func testNormalMessagesInSupportedLanguagesDoNotEscalate() {
        let examples = [
            "Le dîner est prévu samedi soir chez Marie.",
            "团队会议安排在明天下午三点。",
            "موعد اجتماع الفريق غداً في الساعة الثالثة.",
            "ਟੀਮ ਦੀ ਮੀਟਿੰਗ ਕੱਲ੍ਹ ਤਿੰਨ ਵਜੇ ਹੈ।",
        ]

        for text in examples {
            XCTAssertFalse(evaluate(text).escalated, text)
        }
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

    /// The local model classifies this benign Punjabi library reminder as a
    /// scam on its own, with high confidence and no supporting evidence. The
    /// gate is what keeps that away from the user: an ordinary message matches
    /// no categories, so it never reaches Stage 2 at all. Over-warning a
    /// Punjabi speaker about routine mail is its own harm, so this stays
    /// pinned.
    func testBenignPunjabiMessageNeverReachesTheModel() async throws {
        let client = RecordingStage2Client()
        let broker = InputBroker(stage2Client: client)

        let outcome = try await broker.submit(
            InputEvent(
                source: .pastedText,
                text: "ਯਾਦ ਦਿਵਾਉਣਾ: ਤੁਹਾਡੀ ਲਾਇਬ੍ਰੇਰੀ ਕਿਤਾਬ ਅਗਲੇ ਸੋਮਵਾਰ ਵਾਪਸ ਕਰਨੀ ਹੈ। ਲੋੜ ਹੋਵੇ ਤਾਂ ਕਾਊਂਟਰ ਨਾਲ ਸੰਪਰਕ ਕਰੋ।",
                language: "pa"
            )
        )

        XCTAssertEqual(outcome.route, .noAnalysis)
        XCTAssertNil(outcome.analysisResult)
        XCTAssertTrue(outcome.gateResult.firedCategories.isEmpty)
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

    func testDuplicateWindowRunsFromTheLastAnalysisNotTheLastSighting() async throws {
        // Content that stays on screen is resubmitted continuously by the
        // rescan heartbeat. The window must expire relative to the last
        // analysis so a persistent threat is re-reported instead of being
        // suppressed forever by its own repeats.
        let client = RecordingStage2Client()
        let broker = InputBroker(
            stage2Client: client,
            configuration: InputBroker.Configuration(
                duplicateWindow: 10,
                stage2Cooldown: 0
            )
        )
        let event = screenEvent(
            text: "CRA final notice: pay $500 immediately.",
            applicationBundleID: "com.apple.mail"
        )
        let start = Date(timeIntervalSince1970: 2_000)

        let first = try await broker.submit(event, receivedAt: start)
        XCTAssertEqual(first.route, .analyzed)

        // Steady resubmissions inside the window stay suppressed.
        for seconds in stride(from: 2.0, to: 10.0, by: 2.0) {
            let repeated = try await broker.submit(
                event,
                receivedAt: start.addingTimeInterval(seconds)
            )
            XCTAssertEqual(repeated.route, .duplicateSuppressed, "at +\(seconds)s")
        }

        let afterWindow = try await broker.submit(
            event,
            receivedAt: start.addingTimeInterval(10)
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
        let domText = "IRCC final notice:\nPay CA$975 within 24 hours."
        let ocrText = "  ircc FINAL notice: Pay CA$975   within 24 hours.  "
        let now = Date(timeIntervalSince1970: 4_000)
        let dom = InputEvent(
            source: .browserDOMReservedForFutureUse,
            applicationBundleID: "com.apple.Safari",
            windowID: "window-12",
            windowTitle: "Immigration notice",
            browserTabID: "12:0",
            url: "https://notice.example.test",
            text: domText,
            metadata: InputMetadata(
                browserContentKind: .visiblePage,
                browserExtensionConnection: .connected,
                sourceSpecific: ["dom_visible_text_hash": TextNormalizer.normalizedHash(domText)]
            )
        )
        let ocr = InputEvent(
            source: .screenOCR,
            applicationBundleID: "com.apple.Safari",
            windowID: "screen-capture-window-904",
            windowTitle: "Immigration notice",
            text: ocrText,
            metadata: InputMetadata(ocrConfidence: 0.95)
        )

        let domOutcome = try await broker.submit(dom, receivedAt: now)
        let ocrOutcome = try await broker.submit(ocr, receivedAt: now.addingTimeInterval(1))

        XCTAssertEqual(domOutcome.route, .analyzed)
        XCTAssertEqual(ocrOutcome.route, .lowerPrioritySuppressed)
        XCTAssertEqual(ocrOutcome.event.url, "https://notice.example.test")
        XCTAssertTrue(ocrOutcome.diagnostics.suppressedAsDuplicate)
        let callCount = await client.callCount()
        XCTAssertEqual(callCount, 1)
    }

    func testDifferentSafariTabsAreNeverCombinedAndAmbiguousOCRIsNotSuppressed() async throws {
        let client = RecordingStage2Client()
        let broker = InputBroker(
            stage2Client: client,
            configuration: InputBroker.Configuration(stage2Cooldown: 0)
        )
        let text = "IRCC final notice: pay CA$975 within 24 hours."
        let now = Date(timeIntervalSince1970: 4_500)
        let firstTab = browserDOMEvent(
            text: text,
            applicationBundleID: "com.apple.Safari",
            windowID: "safari-window",
            tabID: "tab-1",
            url: "https://first.example.test"
        )
        let secondTab = browserDOMEvent(
            text: text,
            applicationBundleID: "com.apple.Safari",
            windowID: "safari-window",
            tabID: "tab-2",
            url: "https://second.example.test"
        )

        let first = try await broker.submit(firstTab, receivedAt: now)
        let second = try await broker.submit(secondTab, receivedAt: now.addingTimeInterval(1))
        let ocr = try await broker.submit(
            InputEvent(
                source: .screenOCR,
                applicationBundleID: "com.apple.Safari",
                windowID: "safari-window",
                windowTitle: "Immigration notice",
                text: text,
                metadata: InputMetadata(ocrConfidence: 0.95)
            ),
            receivedAt: now.addingTimeInterval(2)
        )

        XCTAssertEqual(first.route, .analyzed)
        XCTAssertEqual(second.route, .analyzed)
        XCTAssertEqual(ocr.route, .analyzed)
        XCTAssertNil(ocr.event.url, "An ambiguous tab match must not merge either URL")
        let callCount = await client.callCount()
        XCTAssertEqual(callCount, 3)
    }

    func testMailAndSafariMatchingTextAreNotCombined() async throws {
        let client = RecordingStage2Client()
        let broker = InputBroker(
            stage2Client: client,
            configuration: InputBroker.Configuration(stage2Cooldown: 0)
        )
        let text = "CRA final notice: pay $500 immediately."
        let now = Date(timeIntervalSince1970: 4_700)

        let safari = try await broker.submit(
            browserDOMEvent(
                text: text,
                applicationBundleID: "com.apple.Safari",
                windowID: "shared-window-label",
                tabID: "tab-1",
                url: "https://notice.example.test"
            ),
            receivedAt: now
        )
        let mail = try await broker.submit(
            InputEvent(
                source: .screenOCR,
                applicationBundleID: "com.apple.mail",
                windowID: "shared-window-label",
                windowTitle: "Immigration notice",
                text: text,
                metadata: InputMetadata(ocrConfidence: 0.95)
            ),
            receivedAt: now.addingTimeInterval(1)
        )

        XCTAssertEqual(safari.route, .analyzed)
        XCTAssertEqual(mail.route, .analyzed)
        XCTAssertNil(mail.event.url)
        let callCount = await client.callCount()
        XCTAssertEqual(callCount, 2)
    }

    func testAccessibilityTextHasPriorityOverOCRAndPastedText() async throws {
        let client = RecordingStage2Client()
        let broker = InputBroker(stage2Client: client)
        let text = "CRA final notice: pay $500 immediately."
        let now = Date(timeIntervalSince1970: 4_800)
        let accessibility = InputEvent(
            source: .accessibilityText,
            applicationBundleID: "com.apple.mail",
            windowID: "mail-window",
            text: text
        )
        let ocr = InputEvent(
            source: .screenOCR,
            applicationBundleID: "com.apple.mail",
            windowID: "mail-window",
            text: text,
            metadata: InputMetadata(ocrConfidence: 0.95)
        )
        let paste = InputEvent(
            source: .pastedText,
            applicationBundleID: "com.apple.mail",
            windowID: "mail-window",
            text: text
        )

        let accessibilityOutcome = try await broker.submit(accessibility, receivedAt: now)
        let ocrOutcome = try await broker.submit(ocr, receivedAt: now.addingTimeInterval(1))
        let pasteOutcome = try await broker.submit(paste, receivedAt: now.addingTimeInterval(2))
        XCTAssertEqual(accessibilityOutcome.route, .analyzed)
        XCTAssertEqual(ocrOutcome.route, .lowerPrioritySuppressed)
        XCTAssertEqual(pasteOutcome.route, .lowerPrioritySuppressed)
        let callCount = await client.callCount()
        XCTAssertEqual(callCount, 1)
    }

    func testDOMHasPriorityOverAccessibilityText() async throws {
        let client = RecordingStage2Client()
        let broker = InputBroker(stage2Client: client)
        let text = "CRA final notice: pay $500 immediately."
        let now = Date(timeIntervalSince1970: 4_850)
        _ = try await broker.submit(
            browserDOMEvent(
                text: text,
                applicationBundleID: "com.apple.Safari",
                windowID: "safari-window",
                tabID: "tab-1",
                url: "https://notice.example.test"
            ),
            receivedAt: now
        )
        let accessibility = InputEvent(
            source: .accessibilityText,
            applicationBundleID: "com.apple.Safari",
            windowID: "safari-window",
            windowTitle: "Immigration notice",
            text: text
        )

        let outcome = try await broker.submit(
            accessibility,
            receivedAt: now.addingTimeInterval(1)
        )

        XCTAssertEqual(outcome.route, .lowerPrioritySuppressed)
        XCTAssertEqual(outcome.event.url, "https://notice.example.test")
        let callCount = await client.callCount()
        XCTAssertEqual(callCount, 1)
    }

    func testOCRHasPriorityOverContextualPastedText() async throws {
        let client = RecordingStage2Client()
        let broker = InputBroker(stage2Client: client)
        let text = "CRA final notice: pay $500 immediately."
        let now = Date(timeIntervalSince1970: 4_875)
        _ = try await broker.submit(
            InputEvent(
                source: .screenOCR,
                applicationBundleID: "com.apple.mail",
                windowID: "mail-window",
                text: text,
                metadata: InputMetadata(ocrConfidence: 0.95)
            ),
            receivedAt: now
        )
        let paste = InputEvent(
            source: .pastedText,
            applicationBundleID: "com.apple.mail",
            windowID: "mail-window",
            text: text
        )

        let outcome = try await broker.submit(paste, receivedAt: now.addingTimeInterval(1))

        XCTAssertEqual(outcome.route, .lowerPrioritySuppressed)
        let callCount = await client.callCount()
        XCTAssertEqual(callCount, 1)
    }

    func testDisconnectedExtensionDoesNotSuppressMatchingSafariOCR() async throws {
        let client = RecordingStage2Client()
        let broker = InputBroker(
            stage2Client: client,
            configuration: InputBroker.Configuration(stage2Cooldown: 0)
        )
        let text = "CRA final notice: pay $500 immediately."
        let now = Date(timeIntervalSince1970: 4_900)
        _ = try await broker.submit(
            browserDOMEvent(
                text: text,
                applicationBundleID: "com.apple.Safari",
                windowID: "safari-window",
                tabID: "tab-1",
                url: "https://notice.example.test"
            ),
            receivedAt: now
        )

        let disconnectedOCR = InputEvent(
            source: .screenOCR,
            applicationBundleID: "com.apple.Safari",
            windowID: "safari-window",
            windowTitle: "Immigration notice",
            text: text,
            metadata: InputMetadata(
                ocrConfidence: 0.95,
                browserExtensionConnection: .disconnected
            )
        )
        let outcome = try await broker.submit(
            disconnectedOCR,
            receivedAt: now.addingTimeInterval(1)
        )

        XCTAssertEqual(outcome.route, .analyzed)
        XCTAssertNil(outcome.event.url)
        let callCount = await client.callCount()
        XCTAssertEqual(callCount, 2)
    }

    func testExpiredDOMCoverageDoesNotSuppressOCRAfterExtensionDisconnects() async throws {
        let client = RecordingStage2Client()
        let broker = InputBroker(
            stage2Client: client,
            configuration: InputBroker.Configuration(stage2Cooldown: 0)
        )
        let text = "CRA final notice: pay $500 immediately."
        let now = Date(timeIntervalSince1970: 4_950)
        _ = try await broker.submit(
            browserDOMEvent(
                text: text,
                applicationBundleID: "com.apple.Safari",
                windowID: "safari-window",
                tabID: "tab-1",
                url: "https://notice.example.test"
            ),
            receivedAt: now
        )
        let ocr = InputEvent(
            source: .screenOCR,
            applicationBundleID: "com.apple.Safari",
            windowID: "safari-window",
            windowTitle: "Immigration notice",
            text: text,
            metadata: InputMetadata(ocrConfidence: 0.95)
        )

        let outcome = try await broker.submit(ocr, receivedAt: now.addingTimeInterval(30))

        XCTAssertEqual(outcome.route, .analyzed)
        XCTAssertNil(outcome.event.url)
        let callCount = await client.callCount()
        XCTAssertEqual(callCount, 2)
    }

    func testBrowserFallbackSurfacesNeverSuppressMatchingOCR() async throws {
        let fallbackKinds: [BrowserContentKind] = [
            .pdf,
            .permissionDialog,
            .image,
            .extensionRestrictedPage,
        ]
        for (index, kind) in fallbackKinds.enumerated() {
            let client = RecordingStage2Client()
            let broker = InputBroker(
                stage2Client: client,
                configuration: InputBroker.Configuration(stage2Cooldown: 0)
            )
            let text = "CRA final notice: pay $500 immediately."
            let now = Date(timeIntervalSince1970: 5_100 + Double(index * 100))
            _ = try await broker.submit(
                browserDOMEvent(
                    text: text,
                    applicationBundleID: "com.apple.Safari",
                    windowID: "safari-window",
                    tabID: "tab-1",
                    url: "https://notice.example.test"
                ),
                receivedAt: now
            )
            let fallbackOCR = InputEvent(
                source: .screenOCR,
                applicationBundleID: "com.apple.Safari",
                windowID: "safari-window",
                windowTitle: "Immigration notice",
                text: text,
                metadata: InputMetadata(
                    ocrConfidence: 0.95,
                    browserContentKind: kind
                )
            )

            let outcome = try await broker.submit(
                fallbackOCR,
                receivedAt: now.addingTimeInterval(1)
            )

            XCTAssertEqual(outcome.route, .analyzed, "Unexpected suppression for \(kind)")
            let callCount = await client.callCount()
            XCTAssertEqual(callCount, 2)
        }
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

    func testClearingTransientStateRemovesDuplicateHashes() async throws {
        let broker = InputBroker(stage2Client: RecordingStage2Client())
        let event = InputEvent(
            source: .pastedText,
            text: "Please review this ordinary appointment reminder."
        )
        let now = Date(timeIntervalSince1970: 1_800_000_000)

        let first = try await broker.submit(event, receivedAt: now)
        let duplicate = try await broker.submit(event, receivedAt: now.addingTimeInterval(1))
        await broker.clearTransientState()
        let afterClear = try await broker.submit(event, receivedAt: now.addingTimeInterval(2))

        XCTAssertEqual(first.route, .noAnalysis)
        XCTAssertEqual(duplicate.route, .duplicateSuppressed)
        XCTAssertEqual(afterClear.route, .noAnalysis)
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

    private func browserDOMEvent(
        text: String,
        applicationBundleID: String,
        windowID: String,
        tabID: String,
        url: String
    ) -> InputEvent {
        InputEvent(
            source: .browserDOMReservedForFutureUse,
            applicationBundleID: applicationBundleID,
            windowID: windowID,
            windowTitle: "Immigration notice",
            browserTabID: tabID,
            url: url,
            text: text,
            metadata: InputMetadata(
                browserContentKind: .visiblePage,
                browserExtensionConnection: .connected,
                sourceSpecific: ["dom_visible_text_hash": TextNormalizer.normalizedHash(text)]
            )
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
