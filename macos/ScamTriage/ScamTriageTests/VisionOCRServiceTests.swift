import AppKit
import XCTest
@testable import ScamTriage

final class VisionOCRServiceTests: XCTestCase {
    func testEnglishFixtureCropsToChangedRectangle() async throws {
        let fixture = OCRFixture(
            language: "en-US",
            selectedText: "CRA final notice: Pay $500 now.",
            excludedText: "IGNORE PASSWORD"
        )

        let result = try await VisionOCRService().recognizeText(
            in: fixture.image,
            changedRectangles: [fixture.selectedRectangle],
            recognitionLanguages: [fixture.language]
        )

        XCTAssertTrue(result.recognizedText.localizedCaseInsensitiveContains("CRA"))
        XCTAssertTrue(result.recognizedText.contains("500"))
        XCTAssertFalse(result.recognizedText.localizedCaseInsensitiveContains("PASSWORD"))
        XCTAssertEqual(result.language, "en-US")
        XCTAssertFalse(result.lines.isEmpty)
        XCTAssertGreaterThan(result.confidence, 0)
        XCTAssertTrue(result.lines.allSatisfy { $0.boundingBox.minX < 0.55 })
    }

    func testFrenchFixture() async throws {
        let fixture = OCRFixture(
            language: "fr-FR",
            selectedText: "Avis final : payez 500 $ immédiatement."
        )

        let result = try await VisionOCRService().recognizeText(
            in: fixture.image,
            changedRectangles: [fixture.fullRectangle],
            recognitionLanguages: [fixture.language]
        )

        XCTAssertTrue(result.recognizedText.localizedCaseInsensitiveContains("Avis final"))
        XCTAssertTrue(result.recognizedText.contains("500"))
        XCTAssertEqual(result.language, "fr-FR")
    }

    func testSimplifiedChineseFixture() async throws {
        let fixture = OCRFixture(
            language: "zh-Hans",
            selectedText: "最终通知：立即支付500元"
        )

        let result = try await VisionOCRService().recognizeText(
            in: fixture.image,
            changedRectangles: [fixture.fullRectangle],
            recognitionLanguages: [fixture.language]
        )

        XCTAssertTrue(result.recognizedText.contains("立即"))
        XCTAssertTrue(result.recognizedText.contains("500"))
        XCTAssertEqual(result.language, "zh-Hans")
    }

    func testArabicFixture() async throws {
        let fixture = OCRFixture(
            language: "ar-SA",
            selectedText: "إشعار نهائي: ادفع 500 دولار الآن"
        )

        let result = try await VisionOCRService().recognizeText(
            in: fixture.image,
            changedRectangles: [fixture.fullRectangle],
            recognitionLanguages: [fixture.language]
        )

        XCTAssertTrue(result.recognizedText.contains("500"))
        XCTAssertTrue(
            result.recognizedText.contains("ادفع")
                || result.recognizedText.contains("نهائي")
        )
        XCTAssertEqual(result.language, "ar-SA")
    }

    func testNormalizationPreservesSafetyRelevantFormatting() {
        let input = "  Pay\tCA$1,250.00  at\nhttps://example.ca/a?b=1,  or call +1 (416) 555-0123! "

        let normalized = VisionOCRService.normalizeWhitespace(input)

        XCTAssertEqual(
            normalized,
            "Pay CA$1,250.00 at https://example.ca/a?b=1, or call +1 (416) 555-0123!"
        )
    }

    func testDuplicateOverlappingDetectionKeepsHigherConfidenceLine() {
        let low = OCRLine(
            text: "CRA final notice",
            boundingBox: CGRect(x: 0.1, y: 0.1, width: 0.5, height: 0.1),
            confidence: 0.60
        )
        let high = OCRLine(
            text: "CRA  final notice",
            boundingBox: CGRect(x: 0.11, y: 0.1, width: 0.5, height: 0.1),
            confidence: 0.92
        )

        let result = VisionOCRService.removingDuplicates(from: [low, high])

        XCTAssertEqual(result, [high])
    }

    func testLinesAreMergedTopToBottomAndLeftToRight() {
        let bottom = OCRLine(
            text: "third",
            boundingBox: CGRect(x: 0.1, y: 0.7, width: 0.2, height: 0.08),
            confidence: 0.9
        )
        let topRight = OCRLine(
            text: "second",
            boundingBox: CGRect(x: 0.55, y: 0.1, width: 0.3, height: 0.08),
            confidence: 0.9
        )
        let topLeft = OCRLine(
            text: "first",
            boundingBox: CGRect(x: 0.1, y: 0.11, width: 0.3, height: 0.08),
            confidence: 0.9
        )

        let result = VisionOCRService.mergeLinesInReadingOrder([bottom, topRight, topLeft])

        XCTAssertEqual(result.map(\.text), ["first", "second", "third"])
    }

    func testNoChangedRectanglesReturnsUncertainEmptyResult() async throws {
        let fixture = OCRFixture(language: "en-US", selectedText: "Visible text")

        let result = try await VisionOCRService().recognizeText(
            in: fixture.image,
            changedRectangles: [],
            recognitionLanguages: [fixture.language]
        )

        XCTAssertEqual(result.recognizedText, "")
        XCTAssertEqual(result.confidence, 0)
        XCTAssertTrue(result.isUncertain)
    }
}

private struct OCRFixture {
    let language: String
    let image: CGImage
    let selectedRectangle: CGRect

    var fullRectangle: CGRect {
        CGRect(x: 0, y: 0, width: image.width, height: image.height)
    }

    init(language: String, selectedText: String, excludedText: String? = nil) {
        self.language = language
        let size = NSSize(width: 1_000, height: 220)
        let selectedWidth: CGFloat = excludedText == nil ? size.width : 520

        let fixtureImage = NSImage(size: size)
        fixtureImage.lockFocus()
        NSColor.white.setFill()
        NSRect(origin: .zero, size: size).fill()
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 38, weight: .medium),
            .foregroundColor: NSColor.black,
        ]
        (selectedText as NSString).draw(at: NSPoint(x: 24, y: 82), withAttributes: attributes)
        if let excludedText {
            (excludedText as NSString).draw(at: NSPoint(x: 590, y: 82), withAttributes: attributes)
        }
        fixtureImage.unlockFocus()

        let fixtureCGImage = fixtureImage.cgImage(
            forProposedRect: nil,
            context: nil,
            hints: [.interpolation: NSImageInterpolation.high]
        )!
        image = fixtureCGImage
        selectedRectangle = CGRect(
            x: 0,
            y: 0,
            width: selectedWidth * CGFloat(fixtureCGImage.width) / size.width,
            height: CGFloat(fixtureCGImage.height)
        )
    }
}
