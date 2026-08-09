import SwiftUI

struct ResultCardView: View {
    let result: ScamAnalysisResult
    let language: AppLanguage
    let onDismiss: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 15) {
                Image(systemName: result.verdict.interfaceIcon)
                    .font(.system(size: 25, weight: .semibold))
                    .foregroundStyle(result.verdict.interfaceColor)
                    .frame(width: 50, height: 50)
                    .background(result.verdict.interfaceColor.opacity(0.1), in: RoundedRectangle(cornerRadius: 13))

                VStack(alignment: .leading, spacing: 5) {
                    Text(result.verdict.displayName)
                        .font(.caption.weight(.bold))
                        .tracking(1)
                        .foregroundStyle(result.verdict.interfaceColor)
                        .textCase(.uppercase)
                    Text(resultTitle)
                        .font(.system(size: 22, weight: .bold, design: .rounded))
                    if result.verdict == .safe {
                        Text("No strong indicators were found. This is not a guarantee of safety.")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                }

                Spacer()

                Button(action: onDismiss) {
                    Image(systemName: "xmark")
                        .frame(width: 26, height: 26)
                        .background(.secondary.opacity(0.08), in: Circle())
                }
                .buttonStyle(.plain)
                .help("Dismiss result")
                .accessibilityLabel("Dismiss result")
            }
            .padding(22)

            Divider()

            VStack(alignment: .leading, spacing: 22) {
                if !result.redFlags.isEmpty {
                    VStack(alignment: .leading, spacing: 14) {
                        Text("Why this looks suspicious")
                            .font(.headline)

                        ForEach(Array(result.redFlags.prefix(3).enumerated()), id: \.offset) { item in
                            redFlagRow(number: item.offset + 1, flag: item.element)
                        }
                    }
                }

                if !result.gateCategories.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Signals detected")
                            .font(.subheadline.weight(.semibold))
                        FlowLayout(spacing: 7) {
                            ForEach(result.gateCategories, id: \.self) { category in
                                SignalBadge(title: signalTitle(category), systemImage: signalIcon(category))
                            }
                        }
                        Text("Several warning signals were found, so Scam Triage performed a deeper local AI analysis.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                VStack(alignment: .leading, spacing: 10) {
                    Text("Recommended next step")
                        .font(.subheadline.weight(.semibold))
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: "arrow.right.circle.fill")
                            .font(.title3)
                            .foregroundStyle(ScamTriagePalette.brand)
                        Text(result.localizedNextStep(for: language))
                            .font(.body.weight(.medium))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(15)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(ScamTriagePalette.brand.opacity(0.07), in: RoundedRectangle(cornerRadius: 12))
                }

                HStack(spacing: 22) {
                    metadata(label: "Source", value: sourceTitle)
                    metadata(label: "Confidence", value: result.confidence.formatted(.percent.precision(.fractionLength(0))))
                    metadata(label: "Language", value: result.language.uppercased())
                    Spacer()
                    Label("Analyzed locally", systemImage: "lock.fill")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(ScamTriagePalette.safe)
                }
            }
            .padding(22)
        }
        .background(ScamTriagePalette.card, in: RoundedRectangle(cornerRadius: 16))
        .overlay {
            RoundedRectangle(cornerRadius: 16)
                .stroke(result.verdict.interfaceColor.opacity(0.38), lineWidth: 1)
        }
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .accessibilityIdentifier("analysisResultCard")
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
        return result.scamType
            .replacingOccurrences(of: "_", with: " ")
            .localizedCapitalized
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

    private func metadata(label: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.callout.weight(.semibold))
        }
    }

    private func redFlagRow(number: Int, flag: RedFlag) -> some View {
        HStack(alignment: .top, spacing: 13) {
            Text(String(number))
                .font(.caption.weight(.bold))
                .foregroundStyle(result.verdict.interfaceColor)
                .frame(width: 24, height: 24)
                .background(result.verdict.interfaceColor.opacity(0.1), in: Circle())

            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 8) {
                    if let start = flag.startSeconds {
                        Text(formatTime(start))
                            .font(.caption.monospacedDigit().weight(.semibold))
                            .foregroundStyle(result.verdict.interfaceColor)
                    }
                    Text("“\(flag.quote)”")
                        .font(.body.weight(.semibold))
                        .textSelection(.enabled)
                }
                Text(flag.localizedReason(for: language))
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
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

    private func signalIcon(_ raw: String) -> String {
        switch raw.lowercased() {
        case "money", "payment": "dollarsign.circle.fill"
        case "urgency": "clock.badge.exclamationmark.fill"
        case "authority", "impersonation": "building.columns.fill"
        case "credential": "key.fill"
        case "link": "link"
        case "threat": "exclamationmark.bubble.fill"
        case "secrecy": "person.fill.questionmark"
        case "remote_access": "desktopcomputer.trianglebadge.exclamationmark"
        default: "exclamationmark.triangle.fill"
        }
    }
}

struct PreliminaryResultCardView: View {
    let analysis: PreliminaryAnalysis
    let language: AppLanguage

    var body: some View {
        SurfaceCard(padding: 22) {
            VStack(alignment: .leading, spacing: 18) {
                HStack(spacing: 14) {
                    Image(systemName: "sparkle.magnifyingglass")
                        .font(.title2)
                        .foregroundStyle(ScamTriagePalette.warning)
                        .frame(width: 46, height: 46)
                        .background(ScamTriagePalette.warning.opacity(0.1), in: RoundedRectangle(cornerRadius: 12))
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Signals detected")
                            .font(.title3.weight(.semibold))
                        Text("Checking these warning signs with local AI…")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    ProgressView()
                        .controlSize(.small)
                }

                if !analysis.redFlags.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(analysis.redFlags) { flag in
                            HStack(alignment: .top, spacing: 10) {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .foregroundStyle(ScamTriagePalette.warning)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text("“\(flag.quote)”")
                                        .font(.body.weight(.semibold))
                                        .textSelection(.enabled)
                                    Text(flag.localizedReason(for: language))
                                        .font(.callout)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }
            }
        }
        .overlay {
            RoundedRectangle(cornerRadius: 16)
                .stroke(ScamTriagePalette.warning.opacity(0.35), lineWidth: 1)
        }
        .accessibilityIdentifier("preliminaryResultCard")
    }
}

private struct FlowLayout: Layout {
    var spacing: CGFloat

    func sizeThatFits(
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout ()
    ) -> CGSize {
        let result = layout(proposal: proposal, subviews: subviews)
        return result.size
    }

    func placeSubviews(
        in bounds: CGRect,
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout ()
    ) {
        let result = layout(proposal: ProposedViewSize(width: bounds.width, height: proposal.height), subviews: subviews)
        for (index, point) in result.points.enumerated() {
            subviews[index].place(at: CGPoint(x: bounds.minX + point.x, y: bounds.minY + point.y), proposal: .unspecified)
        }
    }

    private func layout(proposal: ProposedViewSize, subviews: Subviews) -> (size: CGSize, points: [CGPoint]) {
        let maxWidth = proposal.width ?? .infinity
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        var points: [CGPoint] = []

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > 0, x + size.width > maxWidth {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            points.append(CGPoint(x: x, y: y))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }

        return (CGSize(width: maxWidth.isFinite ? maxWidth : x, height: y + rowHeight), points)
    }
}
