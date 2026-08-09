import SwiftUI

struct ResultCardView: View {
    let result: ScamAnalysisResult
    let language: AppLanguage
    let onDismiss: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            Rectangle()
                .fill(result.verdict.interfaceColor)
                .frame(width: 3)

            VStack(alignment: .leading, spacing: 0) {
                header
                    .padding(22)

                Divider()

                VStack(alignment: .leading, spacing: 24) {
                    if !result.redFlags.isEmpty {
                        redFlags
                    }

                    if !result.gateCategories.isEmpty {
                        signals
                    }

                    nextStep
                    metadata
                }
                .padding(22)
            }
        }
        .background(ScamTriagePalette.card)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(ScamTriagePalette.hairline, lineWidth: 0.5)
        }
        .accessibilityIdentifier("analysisResultCard")
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                Text(result.verdict.displayName)
                    .font(.caption.weight(.semibold))
                    .tracking(0.8)
                    .foregroundStyle(result.verdict.interfaceColor)
                    .textCase(.uppercase)

                Text(resultTitle)
                    .font(.title2.weight(.semibold))

                if result.verdict == .safe {
                    Text("No strong indicators were found. This is not a guarantee of safety.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer()

            Button(action: onDismiss) {
                Image(systemName: "xmark")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)
                    .frame(width: 24, height: 24)
            }
            .buttonStyle(.plain)
            .help("Dismiss result")
            .accessibilityLabel("Dismiss result")
        }
    }

    private var redFlags: some View {
        VStack(alignment: .leading, spacing: 16) {
            sectionTitle("Why this looks suspicious")

            ForEach(Array(result.redFlags.prefix(3).enumerated()), id: \.offset) { item in
                HStack(alignment: .top, spacing: 16) {
                    Text(String(format: "%02d", item.offset + 1))
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.tertiary)
                        .frame(width: 24, alignment: .leading)

                    VStack(alignment: .leading, spacing: 5) {
                        HStack(spacing: 8) {
                            if let start = item.element.startSeconds {
                                Text(formatTime(start))
                                    .font(.caption.monospacedDigit().weight(.medium))
                                    .foregroundStyle(result.verdict.interfaceColor)
                            }
                            Text("“\(item.element.quote)”")
                                .font(.body.weight(.medium))
                                .textSelection(.enabled)
                        }
                        Text(item.element.localizedReason(for: language))
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    private var signals: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionTitle("Signals detected")
            Text(result.gateCategories.map(signalTitle).joined(separator: "  ·  "))
                .font(.callout.weight(.medium))
            Text("Several warning signals were found, so Scam Triage performed a deeper local analysis.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var nextStep: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionTitle("Recommended next step")
            Text(result.localizedNextStep(for: language))
                .font(.body.weight(.medium))
                .fixedSize(horizontal: false, vertical: true)
                .padding(.leading, 14)
                .overlay(alignment: .leading) {
                    Rectangle()
                        .fill(ScamTriagePalette.brand)
                        .frame(width: 2)
                }
        }
    }

    private var metadata: some View {
        HStack(spacing: 20) {
            metadataItem(label: "Source", value: sourceTitle)
            metadataItem(label: "Confidence", value: result.confidence.formatted(.percent.precision(.fractionLength(0))))
            metadataItem(label: "Language", value: result.language.uppercased())
            Spacer()
            Text("Analyzed locally")
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
        }
        .padding(.top, 2)
    }

    private func sectionTitle(_ title: LocalizedStringResource) -> some View {
        Text(title)
            .font(.subheadline.weight(.semibold))
    }

    private func metadataItem(label: LocalizedStringResource, value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.caption2)
                .foregroundStyle(.tertiary)
            Text(value)
                .font(.caption.weight(.medium))
        }
    }

    private var resultTitle: String {
        guard !result.scamType.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            switch result.verdict {
            case .scam: return "This is likely a scam"
            case .suspicious: return "This deserves a careful check"
            case .safe: return "No strong warning signs found"
            case .uncertain: return "There is not enough information"
            }
        }
        return result.scamType.replacingOccurrences(of: "_", with: " ").localizedCapitalized
    }

    private var sourceTitle: String {
        switch result.source {
        case .pastedText: "Pasted text"
        case .accessibilityText: "Accessibility text"
        case .screenOCR: "Screen OCR"
        case .manualScan: "Manual scan"
        case .browserDOMReservedForFutureUse: "Browser"
        case .audioTranscriptReservedForFutureUse: "Voice transcript"
        }
    }

    private func formatTime(_ seconds: Double) -> String {
        let totalSeconds = max(0, Int(seconds.rounded(.down)))
        return String(format: "%02d:%02d", totalSeconds / 60, totalSeconds % 60)
    }

    private func signalTitle(_ raw: String) -> String {
        switch raw.lowercased() {
        case "money", "payment": "Payment request"
        case "urgency": "Urgency"
        case "authority", "impersonation": "Authority claim"
        case "credential": "Credential request"
        case "link": "Link"
        case "threat": "Threat"
        case "secrecy": "Secrecy"
        case "remote_access": "Remote access"
        default: raw.replacingOccurrences(of: "_", with: " ").localizedCapitalized
        }
    }
}

struct PreliminaryResultCardView: View {
    let analysis: PreliminaryAnalysis
    let language: AppLanguage

    var body: some View {
        HStack(spacing: 0) {
            Rectangle()
                .fill(ScamTriagePalette.warning)
                .frame(width: 3)

            VStack(alignment: .leading, spacing: 18) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Signals detected")
                            .font(.headline)
                        Text("Checking these warning signs with local AI…")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    ProgressView()
                        .controlSize(.small)
                }

                ForEach(analysis.redFlags) { flag in
                    VStack(alignment: .leading, spacing: 4) {
                        Text("“\(flag.quote)”")
                            .font(.body.weight(.medium))
                            .textSelection(.enabled)
                        Text(flag.localizedReason(for: language))
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .padding(22)
        }
        .background(ScamTriagePalette.card)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(ScamTriagePalette.hairline, lineWidth: 0.5)
        }
        .accessibilityIdentifier("preliminaryResultCard")
    }
}
