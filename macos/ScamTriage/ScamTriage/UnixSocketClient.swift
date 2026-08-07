import Darwin
import Foundation

protocol AnalysisClient: Sendable {
    func analyze(_ event: InputEvent) async throws -> ScamAnalysisResult
}

enum IPCError: LocalizedError {
    case socketPathTooLong
    case connectionFailed(String)
    case writeFailed(String)
    case requestTooLarge
    case responseTooLarge
    case incompleteResponse
    case emptyResponse
    case invalidResponse(Error)

    var errorDescription: String? {
        switch self {
        case .socketPathTooLong:
            String(localized: "The local inference socket path is too long.")
        case .connectionFailed(let reason):
            "\(String(localized: "Could not connect to local inference:")) \(reason)"
        case .writeFailed(let reason):
            "\(String(localized: "Could not send text to local inference:")) \(reason)"
        case .requestTooLarge:
            String(localized: "The text is too large for local inference.")
        case .responseTooLarge:
            String(localized: "Local inference returned an oversized response.")
        case .incompleteResponse:
            String(localized: "Local inference returned an incomplete response.")
        case .emptyResponse:
            String(localized: "Local inference closed without returning a result.")
        case .invalidResponse:
            String(localized: "Local inference returned an invalid result.")
        }
    }
}

struct UnixSocketClient: AnalysisClient {
    let socketURL: URL
    let audioLimits: AudioPrivacyLimits
    let audioCredentialStore: AudioSessionCredentialStore

    init(
        socketURL: URL = Self.defaultSocketURL(),
        audioLimits: AudioPrivacyLimits = .fromEnvironment(),
        audioCredentialStore: AudioSessionCredentialStore = AudioSessionCredentialStore()
    ) {
        self.socketURL = socketURL
        self.audioLimits = audioLimits
        self.audioCredentialStore = audioCredentialStore
    }

    nonisolated static func defaultSocketURL() -> URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appending(path: "Library/Application Support/ScamTriage", directoryHint: .isDirectory)
            .appending(path: "inference.sock", directoryHint: .notDirectory)
    }

    nonisolated static func isServerReachable(at socketURL: URL) -> Bool {
        let descriptor = Darwin.socket(AF_UNIX, SOCK_STREAM, 0)
        guard descriptor >= 0 else { return false }
        defer { Darwin.close(descriptor) }

        do {
            try connect(descriptor: descriptor, path: socketURL.path)
            return true
        } catch {
            return false
        }
    }

    func analyze(_ event: InputEvent) async throws -> ScamAnalysisResult {
        let socketURL = socketURL
        return try await Task.detached {
            try Self.analyzeSynchronously(event, socketURL: socketURL)
        }.value
    }

    nonisolated private static func analyzeSynchronously(
        _ event: InputEvent,
        socketURL: URL
    ) throws -> ScamAnalysisResult {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        var request = try encoder.encode(event)
        request.append(0x0A)
        guard request.count <= 1_048_576 else {
            throw IPCError.requestTooLarge
        }

        let descriptor = Darwin.socket(AF_UNIX, SOCK_STREAM, 0)
        guard descriptor >= 0 else {
            throw IPCError.connectionFailed(currentError())
        }
        defer { Darwin.close(descriptor) }

        try configureTimeouts(descriptor: descriptor)
        try connect(descriptor: descriptor, path: socketURL.path)
        try sendAll(request, descriptor: descriptor)

        var response = Data()
        var buffer = [UInt8](repeating: 0, count: 4096)
        var receivedNewline = false
        while response.count <= 1_048_576 {
            let count = Darwin.recv(descriptor, &buffer, buffer.count, 0)
            if count < 0 {
                if errno == EINTR { continue }
                if errno == EAGAIN || errno == EWOULDBLOCK {
                    throw IPCError.connectionFailed("timed out")
                }
                throw IPCError.connectionFailed(currentError())
            }
            if count == 0 { break }
            response.append(contentsOf: buffer.prefix(count))
            if let newline = response.firstIndex(of: 0x0A) {
                response = response[..<newline]
                receivedNewline = true
                break
            }
        }

        guard response.count <= 1_048_576 else {
            throw IPCError.responseTooLarge
        }
        guard !response.isEmpty else {
            throw IPCError.emptyResponse
        }
        guard receivedNewline else {
            throw IPCError.incompleteResponse
        }

        do {
            return try JSONDecoder().decode(ScamAnalysisResult.self, from: response)
        } catch {
            throw IPCError.invalidResponse(error)
        }
    }

    nonisolated static func connect(descriptor: Int32, path: String) throws {
        let pathBytes = Array(path.utf8CString)
        var address = sockaddr_un()
        guard pathBytes.count <= MemoryLayout.size(ofValue: address.sun_path) else {
            throw IPCError.socketPathTooLong
        }

        address.sun_len = UInt8(MemoryLayout<sockaddr_un>.size)
        address.sun_family = sa_family_t(AF_UNIX)
        let pathOffset = MemoryLayout<sockaddr_un>.offset(of: \.sun_path)!
        pathBytes.withUnsafeBytes { source in
            withUnsafeMutableBytes(of: &address) { destination in
                destination.baseAddress!
                    .advanced(by: pathOffset)
                    .copyMemory(from: source.baseAddress!, byteCount: pathBytes.count)
            }
        }

        let result = withUnsafePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                Darwin.connect(descriptor, $0, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
        guard result == 0 else {
            throw IPCError.connectionFailed(currentError())
        }
    }

    nonisolated static func sendAll(_ data: Data, descriptor: Int32) throws {
        try data.withUnsafeBytes { bytes in
            var sent = 0
            while sent < bytes.count {
                let count = Darwin.send(
                    descriptor,
                    bytes.baseAddress!.advanced(by: sent),
                    bytes.count - sent,
                    MSG_NOSIGNAL
                )
                if count < 0 {
                    if errno == EINTR { continue }
                    throw IPCError.writeFailed(currentError())
                }
                sent += count
            }
        }
    }

    /// Stage 2 runs a local model on CPU, so the socket must outlast generation.
    /// Measured worst case is a few seconds; this leaves headroom for a cold
    /// model load without letting a wedged sidecar block the caller forever.
    nonisolated static let analysisTimeoutSeconds = 120

    nonisolated static func configureTimeouts(
        descriptor: Int32,
        seconds: Int = analysisTimeoutSeconds
    ) throws {
        var timeout = timeval(tv_sec: seconds, tv_usec: 0)
        let size = socklen_t(MemoryLayout<timeval>.size)
        let receiveResult = withUnsafePointer(to: &timeout) {
            Darwin.setsockopt(descriptor, SOL_SOCKET, SO_RCVTIMEO, $0, size)
        }
        let sendResult = withUnsafePointer(to: &timeout) {
            Darwin.setsockopt(descriptor, SOL_SOCKET, SO_SNDTIMEO, $0, size)
        }
        guard receiveResult == 0, sendResult == 0 else {
            throw IPCError.connectionFailed(currentError())
        }
    }

    nonisolated static func currentError() -> String {
        String(cString: strerror(errno))
    }
}

nonisolated final class AudioSessionCredentialStore: @unchecked Sendable {
    private struct Key: Hashable {
        let requestID: UUID
        let sessionID: UUID
    }

    private var credentials: [Key: UUID] = [:]
    private var latestBySession: [UUID: Key] = [:]
    private let lock = NSLock()

    func set(_ token: UUID, requestID: UUID, sessionID: UUID) {
        lock.lock()
        let key = Key(requestID: requestID, sessionID: sessionID)
        if let previous = latestBySession[sessionID], previous != key {
            credentials.removeValue(forKey: previous)
        }
        credentials[key] = token
        latestBySession[sessionID] = key
        lock.unlock()
    }

    func credential(requestID: UUID, sessionID: UUID) -> (requestID: UUID, token: UUID)? {
        lock.lock(); defer { lock.unlock() }
        let requested = Key(requestID: requestID, sessionID: sessionID)
        let key = credentials[requested] == nil ? latestBySession[sessionID] : requested
        guard let key, let token = credentials[key] else { return nil }
        return (key.requestID, token)
    }

    func remove(requestID: UUID, sessionID: UUID) {
        lock.lock()
        let requested = Key(requestID: requestID, sessionID: sessionID)
        let key = credentials[requested] == nil ? latestBySession[sessionID] : requested
        if let key {
            credentials.removeValue(forKey: key)
            if latestBySession[sessionID] == key {
                latestBySession.removeValue(forKey: sessionID)
            }
        }
        lock.unlock()
    }

    func removeAll() {
        lock.lock()
        credentials.removeAll(keepingCapacity: false)
        latestBySession.removeAll(keepingCapacity: false)
        lock.unlock()
    }
}
