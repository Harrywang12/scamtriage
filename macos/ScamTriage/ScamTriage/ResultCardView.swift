import SwiftUI

struct ResultCardView: View {
    let result: ScamAnalysisResult
    let onDismiss: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Label(result.verdict.displayName, systemImage: verdictIcon)
                        .font(.title3.weight(.bold))
                        .foregroundStyle(verdictColor)
                    if let localizedScamType = result.localizedScamType {
                        Text(localizedScamType)
                            .font(.headline)
                    } else {
                        Text(verbatim: result.scamType)
                            .font(.headline)
                    }
                }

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
                            Text(flag.reason)
                                .font(.callout)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("Next step")
                    .font(.subheadline.weight(.semibold))
                Label(result.nextStep, systemImage: "arrow.right.circle.fill")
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
