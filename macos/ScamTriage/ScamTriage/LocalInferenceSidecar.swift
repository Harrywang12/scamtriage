import AppKit
import Foundation

@MainActor
final class LocalInferenceSidecar {
    enum Backend: String, Sendable {
        case fake
        case openvino
    }

    enum StartupError: LocalizedError {
        case missingPython(URL)
        case exitedBeforeReady(Int32)
        case timedOut

        var errorDescription: String? {
            switch self {
            case .missingPython(let url):
                "\(String(localized: "Local inference is not installed. Create the Python environment at:")) \(url.deletingLastPathComponent().deletingLastPathComponent().path)."
            case .exitedBeforeReady(let status):
                "\(String(localized: "Local inference exited before it was ready. Status:")) \(status)."
            case .timedOut:
                String(localized: "Local inference did not become ready before the startup timeout.")
            }
        }
    }

    let socketURL: URL
    private let pythonURL: URL
    private let inferenceRoot: URL
    private let backend: Backend
    private let modelURL: URL
    private let asrBackend: Backend
    private let asrModelURL: URL
    private let startupTimeoutSeconds: Double
    private var process: Process?
    private var stoppingIntentionally = false
    private var terminationObserver: NSObjectProtocol?
    var modelLoadingHandler: ((Bool) -> Void)?
    var audioInterruptionHandler: (() -> Void)?

    var diagnosticsBackend: InferenceBackendKind {
        switch backend {
        case .fake: .fake
        case .openvino: .openVINO
        }
    }

    convenience init() {
        let repositoryRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let inferenceRoot = repositoryRoot.appending(path: "inference", directoryHint: .isDirectory)
        let environment = ProcessInfo.processInfo.environment
        let backend = Backend(rawValue: environment["SCAM_TRIAGE_MODEL_BACKEND"] ?? "fake") ?? .fake
        let modelURL = environment["SCAM_TRIAGE_MODEL_PATH"].map {
            URL(fileURLWithPath: $0)
        } ?? repositoryRoot
            .appending(path: "models", directoryHint: .isDirectory)
            .appending(path: "Qwen2.5-1.5B-Instruct-fp16-ov", directoryHint: .isDirectory)
        let asrBackend = Backend(
            rawValue: environment["SCAM_TRIAGE_ASR_BACKEND"] ?? "openvino"
        ) ?? .openvino
        let asrModelURL = environment["SCAM_TRIAGE_ASR_MODEL_PATH"].map {
            URL(fileURLWithPath: $0)
        } ?? repositoryRoot
            .appending(path: "models", directoryHint: .isDirectory)
            .appending(path: "whisper-base-fp16-ov", directoryHint: .isDirectory)
        self.init(
            socketURL: UnixSocketClient.defaultSocketURL(),
            pythonURL: inferenceRoot.appending(path: ".venv/bin/python", directoryHint: .notDirectory),
            inferenceRoot: inferenceRoot,
            backend: backend,
            modelURL: modelURL,
            asrBackend: asrBackend,
            asrModelURL: asrModelURL
        )
    }

    init(
        socketURL: URL,
        pythonURL: URL,
        inferenceRoot: URL,
        backend: Backend = .fake,
        modelURL: URL? = nil,
        asrBackend: Backend = .fake,
        asrModelURL: URL? = nil,
        startupTimeoutSeconds: Double = 120
    ) {
        self.socketURL = socketURL
        self.pythonURL = pythonURL
        self.inferenceRoot = inferenceRoot
        self.backend = backend
        self.asrBackend = asrBackend
        self.modelURL = modelURL ?? inferenceRoot
            .deletingLastPathComponent()
            .appending(path: "models", directoryHint: .isDirectory)
            .appending(path: "Qwen2.5-1.5B-Instruct-fp16-ov", directoryHint: .isDirectory)
        self.asrModelURL = asrModelURL ?? inferenceRoot
            .deletingLastPathComponent()
            .appending(path: "models", directoryHint: .isDirectory)
            .appending(path: "whisper-base-fp16-ov", directoryHint: .isDirectory)
        self.startupTimeoutSeconds = startupTimeoutSeconds
        terminationObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.willTerminateNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.stop()
            }
        }
    }

    deinit {
        if let process, process.isRunning {
            process.terminate()
        }
        if let terminationObserver {
            NotificationCenter.default.removeObserver(terminationObserver)
        }
    }

    func start() async throws {
        if UnixSocketClient.isServerReachable(at: socketURL) {
            return
        }
        if let process, process.isRunning {
            try await waitUntilReady(process)
            return
        }
        guard FileManager.default.isExecutableFile(atPath: pythonURL.path) else {
            throw StartupError.missingPython(pythonURL)
        }

        let process = Process()
        process.executableURL = pythonURL
        process.arguments = [
            "-m", "scam_triage_inference.server",
            "--socket", socketURL.path,
            "--backend", backend.rawValue,
            "--model-path", modelURL.path,
            "--asr-backend", asrBackend.rawValue,
            "--asr-model-path", asrModelURL.path,
        ]
        process.currentDirectoryURL = inferenceRoot
        var environment = ProcessInfo.processInfo.environment
        environment["PYTHONPATH"] = inferenceRoot.appending(path: "src", directoryHint: .isDirectory).path
        process.environment = environment
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        process.terminationHandler = { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, !self.stoppingIntentionally else { return }
                self.audioInterruptionHandler?()
            }
        }

        let reportsModelLoading = backend == .openvino
        if reportsModelLoading {
            modelLoadingHandler?(true)
        }
        do {
            try process.run()
            self.process = process
            try await waitUntilReady(process)
            if reportsModelLoading {
                modelLoadingHandler?(false)
            }
        } catch {
            if reportsModelLoading {
                modelLoadingHandler?(false)
            }
            stop()
            throw error
        }
    }

    func stop() {
        guard let process else { return }
        stoppingIntentionally = true
        process.terminationHandler = nil
        if process.isRunning {
            process.terminate()
            process.waitUntilExit()
        }
        self.process = nil
        stoppingIntentionally = false
    }

    private func waitUntilReady(_ process: Process) async throws {
        let attempts = max(1, Int(startupTimeoutSeconds / 0.05))
        for _ in 0..<attempts {
            if UnixSocketClient.isServerReachable(at: socketURL) {
                return
            }
            if !process.isRunning {
                throw StartupError.exitedBeforeReady(process.terminationStatus)
            }
            try await Task.sleep(for: .milliseconds(50))
        }
        throw StartupError.timedOut
    }
}
