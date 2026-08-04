import CoreVideo
import XCTest
@testable import ScamTriage

final class ChangedRegionDetectorTests: XCTestCase {
    private let width = 160
    private let height = 96

    func testNoChangeProducesNoRegions() {
        let detector = ChangedRegionDetector()
        let frame = makeFrame()

        XCTAssertEqual(detector.analyze(frame).kind, .baseline)
        let result = detector.analyze(frame)

        XCTAssertEqual(result.kind, .unchanged)
        XCTAssertTrue(result.rectangles.isEmpty)
    }

    func testPixelBufferIsDownscaledAndConvertedToLuminance() throws {
        var optionalBuffer: CVPixelBuffer?
        let status = CVPixelBufferCreate(
            kCFAllocatorDefault,
            400,
            200,
            kCVPixelFormatType_32BGRA,
            nil,
            &optionalBuffer
        )
        XCTAssertEqual(status, kCVReturnSuccess)
        let pixelBuffer = try XCTUnwrap(optionalBuffer)
        CVPixelBufferLockBaseAddress(pixelBuffer, [])
        defer { CVPixelBufferUnlockBaseAddress(pixelBuffer, []) }
        let bytesPerRow = CVPixelBufferGetBytesPerRow(pixelBuffer)
        let bytes = try XCTUnwrap(CVPixelBufferGetBaseAddress(pixelBuffer))
            .assumingMemoryBound(to: UInt8.self)
        for y in 0..<200 {
            for x in 0..<400 {
                let pixel = bytes.advanced(by: y * bytesPerRow + x * 4)
                pixel[0] = 0
                pixel[1] = 0
                pixel[2] = 255
                pixel[3] = 255
            }
        }

        let frame = try XCTUnwrap(LuminanceFrame(pixelBuffer: pixelBuffer, maximumDimension: 100))

        XCTAssertEqual(frame.width, 100)
        XCTAssertEqual(frame.height, 50)
        XCTAssertTrue(frame.pixels.allSatisfy { (75...77).contains($0) })
    }

    func testCursorBlinkIsIgnored() {
        let detector = ChangedRegionDetector()
        _ = detector.analyze(makeFrame())

        let result = detector.analyze(
            makeFrame(rectangles: [(CGRect(x: 40, y: 32, width: 2, height: 12), 245)])
        )

        XCTAssertEqual(result.kind, .unchanged)
        XCTAssertTrue(result.rectangles.isEmpty)
    }

    func testNewMessageProducesMergedChangedRegion() {
        let detector = ChangedRegionDetector()
        _ = detector.analyze(makeFrame())

        let result = detector.analyze(
            makeFrame(rectangles: [(CGRect(x: 32, y: 32, width: 64, height: 20), 220)])
        )

        XCTAssertEqual(result.kind, .incremental)
        XCTAssertEqual(result.rectangles.count, 1)
        XCTAssertTrue(result.rectangles[0].contains(CGPoint(x: 48, y: 40)))
    }

    func testScrollingProducesIncrementalRegions() {
        let detector = ChangedRegionDetector()
        let original = patternedFrame(verticalOffset: 0)
        let scrolled = patternedFrame(verticalOffset: 4)
        _ = detector.analyze(original)

        let result = detector.analyze(scrolled)

        XCTAssertEqual(result.kind, .incremental)
        XCTAssertFalse(result.rectangles.isEmpty)
        XCTAssertLessThanOrEqual(result.changedFraction, 0.60)
    }

    func testApplicationSwitchIsMeaningfulButNotFullReplacement() {
        let detector = ChangedRegionDetector()
        _ = detector.analyze(makeFrame())

        let result = detector.analyze(
            makeFrame(rectangles: [(CGRect(x: 0, y: 0, width: 80, height: 96), 180)])
        )

        XCTAssertEqual(result.kind, .incremental)
        XCTAssertEqual(result.rectangles, [CGRect(x: 0, y: 0, width: 80, height: 96)])
    }

    func testFullScreenReplacementAboveSixtyPercent() {
        let detector = ChangedRegionDetector()
        _ = detector.analyze(makeFrame(fill: 20))

        let result = detector.analyze(makeFrame(fill: 230))

        XCTAssertEqual(result.kind, .fullReplacement)
        XCTAssertEqual(result.changedFraction, 1, accuracy: 0.001)
        XCTAssertEqual(
            result.rectangles,
            [CGRect(x: 0, y: 0, width: width, height: height)]
        )
    }

    func testExactlySixtyPercentIsNotFullReplacement() {
        let detector = ChangedRegionDetector()
        _ = detector.analyze(makeFrame(fill: 20))

        let result = detector.analyze(
            makeFrame(rectangles: [(CGRect(x: 0, y: 0, width: 96, height: 96), 230)])
        )

        XCTAssertEqual(result.kind, .incremental)
        XCTAssertEqual(result.changedFraction, 0.60, accuracy: 0.001)
    }

    func testClearRemovesPreviousFrameData() {
        let detector = ChangedRegionDetector()
        _ = detector.analyze(makeFrame(fill: 20))
        detector.clear()

        let result = detector.analyze(makeFrame(fill: 230))

        XCTAssertEqual(result.kind, .baseline)
        XCTAssertTrue(result.rectangles.isEmpty)
    }

    private func makeFrame(
        fill: UInt8 = 20,
        rectangles: [(CGRect, UInt8)] = []
    ) -> LuminanceFrame {
        var pixels = [UInt8](repeating: fill, count: width * height)
        for (rectangle, value) in rectangles {
            let minX = max(0, Int(rectangle.minX))
            let maxX = min(width, Int(rectangle.maxX))
            let minY = max(0, Int(rectangle.minY))
            let maxY = min(height, Int(rectangle.maxY))
            for y in minY..<maxY {
                for x in minX..<maxX {
                    pixels[y * width + x] = value
                }
            }
        }
        return LuminanceFrame(width: width, height: height, pixels: pixels)
    }

    private func patternedFrame(verticalOffset: Int) -> LuminanceFrame {
        var pixels = [UInt8](repeating: 20, count: width * height)
        for y in 16..<80 {
            for x in 32..<128 {
                pixels[y * width + x] = ((y + verticalOffset) / 4).isMultiple(of: 2)
                    ? 40
                    : 210
            }
        }
        return LuminanceFrame(width: width, height: height, pixels: pixels)
    }
}
