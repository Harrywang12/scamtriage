import SwiftUI

#if DEBUG
struct DeveloperASRDiagnosticsView: View {
    let diagnostics: ASRDiagnostics

    var body: some View {
        DisclosureGroup("ASR diagnostics") {
            Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 6) {
                row("ASR backend", diagnostics.backend)
                row("Lifecycle state", diagnostics.lifecycleState.rawValue)
                row("Model load time", formatted(diagnostics.modelLoadSeconds))
                row("Transcription time", formatted(diagnostics.transcriptionSeconds))
                row("Audio duration", "\(diagnostics.audioDurationSeconds.formatted()) s")
                row("Chunk count", String(diagnostics.chunkCount))
                row("Cancelled", diagnostics.cancelled ? "yes" : "no")
                row("Timed out", diagnostics.timedOut ? "yes" : "no")
            }
        }
        .font(.callout)
        .padding(14)
        .background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 6))
    }

    private func row(_ label: LocalizedStringResource, _ value: String) -> some View {
        GridRow {
            Text(label).foregroundStyle(.secondary)
            Text(value).font(.caption.monospaced()).textSelection(.enabled)
        }
    }

    private func formatted(_ seconds: Double?) -> String {
        guard let seconds else { return "not available" }
        return "\(seconds.formatted(.number.precision(.fractionLength(3)))) s"
    }
}

struct DeveloperDiagnosticsView: View {
    let diagnostics: BrokerDiagnostics

    var body: some View {
        DisclosureGroup("Input broker diagnostics") {
            Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 6) {
                row("Source", diagnostics.source.rawValue)
                row("Normalized hash", diagnostics.normalizedTextHash)
                row(
                    "Fired categories",
                    diagnostics.firedCategories.map(\.rawValue).joined(separator: ", ")
                )
                row("Gate score", String(diagnostics.gateScore))
                row("Escalated", yesNo(diagnostics.escalated))
                row("Duplicate suppressed", yesNo(diagnostics.suppressedAsDuplicate))
                row("Cooldown prevented Stage 2", yesNo(diagnostics.cooldownPreventedStage2))
                if let confidence = diagnostics.ocrConfidence {
                    row(
                        "OCR confidence",
                        confidence.formatted(.number.precision(.fractionLength(2)))
                    )
                } else {
                    row(
                        "OCR confidence",
                        LocalizedStringResource(stringLiteral: "not applicable")
                    )
                }
            }

            ForEach(Stage1Category.allCases, id: \.self) { category in
                if let evidence = diagnostics.categoryEvidence[category] {
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 4) {
                            Text(category.rawValue)
                            Text("evidence")
                        }
                        .font(.caption.weight(.semibold))
                        ForEach(evidence, id: \.ruleID) { item in
                            Text("\(item.ruleID): “\(item.quote)”")
                                .font(.caption.monospaced())
                                .textSelection(.enabled)
                        }
                    }
                    .padding(.top, 6)
                }
            }

            if let result = diagnostics.finalResult {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Final fake-backend result")
                        .font(.caption.weight(.semibold))
                    Text("\(result.verdict.rawValue) · \(result.scamType) · \(result.confidence.formatted(.number.precision(.fractionLength(2))))")
                        .font(.caption.monospaced())
                    Text(result.nextStep)
                        .font(.caption)
                }
                .padding(.top, 6)
            }
        }
        .font(.callout)
        .padding(14)
        .background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 6))
    }

    private func row(_ label: LocalizedStringResource, _ value: String) -> some View {
        GridRow {
            Text(label)
                .foregroundStyle(.secondary)
            if value.isEmpty {
                Text("none")
                    .font(.caption.monospaced())
            } else {
                Text(value)
                    .font(.caption.monospaced())
                    .textSelection(.enabled)
            }
        }
    }

    private func row(
        _ label: LocalizedStringResource,
        _ value: LocalizedStringResource
    ) -> some View {
        GridRow {
            Text(label)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.caption.monospaced())
        }
    }

    private func yesNo(_ value: Bool) -> LocalizedStringResource {
        value ? "yes" : "no"
    }
}
#endif
