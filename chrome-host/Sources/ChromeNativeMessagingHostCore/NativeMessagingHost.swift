import BrowserBridgeProtocol
import Darwin
import Foundation

public protocol BrowserBridgeTransport {
    func analyze(_ request: SafariBridgeRequest) -> SafariBridgeResponse
}

public struct UnixSocketBrowserBridgeTransport: BrowserBridgeTransport {
    private let socketURL: URL
    private let timeout: TimeInterval

    public init(
        socketURL: URL = ChromeBridgeSocketLocation.socketURL(),
        // This bridge waits on the same local Stage 2 generation the app does.
        timeout: TimeInterval = 120
    ) {
        self.socketURL = socketURL
        self.timeout = timeout
    }

    public func analyze(_ request: SafariBridgeRequest) -> SafariBridgeResponse {
        guard var requestData = try? JSONEncoder().encode(request) else {
            return .failure(
                .invalidMessage,
                requestId: request.requestId,
                errorCode: "bridge_encoding_failed"
            )
        }
        requestData.append(0x0A)

        let descriptor = Darwin.socket(AF_UNIX, SOCK_STREAM, 0)
        guard descriptor >= 0 else {
            return disconnected(requestID: request.requestId)
        }
        defer { Darwin.close(descriptor) }

        do {
            try configureTimeouts(descriptor)
            try connect(descriptor, path: socketURL.path)
            try sendAll(requestData, descriptor: descriptor)
            let responseData = try receiveLine(descriptor: descriptor)
            return try JSONDecoder().decode(SafariBridgeResponse.self, from: responseData)
        } catch {
            return disconnected(requestID: request.requestId)
        }
    }

    private func disconnected(requestID: String) -> SafariBridgeResponse {
        .failure(
            .appNotRunning,
            requestId: requestID,
            errorCode: "app_bridge_unreachable"
        )
    }

    private func connect(_ descriptor: Int32, path: String) throws {
        var address = sockaddr_un()
        let pathBytes = Array(path.utf8CString)
        guard pathBytes.count <= MemoryLayout.size(ofValue: address.sun_path) else {
            throw TransportError.pathTooLong
        }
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
                Darwin.connect(descriptor, $0, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
        guard result == 0 else { throw TransportError.system }
    }

    private func configureTimeouts(_ descriptor: Int32) throws {
        var value = timeval(tv_sec: Int(timeout), tv_usec: 0)
        let size = socklen_t(MemoryLayout<timeval>.size)
        guard Darwin.setsockopt(descriptor, SOL_SOCKET, SO_RCVTIMEO, &value, size) == 0,
              Darwin.setsockopt(descriptor, SOL_SOCKET, SO_SNDTIMEO, &value, size) == 0 else {
            throw TransportError.system
        }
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
                    throw TransportError.system
                }
                sent += count
            }
        }
    }

    private func receiveLine(descriptor: Int32) throws -> Data {
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 4_096)
        while data.count <= NativeMessagingHost.maximumResponseBytes {
            let count = Darwin.recv(descriptor, &buffer, buffer.count, 0)
            if count < 0 {
                if errno == EINTR { continue }
                throw TransportError.system
            }
            guard count > 0 else { throw TransportError.incomplete }
            data.append(contentsOf: buffer.prefix(count))
            if let newline = data.firstIndex(of: 0x0A) {
                return Data(data[..<newline])
            }
        }
        throw TransportError.tooLarge
    }

    private enum TransportError: Error {
        case system
        case incomplete
        case tooLarge
        case pathTooLong
    }
}

public struct NativeMessagingHost {
    public static let maximumRequestBytes = SafariNativeMessageValidator.maximumPayloadBytes
    public static let maximumResponseBytes = 1_048_576

    private let transport: any BrowserBridgeTransport
    private let allowedOrigin: String

    public init(
        transport: any BrowserBridgeTransport = UnixSocketBrowserBridgeTransport(),
        allowedOrigin: String = chromeDevelopmentOrigin
    ) {
        self.transport = transport
        self.allowedOrigin = allowedOrigin
    }

    public func run(
        input: FileHandle = .standardInput,
        output: FileHandle = .standardOutput,
        callerOrigin: String?
    ) {
        guard callerOrigin == allowedOrigin else {
            write(
                .failure(.invalidMessage, errorCode: "caller_origin_not_allowed"),
                to: output
            )
            return
        }

        while true {
            do {
                guard let header = try readExactly(4, from: input) else { return }
                let length = Int(header.withUnsafeBytes { bytes in
                    bytes.loadUnaligned(as: UInt32.self)
                })
                guard length > 0, length <= Self.maximumRequestBytes else {
                    write(
                        .failure(.invalidMessage, errorCode: "payload_too_large"),
                        to: output
                    )
                    return
                }
                guard let payload = try readExactly(length, from: input) else {
                    write(
                        .failure(.invalidMessage, errorCode: "incomplete_payload"),
                        to: output
                    )
                    return
                }
                write(process(payload), to: output)
            } catch {
                write(
                    .failure(.invalidMessage, errorCode: "native_message_io_failed"),
                    to: output
                )
                return
            }
        }
    }

    public func process(_ payload: Data) -> SafariBridgeResponse {
        guard String(data: payload, encoding: .utf8) != nil else {
            return .failure(.invalidMessage, errorCode: "invalid_encoding")
        }

        let request: SafariNativeRequestEnvelope
        do {
            let object = try JSONSerialization.jsonObject(with: payload)
            request = try SafariNativeMessageValidator.decodeAndValidate(object)
        } catch let error as SafariNativeValidationError {
            return .failure(.invalidMessage, errorCode: error.rawValue)
        } catch {
            return .failure(.invalidMessage, errorCode: "invalid_json")
        }

        guard request.type == .analyzePage else {
            return .failure(
                .invalidMessage,
                requestId: request.requestId,
                errorCode: "unsupported_message_type"
            )
        }
        guard request.browser == .chrome || request.browser == .chromium else {
            return .failure(
                .invalidMessage,
                requestId: request.requestId,
                errorCode: "invalid_browser"
            )
        }
        guard let windowID = request.windowId,
              let tabID = request.tabId,
              let state = request.state else {
            return .failure(
                .invalidMessage,
                requestId: request.requestId,
                errorCode: "missing_page_state"
            )
        }

        return transport.analyze(
            SafariBridgeRequest(
                schemaVersion: safariBridgeSchemaVersion,
                requestId: request.requestId,
                browser: request.browser,
                windowId: windowID,
                tabId: tabID,
                pageState: state
            )
        )
    }

    private func readExactly(_ byteCount: Int, from input: FileHandle) throws -> Data? {
        var data = Data()
        while data.count < byteCount {
            let chunk = try input.read(upToCount: byteCount - data.count) ?? Data()
            if chunk.isEmpty {
                if data.isEmpty { return nil }
                throw NativeMessageIOError.incomplete
            }
            data.append(chunk)
        }
        return data
    }

    private func write(_ response: SafariBridgeResponse, to output: FileHandle) {
        guard let payload = try? JSONEncoder().encode(response),
              payload.count <= Self.maximumResponseBytes else {
            return
        }
        var length = UInt32(payload.count)
        let header = withUnsafeBytes(of: &length) { Data($0) }
        try? output.write(contentsOf: header)
        try? output.write(contentsOf: payload)
    }

    private enum NativeMessageIOError: Error {
        case incomplete
    }
}
