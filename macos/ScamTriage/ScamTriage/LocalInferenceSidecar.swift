import AppKit
import Foundation

@MainActor
final class LocalInferenceSidecar {
    enum StartupError: LocalizedError {
        case missingPython(URL)
        case exitedBeforeReady(Int32)
        case timedOut

        var errorDescription: String? {
            switch self {
            case .missingPython(let url):
                "Local inference is not installed. Create the Python environment at \(url.deletingLastPathComponent().deletingLastPathComponent().path)."
            case .exitedBeforeReady(let status):
                "Local inference exited before it was ready (status \(status))."
            case .timedOut:
                "Local inference did not become ready within five seconds."
            }
        }
    }

    let socketURL: URL
    private let pythonURL: URL
    private let inferenceRoot: URL
    private var process: Process?
    private var terminationObserver: NSObjectProtocol?

    convenience init() {
        let repositoryRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let inferenceRoot = repositoryRoot.appending(path: "inference", directoryHint: .isDirectory)
        self.init(
            socketURL: UnixSocketClient.defaultSocketURL(),
            pythonURL: inferenceRoot.appending(path: ".venv/bin/python", directoryHint: .notDirectory),
            inferenceRoot: inferenceRoot
        )
    }

    init(socketURL: URL, pythonURL: URL, inferenceRoot: URL) {
        self.socketURL = socketURL
        self.pythonURL = pythonURL
        self.inferenceRoot = inferenceRoot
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
        process.arguments = ["-m", "scam_triage_inference.server", "--socket", socketURL.path]
        process.currentDirectoryURL = inferenceRoot
        var environment = ProcessInfo.processInfo.environment
        environment["PYTHONPATH"] = inferenceRoot.appending(path: "src", directoryHint: .isDirectory).path
        process.environment = environment
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice

        try process.run()
        self.process = process
        do {
            try await waitUntilReady(process)
        } catch {
            stop()
            throw error
        }
    }

    func stop() {
        guard let process else { return }
        if process.isRunning {
            process.terminate()
            process.waitUntilExit()
        }
        self.process = nil
    }

    private func waitUntilReady(_ process: Process) async throws {
        for _ in 0..<100 {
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
