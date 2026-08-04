import Combine
import Foundation

@MainActor
final class AppModel: ObservableObject {
    @Published private(set) var status: AppStatus = .stopped
    @Published private(set) var monitoringSessionActive = false
    @Published private(set) var result: ScamAnalysisResult?
    @Published private(set) var errorMessage: String?
    @Published var pasteText = ""
    @Published var showsPermissionScreen = false

    private let client: any AnalysisClient
    private let permission: any ScreenRecordingPermissionProviding

    convenience init() {
        self.init(client: UnixSocketClient(), permission: ScreenRecordingPermission())
    }

    init(
        client: any AnalysisClient,
        permission: any ScreenRecordingPermissionProviding
    ) {
        self.client = client
        self.permission = permission
    }

    var isWatchingActive: Bool {
        monitoringSessionActive && status != .paused && status != .error
    }

    var canStart: Bool {
        !monitoringSessionActive || status == .paused
    }

    var canPause: Bool {
        monitoringSessionActive && status != .paused
    }

    var canStop: Bool {
        monitoringSessionActive
    }

    var canAnalyzePaste: Bool {
        !pasteText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && status != .processing
    }

    func startWatching() {
        errorMessage = nil
        if monitoringSessionActive && status == .paused {
            status = .watching
            return
        }

        guard permission.hasAccess() else {
            status = .requestingPermission
            showsPermissionScreen = true
            return
        }

        monitoringSessionActive = true
        status = .watching
        showsPermissionScreen = false
    }

    func requestScreenRecordingAccess() {
        status = .requestingPermission
        if permission.requestAccess() {
            monitoringSessionActive = true
            status = .watching
            showsPermissionScreen = false
        }
    }

    func openScreenRecordingSettings() {
        permission.openSettings()
    }

    func pause() {
        guard monitoringSessionActive else { return }
        status = .paused
    }

    func stop() {
        monitoringSessionActive = false
        status = .stopped
        errorMessage = nil
        showsPermissionScreen = false
    }

    func useClipboardText(_ text: String?) {
        pasteText = text ?? ""
    }

    func analyzePastedText() async {
        let text = pasteText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, status != .processing else { return }

        let statusBeforeAnalysis = status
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
                status = statusBeforeAnalysis == .paused ? .paused : .watching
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
            status = monitoringSessionActive ? .watching : .stopped
        }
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
