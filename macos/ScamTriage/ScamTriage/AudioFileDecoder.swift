import AVFoundation
import Foundation

struct AVAudioFileDecoder: AudioFileDecoding {
    let limits: AudioPrivacyLimits

    init(limits: AudioPrivacyLimits = .fromEnvironment()) {
        self.limits = limits
    }

    func decode(
        url: URL,
        progress: @escaping @Sendable (Double) -> Void
    ) async throws -> DecodedAudio {
        try await Task.detached(priority: .userInitiated) {
            try Self.decodeSynchronously(url: url, limits: limits, progress: progress)
        }.value
    }

    nonisolated private static func decodeSynchronously(
        url: URL,
        limits: AudioPrivacyLimits,
        progress: @escaping @Sendable (Double) -> Void
    ) throws -> DecodedAudio {
        let fileExtension = url.pathExtension.lowercased()
        guard AudioImportLimits.supportedExtensions.contains(fileExtension) else {
            throw AudioImportError.unsupportedFormat
        }

        let accessed = url.startAccessingSecurityScopedResource()
        defer {
            if accessed { url.stopAccessingSecurityScopedResource() }
        }
        do {
            let values = try url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
            guard values.isRegularFile == true else { throw AudioImportError.corruptFile }
            guard let fileSize = values.fileSize, fileSize > 0 else {
                throw AudioImportError.emptyFile
            }
            guard Int64(fileSize) <= limits.maximumImportedFileBytes else {
                throw AudioImportError.fileTooLarge
            }
        } catch let error as AudioImportError {
            throw error
        } catch {
            throw AudioImportError.corruptFile
        }

        let file: AVAudioFile
        do {
            file = try AVAudioFile(forReading: url)
        } catch {
            throw AudioImportError.corruptFile
        }
        guard file.length > 0, file.processingFormat.sampleRate > 0 else {
            throw AudioImportError.emptyFile
        }

        let sourceDuration = Double(file.length) / file.processingFormat.sampleRate
        guard sourceDuration.isFinite, sourceDuration > 0 else {
            throw AudioImportError.corruptFile
        }
        guard sourceDuration <= limits.maximumImportedDurationSeconds else {
            throw AudioImportError.audioTooLong
        }

        guard let outputFormat = AVAudioFormat(
            commonFormat: .pcmFormatFloat32,
            sampleRate: Double(AudioImportLimits.sampleRate),
            channels: AVAudioChannelCount(AudioImportLimits.channelCount),
            interleaved: false
        ), let converter = AVAudioConverter(
            from: file.processingFormat,
            to: outputFormat
        ) else {
            throw AudioImportError.conversionFailed
        }

        let outputCapacity: AVAudioFrameCount = 4_096
        var samples: [Float] = []
        samples.reserveCapacity(min(
            limits.maximumImportedSamples,
            Int(ceil(sourceDuration * Double(AudioImportLimits.sampleRate)))
        ))
        var reachedEnd = false
        var readError: Error?

        while !reachedEnd {
            try Task.checkCancellation()
            guard let outputBuffer = AVAudioPCMBuffer(
                pcmFormat: outputFormat,
                frameCapacity: outputCapacity
            ) else {
                throw AudioImportError.conversionFailed
            }
            var conversionError: NSError?
            let status = converter.convert(to: outputBuffer, error: &conversionError) {
                requestedFrames, inputStatus in
                if Task.isCancelled {
                    inputStatus.pointee = .noDataNow
                    return nil
                }
                guard !reachedEnd else {
                    inputStatus.pointee = .endOfStream
                    return nil
                }
                let remainingFrames = file.length - file.framePosition
                guard remainingFrames > 0, requestedFrames > 0 else {
                    reachedEnd = true
                    inputStatus.pointee = .endOfStream
                    return nil
                }
                let framesToRead = AVAudioFrameCount(
                    min(AVAudioFramePosition(requestedFrames), remainingFrames)
                )
                guard let inputBuffer = AVAudioPCMBuffer(
                    pcmFormat: file.processingFormat,
                    frameCapacity: framesToRead
                ) else {
                    readError = AudioImportError.conversionFailed
                    inputStatus.pointee = .noDataNow
                    return nil
                }
                do {
                    try file.read(into: inputBuffer, frameCount: framesToRead)
                } catch {
                    readError = error
                    inputStatus.pointee = .noDataNow
                    return nil
                }
                if inputBuffer.frameLength == 0 {
                    reachedEnd = true
                    inputStatus.pointee = .endOfStream
                    return nil
                }
                inputStatus.pointee = .haveData
                progress(min(1, Double(file.framePosition) / Double(file.length)))
                return inputBuffer
            }

            if readError != nil { throw AudioImportError.conversionFailed }
            if conversionError != nil { throw AudioImportError.conversionFailed }
            guard let channel = outputBuffer.floatChannelData?.pointee else {
                throw AudioImportError.invalidConvertedAudio
            }
            let produced = Int(outputBuffer.frameLength)
            if produced > 0 {
                guard samples.count + produced <= limits.maximumImportedSamples else {
                    throw AudioImportError.audioTooLong
                }
                samples.append(contentsOf: UnsafeBufferPointer(start: channel, count: produced))
            }
            switch status {
            case .endOfStream:
                reachedEnd = true
            case .error:
                throw AudioImportError.conversionFailed
            case .haveData, .inputRanDry:
                break
            @unknown default:
                throw AudioImportError.conversionFailed
            }
        }

        try Task.checkCancellation()
        guard !samples.isEmpty else { throw AudioImportError.emptyFile }
        progress(1)
        return DecodedAudio(
            samples: samples,
            durationSeconds: Double(samples.count) / Double(AudioImportLimits.sampleRate),
            sampleRate: AudioImportLimits.sampleRate,
            channelCount: AudioImportLimits.channelCount
        )
    }
}
