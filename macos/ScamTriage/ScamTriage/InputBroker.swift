import Foundation

nonisolated enum InputBrokerRoute: String, Codable, Sendable {
    case noAnalysis = "no_analysis"
    case duplicateSuppressed = "duplicate_suppressed"
    case lowerPrioritySuppressed = "lower_priority_suppressed"
    case cooldownPreventedStage2 = "cooldown_prevented_stage_2"
    case lowConfidenceUncertain = "low_confidence_uncertain"
    case analyzed
}

nonisolated struct BrokerDiagnostics: Equatable, Sendable {
    let source: InputSource
    let normalizedTextHash: String
    let firedCategories: [Stage1Category]
    let categoryEvidence: [Stage1Category: [CategoryEvidence]]
    let gateScore: Int
    let escalated: Bool
    let suppressedAsDuplicate: Bool
    let cooldownPreventedStage2: Bool
    let ocrConfidence: Double?
    let finalResult: ScamAnalysisResult?
}

nonisolated struct InputBrokerOutcome: Equatable, Sendable {
    let event: InputEvent
    let gateResult: GateResult
    let route: InputBrokerRoute
    let analysisResult: ScamAnalysisResult?
    let diagnostics: BrokerDiagnostics
}

protocol InputBrokering: Sendable {
    func submit(_ event: InputEvent, receivedAt: Date) async throws -> InputBrokerOutcome
    func clearTransientState() async
}

extension InputBrokering {
    func submit(_ event: InputEvent) async throws -> InputBrokerOutcome {
        try await submit(event, receivedAt: Date())
    }
}

actor InputBroker: InputBrokering {
    nonisolated struct Configuration: Equatable, Sendable {
        var duplicateWindow: TimeInterval = 30
        var stage2Cooldown: TimeInterval = 8
        var minimumOCRConfidence = 0.35

        init(
            duplicateWindow: TimeInterval = 30,
            stage2Cooldown: TimeInterval = 8,
            minimumOCRConfidence: Double = 0.35
        ) {
            precondition(duplicateWindow >= 0)
            precondition(stage2Cooldown >= 0)
            precondition((0...1).contains(minimumOCRConfidence))
            self.duplicateWindow = duplicateWindow
            self.stage2Cooldown = stage2Cooldown
            self.minimumOCRConfidence = minimumOCRConfidence
        }
    }

    typealias Stage2Preparation = @Sendable () async throws -> Void

    private struct SourceContext: Hashable {
        let source: InputSource
        let applicationIdentity: String
        let windowOrTabIdentity: String
    }

    private struct DuplicateIdentity: Hashable {
        let normalizedTextHash: String
        let context: SourceContext
    }

    private struct CoordinationContext: Hashable, Sendable {
        let applicationIdentity: String
        let windowIdentity: String?
        let normalizedWindowTitle: String?
        let tabIdentity: String?
    }

    private struct RepresentationRecord: Sendable {
        let source: InputSource
        let priority: Int
        let context: CoordinationContext
        let normalizedTextHash: String
        let url: String?
        let browserContentKind: BrowserContentKind?
        let browserExtensionConnection: BrowserExtensionConnection?
        let receivedAt: Date
    }

    private struct CoordinationDecision {
        let mergedURL: String?
        let suppressAsLowerPriority: Bool
    }

    private let stage2Client: any AnalysisClient
    private let configuration: Configuration
    private let gate: DeterministicHeuristicGate
    private let prepareStage2: Stage2Preparation
    private var duplicateTimestamps: [DuplicateIdentity: Date] = [:]
    private var stage2Timestamps: [SourceContext: Date] = [:]
    private var representations: [RepresentationRecord] = []

    init(
        stage2Client: any AnalysisClient,
        configuration: Configuration = Configuration(),
        gate: DeterministicHeuristicGate = DeterministicHeuristicGate(),
        prepareStage2: @escaping Stage2Preparation = {}
    ) {
        self.stage2Client = stage2Client
        self.configuration = configuration
        self.gate = gate
        self.prepareStage2 = prepareStage2
    }

    func submit(_ submittedEvent: InputEvent, receivedAt: Date) async throws -> InputBrokerOutcome {
        var event = submittedEvent.normalizedForBroker()
        pruneState(at: receivedAt)
        let representationHash = normalizedRepresentationHash(for: event)
        let coordination = coordinationDecision(
            for: event,
            normalizedTextHash: representationHash
        )
        event = event.withURL(coordination.mergedURL)
        let gateResult = gate.evaluate(event)
        let lowConfidence = event.metadata.ocrConfidence.map {
            $0 < configuration.minimumOCRConfidence
        } ?? false
        let routedEvent = event.withGateResult(gateResult, lowConfidence: lowConfidence)
        let context = sourceContext(for: routedEvent)
        let duplicateIdentity = DuplicateIdentity(
            normalizedTextHash: gateResult.normalizedTextHash,
            context: context
        )

        if coordination.suppressAsLowerPriority {
            return outcome(
                event: routedEvent,
                gateResult: gateResult,
                route: .lowerPrioritySuppressed,
                analysisResult: nil
            )
        }

        if let previous = duplicateTimestamps[duplicateIdentity],
           receivedAt.timeIntervalSince(previous) < configuration.duplicateWindow {
            // The timestamp deliberately is not refreshed here. Sliding it on
            // every suppressed frame kept content that stays on screen — with
            // any incidental pixel change nearby — permanently inside the
            // duplicate window, so a persistent threat was analyzed once and
            // never re-reported. The window now runs from the last analysis.
            return outcome(
                event: routedEvent,
                gateResult: gateResult,
                route: .duplicateSuppressed,
                analysisResult: nil
            )
        }
        duplicateTimestamps[duplicateIdentity] = receivedAt
        recordRepresentation(
            routedEvent,
            normalizedTextHash: representationHash,
            receivedAt: receivedAt
        )

        if lowConfidence {
            let result = lowConfidenceResult(for: routedEvent, gateResult: gateResult)
            return outcome(
                event: routedEvent,
                gateResult: gateResult,
                route: .lowConfidenceUncertain,
                analysisResult: result
            )
        }

        guard gateResult.escalated else {
            return outcome(
                event: routedEvent,
                gateResult: gateResult,
                route: .noAnalysis,
                analysisResult: nil
            )
        }

        if let previous = stage2Timestamps[context],
           receivedAt.timeIntervalSince(previous) < configuration.stage2Cooldown {
            return outcome(
                event: routedEvent,
                gateResult: gateResult,
                route: .cooldownPreventedStage2,
                analysisResult: nil
            )
        }

        // Reserve the context before suspension so concurrent submissions cannot bypass cooldown.
        stage2Timestamps[context] = receivedAt
        try await prepareStage2()
        let analysis = try await stage2Client.analyze(routedEvent)
        return outcome(
            event: routedEvent,
            gateResult: gateResult,
            route: .analyzed,
            analysisResult: analysis
        )
    }

    func clearTransientState() {
        duplicateTimestamps.removeAll(keepingCapacity: false)
        stage2Timestamps.removeAll(keepingCapacity: false)
        representations.removeAll(keepingCapacity: false)
    }

    private func sourceContext(for event: InputEvent) -> SourceContext {
        let applicationIdentity = normalizedIdentifier(event.applicationBundleID) ?? ""
        let windowOrTabIdentity: String
        if let browserTabID = event.browserTabID {
            windowOrTabIdentity = "tab:\(TextNormalizer.matchingText(browserTabID))"
        } else if let windowID = event.windowID {
            windowOrTabIdentity = "window-id:\(TextNormalizer.matchingText(windowID))"
        } else if let windowTitle = event.windowTitle {
            windowOrTabIdentity = "window-title:\(TextNormalizer.matchingText(windowTitle))"
        } else if let displayID = event.displayID {
            windowOrTabIdentity = "display:\(displayID)"
        } else {
            windowOrTabIdentity = ""
        }
        return SourceContext(
            source: event.source,
            applicationIdentity: applicationIdentity,
            windowOrTabIdentity: windowOrTabIdentity
        )
    }

    private func pruneState(at now: Date) {
        duplicateTimestamps = duplicateTimestamps.filter {
            now.timeIntervalSince($0.value) < configuration.duplicateWindow
        }
        stage2Timestamps = stage2Timestamps.filter {
            now.timeIntervalSince($0.value) < configuration.stage2Cooldown
        }
        representations = representations.filter {
            now.timeIntervalSince($0.receivedAt) < configuration.duplicateWindow
        }
    }

    private func coordinationDecision(
        for event: InputEvent,
        normalizedTextHash: String
    ) -> CoordinationDecision {
        guard let context = coordinationContext(for: event) else {
            return CoordinationDecision(mergedURL: event.url, suppressAsLowerPriority: false)
        }
        let matches = representations.filter { record in
            record.source != event.source
                && record.normalizedTextHash == normalizedTextHash
                && contextsMayRepresentSameContent(
                    record,
                    incomingSource: event.source,
                    incomingContext: context
                )
        }
        guard !matches.isEmpty, !hasAmbiguousBrowserTabs(matches, incoming: context) else {
            return CoordinationDecision(mergedURL: event.url, suppressAsLowerPriority: false)
        }

        let eligibleMatches = matches.filter { permitsSuppression(of: event, by: $0) }
        let canonical = eligibleMatches.sorted { lhs, rhs in
            if lhs.priority != rhs.priority { return lhs.priority > rhs.priority }
            return lhs.receivedAt > rhs.receivedAt
        }.first
        let mergedURL = event.url ?? canonical?.url
        let incomingPriority = sourcePriority(event.source)
        let suppress = eligibleMatches.contains { record in
            record.priority >= incomingPriority
        }
        return CoordinationDecision(
            mergedURL: mergedURL,
            suppressAsLowerPriority: suppress
        )
    }

    private func recordRepresentation(
        _ event: InputEvent,
        normalizedTextHash: String,
        receivedAt: Date
    ) {
        guard let context = coordinationContext(for: event) else { return }
        representations.removeAll { record in
            record.source == event.source
                && record.normalizedTextHash == normalizedTextHash
                && record.context == context
        }
        representations.append(
            RepresentationRecord(
                source: event.source,
                priority: sourcePriority(event.source),
                context: context,
                normalizedTextHash: normalizedTextHash,
                url: event.url,
                browserContentKind: event.metadata.browserContentKind,
                browserExtensionConnection: event.metadata.browserExtensionConnection,
                receivedAt: receivedAt
            )
        )
    }

    private func coordinationContext(for event: InputEvent) -> CoordinationContext? {
        guard let applicationIdentity = normalizedIdentifier(event.applicationBundleID) else {
            return nil
        }
        return CoordinationContext(
            applicationIdentity: applicationIdentity,
            windowIdentity: normalizedIdentifier(event.windowID),
            normalizedWindowTitle: event.windowTitle.flatMap { title in
                let normalized = TextNormalizer.matchingText(title)
                return normalized.isEmpty ? nil : normalized
            },
            tabIdentity: normalizedIdentifier(event.browserTabID)
        )
    }

    private func contextsMayRepresentSameContent(
        _ existing: RepresentationRecord,
        incomingSource: InputSource,
        incomingContext: CoordinationContext
    ) -> Bool {
        let existingContext = existing.context
        guard existingContext.applicationIdentity == incomingContext.applicationIdentity else {
            return false
        }
        if let existingTab = existingContext.tabIdentity,
           let incomingTab = incomingContext.tabIdentity,
           existingTab != incomingTab {
            return false
        }

        let crossesBrowserDOMBoundary = existing.source == .browserDOMReservedForFutureUse
            || incomingSource == .browserDOMReservedForFutureUse
        if crossesBrowserDOMBoundary,
           let existingTitle = existingContext.normalizedWindowTitle,
           let incomingTitle = incomingContext.normalizedWindowTitle {
            // WebExtension window IDs and ScreenCaptureKit window IDs are different namespaces.
            return existingTitle == incomingTitle
        }
        if let existingWindow = existingContext.windowIdentity,
           let incomingWindow = incomingContext.windowIdentity {
            return existingWindow == incomingWindow
        }
        guard let existingTitle = existingContext.normalizedWindowTitle,
              let incomingTitle = incomingContext.normalizedWindowTitle else {
            return false
        }
        return existingTitle == incomingTitle
    }

    private func hasAmbiguousBrowserTabs(
        _ matches: [RepresentationRecord],
        incoming: CoordinationContext
    ) -> Bool {
        guard incoming.tabIdentity == nil else { return false }
        let matchedTabs = Set(matches.compactMap(\.context.tabIdentity))
        return matchedTabs.count > 1
    }

    private func permitsSuppression(
        of incoming: InputEvent,
        by existing: RepresentationRecord
    ) -> Bool {
        guard existing.source == .browserDOMReservedForFutureUse,
              isBrowserOCR(incoming) else {
            return true
        }
        guard existing.browserExtensionConnection != .disconnected,
              existing.browserContentKind != .pdf,
              existing.browserContentKind != .permissionDialog,
              existing.browserContentKind != .image,
              existing.browserContentKind != .extensionRestrictedPage,
              incoming.metadata.browserExtensionConnection != .disconnected,
              incoming.metadata.browserContentKind != .pdf,
              incoming.metadata.browserContentKind != .permissionDialog,
              incoming.metadata.browserContentKind != .image,
              incoming.metadata.browserContentKind != .extensionRestrictedPage,
              !looksLikePDF(incoming) else {
            return false
        }
        return true
    }

    private func isBrowserOCR(_ event: InputEvent) -> Bool {
        (event.source == .screenOCR || event.source == .manualScan)
            && Self.browserBundleIDs.contains(event.applicationBundleID ?? "")
    }

    private func looksLikePDF(_ event: InputEvent) -> Bool {
        let title = TextNormalizer.matchingText(event.windowTitle ?? "")
        let url = event.url?.lowercased() ?? ""
        return title.hasSuffix(".pdf") || url.hasSuffix(".pdf") || url.contains(".pdf?")
    }

    private func normalizedRepresentationHash(for event: InputEvent) -> String {
        if event.source == .browserDOMReservedForFutureUse,
           let visibleTextHash = event.metadata.sourceSpecific["dom_visible_text_hash"],
           visibleTextHash.range(of: "^[a-f0-9]{64}$", options: .regularExpression) != nil {
            return visibleTextHash
        }
        return TextNormalizer.normalizedHash(event.text)
    }

    private func sourcePriority(_ source: InputSource) -> Int {
        switch source {
        case .browserDOMReservedForFutureUse: 4
        case .accessibilityText: 3
        case .screenOCR, .manualScan: 2
        case .pastedText: 1
        case .audioTranscriptReservedForFutureUse: 0
        }
    }

    private func normalizedIdentifier(_ value: String?) -> String? {
        guard let value else { return nil }
        let normalized = TextNormalizer.matchingText(value)
        return normalized.isEmpty ? nil : normalized
    }

    private nonisolated static let browserBundleIDs = Set([
        "com.apple.Safari",
        "com.google.Chrome",
        "org.chromium.Chromium",
    ])

    private func lowConfidenceResult(
        for event: InputEvent,
        gateResult: GateResult
    ) -> ScamAnalysisResult {
        ScamAnalysisResult(
            verdict: .uncertain,
            scamType: "Low-confidence OCR",
            redFlags: [],
            nextStep: NextStep.checkOriginalMessage.text(for: .english),
            nextStepID: NextStep.checkOriginalMessage.rawValue,
            language: event.language == "auto" ? "en" : event.language,
            confidence: event.metadata.ocrConfidence ?? 0,
            source: event.source,
            gateCategories: gateResult.firedCategories.map(\.rawValue)
        )
    }

    private func outcome(
        event: InputEvent,
        gateResult: GateResult,
        route: InputBrokerRoute,
        analysisResult: ScamAnalysisResult?
    ) -> InputBrokerOutcome {
        let diagnostics = BrokerDiagnostics(
            source: event.source,
            normalizedTextHash: gateResult.normalizedTextHash,
            firedCategories: gateResult.firedCategories,
            categoryEvidence: gateResult.categoryEvidence,
            gateScore: gateResult.score,
            escalated: gateResult.escalated,
            suppressedAsDuplicate: route == .duplicateSuppressed
                || route == .lowerPrioritySuppressed,
            cooldownPreventedStage2: route == .cooldownPreventedStage2,
            ocrConfidence: event.metadata.ocrConfidence,
            finalResult: analysisResult
        )
        return InputBrokerOutcome(
            event: event,
            gateResult: gateResult,
            route: route,
            analysisResult: analysisResult,
            diagnostics: diagnostics
        )
    }
}
