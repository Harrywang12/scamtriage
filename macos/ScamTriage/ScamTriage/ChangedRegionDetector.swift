import CoreGraphics
import CoreVideo
import Foundation

nonisolated struct LuminanceFrame: Equatable, Sendable {
    let width: Int
    let height: Int
    let pixels: [UInt8]

    init(width: Int, height: Int, pixels: [UInt8]) {
        precondition(width > 0 && height > 0)
        precondition(pixels.count == width * height)
        self.width = width
        self.height = height
        self.pixels = pixels
    }

    init?(pixelBuffer: CVPixelBuffer, maximumDimension: Int = 320) {
        guard CVPixelBufferGetPixelFormatType(pixelBuffer) == kCVPixelFormatType_32BGRA else {
            return nil
        }

        let sourceWidth = CVPixelBufferGetWidth(pixelBuffer)
        let sourceHeight = CVPixelBufferGetHeight(pixelBuffer)
        guard sourceWidth > 0, sourceHeight > 0, maximumDimension > 0 else { return nil }

        let scale = min(1, Double(maximumDimension) / Double(max(sourceWidth, sourceHeight)))
        let outputWidth = max(1, Int((Double(sourceWidth) * scale).rounded(.down)))
        let outputHeight = max(1, Int((Double(sourceHeight) * scale).rounded(.down)))

        CVPixelBufferLockBaseAddress(pixelBuffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(pixelBuffer, .readOnly) }
        guard let baseAddress = CVPixelBufferGetBaseAddress(pixelBuffer) else { return nil }

        let bytesPerRow = CVPixelBufferGetBytesPerRow(pixelBuffer)
        let bytes = baseAddress.assumingMemoryBound(to: UInt8.self)
        var output = [UInt8](repeating: 0, count: outputWidth * outputHeight)

        for outputY in 0..<outputHeight {
            let sourceY = min(sourceHeight - 1, outputY * sourceHeight / outputHeight)
            let row = bytes.advanced(by: sourceY * bytesPerRow)
            for outputX in 0..<outputWidth {
                let sourceX = min(sourceWidth - 1, outputX * sourceWidth / outputWidth)
                let pixel = row.advanced(by: sourceX * 4)
                let blue = Int(pixel[0])
                let green = Int(pixel[1])
                let red = Int(pixel[2])
                output[outputY * outputWidth + outputX] = UInt8(
                    min(255, (29 * blue + 150 * green + 77 * red) >> 8)
                )
            }
        }

        self.init(width: outputWidth, height: outputHeight, pixels: output)
    }
}

nonisolated final class ChangedRegionDetector: @unchecked Sendable {
    struct Configuration: Sendable {
        var tileSize = 16
        var pixelDifferenceThreshold: UInt8 = 18
        var changedPixelFractionPerTile = 0.08
        var averageDifferencePerTile = 8.0
        var tinyChangeFraction = 0.005
        var fullReplacementFraction = 0.60
    }

    private struct Tile: Hashable {
        let column: Int
        let row: Int
    }

    private let configuration: Configuration
    private var previousFrame: LuminanceFrame?

    init(configuration: Configuration = Configuration()) {
        precondition(configuration.tileSize > 0)
        self.configuration = configuration
    }

    func analyze(_ frame: LuminanceFrame) -> ChangedRegionResult {
        guard let previousFrame else {
            self.previousFrame = frame
            return ChangedRegionResult(kind: .baseline, rectangles: [], changedFraction: 0)
        }

        guard previousFrame.width == frame.width, previousFrame.height == frame.height else {
            self.previousFrame = frame
            return ChangedRegionResult(
                kind: .fullReplacement,
                rectangles: [CGRect(x: 0, y: 0, width: frame.width, height: frame.height)],
                changedFraction: 1
            )
        }

        let tileSize = configuration.tileSize
        let columns = (frame.width + tileSize - 1) / tileSize
        let rows = (frame.height + tileSize - 1) / tileSize
        var changedTiles = Set<Tile>()
        var changedPixelCounts: [Tile: Int] = [:]
        var coveredPixelCount = 0

        for row in 0..<rows {
            for column in 0..<columns {
                let minX = column * tileSize
                let minY = row * tileSize
                let maxX = min(frame.width, minX + tileSize)
                let maxY = min(frame.height, minY + tileSize)
                let area = (maxX - minX) * (maxY - minY)
                var changedPixels = 0
                var totalDifference = 0

                for y in minY..<maxY {
                    let offset = y * frame.width
                    for x in minX..<maxX {
                        let index = offset + x
                        let difference = abs(Int(frame.pixels[index]) - Int(previousFrame.pixels[index]))
                        totalDifference += difference
                        if difference >= Int(configuration.pixelDifferenceThreshold) {
                            changedPixels += 1
                        }
                    }
                }

                let changedFraction = Double(changedPixels) / Double(area)
                let averageDifference = Double(totalDifference) / Double(area)
                if changedFraction >= configuration.changedPixelFractionPerTile
                    || averageDifference >= configuration.averageDifferencePerTile {
                    let tile = Tile(column: column, row: row)
                    changedTiles.insert(tile)
                    changedPixelCounts[tile] = changedPixels
                    coveredPixelCount += area
                }
            }
        }

        self.previousFrame = frame
        guard !changedTiles.isEmpty else {
            return ChangedRegionResult(kind: .unchanged, rectangles: [], changedFraction: 0)
        }

        let frameArea = frame.width * frame.height
        let changedFraction = Double(coveredPixelCount) / Double(frameArea)
        if changedFraction > configuration.fullReplacementFraction {
            return ChangedRegionResult(
                kind: .fullReplacement,
                rectangles: [CGRect(x: 0, y: 0, width: frame.width, height: frame.height)],
                changedFraction: changedFraction
            )
        }

        let rectangles = mergedRectangles(
            for: changedTiles,
            changedPixelCounts: changedPixelCounts,
            frameWidth: frame.width,
            frameHeight: frame.height
        )
        return ChangedRegionResult(
            kind: rectangles.isEmpty ? .unchanged : .incremental,
            rectangles: rectangles,
            changedFraction: rectangles.isEmpty ? 0 : changedFraction
        )
    }

    func clear() {
        previousFrame = nil
    }

    private func mergedRectangles(
        for changedTiles: Set<Tile>,
        changedPixelCounts: [Tile: Int],
        frameWidth: Int,
        frameHeight: Int
    ) -> [CGRect] {
        var remaining = changedTiles
        var rectangles: [CGRect] = []
        let frameArea = frameWidth * frameHeight

        while let start = remaining.first {
            var queue = [start]
            var index = 0
            var component: [Tile] = []
            remaining.remove(start)

            while index < queue.count {
                let tile = queue[index]
                index += 1
                component.append(tile)
                let neighbors = [
                    Tile(column: tile.column - 1, row: tile.row),
                    Tile(column: tile.column + 1, row: tile.row),
                    Tile(column: tile.column, row: tile.row - 1),
                    Tile(column: tile.column, row: tile.row + 1),
                ]
                for neighbor in neighbors where remaining.remove(neighbor) != nil {
                    queue.append(neighbor)
                }
            }

            let minColumn = component.map(\.column).min() ?? 0
            let maxColumn = component.map(\.column).max() ?? 0
            let minRow = component.map(\.row).min() ?? 0
            let maxRow = component.map(\.row).max() ?? 0
            let width = min(frameWidth, (maxColumn + 1) * configuration.tileSize)
                - minColumn * configuration.tileSize
            let height = min(frameHeight, (maxRow + 1) * configuration.tileSize)
                - minRow * configuration.tileSize
            let changedPixels = component.reduce(0) { $0 + (changedPixelCounts[$1] ?? 0) }
            let isTiny = Double(changedPixels) / Double(frameArea) <= configuration.tinyChangeFraction
                && width <= configuration.tileSize * 2
                && height <= configuration.tileSize * 2
            guard !isTiny else { continue }

            rectangles.append(
                CGRect(
                    x: minColumn * configuration.tileSize,
                    y: minRow * configuration.tileSize,
                    width: width,
                    height: height
                )
            )
        }

        return rectangles.sorted {
            $0.minY == $1.minY ? $0.minX < $1.minX : $0.minY < $1.minY
        }
    }
}
