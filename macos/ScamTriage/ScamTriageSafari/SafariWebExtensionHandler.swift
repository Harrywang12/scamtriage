import AppKit
import Darwin
import Foundation
import SafariServices

final class SafariWebExtensionHandler: NSObject, NSExtensionRequestHandling {
    func beginRequest(with context: NSExtensionContext) {
        guard let item = context.inputItems.first as? NSExtensionItem,
              let message = extensionMessage(from: item) else {
            reply(
                context,
                with: .failure(.invalidMessage, errorCode: "missing_native_message")
            )
            return
        }

        let request: SafariNativeRequestEnvelope
        do {
            request = try SafariNativeMessageValidator.decodeAndValidate(message)
        } catch let error as SafariNativeValidationError {
            reply(
                context,
                with: .failure(.invalidMessage, errorCode: error.rawValue)
            )
            return
        } catch {
            reply(
                context,
                with: .failure(.invalidMessage, errorCode: "invalid_native_message")
            )
            return
        }

        switch request.type {
        case .openApp:
            let opened = NSWorkspace.shared.open(containingApplicationURL())
            reply(
                context,
                with: SafariBridgeResponse(
                    schemaVersion: safariBridgeSchemaVersion,
                    connectionState: opened ? .connected : .unavailable,
                    accepted: opened,
                    duplicate: false,
                    route: nil,
                    requestId: request.requestId,
                    analysisResult: nil,
                    errorCode: opened ? nil : "containing_app_open_failed"
                )
            )

        case .analyzePage:
            guard let windowID = request.windowId,
                  let tabID = request.tabId,
                  let state = request.state else {
                reply(
                    context,
                    with: .failure(
                        .invalidMessage,
                        requestId: request.requestId,
                        errorCode: "missing_page_state"
                    )
                )
                return
            }
            let bridgeRequest = SafariBridgeRequest(
                schemaVersion: safariBridgeSchemaVersion,
                requestId: request.requestId,
                browser: request.browser,
                windowId: windowID,
                tabId: tabID,
                pageState: state
            )
            DispatchQueue.global(qos: .userInitiated).async {
                let response = SafariAppBridgeClient().analyze(bridgeRequest)
                self.reply(context, with: response)
            }
        }
    }

    private func containingApplicationURL() -> URL {
        Bundle.main.bundleURL
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }

    private func reply(_ context: NSExtensionContext, with response: SafariBridgeResponse) {
        let item = NSExtensionItem()
        let object: Any
        if let data = try? JSONEncoder().encode(response),
           let encodedObject = try? JSONSerialization.jsonObject(with: data) {
            object = encodedObject
        } else {
            object = [
                "schemaVersion": safariBridgeSchemaVersion,
                "connectionState": SafariConnectionStatePayload.unavailable.rawValue,
                "accepted": false,
                "duplicate": false,
                "errorCode": "response_encoding_failed",
            ]
        }
        if #available(macOS 11.0, *) {
            item.userInfo = [SFExtensionMessageKey: object]
        } else {
            item.userInfo = ["message": object]
        }
        context.completeRequest(returningItems: [item], completionHandler: nil)
    }

    private func extensionMessage(from item: NSExtensionItem) -> Any? {
        if #available(macOS 11.0, *) {
            return item.userInfo?[SFExtensionMessageKey]
        }
        return item.userInfo?["message"]
    }
}

private struct SafariAppBridgeClient {
    private static let maximumMessageBytes = 1_048_576
    // This bridge waits on the same local Stage 2 generation the app does.
    private let timeout: TimeInterval = 120

    func analyze(_ request: SafariBridgeRequest) -> SafariBridgeResponse {
        guard let socketURL = SafariBridgeSocketLocation.socketURL() else {
            return .failure(
                .appNotRunning,
                requestId: request.requestId,
                errorCode: "app_group_unavailable"
            )
        }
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
            return .failure(
                .appNotRunning,
                requestId: request.requestId,
                errorCode: "app_bridge_socket_failed"
            )
        }
        defer { Darwin.close(descriptor) }

        do {
            try configureTimeouts(descriptor)
            try connect(descriptor, path: socketURL.path)
            try sendAll(requestData, descriptor: descriptor)
            let responseData = try receiveLine(descriptor: descriptor)
            return try JSONDecoder().decode(SafariBridgeResponse.self, from: responseData)
        } catch {
            return .failure(
                .appNotRunning,
                requestId: request.requestId,
                errorCode: "app_bridge_unreachable"
            )
        }
    }

    private func connect(_ descriptor: Int32, path: String) throws {
        var address = sockaddr_un()
        let pathBytes = Array(path.utf8CString)
        guard pathBytes.count <= MemoryLayout.size(ofValue: address.sun_path) else {
            throw BridgeError.pathTooLong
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
        guard result == 0 else { throw BridgeError.system }
    }

    private func configureTimeouts(_ descriptor: Int32) throws {
        var value = timeval(tv_sec: Int(timeout), tv_usec: 0)
        let size = socklen_t(MemoryLayout<timeval>.size)
        guard Darwin.setsockopt(descriptor, SOL_SOCKET, SO_RCVTIMEO, &value, size) == 0,
              Darwin.setsockopt(descriptor, SOL_SOCKET, SO_SNDTIMEO, &value, size) == 0 else {
            throw BridgeError.system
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
                    throw BridgeError.system
                }
                sent += count
            }
        }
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

    private enum BridgeError: Error {
        case system
        case incomplete
        case tooLarge
        case pathTooLong
    }
}
