import AVFoundation
import AppKit
import Foundation

enum MicrophoneSessionState: String, Sendable {
    case idle
    case awaitingConfirmation
    case requestingPermission
    case starting
    case active
    case stopping
    case stopped
    case failed
}

enum MicrophoneCaptureError: LocalizedError, Equatable {
    case permissionDenied
    case noInputDevice
    case invalidSampleRate
    case invalidChannelCount
    case engineFailure
    case interrupted
    case inputUnavailable
    case durationLimitReached
    case importedAudioActive
    case sidecarDisconnected

    var errorDescription: String? {
        switch self {
        case .permissionDenied: "Microphone permission was denied."
        case .noInputDevice: "No microphone input device is available."
        case .invalidSampleRate: "The microphone reported an invalid sample rate."
        case .invalidChannelCount: "The microphone reported no input channels."
        case .engineFailure: "Microphone audio processing failed."
        case .interrupted: "Microphone analysis was interrupted."
        case .inputUnavailable: "The microphone input disappeared."
        case .durationLimitReached: "The microphone analysis time limit was reached."
        case .importedAudioActive: "Close the imported-audio session before analyzing a call."
        case .sidecarDisconnected: "Local speech recognition disconnected."
        }
    }
}

struct MicrophoneInputDescription: Equatable, Sendable {
    let hasInputDevice: Bool
    let sampleRate: Double
    let channelCount: Int
}

@MainActor
protocol MicrophonePermissionProviding: AnyObject {
    func authorizationStatus() -> AVAuthorizationStatus
    func requestAccess() async -> Bool
    func openSystemSettings()
}

@MainActor
final class SystemMicrophonePermission: MicrophonePermissionProviding {
    func authorizationStatus() -> AVAuthorizationStatus {
        switch AVAudioApplication.shared.recordPermission {
        case .granted:
            .authorized
        case .denied:
            .denied
        case .undetermined:
            .notDetermined
        @unknown default:
            .restricted
        }
    }

    func requestAccess() async -> Bool {
        await AVAudioApplication.requestRecordPermission()
    }

    func openSystemSettings() {
        guard let url = URL(
            string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone"
        ) else { return }
        NSWorkspace.shared.open(url)
    }
}

protocol MicrophoneCapturing: AnyObject {
    var isCapturing: Bool { get }
    var inputDescription: MicrophoneInputDescription { get }
    var onPCMBuffer: (@Sendable ([Float]) -> Void)? { get set }
    var onFailure: (@Sendable (MicrophoneCaptureError) -> Void)? { get set }
    func start() throws
    func stop()
}

final class AVAudioEngineMicrophoneCapture: MicrophoneCapturing {
    private let engine = AVAudioEngine()
    private var converter: MicrophonePCMConverter?
    private var isRunning = false
    private var configurationObserver: NSObjectProtocol?

    var onPCMBuffer: (@Sendable ([Float]) -> Void)?
    var onFailure: (@Sendable (MicrophoneCaptureError) -> Void)?
    var isCapturing: Bool { isRunning }

    var inputDescription: MicrophoneInputDescription {
        let format = engine.inputNode.inputFormat(forBus: 0)
        return MicrophoneInputDescription(
            hasInputDevice: engine.inputNode.numberOfInputs > 0,
            sampleRate: format.sampleRate,
            channelCount: Int(format.channelCount)
        )
    }

    func start() throws {
        let description = inputDescription
        guard description.hasInputDevice else { throw MicrophoneCaptureError.noInputDevice }
        guard description.sampleRate > 0 else { throw MicrophoneCaptureError.invalidSampleRate }
        guard description.channelCount > 0 else { throw MicrophoneCaptureError.invalidChannelCount }
        let inputNode = engine.inputNode
        let inputFormat = inputNode.inputFormat(forBus: 0)
        guard let converter = MicrophonePCMConverter(sourceFormat: inputFormat) else {
            throw MicrophoneCaptureError.engineFailure
        }
        self.converter = converter
        inputNode.removeTap(onBus: 0)
        inputNode.installTap(onBus: 0, bufferSize: 2_048, format: nil) { [weak self] buffer, _ in
            guard let self, self.isRunning, let converter = self.converter else { return }
            do {
                let samples = try converter.convert(buffer)
                if !samples.isEmpty { self.onPCMBuffer?(samples) }
            } catch {
                self.onFailure?(.engineFailure)
            }
        }
        do {
            isRunning = true
            engine.prepare()
            try engine.start()
            configurationObserver = NotificationCenter.default.addObserver(
                forName: .AVAudioEngineConfigurationChange,
                object: engine,
                queue: nil
            ) { [weak self] _ in
                guard let self, self.isRunning else { return }
                self.onFailure?(.inputUnavailable)
            }
        } catch {
            isRunning = false
            inputNode.removeTap(onBus: 0)
            self.converter = nil
            throw MicrophoneCaptureError.engineFailure
        }
    }

    func stop() {
        isRunning = false
        if let configurationObserver {
            NotificationCenter.default.removeObserver(configurationObserver)
            self.configurationObserver = nil
        }
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        engine.reset()
        converter = nil
    }
}

final class MicrophonePCMConverter {
    private let targetFormat = AVAudioFormat(
        commonFormat: .pcmFormatFloat32,
        sampleRate: Double(AudioImportLimits.sampleRate),
        channels: AVAudioChannelCount(AudioImportLimits.channelCount),
        interleaved: false
    )!
    private let converter: AVAudioConverter

    init?(sourceFormat: AVAudioFormat) {
        guard sourceFormat.sampleRate > 0, sourceFormat.channelCount > 0,
              let converter = AVAudioConverter(from: sourceFormat, to: targetFormat) else {
            return nil
        }
        self.converter = converter
    }

    func convert(_ input: AVAudioPCMBuffer) throws -> [Float] {
        let outputCapacity = AVAudioFrameCount(
            ceil(
                Double(input.frameLength)
                    * targetFormat.sampleRate
                    / input.format.sampleRate
            ) + 64
        )
        guard let output = AVAudioPCMBuffer(
            pcmFormat: targetFormat,
            frameCapacity: max(1, outputCapacity)
        ) else {
            throw MicrophoneCaptureError.engineFailure
        }

        var suppliedInput = false
        var conversionError: NSError?
        let status = converter.convert(to: output, error: &conversionError) { _, inputStatus in
            guard !suppliedInput else {
                // This is a continuing microphone stream. The converter may ask for
                // another buffer after consuming this tap, but the stream has not ended.
                inputStatus.pointee = .noDataNow
                return nil
            }
            suppliedInput = true
            inputStatus.pointee = .haveData
            return input
        }

        guard conversionError == nil, status != .error else {
            throw MicrophoneCaptureError.engineFailure
        }
        // Sample-rate converters may emit no frames while priming. inputRanDry and an
        // empty output are normal here; the next microphone tap continues the stream.
        guard output.frameLength > 0 else { return [] }
        guard let samples = output.floatChannelData?.pointee else {
            throw MicrophoneCaptureError.engineFailure
        }
        return Array(UnsafeBufferPointer(start: samples, count: Int(output.frameLength)))
    }
}

nonisolated final class PCM16KRingBuffer: @unchecked Sendable {
    enum AppendResult: Equatable, Sendable {
        case accepted
        case rejectedBackpressure(droppedSamples: Int)
    }

    private let capacity: Int
    private let chunkSamples: Int
    private let maximumQueuedChunks: Int
    private var storage: [Float] = []
    private var rejectedSamples = 0
    private let lock = NSLock()

    init(
        capacity: Int = AudioImportLimits.microphoneRingBufferSamples,
        chunkSamples: Int = AudioImportLimits.maximumDecodedChunkBytes / MemoryLayout<Float>.size,
        maximumQueuedChunks: Int = 4
    ) {
        self.capacity = max(1, capacity)
        self.chunkSamples = max(1, chunkSamples)
        self.maximumQueuedChunks = max(1, maximumQueuedChunks)
        storage.reserveCapacity(self.capacity)
    }

    var count: Int { lock.withLock { storage.count } }
    var queuedChunkCount: Int {
        lock.withLock {
            guard !storage.isEmpty else { return 0 }
            return Int(ceil(Double(storage.count) / Double(chunkSamples)))
        }
    }
    var rejectedSampleCount: Int { lock.withLock { rejectedSamples } }

    @discardableResult
    func append(_ samples: [Float]) -> AppendResult {
        guard !samples.isEmpty else { return .accepted }
        return lock.withLock {
            let queueCapacity = chunkSamples * maximumQueuedChunks
            let available = min(capacity, queueCapacity) - storage.count
            guard samples.count <= available else {
                rejectedSamples += samples.count
                return .rejectedBackpressure(droppedSamples: samples.count)
            }
            storage.append(contentsOf: samples)
            return .accepted
        }
    }

    func drain(maxSamples: Int) -> [Float] {
        guard maxSamples > 0 else { return [] }
        return lock.withLock {
            let amount = min(maxSamples, storage.count)
            let result = Array(storage.prefix(amount))
            storage.removeFirst(amount)
            return result
        }
    }

    func clear() {
        lock.withLock {
            for index in storage.indices { storage[index] = 0 }
            storage.removeAll(keepingCapacity: false)
            rejectedSamples = 0
        }
    }
}

nonisolated private extension NSLock {
    func withLock<T>(_ body: () -> T) -> T {
        lock(); defer { unlock() }
        return body()
    }
}
