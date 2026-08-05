import SwiftUI

#if DEBUG
struct LocalizationDiagnosticsView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Localization Diagnostics")
                        .font(.title2.weight(.semibold))
                    Text("A language is not marked supported until every validation gate passes.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("Done", action: dismiss.callAsFunction)
            }

            Grid(alignment: .leading, horizontalSpacing: 18, verticalSpacing: 10) {
                GridRow {
                    Text("Language").font(.caption.weight(.semibold))
                    Text("Interface").font(.caption.weight(.semibold))
                    Text("OCR").font(.caption.weight(.semibold))
                    Text("Model output").font(.caption.weight(.semibold))
                    Text("Native review").font(.caption.weight(.semibold))
                    Text("Claim").font(.caption.weight(.semibold))
                }

                Divider().gridCellColumns(6)

                ForEach(AppLanguage.allCases) { language in
                    let qualification = language.qualification
                    GridRow {
                        Text(language.displayName)
                            .fontWeight(.medium)
                        status(qualification.interfaceStringsComplete, passed: "Complete")
                        status(
                            qualification.ocrBehaviorTested,
                            passed: "Fixture tested",
                            pending: "Not available"
                        )
                        status(
                            qualification.modelOutputContractTested,
                            passed: "Contract tested"
                        )
                        status(
                            qualification.nativeSpeakerReviewed,
                            passed: "Reviewed",
                            pending: "Pending"
                        )
                        status(
                            qualification.mayClaimSupported,
                            passed: "Supported",
                            pending: "Not validated"
                        )
                    }
                }
            }

            Text("Punjabi OCR is not marked tested because this macOS Vision runtime does not advertise Punjabi recognition support. Model-output status covers the structured language contract, not native-speaker quality review.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(24)
        .frame(minWidth: 760, minHeight: 320)
    }

    private func status(
        _ passed: Bool,
        passed passedLabel: LocalizedStringResource,
        pending pendingLabel: LocalizedStringResource = "Pending"
    ) -> some View {
        Label(
            passed ? passedLabel : pendingLabel,
            systemImage: passed ? "checkmark.circle.fill" : "clock"
        )
        .foregroundStyle(passed ? .green : .orange)
        .font(.caption)
    }
}
#endif
