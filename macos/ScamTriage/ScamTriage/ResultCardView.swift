import SwiftUI

struct ResultCardView: View {
    let result: ScamAnalysisResult
    /// The reader's chosen explanation language. Red-flag reasons and the next
    /// step are rendered from the app's own catalog rather than model output.
    let language: AppLanguage
    let onDismiss: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .top) {
                // The verdict stands alone: the model's scam-type label is not
                // stable enough to show users (the same input can produce
                // different categories run to run), so it stays confined to the
                // developer diagnostics view.
                Label(result.verdict.displayName, systemImage: verdictIcon)
                    .font(.title3.weight(.bold))
                    .foregroundStyle(verdictColor)

                Spacer()

                Button(action: onDismiss) {
                    Image(systemName: "xmark")
                }
                .buttonStyle(.borderless)
                .help("Dismiss result")
                .accessibilityLabel("Dismiss result")
            }

            if result.verdict == .safe {
                Label(
                    "No strong indicators were found. This is not a guarantee of safety.",
                    systemImage: "info.circle"
                )
                .font(.callout)
                .foregroundStyle(.secondary)
            }

            if !result.redFlags.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Red flags")
                        .font(.subheadline.weight(.semibold))
                    ForEach(result.redFlags) { flag in
                        VStack(alignment: .leading, spacing: 4) {
                            if let start = flag.startSeconds, let end = flag.endSeconds {
                                Text("\(formatTime(start))–\(formatTime(end))")
                                    .font(.caption.monospacedDigit().weight(.semibold))
                                    .foregroundStyle(.orange)
                            }
                            Text("\"\(flag.quote)\"")
                                .font(.body.weight(.medium))
                                .textSelection(.enabled)
                            Text(flag.localizedReason(for: language))
                                .font(.callout)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("Next step")
                    .font(.subheadline.weight(.semibold))
                Label(
                    result.localizedNextStep(for: language),
                    systemImage: "arrow.right.circle.fill"
                )
                    .foregroundStyle(.primary)
            }

            Divider()

            HStack(spacing: 18) {
                metadata(label: "Source", value: result.source.displayName)
                metadata(label: "Confidence", value: result.confidence.formatted(.percent.precision(.fractionLength(0))))
                metadata(label: "Language", value: result.language.uppercased())
            }
        }
        .padding(18)
        .background(Color(nsColor: .controlBackgroundColor))
        .overlay {
            RoundedRectangle(cornerRadius: 8)
                .stroke(verdictColor.opacity(0.35), lineWidth: 1)
        }
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .accessibilityIdentifier("analysisResultCard")
    }

    private func metadata(label: LocalizedStringResource, value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.callout.weight(.medium))
        }
    }

    private func metadata(
        label: LocalizedStringResource,
        value: LocalizedStringResource
    ) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.callout.weight(.medium))
        }
    }

    private var verdictColor: Color {
        switch result.verdict {
        case .scam, .suspicious: .red
        case .safe: .green
        case .uncertain: .orange
        }
    }

    private var verdictIcon: String {
        switch result.verdict {
        case .scam, .suspicious: "exclamationmark.shield.fill"
        case .safe: "checkmark.shield.fill"
        case .uncertain: "questionmark.diamond.fill"
        }
    }

    private func formatTime(_ seconds: Double) -> String {
        let totalSeconds = max(0, Int(seconds.rounded(.down)))
        return String(format: "%02d:%02d", totalSeconds / 60, totalSeconds % 60)
    }
}

/// The instant first phase of a pasted-text analysis: the Stage 1 gate's
/// matched evidence, shown within milliseconds while local Stage 2 inference
/// refines the verdict. Replaced by the full `ResultCardView` when the final
/// result arrives.
struct PreliminaryResultCardView: View {
    let analysis: PreliminaryAnalysis
    let language: AppLanguage

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 4) {
                Label(Verdict.suspicious.displayName, systemImage: "exclamationmark.shield.fill")
                    .font(.title3.weight(.bold))
                    .foregroundStyle(.red)
                Text("Preliminary result")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            if !analysis.redFlags.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Red flags")
                        .font(.subheadline.weight(.semibold))
                    ForEach(analysis.redFlags) { flag in
                        VStack(alignment: .leading, spacing: 4) {
                            Text("\"\(flag.quote)\"")
                                .font(.body.weight(.medium))
                                .textSelection(.enabled)
                            Text(flag.localizedReason(for: language))
                                .font(.callout)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }

            HStack(spacing: 8) {
                ProgressView()
                    .controlSize(.small)
                Text("Checking further…")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(18)
        .background(Color(nsColor: .controlBackgroundColor))
        .overlay {
            RoundedRectangle(cornerRadius: 8)
                .stroke(Color.red.opacity(0.35), lineWidth: 1)
        }
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .accessibilityIdentifier("preliminaryResultCard")
    }
}
