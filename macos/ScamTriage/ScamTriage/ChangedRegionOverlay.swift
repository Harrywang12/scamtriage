import SwiftUI

#if DEBUG
struct ChangedRegionOverlay: View {
    let report: ChangedRegionReport

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label(report.sourceName, systemImage: "viewfinder.rectangular")
                    .font(.caption.weight(.semibold))
                Spacer()
                Text(report.kind.label)
                    .font(.caption.monospaced())
                Text(report.changedFraction, format: .percent.precision(.fractionLength(1)))
                    .font(.caption.monospacedDigit())
            }

            GeometryReader { proxy in
                ZStack {
                    Color(nsColor: .controlBackgroundColor)
                    ForEach(
                        Array(report.normalizedRectangles.enumerated()),
                        id: \.offset
                    ) { _, rectangle in
                        Rectangle()
                            .stroke(.red, lineWidth: 2)
                            .frame(
                                width: rectangle.width * proxy.size.width,
                                height: rectangle.height * proxy.size.height
                            )
                            .position(
                                x: rectangle.midX * proxy.size.width,
                                y: rectangle.midY * proxy.size.height
                            )
                    }
                }
            }
            .aspectRatio(16 / 9, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 4))
            .overlay {
                RoundedRectangle(cornerRadius: 4)
                    .stroke(Color(nsColor: .separatorColor))
            }
        }
        .accessibilityIdentifier("changedRegionOverlay")
    }
}

private extension ChangeKind {
    var label: LocalizedStringResource {
        switch self {
        case .baseline: "baseline"
        case .unchanged: "unchanged"
        case .incremental: "incremental"
        case .fullReplacement: "full replacement"
        }
    }
}
#endif
