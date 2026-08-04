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
    @Published var pasteText = ""
    @Published var showsPermissionScreen = false
    @Published var showsCaptureSelection = false
    @Published var captureMode: CaptureMode = .applications
    @Published var selectedDisplayIDs: Set<CGDirectDisplayID> = []

    private let client: any AnalysisClient
    private let permission: any ScreenRecordingPermissionProviding
    private let captureCoordinator: any ScreenCaptureCoordinating

    convenience init() {
        self.init(
            client: UnixSocketClient(),
            permission: ScreenRecordingPermission(),
            captureCoordinator: ScreenCaptureCoordinator()
        )
    }

    convenience init(
        client: any AnalysisClient,
        permission: any ScreenRecordingPermissionProviding
    ) {
        self.init(
            client: client,
            permission: permission,
            captureCoordinator: ScreenCaptureCoordinator()
        )
    }

    init(
        client: any AnalysisClient,
        permission: any ScreenRecordingPermissionProviding,
        captureCoordinator: any ScreenCaptureCoordinating
    ) {
        self.client = client
        self.permission = permission
        self.captureCoordinator = captureCoordinator
        captureCoordinator.eventHandler = { [weak self] event in
            self?.handleCaptureEvent(event)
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
            errorMessage = "Screen Recording permission was denied. Allow Scam Triage in System Settings, then try again."
        }
    }

    func openScreenRecordingSettings() {
        permission.openSettings()
    }

    func pause() async {
        guard monitoringSessionActive else { return }
        do {
            try await captureCoordinator.pause()
            capturePaused = true
            status = .paused
        } catch {
            handleCaptureFailure(error)
        }
    }

    func stop() async {
        monitoringSessionActive = false
        capturePaused = false
        status = .stopped
        errorMessage = nil
        showsPermissionScreen = false
        showsCaptureSelection = false
        latestChangeReport = nil
        await captureCoordinator.stop()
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
        guard !text.isEmpty, status != .processing else { return }

        status = .processing
        errorMessage = nil
        result = nil

        let language = UserDefaults.standard.string(forKey: "outputLanguage") ?? "auto"
        let event = InputEvent(source: .paste, text: text, language: language)

        do {
            let analysis = try await client.analyze(event)
            guard analysis.isValid(for: event) else {
                throw IPCError.invalidResponse(ValidationError.invalidResult)
            }
            result = analysis
            if analysis.verdict == .scam || analysis.verdict == .suspicious {
                status = .warning
            } else if monitoringSessionActive {
                status = capturePaused ? .paused : .watching
            } else {
                status = .stopped
            }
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
        case let .failed(message):
            monitoringSessionActive = false
            capturePaused = false
            status = .error
            errorMessage = message
            Task { await captureCoordinator.stop() }
        }
    }

    private func handleCaptureFailure(_ error: any Error) {
        monitoringSessionActive = false
        capturePaused = false
        status = .error
        errorMessage = error.localizedDescription
        Task { await captureCoordinator.stop() }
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
