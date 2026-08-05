import Combine
import CoreGraphics
import Foundation

@MainActor
final class AppModel: ObservableObject {
    @Published private(set) var status: AppStatus = .stopped
    @Published private(set) var monitoringSessionActive = false
    @Published private(set) var capturePaused = false
    @Published private(set) var result: ScamAnalysisResult?
    @Published private(set) var errorMessage: String?
    @Published private(set) var availableDisplays: [CaptureDisplayOption] = []
    @Published private(set) var latestChangeReport: ChangedRegionReport?
    @Published private(set) var latestBrokerRoute: InputBrokerRoute?
    @Published private(set) var latestDiagnostics: BrokerDiagnostics?
    @Published var pasteText = ""
    @Published var showsPermissionScreen = false
    @Published var showsCaptureSelection = false
    @Published var captureMode: CaptureMode = .applications
    @Published var selectedDisplayIDs: Set<CGDirectDisplayID> = []
    @Published var outputLanguage: AppLanguage {
        didSet {
            languageDefaults.set(outputLanguage.rawValue, forKey: AppLanguage.storageKey)
        }
    }

    private let inputBroker: any InputBrokering
    private let permission: any ScreenRecordingPermissionProviding
    private let captureCoordinator: any ScreenCaptureCoordinating
    private let ocrService: any OCRServicing
    private let languageDefaults: UserDefaults
    private var browserBridgeServices: [SafariAppBridgeService] = []
    private var ocrTask: Task<Void, Never>?
    private var ocrTaskID: UUID?

    convenience init() {
#if DEBUG
        let inferenceSidecar = LocalInferenceSidecar()
#else
        let inferenceSidecar: LocalInferenceSidecar? = nil
#endif
        self.init(
            client: UnixSocketClient(),
            permission: ScreenRecordingPermission(),
            captureCoordinator: ScreenCaptureCoordinator(),
            ocrService: VisionOCRService(),
            inferenceSidecar: inferenceSidecar,
            enableSafariBridge: true
        )
    }

    convenience init(
        client: any AnalysisClient,
        permission: any ScreenRecordingPermissionProviding
    ) {
        self.init(
            client: client,
            permission: permission,
            captureCoordinator: ScreenCaptureCoordinator(),
            ocrService: VisionOCRService()
        )
    }

    init(
        client: any AnalysisClient,
        permission: any ScreenRecordingPermissionProviding,
        captureCoordinator: any ScreenCaptureCoordinating,
        ocrService: any OCRServicing = VisionOCRService(),
        inferenceSidecar: LocalInferenceSidecar? = nil,
        inputBroker: (any InputBrokering)? = nil,
        enableSafariBridge: Bool = false,
        languageDefaults: UserDefaults = .standard
    ) {
        self.languageDefaults = languageDefaults
        outputLanguage = AppLanguage.saved(in: languageDefaults)
        self.permission = permission
        self.captureCoordinator = captureCoordinator
        self.ocrService = ocrService
        self.inputBroker = inputBroker ?? InputBroker(
            stage2Client: client,
            prepareStage2: {
                if let inferenceSidecar {
                    try await inferenceSidecar.start()
                }
            }
        )
        inferenceSidecar?.modelLoadingHandler = { [weak self] isLoading in
            guard let self else { return }
            if isLoading {
                self.status = .loadingModel
            } else if self.status == .loadingModel {
                self.status = .processing
            }
        }
        captureCoordinator.eventHandler = { [weak self] event in
            self?.handleCaptureEvent(event)
        }
        if enableSafariBridge {
            let socketURLs = [
                SafariBridgeSocketLocation.socketURL(),
                ChromeBridgeSocketLocation.socketURL(),
            ]
            browserBridgeServices = socketURLs.compactMap { socketURL in
                guard let socketURL else { return nil }
                return SafariAppBridgeService(socketURL: socketURL) { [weak self] request in
                    guard let self else {
                        return .failure(.unavailable, errorCode: "app_model_unavailable")
                    }
                    return await self.handleSafariBridgeRequest(request)
                }
            }
            browserBridgeServices.forEach { $0.start() }
        }
    }

    var isWatchingActive: Bool {
        monitoringSessionActive && !capturePaused
    }

    var canStart: Bool {
        !monitoringSessionActive || capturePaused
    }

    var canPause: Bool {
        monitoringSessionActive && !capturePaused
    }

    var canStop: Bool {
        monitoringSessionActive
    }

    var canAnalyzePaste: Bool {
        !pasteText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && status != .processing
            && status != .loadingModel
    }

    func startWatching() async {
        errorMessage = nil
        if monitoringSessionActive && capturePaused {
            do {
                try await captureCoordinator.resume()
                capturePaused = false
                status = .watching
            } catch {
                handleCaptureFailure(error)
            }
            return
        }

        guard permission.hasAccess() else {
            status = .requestingPermission
            showsPermissionScreen = true
            return
        }

        status = .stopped
        showsPermissionScreen = false
        showsCaptureSelection = true
    }

    func requestScreenRecordingAccess() async {
        status = .requestingPermission
        if permission.requestAccess() {
            status = .stopped
            showsPermissionScreen = false
            showsCaptureSelection = true
            errorMessage = nil
        } else {
            errorMessage = String(
                localized: "Screen Recording permission was denied. Allow Scam Triage in System Settings, then try again.",
                locale: outputLanguage.locale
            )
        }
    }

    func openScreenRecordingSettings() {
        permission.openSettings()
    }

    func pause() async {
        guard monitoringSessionActive else { return }
        do {
            cancelOCR()
            try await captureCoordinator.pause()
            capturePaused = true
            status = .paused
        } catch {
            handleCaptureFailure(error)
        }
    }

    func stop() async {
        cancelOCR()
        monitoringSessionActive = false
        capturePaused = false
        status = .stopped
        errorMessage = nil
        showsPermissionScreen = false
        showsCaptureSelection = false
        latestChangeReport = nil
        latestBrokerRoute = nil
        latestDiagnostics = nil
        await captureCoordinator.stop()
        await inputBroker.clearTransientState()
    }

    func loadAvailableDisplays() async {
        do {
            availableDisplays = try await captureCoordinator.availableDisplays()
            selectedDisplayIDs.formIntersection(Set(availableDisplays.map(\.id)))
            if selectedDisplayIDs.isEmpty, let first = availableDisplays.first {
                selectedDisplayIDs.insert(first.id)
            }
        } catch {
            handleCaptureFailure(error)
        }
    }

    func confirmCaptureSelection() async {
        errorMessage = nil
        showsCaptureSelection = false
        if captureMode == .multipleDisplays {
            do {
                try await captureCoordinator.startDisplays(ids: selectedDisplayIDs)
            } catch {
                handleCaptureFailure(error)
            }
        } else {
            captureCoordinator.presentSystemPicker(for: captureMode)
        }
    }

    func useClipboardText(_ text: String?) {
        pasteText = text ?? ""
    }

    func analyzePastedText() async {
        let text = pasteText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, status != .processing, status != .loadingModel else { return }

        status = .processing
        errorMessage = nil
        result = nil

        let event = InputEvent(
            source: .pastedText,
            text: text,
            language: outputLanguage.rawValue
        )

        do {
            let outcome = try await inputBroker.submit(event)
            try handleBrokerOutcome(outcome)
        } catch {
            status = .error
            errorMessage = error.localizedDescription
        }
    }

    func dismissResult() {
        result = nil
        if status == .warning {
            status = monitoringSessionActive ? (capturePaused ? .paused : .watching) : .stopped
        }
    }

    func handleSafariBridgeRequest(_ request: SafariBridgeRequest) async -> SafariBridgeResponse {
        let envelope = SafariNativeRequestEnvelope(
            schemaVersion: request.schemaVersion,
            type: .analyzePage,
            requestId: request.requestId,
            browser: request.browser,
            windowId: request.windowId,
            tabId: request.tabId,
            state: request.pageState
        )
        do {
            try SafariNativeMessageValidator.validate(envelope)
        } catch let error as SafariNativeValidationError {
            return .failure(
                .invalidMessage,
                requestId: request.requestId,
                errorCode: error.rawValue
            )
        } catch {
            return .failure(
                .invalidMessage,
                requestId: request.requestId,
                errorCode: "invalid_bridge_request"
            )
        }

        guard let requestID = UUID(uuidString: request.requestId),
              let capturedAt = SafariNativeMessageValidator.parseTimestamp(
                request.pageState.capturedAt
              ) else {
            return .failure(
                .invalidMessage,
                requestId: request.requestId,
                errorCode: "invalid_request_context"
            )
        }

        let page = request.pageState
        let event = InputEvent(
            requestID: requestID,
            source: .browserDOMReservedForFutureUse,
            capturedAt: capturedAt,
            applicationBundleID: request.browser.applicationBundleIdentifier,
            windowID: request.windowId,
            windowTitle: page.title,
            browserTabID: request.tabId,
            url: page.url,
            text: page.analysisText,
            language: outputLanguage.rawValue,
            metadata: InputMetadata(
                browserContentKind: .visiblePage,
                browserExtensionConnection: .connected,
                sourceSpecific: [
                    "browser": request.browser.rawValue,
                    "dom_visible_text_hash": TextNormalizer.normalizedHash(page.visibleText),
                    "extension_content_hash": page.normalizedContentHash,
                    "trigger": page.trigger,
                    "link_count": String(page.links.count),
                    "form_field_types": page.formFields.map(\.type).joined(separator: ","),
                    "truncated": String(page.truncated),
                ]
            )
        )

        do {
            let outcome = try await inputBroker.submit(event)
            try handleBrokerOutcome(outcome)
            return SafariBridgeResponse(
                schemaVersion: safariBridgeSchemaVersion,
                connectionState: .connected,
                accepted: true,
                duplicate: outcome.route == .duplicateSuppressed
                    || outcome.route == .lowerPrioritySuppressed,
                route: outcome.route.rawValue,
                requestId: request.requestId,
                analysisResult: outcome.analysisResult.map(SafariAnalysisResultPayload.init),
                errorCode: nil
            )
        } catch {
            return .failure(
                .connected,
                requestId: request.requestId,
                errorCode: "analysis_failed"
            )
        }
    }

    private func handleCaptureEvent(_ event: CaptureCoordinatorEvent) {
        switch event {
        case .started:
            monitoringSessionActive = true
            capturePaused = false
            status = .watching
            errorMessage = nil
            showsCaptureSelection = false
        case .pausedForLock:
            if monitoringSessionActive {
                capturePaused = true
                status = .paused
            }
        case .resumedAfterUnlock:
            if monitoringSessionActive {
                capturePaused = false
                status = .watching
            }
        case let .regionsChanged(report):
            latestChangeReport = report
        case let .ocrRequested(frame):
            analyzeOCRFrameWhenReady(frame)
        case let .failed(message):
            cancelOCR()
            monitoringSessionActive = false
            capturePaused = false
            status = .error
            errorMessage = message
            Task { await captureCoordinator.stop() }
        }
    }

    private func handleCaptureFailure(_ error: any Error) {
        cancelOCR()
        monitoringSessionActive = false
        capturePaused = false
        status = .error
        errorMessage = error.localizedDescription
        Task { await captureCoordinator.stop() }
    }

    private func analyzeOCRFrameWhenReady(_ frame: OCRFrame) {
        // Keep at most one in-memory frame in the OCR/inference path. A later comparison frame
        // will be considered after this task releases its image and text.
        guard ocrTask == nil, monitoringSessionActive, !capturePaused else { return }
        let taskID = UUID()
        ocrTaskID = taskID
        ocrTask = Task { [weak self] in
            guard let self else { return }
            await self.analyzeOCRFrame(frame)
            if self.ocrTaskID == taskID {
                self.ocrTask = nil
                self.ocrTaskID = nil
            }
        }
    }

    private func analyzeOCRFrame(_ frame: OCRFrame) async {
        do {
            let ocr = try await ocrService.recognizeText(
                in: frame.image,
                changedRectangles: frame.changedRectangles,
                recognitionLanguages: []
            )
            guard !Task.isCancelled, monitoringSessionActive, !capturePaused else { return }
            guard !ocr.recognizedText.isEmpty else { return }

            let event = InputEvent(
                source: .screenOCR,
                applicationBundleID: frame.applicationBundleID,
                windowID: frame.windowID,
                windowTitle: frame.windowTitle,
                displayID: frame.displayID,
                text: ocr.recognizedText,
                language: outputLanguage.rawValue,
                metadata: InputMetadata(
                    ocrConfidence: ocr.confidence,
                    sourceSpecific: [
                        "capture_source_name": frame.sourceName,
                        "changed_rectangle_count": String(frame.changedRectangles.count),
                        "ocr_language": ocr.language ?? "unknown",
                    ]
                )
            )
            let outcome = try await inputBroker.submit(event)
            guard !Task.isCancelled, monitoringSessionActive, !capturePaused else { return }
            try handleBrokerOutcome(outcome)
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled, monitoringSessionActive else { return }
            status = .error
            errorMessage = error.localizedDescription
        }
    }

    private func updateStatus(for analysis: ScamAnalysisResult) {
        if analysis.verdict == .scam || analysis.verdict == .suspicious {
            status = .warning
        } else if monitoringSessionActive {
            status = capturePaused ? .paused : .watching
        } else {
            status = .stopped
        }
    }

    private func handleBrokerOutcome(_ outcome: InputBrokerOutcome) throws {
        latestBrokerRoute = outcome.route
        latestDiagnostics = outcome.diagnostics
        errorMessage = nil
        if let analysis = outcome.analysisResult {
            guard analysis.isValid(for: outcome.event) else {
                throw IPCError.invalidResponse(ValidationError.invalidResult)
            }
            result = analysis
            updateStatus(for: analysis)
        } else if monitoringSessionActive {
            status = capturePaused ? .paused : .watching
        } else {
            status = .stopped
        }
    }

    private func cancelOCR() {
        ocrTask?.cancel()
        ocrTask = nil
        ocrTaskID = nil
    }
}

private enum ValidationError: Error {
    case invalidResult
}

private extension ScamAnalysisResult {
    func isValid(for event: InputEvent) -> Bool {
        redFlags.count <= 3
            && (0...1).contains(confidence)
            && source == event.source
            && !scamType.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !nextStep.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && redFlags.allSatisfy { flag in
                !flag.quote.isEmpty
                    && !flag.reason.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    && event.text.contains(flag.quote)
            }
    }
}

private extension SafariAnalysisResultPayload {
    init(_ result: ScamAnalysisResult) {
        self.init(
            verdict: result.verdict.rawValue,
            scamType: result.scamType,
            redFlags: result.redFlags.map {
                SafariAnalysisRedFlagPayload(
                    quote: $0.quote,
                    reason: $0.reason,
                    startSeconds: $0.startSeconds,
                    endSeconds: $0.endSeconds
                )
            },
            nextStep: result.nextStep,
            language: result.language,
            confidence: result.confidence,
            source: result.source.rawValue,
            gateCategories: result.gateCategories
        )
    }
}
