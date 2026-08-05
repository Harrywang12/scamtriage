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

    private struct BrowserDOMIdentity: Hashable {
        let applicationIdentity: String
        let normalizedWindowTitle: String
        let normalizedTextHash: String
    }

    private let stage2Client: any AnalysisClient
    private let configuration: Configuration
    private let gate: DeterministicHeuristicGate
    private let prepareStage2: Stage2Preparation
    private var duplicateTimestamps: [DuplicateIdentity: Date] = [:]
    private var stage2Timestamps: [SourceContext: Date] = [:]
    private var browserDOMTimestamps: [BrowserDOMIdentity: Date] = [:]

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
        let event = submittedEvent.normalizedForBroker()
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
        pruneState(at: receivedAt)

        if routedEvent.source == .screenOCR,
           let browserIdentity = browserDOMIdentity(
            for: routedEvent,
            normalizedTextHash: gateResult.normalizedTextHash
           ), browserDOMTimestamps[browserIdentity] != nil {
            return outcome(
                event: routedEvent,
                gateResult: gateResult,
                route: .lowerPrioritySuppressed,
                analysisResult: nil
            )
        }

        if routedEvent.source == .browserDOMReservedForFutureUse,
           let browserIdentity = browserDOMIdentity(
            for: routedEvent,
            normalizedTextHash: routedEvent.metadata.sourceSpecific["dom_visible_text_hash"]
                ?? gateResult.normalizedTextHash
           ) {
            browserDOMTimestamps[browserIdentity] = receivedAt
        }

        if let previous = duplicateTimestamps[duplicateIdentity],
           receivedAt.timeIntervalSince(previous) < configuration.duplicateWindow {
            duplicateTimestamps[duplicateIdentity] = receivedAt
            return outcome(
                event: routedEvent,
                gateResult: gateResult,
                route: .duplicateSuppressed,
                analysisResult: nil
            )
        }
        duplicateTimestamps[duplicateIdentity] = receivedAt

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
        browserDOMTimestamps.removeAll(keepingCapacity: false)
    }

    private func sourceContext(for event: InputEvent) -> SourceContext {
        let applicationIdentity = event.applicationBundleID ?? ""
        let windowOrTabIdentity: String
        if let browserTabID = event.browserTabID {
            windowOrTabIdentity = "tab:\(browserTabID)"
        } else if let windowID = event.windowID {
            windowOrTabIdentity = "window-id:\(windowID)"
        } else if let windowTitle = event.windowTitle {
            windowOrTabIdentity = "window-title:\(windowTitle)"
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
        browserDOMTimestamps = browserDOMTimestamps.filter {
            now.timeIntervalSince($0.value) < configuration.duplicateWindow
        }
    }

    private func browserDOMIdentity(
        for event: InputEvent,
        normalizedTextHash: String
    ) -> BrowserDOMIdentity? {
        let browserBundleIDs = Set([
            "com.apple.Safari",
            "com.google.Chrome",
            "org.chromium.Chromium",
        ])
        guard let applicationBundleID = event.applicationBundleID,
              browserBundleIDs.contains(applicationBundleID),
              let windowTitle = event.windowTitle,
              !TextNormalizer.normalize(windowTitle).isEmpty else {
            return nil
        }
        return BrowserDOMIdentity(
            applicationIdentity: applicationBundleID,
            normalizedWindowTitle: TextNormalizer.matchingText(windowTitle),
            normalizedTextHash: normalizedTextHash
        )
    }

    private func lowConfidenceResult(
        for event: InputEvent,
        gateResult: GateResult
    ) -> ScamAnalysisResult {
        ScamAnalysisResult(
            verdict: .uncertain,
            scamType: "Low-confidence OCR",
            redFlags: [],
            nextStep: "Check the original message or paste its text before taking action.",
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
