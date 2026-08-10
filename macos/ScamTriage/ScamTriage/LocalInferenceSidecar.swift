import AppKit
import Darwin
import Foundation

@MainActor
final class LocalInferenceSidecar {
    enum Backend: String, Sendable {
        case fake
        case openvino
    }

    enum StartupError: LocalizedError {
        case missingExecutable(URL)
        case missingBundledResource(String)
        case exitedBeforeReady(Int32)
        case timedOut

        var errorDescription: String? {
            switch self {
            case .missingExecutable(let url):
                "\(String(localized: "Local inference executable is missing:")) \(url.path)."
            case .missingBundledResource(let name):
                "\(String(localized: "A required bundled local resource is missing:")) \(name)."
            case .exitedBeforeReady(let status):
                "\(String(localized: "Local inference exited before it was ready. Status:")) \(status)."
            case .timedOut:
                String(localized: "Local inference did not become ready before the startup timeout.")
            }
        }
    }

    struct LaunchConfiguration: Equatable, Sendable {
        let executableURL: URL
        let argumentsPrefix: [String]
        let workingDirectoryURL: URL
        let modelURL: URL
        let asrModelURL: URL
        let knowledgeURL: URL
        let isBundled: Bool
    }

    let socketURL: URL
    private let executableURL: URL
    private let argumentsPrefix: [String]
    private let workingDirectoryURL: URL
    private let usesBundledResources: Bool
    private let backend: Backend
    private let modelURL: URL
    private let asrBackend: Backend
    private let asrModelURL: URL
    private let knowledgeURL: URL
    private let startupTimeoutSeconds: Double
    private var process: Process?
    private var startTask: Task<Void, any Error>?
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
        let environment = ProcessInfo.processInfo.environment
        let launch = Self.resolveLaunchConfiguration(environment: environment)
        let backend = Self.resolveTextBackend(environment: environment)
        let asrBackend = Backend(
            rawValue: environment["SCAM_TRIAGE_ASR_BACKEND"] ?? "openvino"
        ) ?? .openvino
        self.init(
            socketURL: UnixSocketClient.defaultSocketURL(),
            executableURL: launch.executableURL,
            argumentsPrefix: launch.argumentsPrefix,
            workingDirectoryURL: launch.workingDirectoryURL,
            usesBundledResources: launch.isBundled,
            backend: backend,
            modelURL: launch.modelURL,
            asrBackend: asrBackend,
            asrModelURL: launch.asrModelURL,
            knowledgeURL: launch.knowledgeURL
        )
    }

    convenience init(
        socketURL: URL,
        pythonURL: URL,
        inferenceRoot: URL,
        backend: Backend = .fake,
        modelURL: URL? = nil,
        asrBackend: Backend = .fake,
        asrModelURL: URL? = nil,
        knowledgeURL: URL? = nil,
        startupTimeoutSeconds: Double = 120
    ) {
        self.init(
            socketURL: socketURL,
            executableURL: pythonURL,
            argumentsPrefix: ["-m", "scam_triage_inference.server"],
            workingDirectoryURL: inferenceRoot,
            usesBundledResources: false,
            backend: backend,
            modelURL: modelURL,
            asrBackend: asrBackend,
            asrModelURL: asrModelURL,
            knowledgeURL: knowledgeURL,
            startupTimeoutSeconds: startupTimeoutSeconds
        )
    }

    init(
        socketURL: URL,
        executableURL: URL,
        argumentsPrefix: [String],
        workingDirectoryURL: URL,
        usesBundledResources: Bool,
        backend: Backend = .fake,
        modelURL: URL? = nil,
        asrBackend: Backend = .fake,
        asrModelURL: URL? = nil,
        knowledgeURL: URL? = nil,
        startupTimeoutSeconds: Double = 120
    ) {
        self.socketURL = socketURL
        self.executableURL = executableURL
        self.argumentsPrefix = argumentsPrefix
        self.workingDirectoryURL = workingDirectoryURL
        self.usesBundledResources = usesBundledResources
        self.backend = backend
        self.asrBackend = asrBackend
        self.modelURL = modelURL ?? workingDirectoryURL
            .deletingLastPathComponent()
            .appending(path: "models", directoryHint: .isDirectory)
            .appending(path: "Qwen2.5-1.5B-Instruct-int4-ov", directoryHint: .isDirectory)
        self.asrModelURL = asrModelURL ?? workingDirectoryURL
            .deletingLastPathComponent()
            .appending(path: "models", directoryHint: .isDirectory)
            .appending(path: "whisper-base-fp16-ov", directoryHint: .isDirectory)
        self.knowledgeURL = knowledgeURL ?? workingDirectoryURL
            .appending(path: "src/scam_triage/knowledge", directoryHint: .isDirectory)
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

    nonisolated static func resolveLaunchConfiguration(
        bundle: Bundle = .main,
        environment: [String: String] = ProcessInfo.processInfo.environment,
        sourceFileURL: URL = URL(fileURLWithPath: #filePath)
    ) -> LaunchConfiguration {
        let repositoryRoot = sourceFileURL
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let developmentInferenceRoot = repositoryRoot
            .appending(path: "inference", directoryHint: .isDirectory)
        let developmentModelsRoot = repositoryRoot
            .appending(path: "models", directoryHint: .isDirectory)

        if let resources = bundle.resourceURL {
            let packageRoot = resources.absoluteURL.standardizedFileURL
                .appending(path: "ScamTriage", directoryHint: .isDirectory)
            let sidecarDirectory = packageRoot
                .appending(path: "Inference", directoryHint: .isDirectory)
                .appending(path: "scam-triage-inference", directoryHint: .isDirectory)
            let sidecar = sidecarDirectory
                .appending(path: "scam-triage-inference", directoryHint: .notDirectory)
            if FileManager.default.isExecutableFile(atPath: sidecar.path) {
                let modelsRoot = packageRoot.appending(path: "Models", directoryHint: .isDirectory)
                return LaunchConfiguration(
                    executableURL: sidecar,
                    argumentsPrefix: [],
                    workingDirectoryURL: sidecarDirectory,
                    modelURL: overriddenModelURL(
                        variable: "SCAM_TRIAGE_MODEL_PATH",
                        environment: environment,
                        fallback: modelsRoot.appending(
                            path: "Qwen2.5-1.5B-Instruct-int4-ov",
                            directoryHint: .isDirectory
                        )
                    ),
                    asrModelURL: overriddenModelURL(
                        variable: "SCAM_TRIAGE_ASR_MODEL_PATH",
                        environment: environment,
                        fallback: modelsRoot.appending(
                            path: "whisper-base-fp16-ov",
                            directoryHint: .isDirectory
                        )
                    ),
                    knowledgeURL: overriddenModelURL(
                        variable: "SCAM_TRIAGE_KNOWLEDGE_PATH",
                        environment: environment,
                        fallback: packageRoot.appending(
                            path: "Knowledge",
                            directoryHint: .isDirectory
                        )
                    ),
                    isBundled: true
                )
            }
        }

        return LaunchConfiguration(
            executableURL: developmentInferenceRoot
                .appending(path: ".venv/bin/python", directoryHint: .notDirectory),
            argumentsPrefix: ["-m", "scam_triage_inference.server"],
            workingDirectoryURL: developmentInferenceRoot,
            modelURL: overriddenModelURL(
                variable: "SCAM_TRIAGE_MODEL_PATH",
                environment: environment,
                fallback: developmentModelsRoot.appending(
                    path: "Qwen2.5-1.5B-Instruct-int4-ov",
                    directoryHint: .isDirectory
                )
            ),
            asrModelURL: overriddenModelURL(
                variable: "SCAM_TRIAGE_ASR_MODEL_PATH",
                environment: environment,
                fallback: developmentModelsRoot.appending(
                    path: "whisper-base-fp16-ov",
                    directoryHint: .isDirectory
                )
            ),
            knowledgeURL: overriddenModelURL(
                variable: "SCAM_TRIAGE_KNOWLEDGE_PATH",
                environment: environment,
                fallback: developmentInferenceRoot
                    .appending(path: "src/scam_triage/knowledge", directoryHint: .isDirectory)
            ),
            isBundled: false
        )
    }

    private nonisolated static func overriddenModelURL(
        variable: String,
        environment: [String: String],
        fallback: URL
    ) -> URL {
        guard let value = environment[variable], !value.isEmpty else { return fallback }
        return URL(fileURLWithPath: value)
    }

    nonisolated static func resolveTextBackend(
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) -> Backend {
        Backend(rawValue: environment["SCAM_TRIAGE_MODEL_BACKEND"] ?? "openvino")
            ?? .openvino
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
        // Coalesce concurrent callers (microphone preparation, Stage-2 screen
        // analysis, and launch prewarm all call start). Without this, two
        // callers racing through the reachability check spawn two server
        // processes; the loser exits with "already running" and its
        // termination handler tears down healthy audio sessions.
        if let startTask {
            try await startTask.value
            return
        }
        let task = Task { try await performStart() }
        startTask = task
        defer { startTask = nil }
        try await task.value
    }

    private func performStart() async throws {
        if UnixSocketClient.isServerReachable(at: socketURL) {
            return
        }
        if let process, process.isRunning {
            try await waitUntilReady(process)
            return
        }
        guard FileManager.default.isExecutableFile(atPath: executableURL.path) else {
            throw StartupError.missingExecutable(executableURL)
        }
        if usesBundledResources {
            guard modelURL.isFileURL,
                  FileManager.default.fileExists(atPath: modelURL.path) else {
                throw StartupError.missingBundledResource("text model")
            }
            guard asrModelURL.isFileURL,
                  FileManager.default.fileExists(atPath: asrModelURL.path) else {
                throw StartupError.missingBundledResource("speech model")
            }
            guard knowledgeURL.isFileURL,
                  FileManager.default.fileExists(atPath: knowledgeURL.path) else {
                throw StartupError.missingBundledResource("knowledge pack")
            }
        }

        let process = Process()
        process.executableURL = executableURL
        process.arguments = argumentsPrefix + [
            "--socket", socketURL.path,
            "--backend", backend.rawValue,
            "--model-path", modelURL.path,
            "--knowledge-path", knowledgeURL.path,
            "--asr-backend", asrBackend.rawValue,
            "--asr-model-path", asrModelURL.path,
        ]
        process.currentDirectoryURL = workingDirectoryURL
        var environment = ProcessInfo.processInfo.environment
        if !usesBundledResources {
            environment["PYTHONPATH"] = workingDirectoryURL
                .appending(path: "src", directoryHint: .isDirectory).path
        } else {
            environment.removeValue(forKey: "PYTHONPATH")
        }
        environment["PYTHONDONTWRITEBYTECODE"] = "1"
        environment["HF_HUB_OFFLINE"] = "1"
        environment["TRANSFORMERS_OFFLINE"] = "1"
        environment["OPENVINO_TELEMETRY_OPT_OUT"] = "1"
        environment["DO_NOT_TRACK"] = "1"
        process.environment = environment
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        process.terminationHandler = { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, !self.stoppingIntentionally else { return }
                // Only treat the exit as an interruption when no server owns
                // the socket anymore. A redundant process that lost the
                // socket race exits harmlessly while the real server keeps
                // serving; the 500ms audio health probe still catches any
                // genuine loss of the backend.
                guard !UnixSocketClient.isServerReachable(at: self.socketURL) else { return }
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
            let gracefulExitDeadline = Date().addingTimeInterval(1)
            while process.isRunning, Date() < gracefulExitDeadline {
                usleep(10_000)
            }
            if process.isRunning {
                Darwin.kill(process.processIdentifier, SIGKILL)
            }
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
