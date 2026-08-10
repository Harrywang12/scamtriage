import AppKit
import AVFoundation
import Combine
import CoreGraphics
import Foundation

@MainActor
final class AppModel: ObservableObject {
    @Published private(set) var status: AppStatus = .stopped
    @Published private(set) var monitoringSessionActive = false
    @Published private(set) var capturePaused = false
    @Published private(set) var pauseReason: CapturePauseReason?
    @Published private(set) var screenLocked = false
    @Published private(set) var result: ScamAnalysisResult?
    @Published private(set) var preliminaryResult: PreliminaryAnalysis?
    @Published private(set) var analysisNotice: AnalysisNotice?
    @Published private(set) var errorMessage: String?
    @Published private(set) var availableDisplays: [CaptureDisplayOption] = []
    @Published private(set) var latestChangeReport: ChangedRegionReport?
    @Published private(set) var notificationPermissionState: NotificationPermissionState = .unknown
    @Published private(set) var lastNotificationDeliveryFailure: String?
    @Published private(set) var lastScreenScanAt: Date?
    @Published private(set) var latestBrokerRoute: InputBrokerRoute?
    @Published private(set) var latestDiagnostics: BrokerDiagnostics?
    @Published private(set) var captureSelection = CaptureSelectionSnapshot.empty
    @Published private(set) var currentApplicationBundleID: String?
    @Published private(set) var currentApplicationName: String?
    @Published private(set) var currentWebsiteOrigin: String?
    @Published private(set) var pausedApplicationBundleIDs: Set<String> = []
    @Published private(set) var pausedWebsiteOrigins: Set<String> = []
    @Published private(set) var connectedBrowserExtensions: Set<String> = []
    @Published private(set) var retentionState: PrivacyRetentionState = .cleared
    @Published private(set) var audioLifecycleState: ASRLifecycleState = .unloaded
    @Published private(set) var audioProgress = 0.0
    @Published private(set) var importedAudioSession: ImportedAudioSession?
    @Published private(set) var audioErrorMessage: String?
    @Published private(set) var microphoneLastError: MicrophoneCaptureError?
    @Published private(set) var latestASRDiagnostics: ASRDiagnostics?
    @Published private(set) var isAnalyzingTranscript = false
    @Published private(set) var microphoneState: MicrophoneSessionState = .idle
    @Published private(set) var microphoneElapsedSeconds = 0.0
    @Published private(set) var microphoneTranscript: [EditableTranscriptSegment] = []
    @Published private(set) var microphoneTranscriptionState = "Waiting for speech"
    @Published private(set) var microphoneRiskState = "No risk signals yet"
    @Published private(set) var microphoneAnalysisResult: ScamAnalysisResult?
    /// The verdict from the call session that just ended, kept on screen after
    /// Stop so the finding can still be read instead of vanishing with the
    /// session. Only the verdict and its quoted evidence survive: the
    /// transcript, ring buffer, and audio are still wiped on stop.
    @Published private(set) var lastCallAnalysisResult: ScamAnalysisResult?
    @Published private(set) var isLocalASRActive = false
    @Published private(set) var isLocalVishingAnalysisActive = false
    @Published private(set) var audioChunkCount = 0
    @Published private(set) var audioBackpressureCount = 0
    @Published var showsCallConfirmation = false
    @Published private(set) var applicationAllowlist: Set<String>
    @Published private(set) var applicationDenylist: Set<String>
    @Published var pasteText = ""
    @Published var showsPermissionScreen = false
    @Published var showsCaptureSelection = false
    @Published var showsAudioImporter = false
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
    private var applicationPolicy: ApplicationPrivacyPolicy
    private let browserConnectionLifetime: TimeInterval
    private let audioDecoder: any AudioFileDecoding
    let audioPrivacyLimits: AudioPrivacyLimits
    private let audioClient: (any AudioTranscriptionClient)?
    private let liveAudioClient: (any LiveAudioTranscriptionClient)?
    private let vishingClient: (any AudioVishingClient)?
    private let microphonePermission: any MicrophonePermissionProviding
    private let microphoneCapture: any MicrophoneCapturing
    private let audioFileCreationAudit: any AudioFileCreationAuditing
    private let threatNotifier: any ThreatNotifying
    private let prepareLocalInference: () async throws -> Void
    private(set) var inferenceBackend: InferenceBackendKind
    private var browserBridgeServices: [SafariAppBridgeService] = []
    private var ocrTask: Task<Void, Never>?
    private var ocrTaskID: UUID?
    private let screenRescanInterval: TimeInterval
    private var rescanHeartbeatTask: Task<Void, Never>?
    private var timedPauseTask: Task<Void, Never>?
    private var browserConnectionExpiryTasks: [String: Task<Void, Never>] = [:]
    private var activationObserver: NSObjectProtocol?
    private var terminationObserver: NSObjectProtocol?
    private var audioTask: Task<Void, Never>?
    private var vishingTask: Task<Void, Never>?
    /// A transcript window arrived while an analysis was still running; the
    /// newest transcript is analyzed once that analysis returns.
    private var pendingVishingAnalysis = false
    private var microphoneTask: Task<Void, Never>?
    private var microphoneTimerTask: Task<Void, Never>?
    private var audioHealthTask: Task<Void, Never>?
    private var microphoneRingBuffer: PCM16KRingBuffer
    private var microphoneDeduplicator = TranscriptOverlapDeduplicator()
    private var microphoneSessionID: UUID?
    private var microphonePendingRequestID: UUID?
    private var pendingASRRequests = 0
    private var audioFileAuditSessionStarted = false
    private var statusBeforeModelLoad: AppStatus = .stopped
    // Mirrors the broker's own gate for the instant preliminary card only;
    // routing decisions remain the broker's.
    private let previewGate = DeterministicHeuristicGate()

    convenience init() {
        let audioLimits = AudioPrivacyLimits.fromEnvironment()
        let audioCredentials = AudioSessionCredentialStore()
        let audioSocket = UnixSocketClient(
            audioLimits: audioLimits,
            audioCredentialStore: audioCredentials
        )
        let inferenceSidecar = LocalInferenceSidecar()
        self.init(
            client: UnixSocketClient(),
            audioClient: audioSocket,
            liveAudioClient: audioSocket,
            vishingClient: audioSocket,
            audioDecoder: AVAudioFileDecoder(limits: audioLimits),
            audioPrivacyLimits: audioLimits,
            permission: ScreenRecordingPermission(),
            captureCoordinator: ScreenCaptureCoordinator(),
            ocrService: VisionOCRService(),
            inferenceSidecar: inferenceSidecar,
            enableSafariBridge: true,
            microphonePermission: SystemMicrophonePermission(),
            microphoneCapture: AVAudioEngineMicrophoneCapture(),
            threatNotifier: SystemThreatNotifier()
        )
    }

    convenience init(
        client: any AnalysisClient,
        permission: any ScreenRecordingPermissionProviding
    ) {
        self.init(
            client: client,
            audioClient: nil,
            vishingClient: nil,
            permission: permission,
            captureCoordinator: ScreenCaptureCoordinator(),
            ocrService: VisionOCRService()
        )
    }

    init(
        client: any AnalysisClient,
        audioClient: (any AudioTranscriptionClient)? = nil,
        liveAudioClient: (any LiveAudioTranscriptionClient)? = nil,
        vishingClient: (any AudioVishingClient)? = nil,
        audioDecoder: any AudioFileDecoding = AVAudioFileDecoder(),
        audioPrivacyLimits: AudioPrivacyLimits = .fromEnvironment(),
        permission: any ScreenRecordingPermissionProviding,
        captureCoordinator: any ScreenCaptureCoordinating,
        ocrService: any OCRServicing = VisionOCRService(),
        inferenceSidecar: LocalInferenceSidecar? = nil,
        inputBroker: (any InputBrokering)? = nil,
        enableSafariBridge: Bool = false,
        microphonePermission: (any MicrophonePermissionProviding)? = nil,
        microphoneCapture: (any MicrophoneCapturing)? = nil,
        audioFileCreationAudit: (any AudioFileCreationAuditing)? = nil,
        threatNotifier: (any ThreatNotifying)? = nil,
        localInferencePreparer: (() async throws -> Void)? = nil,
        languageDefaults: UserDefaults = .standard,
        ownBundleIdentifier: String? = Bundle.main.bundleIdentifier,
        browserConnectionLifetime: TimeInterval = 60,
        screenRescanInterval: TimeInterval = 12
    ) {
        self.screenRescanInterval = screenRescanInterval
        let policy = ApplicationPrivacyPolicy(
            defaults: languageDefaults,
            ownBundleIdentifier: ownBundleIdentifier
        )
        self.languageDefaults = languageDefaults
        applicationPolicy = policy
        applicationAllowlist = policy.allowlist
        applicationDenylist = policy.denylist
        self.browserConnectionLifetime = browserConnectionLifetime
        self.audioClient = audioClient
        self.liveAudioClient = liveAudioClient ?? (audioClient as? any LiveAudioTranscriptionClient)
        self.vishingClient = vishingClient
        self.audioDecoder = audioDecoder
        self.audioPrivacyLimits = audioPrivacyLimits
        microphoneRingBuffer = PCM16KRingBuffer(
            capacity: audioPrivacyLimits.effectiveRingBufferSamples,
            chunkSamples: audioPrivacyLimits.pcmChunkSamples,
            maximumQueuedChunks: audioPrivacyLimits.maximumQueuedChunks
        )
        self.microphonePermission = microphonePermission ?? SystemMicrophonePermission()
        self.microphoneCapture = microphoneCapture ?? AVAudioEngineMicrophoneCapture()
        self.audioFileCreationAudit = audioFileCreationAudit ?? AudioFileCreationAuditFactory.makeDefault()
        self.threatNotifier = threatNotifier ?? NoopThreatNotifier()
        self.prepareLocalInference = localInferencePreparer ?? {
            if let inferenceSidecar {
                try await inferenceSidecar.start()
            }
        }
        inferenceBackend = inferenceSidecar?.diagnosticsBackend ?? .externalLocal
        outputLanguage = AppLanguage.saved(in: languageDefaults)
        self.permission = permission
        self.captureCoordinator = captureCoordinator
        self.ocrService = ocrService
        self.inputBroker = inputBroker ?? InputBroker(
            stage2Client: client,
            // Tuned below the broker defaults (30s/8s) so the periodic
            // full-rescan heartbeat re-analyzes a still-visible threat every
            // cycle: duplicateWindow stays under the heartbeat interval, and a
            // short Stage-2 cooldown keeps new popups demo-snappy while still
            // protecting the local sidecar from frame-rate hammering.
            configuration: InputBroker.Configuration(
                duplicateWindow: 10,
                stage2Cooldown: 3
            ),
            prepareStage2: {
                if let inferenceSidecar {
                    try await inferenceSidecar.start()
                }
            }
        )
        inferenceSidecar?.modelLoadingHandler = { [weak self] isLoading in
            guard let self else { return }
            if isLoading {
                if self.status != .loadingModel {
                    self.statusBeforeModelLoad = self.status
                }
                self.status = .loadingModel
            } else if self.status == .loadingModel {
                // A load triggered by an analysis resumes .processing; a launch
                // pre-warm restores whatever idle state the app was in, so the
                // UI is never stranded on "Analyzing locally".
                self.status = self.statusBeforeModelLoad
            }
        }
        inferenceSidecar?.audioInterruptionHandler = { [weak self] in
            self?.handleAudioSidecarInterruption()
        }
        captureCoordinator.eventHandler = { [weak self] event in
            self?.handleCaptureEvent(event)
        }
        captureCoordinator.configureApplicationPolicy(
            allowlist: policy.allowlist,
            denylist: policy.denylist
        )
        activationObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                await self?.revalidateScreenRecordingPermission()
            }
        }
        terminationObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.willTerminateNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.stopAudioAnalysis()
                Task { @MainActor [weak self] in
                    await self?.stop()
                }
            }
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
#if DEBUG
        assert(!self.microphoneCapture.isCapturing, "Microphone capture must be off at launch")
#endif
    }

    deinit {
        audioTask?.cancel()
        audioHealthTask?.cancel()
        vishingTask?.cancel()
        pendingVishingAnalysis = false
        microphoneTask?.cancel()
        microphoneTimerTask?.cancel()
        microphoneCapture.stop()
        timedPauseTask?.cancel()
        browserConnectionExpiryTasks.values.forEach { $0.cancel() }
        if let activationObserver {
            NotificationCenter.default.removeObserver(activationObserver)
        }
        if let terminationObserver {
            NotificationCenter.default.removeObserver(terminationObserver)
        }
    }

    var isWatchingActive: Bool {
        monitoringSessionActive && !capturePaused
    }

    var canStart: Bool {
        !monitoringSessionActive || (capturePaused && !screenLocked)
    }

    var canPause: Bool {
        monitoringSessionActive && !capturePaused
    }

    var canStop: Bool {
        monitoringSessionActive
    }

    var canPauseCurrentApplication: Bool {
        monitoringSessionActive && currentApplicationBundleID != nil
    }

    var canPauseCurrentWebsite: Bool {
        monitoringSessionActive && currentWebsiteOrigin != nil
    }

    var historyEnabled: Bool { false }

    var canAnalyzePaste: Bool {
        !pasteText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && status != .processing
            && status != .loadingModel
    }

    var isAudioBusy: Bool {
        [.decoding, .loading, .transferring, .transcribing].contains(audioLifecycleState)
    }

    var isMicrophoneActive: Bool { microphoneState == .active || microphoneState == .starting }

    var isAudioSessionActive: Bool {
        importedAudioSession != nil
            || isMicrophoneActive
            || [.awaitingConfirmation, .requestingPermission, .stopping].contains(microphoneState)
    }

    var audioSourceType: AudioSourceType {
        if importedAudioSession != nil { return .importedAudio }
        if microphoneState != .idle && microphoneState != .stopped { return .microphone }
        return .none
    }

    var audioPrivacyDiagnostics: AudioPrivacyDiagnostics {
        AudioPrivacyDiagnostics(
            sourceType: audioSourceType,
            sessionActive: isAudioSessionActive,
            microphoneActive: microphoneCapture.isCapturing,
            durationSeconds: importedAudioSession?.durationSeconds ?? microphoneElapsedSeconds,
            chunkCount: audioChunkCount,
            limits: audioPrivacyLimits,
            backend: latestASRDiagnostics?.backend ?? "local_sidecar",
            localOnly: true
        )
    }

    var canStartMicrophoneAnalysis: Bool {
        (microphoneState == .idle || microphoneState == .stopped || microphoneState == .failed)
            && importedAudioSession == nil
    }

    func showAnalyzeCallConfirmation() {
        guard canStartMicrophoneAnalysis, !isAudioBusy else {
            audioErrorMessage = MicrophoneCaptureError.importedAudioActive.localizedDescription
            return
        }
        microphoneState = .awaitingConfirmation
        showsCallConfirmation = true
    }

    func cancelMicrophoneConfirmation() {
        showsCallConfirmation = false
        if microphoneState == .awaitingConfirmation { microphoneState = .idle }
    }

    func startMicrophoneAnalysis() async {
        guard microphoneState == .awaitingConfirmation else { return }
        guard !isAudioBusy, importedAudioSession == nil else {
            cancelMicrophoneConfirmation()
            audioErrorMessage = MicrophoneCaptureError.importedAudioActive.localizedDescription
            return
        }
        showsCallConfirmation = false
        microphoneState = .requestingPermission
        let permissionGranted: Bool
        switch microphonePermission.authorizationStatus() {
        case .authorized:
            permissionGranted = true
        case .notDetermined:
            // This is the only point where macOS may display its microphone prompt:
            // after the user deliberately selected Start Analysis.
            permissionGranted = await microphonePermission.requestAccess()
        case .denied:
            // macOS will not present its permission prompt again after a denial.
            // Take the user to the exact pane where access can be restored.
            microphonePermission.openSystemSettings()
            permissionGranted = false
        case .restricted:
            permissionGranted = false
        @unknown default:
            permissionGranted = false
        }
        guard permissionGranted else {
            microphoneState = .failed
            microphoneLastError = .permissionDenied
            audioErrorMessage = MicrophoneCaptureError.permissionDenied.localizedDescription
            return
        }
        let description = microphoneCapture.inputDescription
        guard description.hasInputDevice else { return failMicrophone(.noInputDevice) }
        guard description.sampleRate > 0 else { return failMicrophone(.invalidSampleRate) }
        guard description.channelCount > 0 else { return failMicrophone(.invalidChannelCount) }

        microphoneState = .starting
        beginAudioFileAudit()
        audioErrorMessage = nil
        microphoneLastError = nil
        // A new session replaces the retained verdict from the previous one.
        lastCallAnalysisResult = nil
        microphoneElapsedSeconds = 0
        microphoneTranscript = []
        microphoneTranscriptionState = "Preparing local speech recognition"
        microphoneRiskState = "No risk signals yet"
        microphoneAnalysisResult = nil
        audioChunkCount = 0
        audioBackpressureCount = 0
        isLocalASRActive = false
        isLocalVishingAnalysisActive = false
        pendingASRRequests = 0
        microphoneRingBuffer.clear()
        microphoneDeduplicator.clear()
        microphoneSessionID = UUID()
        let ringBuffer = microphoneRingBuffer
        microphoneCapture.onPCMBuffer = { [weak self] samples in
            let outcome = ringBuffer.append(samples)
            Task { @MainActor [weak self] in
                guard let self, self.isMicrophoneActive else { return }
                switch outcome {
                case .accepted:
                    self.audioChunkCount += Int(
                        ceil(Double(samples.count) / Double(self.audioPrivacyLimits.pcmChunkSamples))
                    )
                case .rejectedBackpressure:
                    self.audioBackpressureCount += 1
                }
            }
        }
        microphoneCapture.onFailure = { [weak self] error in
            Task { @MainActor [weak self] in self?.stopMicrophoneAnalysis(error: error) }
        }
        let sessionID = microphoneSessionID
        do {
            try microphoneCapture.start()
        } catch let error as MicrophoneCaptureError {
            failMicrophone(error)
            return
        } catch {
            failMicrophone(.engineFailure)
            return
        }
        microphoneState = .active
        microphoneTimerTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(250))
                guard !Task.isCancelled else { return }
                await MainActor.run {
                    guard let self, self.microphoneState == .active else { return }
                    self.microphoneElapsedSeconds += 0.25
                    if self.microphoneElapsedSeconds >= self.audioPrivacyLimits.maximumMicrophoneDurationSeconds {
                        self.stopMicrophoneAnalysis(error: .durationLimitReached)
                    } else if [.denied, .restricted].contains(
                        self.microphonePermission.authorizationStatus()
                    ) {
                        self.stopMicrophoneAnalysis(error: .permissionDenied)
                    }
                }
            }
        }

        // Capture begins as soon as permission is granted so the timer and visible
        // microphone indicator reflect reality while the offline sidecar prepares.
        // PCM remains only in the bounded in-memory ring buffer during this wait.
        do {
            try await prepareLocalInference()
        } catch {
            guard microphoneState == .active, microphoneSessionID == sessionID else { return }
            failMicrophone(.sidecarDisconnected)
            return
        }
        // Stop may be selected while the local sidecar is loading. Do not begin
        // transcription after that session has already been cleared.
        guard microphoneState == .active, microphoneSessionID == sessionID else { return }
        microphoneTranscriptionState = "Listening locally"
        isLocalASRActive = true
        startAudioHealthMonitoring()
        microphoneTask = Task { [weak self] in await self?.processMicrophoneWindows() }
    }

    func stopMicrophoneAnalysis(error: MicrophoneCaptureError? = nil) {
        guard microphoneState != .idle || microphoneSessionID != nil else { return }
        microphoneState = .stopping
        microphoneCapture.stop()
        microphoneTask?.cancel()
        microphoneTimerTask?.cancel()
        audioHealthTask?.cancel()
        microphoneTask = nil
        microphoneTimerTask = nil
        if let sessionID = microphoneSessionID, let audioClient {
            let requestID = microphonePendingRequestID ?? sessionID
            Task { await audioClient.cancel(requestID: requestID, sessionID: sessionID) }
        }
        vishingTask?.cancel()
        pendingVishingAnalysis = false
        vishingTask = nil
        microphoneCapture.onPCMBuffer = nil
        microphoneCapture.onFailure = nil
        if let analysis = microphoneAnalysisResult { lastCallAnalysisResult = analysis }
        clearMicrophoneSensitiveState()
        microphoneElapsedSeconds = 0
        isLocalASRActive = false
        isLocalVishingAnalysisActive = false
        pendingASRRequests = 0
        audioChunkCount = 0
        audioBackpressureCount = 0
        microphoneTranscriptionState = "Stopped; temporary microphone data cleared"
        microphoneRiskState = "No risk signals yet"
        microphoneState = error == nil ? .stopped : .failed
        if let error {
            audioErrorMessage = error.localizedDescription
            microphoneLastError = error
        }
        endAudioFileAudit()
    }

    private func failMicrophone(_ error: MicrophoneCaptureError) {
        microphoneCapture.stop()
        microphoneTask?.cancel()
        microphoneTimerTask?.cancel()
        audioHealthTask?.cancel()
        microphoneTask = nil
        microphoneTimerTask = nil
        audioHealthTask = nil
        microphoneCapture.onPCMBuffer = nil
        microphoneCapture.onFailure = nil
        if let analysis = microphoneAnalysisResult { lastCallAnalysisResult = analysis }
        clearMicrophoneSensitiveState()
        microphoneElapsedSeconds = 0
        isLocalASRActive = false
        isLocalVishingAnalysisActive = false
        pendingASRRequests = 0
        audioChunkCount = 0
        audioBackpressureCount = 0
        microphoneState = .failed
        audioErrorMessage = error.localizedDescription
        microphoneLastError = error
        endAudioFileAudit()
    }

    func openMicrophoneSettings() {
        microphonePermission.openSystemSettings()
    }

    private func processMicrophoneWindows() async {
        guard let sessionID = microphoneSessionID, let asr = liveAudioClient else {
            await MainActor.run { self.stopMicrophoneAnalysis(error: .sidecarDisconnected) }
            return
        }
        var window: [Float] = []
        var nextStart = 0.0
        let microphoneWindowSamples = max(1, min(
            AudioImportLimits.microphoneWindowSamples,
            Int(audioPrivacyLimits.transcriptWindowSeconds * Double(AudioImportLimits.sampleRate))
        ))
        let overlapSamples = min(
            Int(AudioImportLimits.microphoneWindowOverlapSeconds * Double(AudioImportLimits.sampleRate)),
            max(0, microphoneWindowSamples / 2)
        )
        let newSamples = microphoneWindowSamples
            - overlapSamples
        while !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(250))
            guard !Task.isCancelled else { return }
            let drained = microphoneRingBuffer.drain(maxSamples: newSamples)
            if !drained.isEmpty { window.append(contentsOf: drained) }
            let required = microphoneWindowSamples
            guard window.count >= required else { continue }
            guard pendingASRRequests < audioPrivacyLimits.maximumPendingASRRequests else {
                audioBackpressureCount += 1
                continue
            }
            let currentWindow = Array(window.prefix(required))
            let requestID = UUID()
            await MainActor.run {
                self.microphonePendingRequestID = requestID
                self.pendingASRRequests += 1
            }
            defer {
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    self.pendingASRRequests = max(0, self.pendingASRRequests - 1)
                }
            }
            do {
                await MainActor.run { self.microphoneTranscriptionState = "Transcribing locally" }
                let segments = try await asr.transcribeLiveWindow(
                    currentWindow,
                    requestID: requestID,
                    sessionID: sessionID,
                    startSeconds: nextStart
                )
                try Task.checkCancellation()
                await MainActor.run { [weak self] in
                    guard let self, self.microphoneSessionID == sessionID else { return }
                    let additions = self.microphoneDeduplicator.append(segments)
                    self.appendToMicrophoneTranscript(additions)
                    self.pruneMicrophoneTranscriptWindow()
                    self.microphoneTranscriptionState = additions.isEmpty ? "Listening locally" : "Partial transcript updated"
                    if !additions.isEmpty { self.analyzeLiveVishing(sessionID: sessionID) }
                    self.microphonePendingRequestID = nil
                }
            } catch is CancellationError {
                return
            } catch {
                await MainActor.run { [weak self] in self?.stopMicrophoneAnalysis(error: .sidecarDisconnected) }
                return
            }
            nextStart += Double(newSamples) / Double(AudioImportLimits.sampleRate)
            window = Array(window.suffix(overlapSamples))
        }
    }

    private func analyzeLiveVishing(sessionID: UUID) {
        guard let client = vishingClient, !microphoneTranscript.isEmpty else { return }
        // A Stage 2 analysis takes several seconds, while a new transcript
        // window arrives every few seconds. Cancelling the running analysis for
        // each new window meant it was always restarted before it could finish,
        // so a live call never produced a verdict. A running analysis is left
        // alone and the newest transcript is analyzed once it returns.
        guard vishingTask == nil else {
            pendingVishingAnalysis = true
            return
        }
        isLocalVishingAnalysisActive = true
        let segments = microphoneTranscript.map { segment in
            ASRTranscriptSegment(text: segment.text, startSeconds: segment.startSeconds, endSeconds: segment.endSeconds, confidence: segment.confidence, detectedLanguage: segment.detectedLanguage)
        }
        let request = VishingAnalysisRequest(requestID: UUID(), sessionID: sessionID, segments: segments, language: outputLanguage.rawValue, timestampAvailability: true, transcriptComplete: false, transcriptQuality: nil)
        let vishingClient = client
        vishingTask = Task<Void, Never> { @MainActor [weak self] in
            guard let self else { return }
            do {
                let response = try await vishingClient.analyzeTranscript(request)
                try Task.checkCancellation()
                guard self.microphoneSessionID == sessionID else { return }
                self.microphoneRiskState = response.gateResult.firedCategories.isEmpty
                    ? "No risk signals yet"
                    : response.gateResult.firedCategories.map(\.rawValue).joined(separator: ", ")
                // A later window that does not escalate on its own must not
                // erase a verdict the call has already earned.
                if let analysis = response.analysisResult {
                    self.microphoneAnalysisResult = analysis
                }
            } catch is CancellationError {
            } catch {
                guard self.microphoneSessionID == sessionID else { return }
                self.stopMicrophoneAnalysis(error: .sidecarDisconnected)
                return
            }
            if self.microphoneSessionID == sessionID {
                self.isLocalVishingAnalysisActive = false
                self.vishingTask = nil
                if self.pendingVishingAnalysis {
                    self.pendingVishingAnalysis = false
                    self.analyzeLiveVishing(sessionID: sessionID)
                }
            }
        }
    }

    private func pruneMicrophoneTranscriptWindow() {
        guard let latestEnd = microphoneTranscript.last?.endSeconds else { return }
        let minimumStart = max(0, latestEnd - audioPrivacyLimits.transcriptWindowSeconds)
        microphoneTranscript.removeAll { $0.endSeconds < minimumStart }
    }

    /// Appends live segments on a single non-overlapping timeline.
    ///
    /// Capture windows overlap by design, so consecutive windows report times
    /// that run backwards over each other. A transcript whose segments overlap
    /// is rejected as inconsistent before it ever reaches the model, which made
    /// live speech return "insufficient evidence" for content that analyzed
    /// correctly when pasted.
    private func appendToMicrophoneTranscript(_ additions: [ASRTranscriptSegment]) {
        for addition in additions {
            let earliestStart = microphoneTranscript.last?.endSeconds ?? 0
            let aligned = addition.startingNoEarlierThan(earliestStart)
            microphoneTranscript.append(EditableTranscriptSegment(aligned))
        }
    }

    /// Discards the verdict kept on screen after a call session ended.
    func clearLastCallAnalysis() {
        lastCallAnalysisResult = nil
    }

    private func clearMicrophoneSensitiveState() {
        microphoneRingBuffer.clear()
        microphoneDeduplicator.clear()
        for index in microphoneTranscript.indices { microphoneTranscript[index].text = "" }
        microphoneTranscript.removeAll(keepingCapacity: false)
        microphoneAnalysisResult = nil
        microphoneSessionID = nil
        microphonePendingRequestID = nil
    }

    var canAnalyzeTranscript: Bool {
        audioLifecycleState == .completed
            && importedAudioSession?.segments.contains {
                !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            } == true
            && !isAnalyzingTranscript
    }

    func selectAudioFile() {
        showsAudioImporter = true
    }

    func importAudio(from url: URL) {
        guard !isMicrophoneActive, microphoneState != .awaitingConfirmation else {
            audioErrorMessage = MicrophoneCaptureError.importedAudioActive.localizedDescription
            return
        }
        closeAudioSession()
        beginAudioFileAudit()
        let requestID = UUID()
        let sessionID = UUID()
        let fileName = url.lastPathComponent
        importedAudioSession = ImportedAudioSession(
            id: sessionID,
            requestID: requestID,
            sourceFileName: fileName,
            durationSeconds: 0,
            segments: [],
            detectedLanguage: nil,
            timestampAvailability: false,
            uncertain: true,
            uncertaintyReasons: ["processing_incomplete"],
            vishingGateResult: nil,
            analysisResult: nil,
            analysisUncertaintyReasons: []
        )
        audioLifecycleState = .decoding
        isLocalASRActive = true
        isLocalVishingAnalysisActive = false
        audioChunkCount = 0
        audioBackpressureCount = 0
        audioProgress = 0
        audioErrorMessage = nil
        latestASRDiagnostics = nil

        audioTask = Task { [weak self] in
            guard let self else { return }
            do {
                var decoded = try await audioDecoder.decode(url: url) { progress in
                    Task { @MainActor [weak self] in
                        guard self?.importedAudioSession?.id == sessionID else { return }
                        self?.audioProgress = min(0.35, max(0, progress) * 0.35)
                    }
                }
                defer { decoded.clear() }
                try Task.checkCancellation()
                guard importedAudioSession?.id == sessionID else { return }
                importedAudioSession = ImportedAudioSession(
                    id: sessionID,
                    requestID: requestID,
                    sourceFileName: fileName,
                    durationSeconds: decoded.durationSeconds,
                    segments: [],
                    detectedLanguage: nil,
                    timestampAvailability: false,
                    uncertain: true,
                    uncertaintyReasons: ["processing_incomplete"],
                    vishingGateResult: nil,
                    analysisResult: nil,
                    analysisUncertaintyReasons: []
                )
                audioLifecycleState = .loading
                try await prepareLocalInference()
                guard let audioClient else { throw AudioImportError.sidecarFailure }
                startAudioHealthMonitoring()
                audioLifecycleState = .transferring
                let result = try await audioClient.transcribe(
                    decoded,
                    requestID: requestID,
                    sessionID: sessionID
                ) { progress in
                    Task { @MainActor [weak self] in
                        guard self?.importedAudioSession?.id == sessionID else { return }
                        self?.audioProgress = 0.35 + min(0.30, max(0, progress) * 0.30)
                        if progress >= 1, self?.audioLifecycleState == .transferring {
                            self?.audioLifecycleState = .transcribing
                        }
                    }
                }
                try Task.checkCancellation()
                guard importedAudioSession?.id == sessionID else { return }
                importedAudioSession = ImportedAudioSession(
                    id: sessionID,
                    requestID: requestID,
                    sourceFileName: fileName,
                    durationSeconds: decoded.durationSeconds,
                    segments: result.segments.map(EditableTranscriptSegment.init),
                    detectedLanguage: result.detectedLanguage,
                    timestampAvailability: result.timestampAvailability,
                    uncertain: result.uncertain,
                    uncertaintyReasons: result.uncertaintyReasons,
                    vishingGateResult: nil,
                    analysisResult: nil,
                    analysisUncertaintyReasons: []
                )
                latestASRDiagnostics = result.diagnostics
                audioChunkCount = result.diagnostics.chunkCount
                audioLifecycleState = .completed
                isLocalASRActive = false
                audioProgress = 1
                audioTask = nil
            } catch is CancellationError {
                clearAudioSessionData(state: .cancelled)
            } catch {
                if case let AudioImportError.server(_, _, diagnostics) = error {
                    latestASRDiagnostics = diagnostics
                } else {
                    latestASRDiagnostics = ASRDiagnostics(
                        backend: "local_sidecar",
                        lifecycleState: .failed,
                        modelLoadSeconds: nil,
                        transcriptionSeconds: nil,
                        audioDurationSeconds: importedAudioSession?.durationSeconds ?? 0,
                        chunkCount: 0,
                        cancelled: false,
                        timedOut: false
                    )
                }
                clearAudioSessionData(state: .failed, errorMessage: error.localizedDescription)
            }
        }
    }

    func cancelAudioImport() {
        guard let session = importedAudioSession else { return }
        audioTask?.cancel()
        audioTask = nil
        vishingTask?.cancel()
        pendingVishingAnalysis = false
        vishingTask = nil
        audioHealthTask?.cancel()
        audioHealthTask = nil
        isAnalyzingTranscript = false
        if let audioClient {
            Task {
                await audioClient.cancel(requestID: session.requestID, sessionID: session.id)
            }
        }
        latestASRDiagnostics = ASRDiagnostics(
            backend: "local_sidecar",
            lifecycleState: .cancelled,
            modelLoadSeconds: nil,
            transcriptionSeconds: nil,
            audioDurationSeconds: session.durationSeconds,
            chunkCount: 0,
            cancelled: true,
            timedOut: false
        )
        clearAudioSessionData(state: .cancelled)
    }

    func closeAudioSession() {
        if let session = importedAudioSession, let audioClient {
            Task {
                await audioClient.cancel(requestID: session.requestID, sessionID: session.id)
            }
        }
        audioTask?.cancel()
        audioTask = nil
        vishingTask?.cancel()
        pendingVishingAnalysis = false
        vishingTask = nil
        audioHealthTask?.cancel()
        audioHealthTask = nil
        clearImportedAudioSensitiveState()
        isAnalyzingTranscript = false
        audioLifecycleState = .unloaded
        audioProgress = 0
        audioErrorMessage = nil
        latestASRDiagnostics = nil
        isLocalASRActive = false
        isLocalVishingAnalysisActive = false
        audioChunkCount = 0
        audioBackpressureCount = 0
        endAudioFileAudit()
    }

    func updateTranscriptSegment(id: UUID, text: String) {
        guard var session = importedAudioSession,
              let index = session.segments.firstIndex(where: { $0.id == id }) else { return }
        session.segments[index].text = text
        session.vishingGateResult = nil
        session.analysisResult = nil
        session.analysisUncertaintyReasons = []
        importedAudioSession = session
    }

    func analyzeImportedTranscript() {
        guard canAnalyzeTranscript,
              let client = vishingClient,
              var session = importedAudioSession else { return }
        let sessionID = session.id
        let segments = session.segments.map {
            ASRTranscriptSegment(
                text: $0.text,
                startSeconds: $0.startSeconds,
                endSeconds: $0.endSeconds,
                confidence: $0.confidence,
                detectedLanguage: $0.detectedLanguage
            )
        }
        let confidences = segments.compactMap(\.confidence)
        let quality = confidences.isEmpty
            ? (session.uncertain ? 0 : 1)
            : confidences.reduce(0, +) / Double(confidences.count)
        let request = VishingAnalysisRequest(
            requestID: UUID(),
            sessionID: sessionID,
            segments: segments,
            language: outputLanguage.rawValue,
            timestampAvailability: session.timestampAvailability,
            transcriptComplete: !session.uncertaintyReasons.contains {
                $0.contains("incomplete") || $0 == "mostly_silence"
            },
            transcriptQuality: quality
        )
        session.vishingGateResult = nil
        session.analysisResult = nil
        session.analysisUncertaintyReasons = []
        importedAudioSession = session
        isAnalyzingTranscript = true
        isLocalVishingAnalysisActive = true
        audioErrorMessage = nil

        vishingTask = Task { [weak self] in
            guard let self else { return }
            do {
                let response = try await client.analyzeTranscript(request)
                try Task.checkCancellation()
                guard response.sessionID == sessionID,
                      response.requestID == request.requestID,
                      var current = importedAudioSession,
                      current.id == sessionID else { return }
                current.vishingGateResult = response.gateResult
                current.analysisResult = response.analysisResult
                current.analysisUncertaintyReasons = response.uncertaintyReasons
                importedAudioSession = current
            } catch is CancellationError {
                // Closing the AudioSession deliberately discards analysis state.
            } catch {
                guard let session = importedAudioSession, session.id == sessionID else { return }
                if let audioClient {
                    await audioClient.cancel(
                        requestID: session.requestID,
                        sessionID: session.id
                    )
                }
                clearAudioSessionData(
                    state: .failed,
                    errorMessage: error.localizedDescription
                )
                return
            }
            if importedAudioSession?.id == sessionID {
                isAnalyzingTranscript = false
                isLocalVishingAnalysisActive = false
                vishingTask = nil
            }
        }
    }

    func dismissImportedTranscriptResult() {
        guard var session = importedAudioSession else { return }
        session.analysisResult = nil
        importedAudioSession = session
    }

    private func clearAudioSessionData(
        state: ASRLifecycleState,
        errorMessage: String? = nil
    ) {
        clearImportedAudioSensitiveState()
        audioHealthTask?.cancel()
        audioHealthTask = nil
        isAnalyzingTranscript = false
        audioProgress = 0
        audioLifecycleState = state
        audioErrorMessage = errorMessage
        isLocalASRActive = false
        isLocalVishingAnalysisActive = false
        audioChunkCount = 0
        audioBackpressureCount = 0
        endAudioFileAudit()
    }

    func stopAudioAnalysis() {
        showsCallConfirmation = false
        if microphoneState != .idle && microphoneState != .stopped {
            stopMicrophoneAnalysis()
        }
        if importedAudioSession != nil || isAudioBusy || isAnalyzingTranscript {
            cancelAudioImport()
        }
    }

    func handleAudioSidecarInterruption() {
        if microphoneState != .idle && microphoneState != .stopped {
            stopMicrophoneAnalysis(error: .sidecarDisconnected)
        }
        if importedAudioSession != nil || isAudioBusy || isAnalyzingTranscript {
            audioTask?.cancel()
            vishingTask?.cancel()
            pendingVishingAnalysis = false
            clearAudioSessionData(
                state: .failed,
                errorMessage: AudioImportError.sidecarFailure.localizedDescription
            )
        }
        audioClient?.clearSessionCredentials()
    }

    private func startAudioHealthMonitoring() {
        audioHealthTask?.cancel()
        guard let audioClient else { return }
        audioHealthTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(500))
                guard !Task.isCancelled, let self, self.isAudioSessionActive else { return }
                guard audioClient.isBackendReachable else {
                    self.handleAudioSidecarInterruption()
                    return
                }
            }
        }
    }

    private func clearImportedAudioSensitiveState() {
        guard var session = importedAudioSession else { return }
        for index in session.segments.indices { session.segments[index].text = "" }
        session.segments.removeAll(keepingCapacity: false)
        session.vishingGateResult = nil
        session.analysisResult = nil
        session.analysisUncertaintyReasons.removeAll(keepingCapacity: false)
        importedAudioSession = nil
    }

    private func beginAudioFileAudit() {
        guard !audioFileAuditSessionStarted else { return }
        audioFileCreationAudit.beginSession()
        audioFileAuditSessionStarted = true
    }

    private func endAudioFileAudit() {
        guard audioFileAuditSessionStarted else { return }
        let violations = audioFileCreationAudit.endSession()
        audioFileAuditSessionStarted = false
#if DEBUG
        assert(violations.isEmpty, "Audio analysis created an audio file in app-owned storage")
#endif
    }

    func startWatching() async {
        errorMessage = nil
        if monitoringSessionActive && capturePaused {
            guard permission.hasAccess() else {
                await handleRevokedScreenRecordingPermission()
                return
            }
            do {
                timedPauseTask?.cancel()
                timedPauseTask = nil
                try await captureCoordinator.resume()
                capturePaused = false
                pauseReason = nil
                status = .watching
                retentionState = .transientMemoryOnly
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
        await pauseCapture(reason: .manual)
    }

    func pauseForFiveMinutes() async {
        await pause(for: 300)
    }

    func pause(for seconds: TimeInterval) async {
        guard seconds > 0 else { return }
        let until = Date().addingTimeInterval(seconds)
        await pauseCapture(reason: .timed(until: until))
        guard capturePaused, pauseReason == .timed(until: until) else { return }
        timedPauseTask?.cancel()
        timedPauseTask = Task { [weak self] in
            let nanoseconds = UInt64(min(seconds, 86_400) * 1_000_000_000)
            try? await Task.sleep(nanoseconds: nanoseconds)
            guard !Task.isCancelled else { return }
            await self?.resumeAfterTimedPause(until: until)
        }
    }

    func pauseThisApplication() {
        guard let bundleIdentifier = currentApplicationBundleID else { return }
        pausedApplicationBundleIDs.insert(bundleIdentifier)
        if result?.source == .screenOCR || result?.source == .browserDOMReservedForFutureUse {
            result = nil
        }
    }

    func pauseThisWebsite() {
        guard let origin = currentWebsiteOrigin else { return }
        pausedWebsiteOrigins.insert(origin)
        if result?.source == .browserDOMReservedForFutureUse { result = nil }
    }

    func addAllowedApplication(_ bundleIdentifier: String) {
        applicationPolicy.addAllowed(bundleIdentifier, defaults: languageDefaults)
        applyApplicationPolicy()
    }

    func removeAllowedApplication(_ bundleIdentifier: String) {
        applicationPolicy.removeAllowed(bundleIdentifier, defaults: languageDefaults)
        applyApplicationPolicy()
    }

    func addDeniedApplication(_ bundleIdentifier: String) {
        applicationPolicy.addDenied(bundleIdentifier, defaults: languageDefaults)
        applyApplicationPolicy()
    }

    func removeDeniedApplication(_ bundleIdentifier: String) {
        applicationPolicy.removeDenied(bundleIdentifier, defaults: languageDefaults)
        applyApplicationPolicy()
    }

    func isMandatoryDeniedApplication(_ bundleIdentifier: String) -> Bool {
        applicationPolicy.mandatoryDenylist.contains(bundleIdentifier)
    }

    func applicationDisplayName(_ bundleIdentifier: String) -> String {
        applicationPolicy.displayName(for: bundleIdentifier)
    }

    func revalidateScreenRecordingPermission() async {
        guard monitoringSessionActive, !permission.hasAccess() else { return }
        await handleRevokedScreenRecordingPermission()
    }

    private func pauseCapture(reason: CapturePauseReason) async {
        guard monitoringSessionActive else { return }
        do {
            timedPauseTask?.cancel()
            timedPauseTask = nil
            cancelOCR()
            try await captureCoordinator.pause()
            capturePaused = true
            pauseReason = reason
            status = .paused
        } catch {
            handleCaptureFailure(error)
        }
    }

    func stop() async {
        stopMicrophoneAnalysis()
        timedPauseTask?.cancel()
        timedPauseTask = nil
        stopRescanHeartbeat()
        threatNotifier.dismissActiveAlert()
        cancelOCR()
        monitoringSessionActive = false
        capturePaused = false
        pauseReason = nil
        screenLocked = false
        status = .stopped
        errorMessage = nil
        showsPermissionScreen = false
        showsCaptureSelection = false
        latestChangeReport = nil
        latestBrokerRoute = nil
        latestDiagnostics = nil
        lastScreenScanAt = nil
        // The finding stays readable after Stop instead of disappearing with
        // the session. Everything the verdict was derived from — screenshots,
        // OCR text, broker state — is still discarded below.
        currentApplicationBundleID = nil
        currentApplicationName = nil
        currentWebsiteOrigin = nil
        pausedApplicationBundleIDs.removeAll(keepingCapacity: false)
        pausedWebsiteOrigins.removeAll(keepingCapacity: false)
        await captureCoordinator.stop()
        await inputBroker.clearTransientState()
        // Reported honestly: a retained verdict still holds quoted evidence in
        // memory, so this is not a fully cleared state.
        retentionState = result == nil ? .cleared : .transientMemoryOnly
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

    func requestNotificationAuthorizationIfNeeded() async {
        notificationPermissionState = await threatNotifier.requestAuthorizationIfNeeded()
    }

    func openNotificationSettings() {
        let bundleID = Bundle.main.bundleIdentifier ?? "harrisonwang.ScamTriage"
        let paneURL = URL(
            string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension?id=\(bundleID)"
        )
        let fallbackURL = URL(string: "x-apple.systempreferences:com.apple.preference.notifications")
        guard let url = paneURL ?? fallbackURL else { return }
        NSWorkspace.shared.open(url)
    }

    /// Starts the local inference sidecar before it is needed.
    ///
    /// Loading the local model takes several seconds. Doing it while the app is
    /// idle at launch means the first analysis costs the same as any other,
    /// instead of paying model load plus analysis on the first click. Failures
    /// are deliberately swallowed: the lazy start inside the broker remains the
    /// path that surfaces errors, at the moment the user actually asks for an
    /// analysis.
    func prewarmLocalInference() async {
        try? await prepareLocalInference()
    }

    func analyzePastedText() async {
        let text = pasteText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, status != .processing, status != .loadingModel else { return }

        status = .processing
        errorMessage = nil
        analysisNotice = nil

        let event = InputEvent(
            source: .pastedText,
            text: text,
            language: outputLanguage.rawValue
        )

        // Show the deterministic Stage 1 result immediately when the text will
        // go on to Stage 2 (several seconds of local inference). The broker
        // re-runs its own gate; evaluating twice is microseconds and leaves the
        // broker's dedupe, cooldown, and routing untouched. Any previous final
        // result stays published underneath, preserving the existing behavior
        // that a suppressed duplicate keeps the prior card visible.
        preliminaryResult = PreliminaryAnalysis(gateResult: previewGate.evaluate(event))

        do {
            let outcome = try await inputBroker.submit(event)
            preliminaryResult = nil
            try handleBrokerOutcome(outcome)
        } catch {
            preliminaryResult = nil
            status = .error
            result = nil
            analysisNotice = nil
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
        recordBrowserExtensionConnection(request.browser)
        currentApplicationBundleID = request.browser.applicationBundleIdentifier
        currentApplicationName = request.browser.rawValue.capitalized
        currentWebsiteOrigin = WebsitePrivacyPolicy.origin(for: page.url)

        guard monitoringSessionActive else {
            return .failure(
                .connected,
                requestId: request.requestId,
                errorCode: "watching_stopped"
            )
        }
        guard !capturePaused else {
            return .failure(
                .connected,
                requestId: request.requestId,
                errorCode: "watching_paused"
            )
        }
        guard applicationPolicy.permits(request.browser.applicationBundleIdentifier),
              !pausedApplicationBundleIDs.contains(
                request.browser.applicationBundleIdentifier
              ) else {
            return .failure(
                .connected,
                requestId: request.requestId,
                errorCode: "application_paused"
            )
        }
        if let origin = currentWebsiteOrigin,
           pausedWebsiteOrigins.contains(origin) {
            return .failure(
                .connected,
                requestId: request.requestId,
                errorCode: "website_paused"
            )
        }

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
                analysisResult: outcome.analysisResult.map {
                    SafariAnalysisResultPayload($0, language: outputLanguage)
                },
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
            pauseReason = nil
            analysisNotice = nil
            status = .watching
            retentionState = .transientMemoryOnly
            errorMessage = nil
            showsCaptureSelection = false
            startRescanHeartbeat()
            Task { [weak self, threatNotifier] in
                let state = await threatNotifier.requestAuthorizationIfNeeded()
                self?.notificationPermissionState = state
            }
        case let .selectionChanged(selection):
            captureSelection = selection
        case .pausedForLock:
            if monitoringSessionActive {
                screenLocked = true
                capturePaused = true
                if pauseReason == nil { pauseReason = .screenLocked }
                status = .paused
            }
        case .resumedAfterUnlock:
            if monitoringSessionActive {
                screenLocked = false
                if pauseReason == .screenLocked {
                    capturePaused = false
                    pauseReason = nil
                    status = .watching
                } else if case let .timed(until) = pauseReason,
                          until <= Date() {
                    Task { await resumeAfterTimedPause(until: until) }
                }
            }
        case let .regionsChanged(report):
            latestChangeReport = report
        case let .ocrRequested(frame):
            analyzeOCRFrameWhenReady(frame)
        case let .failed(message):
            cancelOCR()
            timedPauseTask?.cancel()
            timedPauseTask = nil
            stopRescanHeartbeat()
            monitoringSessionActive = false
            capturePaused = false
            pauseReason = nil
            screenLocked = false
            status = .error
            errorMessage = message
            retentionState = .cleared
            Task {
                await captureCoordinator.stop()
                await inputBroker.clearTransientState()
            }
        }
    }

    private func handleCaptureFailure(_ error: any Error) {
        cancelOCR()
        timedPauseTask?.cancel()
        timedPauseTask = nil
        stopRescanHeartbeat()
        monitoringSessionActive = false
        capturePaused = false
        pauseReason = nil
        screenLocked = false
        status = .error
        errorMessage = error.localizedDescription
        retentionState = .cleared
        Task {
            await captureCoordinator.stop()
            await inputBroker.clearTransientState()
        }
    }

    private func analyzeOCRFrameWhenReady(_ frame: OCRFrame) {
        // Keep at most one in-memory frame in the OCR/inference path. A later comparison frame
        // will be considered after this task releases its image and text.
        guard ocrTask == nil, monitoringSessionActive, !capturePaused else { return }
        currentApplicationBundleID = frame.applicationBundleID
        currentApplicationName = frame.sourceName
        if let bundleIdentifier = frame.applicationBundleID {
            guard applicationPolicy.permits(bundleIdentifier),
                  !pausedApplicationBundleIDs.contains(bundleIdentifier) else { return }
        }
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
            lastScreenScanAt = Date()
            guard !ocr.recognizedText.isEmpty else {
                if result == nil {
                    analysisNotice = AnalysisNotice(
                        kind: .noReadableText,
                        source: .screenOCR,
                        matchedCategories: []
                    )
                }
                return
            }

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
            analysisNotice = nil
            updateStatus(for: analysis)
            if ThreatNotificationPolicy.shouldNotify(
                verdict: analysis.verdict,
                source: outcome.event.source,
                monitoringActive: monitoringSessionActive,
                capturePaused: capturePaused
            ) {
                let applicationName = currentApplicationName
                Task { [weak self, threatNotifier] in
                    let outcome = await threatNotifier.deliverSuspiciousScreenAlert(
                        applicationName: applicationName
                    )
                    guard let self else { return }
                    switch outcome {
                    case .delivered, .throttled:
                        self.notificationPermissionState = .authorized
                        self.lastNotificationDeliveryFailure = nil
                    case .notAuthorized:
                        self.notificationPermissionState = .denied
                    case let .failed(message):
                        self.lastNotificationDeliveryFailure = message
                    }
                }
            }
        } else {
            switch outcome.route {
            case .noAnalysis:
                if outcome.event.source == .pastedText {
                    result = nil
                }
                if result == nil {
                    analysisNotice = AnalysisNotice(
                        kind: .noStrongSignals,
                        source: outcome.event.source,
                        matchedCategories: outcome.gateResult.firedCategories.map(\.rawValue)
                    )
                }
            case .duplicateSuppressed:
                analysisNotice = AnalysisNotice(
                    kind: .unchanged,
                    source: outcome.event.source,
                    matchedCategories: outcome.gateResult.firedCategories.map(\.rawValue)
                )
            case .cooldownPreventedStage2:
                result = nil
                analysisNotice = AnalysisNotice(
                    kind: .temporarilyDeferred,
                    source: outcome.event.source,
                    matchedCategories: outcome.gateResult.firedCategories.map(\.rawValue)
                )
            case .lowerPrioritySuppressed:
                if result == nil {
                    analysisNotice = AnalysisNotice(
                        kind: .higherPrioritySource,
                        source: outcome.event.source,
                        matchedCategories: outcome.gateResult.firedCategories.map(\.rawValue)
                    )
                }
            case .lowConfidenceUncertain, .analyzed:
                break
            }
            if let result {
                updateStatus(for: result)
            } else {
                status = monitoringSessionActive
                    ? (capturePaused ? .paused : .watching)
                    : .stopped
            }
        }
    }

    private func applyApplicationPolicy() {
        applicationAllowlist = applicationPolicy.allowlist
        applicationDenylist = applicationPolicy.denylist
        captureCoordinator.configureApplicationPolicy(
            allowlist: applicationAllowlist,
            denylist: applicationDenylist
        )
        if monitoringSessionActive {
            Task {
                await stop()
                errorMessage = String(
                    localized: "Application privacy policy changed. Start watching again to apply the new capture filter.",
                    locale: outputLanguage.locale
                )
            }
        }
    }

    private func resumeAfterTimedPause(until: Date) async {
        guard monitoringSessionActive,
              pauseReason == .timed(until: until),
              !screenLocked else { return }
        guard permission.hasAccess() else {
            await handleRevokedScreenRecordingPermission()
            return
        }
        do {
            try await captureCoordinator.resume()
            capturePaused = false
            pauseReason = nil
            timedPauseTask = nil
            retentionState = .transientMemoryOnly
            status = .watching
        } catch {
            handleCaptureFailure(error)
        }
    }

    private func handleRevokedScreenRecordingPermission() async {
        await stop()
        status = .requestingPermission
        showsPermissionScreen = true
        errorMessage = String(
            localized: "Screen Recording permission was revoked. Watching has stopped. Restore access in System Settings before starting again.",
            locale: outputLanguage.locale
        )
    }

    private func recordBrowserExtensionConnection(_ browser: SafariBrowserPayload) {
        let identifier = browser.rawValue
        connectedBrowserExtensions.insert(identifier)
        browserConnectionExpiryTasks[identifier]?.cancel()
        let lifetime = browserConnectionLifetime
        browserConnectionExpiryTasks[identifier] = Task { [weak self] in
            let nanoseconds = UInt64(max(0.01, lifetime) * 1_000_000_000)
            try? await Task.sleep(nanoseconds: nanoseconds)
            guard !Task.isCancelled else { return }
            self?.connectedBrowserExtensions.remove(identifier)
            self?.browserConnectionExpiryTasks[identifier] = nil
        }
    }

    private func cancelOCR() {
        ocrTask?.cancel()
        ocrTask = nil
        ocrTaskID = nil
    }

    /// Periodically forces a full re-scan of the watched content so a threat
    /// that stays on screen keeps being re-detected (and re-notified) instead
    /// of only being analyzed once by the change-triggered pipeline. The task
    /// stays alive across pauses; the guard simply skips those ticks.
    private func startRescanHeartbeat() {
        stopRescanHeartbeat()
        guard screenRescanInterval > 0 else { return }
        let interval = screenRescanInterval
        rescanHeartbeatTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(interval))
                guard !Task.isCancelled else { return }
                guard let self else { return }
                guard self.monitoringSessionActive, !self.capturePaused,
                      self.ocrTask == nil else { continue }
                self.captureCoordinator.forceFullRescan()
            }
        }
    }

    private func stopRescanHeartbeat() {
        rescanHeartbeatTask?.cancel()
        rescanHeartbeatTask = nil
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
    /// The banner shown in the browser carries text, not identifiers, so the
    /// explanation is localized here rather than in the extension.
    init(_ result: ScamAnalysisResult, language: AppLanguage) {
        self.init(
            verdict: result.verdict.rawValue,
            scamType: result.scamType,
            redFlags: result.redFlags.map {
                SafariAnalysisRedFlagPayload(
                    quote: $0.quote,
                    reason: $0.localizedReason(for: language),
                    startSeconds: $0.startSeconds,
                    endSeconds: $0.endSeconds
                )
            },
            nextStep: result.localizedNextStep(for: language),
            language: result.language,
            confidence: result.confidence,
            source: result.source.rawValue,
            gateCategories: result.gateCategories
        )
    }
}
