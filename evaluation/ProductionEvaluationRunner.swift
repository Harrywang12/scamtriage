import Foundation

protocol AnalysisClient: Sendable {
    func analyze(_ event: InputEvent) async throws -> ScamAnalysisResult
}
private struct EvaluationRow: Decodable {
    let id: String
    let text: String
    let language: String
    let sourceType: String

    enum CodingKeys: String, CodingKey {
        case id, text, language
        case sourceType = "source_type"
    }
}

private struct Stage1Output: Encodable {
    let id: String
    let escalated: Bool
    let firedCategories: [String]
    let categoryEvidence: [String: [String]]
    let latencyMilliseconds: Double

    enum CodingKeys: String, CodingKey {
        case id, escalated
        case firedCategories = "fired_categories"
        case categoryEvidence = "category_evidence"
        case latencyMilliseconds = "latency_ms"
    }
}

private struct ScreenBenchmarkOutput: Encodable {
    let workload: String
    let simulatedMinutes: Double
    let idleFramesEvaluated: Int
    let idleFramesRejected: Int
    let idleFrameRejectionRate: Double
    let ocrCalls: Int
    let ocrCallsPerMinute: Double
    let repeatedInputs: Int
    let duplicateInputsSuppressed: Int
    let duplicateSuppressionRate: Double

    enum CodingKeys: String, CodingKey {
        case workload
        case simulatedMinutes = "simulated_minutes"
        case idleFramesEvaluated = "idle_frames_evaluated"
        case idleFramesRejected = "idle_frames_rejected"
        case idleFrameRejectionRate = "idle_frame_rejection_rate"
        case ocrCalls = "ocr_calls"
        case ocrCallsPerMinute = "ocr_calls_per_minute"
        case repeatedInputs = "repeated_inputs"
        case duplicateInputsSuppressed = "duplicate_inputs_suppressed"
        case duplicateSuppressionRate = "duplicate_suppression_rate"
    }
}

private struct BenchmarkAnalysisClient: AnalysisClient {
    func analyze(_ event: InputEvent) async throws -> ScamAnalysisResult {
        ScamAnalysisResult(
            verdict: .safe,
            scamType: "no strong scam indicators",
            redFlags: [],
            nextStep: "Verify unexpected requests independently.",
            language: event.language,
            confidence: 0.5,
            source: event.source,
            gateCategories: event.metadata.categoriesFromGate
        )
    }
}

@main
private struct ProductionEvaluationRunner {
    static func main() async throws {
        let arguments = CommandLine.arguments
        guard arguments.count >= 2 else {
            throw RunnerError.usage
        }
        switch arguments[1] {
        case "stage1":
            guard arguments.count == 3 else { throw RunnerError.usage }
            try evaluateStage1(at: URL(fileURLWithPath: arguments[2]))
        case "screen":
            guard arguments.count == 2 else { throw RunnerError.usage }
            try await benchmarkScreenProcessing()
        default:
            throw RunnerError.usage
        }
    }

    private static func evaluateStage1(at datasetURL: URL) throws {
        let data = try Data(contentsOf: datasetURL)
        guard let source = String(data: data, encoding: .utf8) else {
            throw RunnerError.invalidUTF8
        }
        let decoder = JSONDecoder()
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let gate = DeterministicHeuristicGate()

        for line in source.split(whereSeparator: \Character.isNewline) {
            let row = try decoder.decode(EvaluationRow.self, from: Data(line.utf8))
            let event = InputEvent(
                source: inputSource(for: row.sourceType),
                text: row.text,
                language: row.language
            )
            let started = DispatchTime.now().uptimeNanoseconds
            let result = gate.evaluate(event)
            let elapsed = Double(DispatchTime.now().uptimeNanoseconds - started) / 1_000_000
            let output = Stage1Output(
                id: row.id,
                escalated: result.escalated,
                firedCategories: result.firedCategories.map(\.rawValue),
                categoryEvidence: result.categoryEvidence.reduce(into: [:]) { values, item in
                    values[item.key.rawValue] = item.value.map(\.quote)
                },
                latencyMilliseconds: elapsed
            )
            FileHandle.standardOutput.write(try encoder.encode(output))
            FileHandle.standardOutput.write(Data([0x0A]))
        }
    }

    private static func benchmarkScreenProcessing() async throws {
        let detector = ChangedRegionDetector()
        let width = 64
        let height = 64
        let baseline = LuminanceFrame(
            width: width,
            height: height,
            pixels: [UInt8](repeating: 80, count: width * height)
        )
        _ = detector.analyze(baseline)

        let idleFrames = 120
        var rejectedFrames = 0
        var ocrCalls = 0
        for index in 0..<idleFrames {
            var pixels = baseline.pixels
            if index.isMultiple(of: 10) {
                pixels[(index / 10) % pixels.count] = 110
            }
            let result = detector.analyze(
                LuminanceFrame(width: width, height: height, pixels: pixels)
            )
            if result.rectangles.isEmpty {
                rejectedFrames += 1
            } else {
                ocrCalls += 1
            }
        }

        let broker = InputBroker(
            stage2Client: BenchmarkAnalysisClient(),
            configuration: InputBroker.Configuration(
                duplicateWindow: 30,
                stage2Cooldown: 0
            )
        )
        let repeatedInputs = 20
        let repeatedEvent = InputEvent(
            source: .screenOCR,
            applicationBundleID: "com.apple.mail",
            windowID: "phase12-window",
            text: "The community meeting begins at noon."
        )
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        var duplicateInputsSuppressed = 0
        for index in 0..<repeatedInputs {
            let outcome = try await broker.submit(
                repeatedEvent,
                receivedAt: start.addingTimeInterval(Double(index) * 0.5)
            )
            if outcome.route == .duplicateSuppressed {
                duplicateInputsSuppressed += 1
            }
        }

        let repeatedCandidates = repeatedInputs - 1
        let output = ScreenBenchmarkOutput(
            workload: "synthetic_idle_frames_at_2_fps_and_repeated_ocr_text",
            simulatedMinutes: 1,
            idleFramesEvaluated: idleFrames,
            idleFramesRejected: rejectedFrames,
            idleFrameRejectionRate: Double(rejectedFrames) / Double(idleFrames),
            ocrCalls: ocrCalls,
            ocrCallsPerMinute: Double(ocrCalls),
            repeatedInputs: repeatedInputs,
            duplicateInputsSuppressed: duplicateInputsSuppressed,
            duplicateSuppressionRate: Double(duplicateInputsSuppressed)
                / Double(repeatedCandidates)
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        FileHandle.standardOutput.write(try encoder.encode(output))
        FileHandle.standardOutput.write(Data([0x0A]))
    }

    private static func inputSource(for sourceType: String) -> InputSource {
        switch sourceType {
        case "browser_url_metadata": .browserDOMReservedForFutureUse
        case "browser_ocr_only", "screen_ocr": .screenOCR
        default: .pastedText
        }
    }
}

private enum RunnerError: LocalizedError {
    case usage
    case invalidUTF8

    var errorDescription: String? {
        switch self {
        case .usage:
            "Usage: ProductionEvaluationRunner stage1 <dataset.jsonl> | screen"
        case .invalidUTF8:
            "The evaluation dataset is not valid UTF-8."
        }
    }
}
