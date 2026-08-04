import CoreGraphics
import Foundation
import NaturalLanguage
import Vision

nonisolated struct OCRLine: Equatable, Sendable {
    let text: String
    /// Normalized to the full source image with a top-left origin.
    let boundingBox: CGRect
    let confidence: Double
}

nonisolated struct VisionOCRResult: Equatable, Sendable {
    let recognizedText: String
    let lines: [OCRLine]
    let confidence: Double
    let language: String?
    let isUncertain: Bool
}

protocol OCRServicing: Sendable {
    /// Changed rectangles use source-image pixels with a top-left origin.
    func recognizeText(
        in image: CGImage,
        changedRectangles: [CGRect],
        recognitionLanguages: [String]
    ) async throws -> VisionOCRResult
}

actor VisionOCRService: OCRServicing {
    nonisolated static let veryLowConfidenceThreshold = 0.35

    func recognizeText(
        in image: CGImage,
        changedRectangles: [CGRect],
        recognitionLanguages: [String] = []
    ) throws -> VisionOCRResult {
        let imageBounds = CGRect(x: 0, y: 0, width: image.width, height: image.height)
        let cropRectangles = changedRectangles.compactMap { rectangle -> CGRect? in
            let intersection = rectangle.standardized.intersection(imageBounds).integral
                .intersection(imageBounds)
            return intersection.isNull || intersection.isEmpty ? nil : intersection
        }

        var detectedLines: [OCRLine] = []
        for cropRectangle in cropRectangles {
            try Task.checkCancellation()
            guard let croppedImage = image.cropping(to: cropRectangle) else { continue }
            detectedLines.append(
                contentsOf: try recognizeCrop(
                    croppedImage,
                    cropRectangle: cropRectangle,
                    imageBounds: imageBounds,
                    recognitionLanguages: recognitionLanguages
                )
            )
        }

        let lines = Self.mergeLinesInReadingOrder(Self.removingDuplicates(from: detectedLines))
        let recognizedText = lines.map(\.text).joined(separator: "\n")
        let confidence = Self.aggregateConfidence(lines)
        let language = Self.language(
            for: recognizedText,
            requestedLanguages: recognitionLanguages
        )

        return VisionOCRResult(
            recognizedText: recognizedText,
            lines: lines,
            confidence: confidence,
            language: language,
            isUncertain: lines.isEmpty || confidence < Self.veryLowConfidenceThreshold
        )
    }

    private func recognizeCrop(
        _ image: CGImage,
        cropRectangle: CGRect,
        imageBounds: CGRect,
        recognitionLanguages: [String]
    ) throws -> [OCRLine] {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        request.recognitionLanguages = recognitionLanguages
        request.automaticallyDetectsLanguage = recognitionLanguages.isEmpty

        let handler = VNImageRequestHandler(cgImage: image, orientation: .up)
        try handler.perform([request])

        return (request.results ?? []).compactMap { observation in
            guard let candidate = observation.topCandidates(1).first else { return nil }
            let text = Self.normalizeWhitespace(candidate.string)
            guard !text.isEmpty else { return nil }
            return OCRLine(
                text: text,
                boundingBox: Self.sourceBoundingBox(
                    observation.boundingBox,
                    cropRectangle: cropRectangle,
                    imageBounds: imageBounds
                ),
                confidence: Double(candidate.confidence)
            )
        }
    }

    nonisolated static func normalizeWhitespace(_ text: String) -> String {
        text.components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }

    nonisolated static func removingDuplicates(from lines: [OCRLine]) -> [OCRLine] {
        lines.sorted { $0.confidence > $1.confidence }.reduce(into: []) { unique, candidate in
            let normalizedCandidate = duplicateComparisonText(candidate.text)
            let isDuplicate = unique.contains { existing in
                duplicateComparisonText(existing.text) == normalizedCandidate
                    && overlapRatio(existing.boundingBox, candidate.boundingBox) >= 0.5
            }
            if !isDuplicate {
                unique.append(candidate)
            }
        }
    }

    nonisolated static func mergeLinesInReadingOrder(_ lines: [OCRLine]) -> [OCRLine] {
        let verticallySorted = lines.sorted {
            if abs($0.boundingBox.minY - $1.boundingBox.minY) < 0.000_001 {
                return $0.boundingBox.minX < $1.boundingBox.minX
            }
            return $0.boundingBox.minY < $1.boundingBox.minY
        }
        var rows: [[OCRLine]] = []

        for line in verticallySorted {
            if let rowIndex = rows.firstIndex(where: { row in
                guard let first = row.first else { return false }
                let tolerance = max(first.boundingBox.height, line.boundingBox.height) * 0.5
                return abs(first.boundingBox.midY - line.boundingBox.midY) <= tolerance
            }) {
                rows[rowIndex].append(line)
            } else {
                rows.append([line])
            }
        }

        return rows
            .sorted { ($0.first?.boundingBox.midY ?? 0) < ($1.first?.boundingBox.midY ?? 0) }
            .flatMap { $0.sorted { $0.boundingBox.minX < $1.boundingBox.minX } }
    }

    nonisolated private static func sourceBoundingBox(
        _ visionBoundingBox: CGRect,
        cropRectangle: CGRect,
        imageBounds: CGRect
    ) -> CGRect {
        CGRect(
            x: (cropRectangle.minX + visionBoundingBox.minX * cropRectangle.width)
                / imageBounds.width,
            y: (cropRectangle.minY + (1 - visionBoundingBox.maxY) * cropRectangle.height)
                / imageBounds.height,
            width: visionBoundingBox.width * cropRectangle.width / imageBounds.width,
            height: visionBoundingBox.height * cropRectangle.height / imageBounds.height
        )
    }

    nonisolated private static func duplicateComparisonText(_ text: String) -> String {
        normalizeWhitespace(text).folding(
            options: [.caseInsensitive, .diacriticInsensitive],
            locale: Locale(identifier: "en_US_POSIX")
        )
    }

    nonisolated private static func overlapRatio(_ first: CGRect, _ second: CGRect) -> Double {
        let intersection = first.intersection(second)
        guard !intersection.isNull, !intersection.isEmpty else { return 0 }
        let smallestArea = min(first.width * first.height, second.width * second.height)
        guard smallestArea > 0 else { return 0 }
        return intersection.width * intersection.height / smallestArea
    }

    nonisolated private static func aggregateConfidence(_ lines: [OCRLine]) -> Double {
        guard !lines.isEmpty else { return 0 }
        let weighted = lines.reduce(into: (total: 0.0, weight: 0.0)) { result, line in
            let weight = Double(max(line.text.count, 1))
            result.total += line.confidence * weight
            result.weight += weight
        }
        return weighted.total / weighted.weight
    }

    nonisolated private static func language(
        for text: String,
        requestedLanguages: [String]
    ) -> String? {
        if let requestedLanguage = requestedLanguages.first {
            return requestedLanguage
        }
        guard !text.isEmpty else { return nil }
        let recognizer = NLLanguageRecognizer()
        recognizer.processString(text)
        return recognizer.dominantLanguage?.rawValue
    }
}
