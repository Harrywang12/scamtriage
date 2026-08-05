import Darwin
import Foundation

final class SafariAppBridgeService: @unchecked Sendable {
    typealias Handler = @MainActor @Sendable (SafariBridgeRequest) async -> SafariBridgeResponse

    private static let maximumMessageBytes = 1_048_576
    private let configuredSocketURL: URL?
    private let handler: Handler
    private let acceptQueue = DispatchQueue(label: "ScamTriage.SafariBridge.Accept")
    private let connectionQueue = DispatchQueue(
        label: "ScamTriage.SafariBridge.Connection",
        attributes: .concurrent
    )
    private let lock = NSLock()
    private var listenerDescriptor: Int32 = -1
    private var socketURL: URL?

    init(socketURL: URL?, handler: @escaping Handler) {
        configuredSocketURL = socketURL
        self.handler = handler
    }

    func start() {
        guard let url = configuredSocketURL else { return }
        let descriptor = Darwin.socket(AF_UNIX, SOCK_STREAM, 0)
        guard descriptor >= 0 else { return }
        do {
            try prepareSocketDirectory(url.deletingLastPathComponent())
            try bind(descriptor: descriptor, path: url.path)
            guard Darwin.listen(descriptor, 8) == 0 else {
                throw BridgeError.system
            }
            guard Darwin.chmod(url.path, S_IRUSR | S_IWUSR) == 0 else {
                throw BridgeError.system
            }
            lock.lock()
            listenerDescriptor = descriptor
            socketURL = url
            lock.unlock()
            acceptQueue.async { [weak self] in self?.acceptConnections() }
        } catch {
            Darwin.close(descriptor)
            Darwin.unlink(url.path)
        }
    }

    deinit {
        stop()
    }

    private func stop() {
        lock.lock()
        let descriptor = listenerDescriptor
        let url = socketURL
        listenerDescriptor = -1
        socketURL = nil
        lock.unlock()
        if descriptor >= 0 {
            Darwin.shutdown(descriptor, SHUT_RDWR)
            Darwin.close(descriptor)
        }
        if let url { Darwin.unlink(url.path) }
    }

    private func acceptConnections() {
        while true {
            lock.lock()
            let descriptor = listenerDescriptor
            lock.unlock()
            guard descriptor >= 0 else { return }
            let connection = Darwin.accept(descriptor, nil, nil)
            if connection < 0 {
                if errno == EINTR { continue }
                return
            }
            connectionQueue.async { [weak self] in
                self?.handleConnection(connection)
            }
        }
    }

    private func handleConnection(_ descriptor: Int32) {
        guard let data = try? receiveLine(descriptor: descriptor),
              let request = try? JSONDecoder().decode(SafariBridgeRequest.self, from: data) else {
            sendAndClose(
                .failure(.invalidMessage, errorCode: "invalid_bridge_request"),
                descriptor: descriptor
            )
            return
        }
        Task { @MainActor [handler] in
            let response = await handler(request)
            self.connectionQueue.async {
                self.sendAndClose(response, descriptor: descriptor)
            }
        }
    }

    private func sendAndClose(_ response: SafariBridgeResponse, descriptor: Int32) {
        defer { Darwin.close(descriptor) }
        guard var data = try? JSONEncoder().encode(response) else { return }
        data.append(0x0A)
        try? sendAll(data, descriptor: descriptor)
    }

    private func receiveLine(descriptor: Int32) throws -> Data {
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 4_096)
        while data.count <= Self.maximumMessageBytes {
            let count = Darwin.recv(descriptor, &buffer, buffer.count, 0)
            if count < 0 {
                if errno == EINTR { continue }
                throw BridgeError.system
            }
            guard count > 0 else { throw BridgeError.incomplete }
            data.append(contentsOf: buffer.prefix(count))
            if let newline = data.firstIndex(of: 0x0A) {
                return Data(data[..<newline])
            }
        }
        throw BridgeError.tooLarge
    }

    private func sendAll(_ data: Data, descriptor: Int32) throws {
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
                    throw BridgeError.system
                }
                sent += count
            }
        }
    }

    private func bind(descriptor: Int32, path: String) throws {
        var address = sockaddr_un()
        let pathBytes = Array(path.utf8CString)
        guard pathBytes.count <= MemoryLayout.size(ofValue: address.sun_path) else {
            throw BridgeError.pathTooLong
        }
        Darwin.unlink(path)
        address.sun_len = UInt8(MemoryLayout<sockaddr_un>.size)
        address.sun_family = sa_family_t(AF_UNIX)
        let pathOffset = MemoryLayout<sockaddr_un>.offset(of: \.sun_path)!
        pathBytes.withUnsafeBytes { source in
            withUnsafeMutableBytes(of: &address) { destination in
                destination.baseAddress!.advanced(by: pathOffset).copyMemory(
                    from: source.baseAddress!,
                    byteCount: pathBytes.count
                )
            }
        }
        let result = withUnsafePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                Darwin.bind(descriptor, $0, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
        guard result == 0 else { throw BridgeError.system }
    }

    private func prepareSocketDirectory(_ directory: URL) throws {
        try FileManager.default.createDirectory(
            at: directory,
            withIntermediateDirectories: true
        )
        guard Darwin.chmod(directory.path, S_IRWXU) == 0 else {
            throw BridgeError.system
        }
    }

    private enum BridgeError: Error {
        case system
        case incomplete
        case tooLarge
        case pathTooLong
    }
}
