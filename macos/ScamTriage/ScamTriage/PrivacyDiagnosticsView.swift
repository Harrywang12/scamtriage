import SwiftUI

struct PrivacyDiagnosticsView: View {
    @ObservedObject var model: AppModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Privacy Diagnostics")
                        .font(.title2.weight(.semibold))
                    Text("This page shows state and identifiers only. It never shows captured images, OCR text, or model prompts.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("Done", action: dismiss.callAsFunction)
            }

            Grid(alignment: .leading, horizontalSpacing: 24, verticalSpacing: 10) {
                resourceRow("Capture state", model.status.title)
                stringRow("Selected displays", selectedDisplays)
                stringRow("Selected applications", selectedApplications)
                stringRow("Connected browser extensions", connectedExtensions)
                resourceRow("Retention state", model.retentionState.title)
                resourceRow("Inference backend", model.inferenceBackend.title)
                resourceRow("Screenshot retention", "Never saved")
                resourceRow("OCR text retention", "Never saved")
                resourceRow("Analysis history", model.historyEnabled ? "On" : "Off")
            }

            Divider()

            VStack(alignment: .leading, spacing: 6) {
                Text("Application policy")
                    .font(.headline)
                Grid(alignment: .leading, horizontalSpacing: 24, verticalSpacing: 8) {
                    stringRow("Allowlist", joined(model.applicationAllowlist))
                    stringRow("Denylist", joined(model.applicationDenylist))
                    stringRow("Paused applications", joined(model.pausedApplicationBundleIDs))
                    stringRow("Paused websites", joined(model.pausedWebsiteOrigins))
                }
            }

            Spacer()
        }
        .padding(24)
        .frame(minWidth: 720, minHeight: 470)
    }

    private var selectedDisplays: String {
        let names = model.captureSelection.displayNames
        if !names.isEmpty { return names.joined(separator: ", ") }
        let selected = model.availableDisplays
            .filter { model.selectedDisplayIDs.contains($0.id) }
            .map(\.name)
        return joined(Set(selected))
    }

    private var selectedApplications: String {
        let names = model.captureSelection.applicationNames
        if !names.isEmpty { return names.joined(separator: ", ") }
        if model.monitoringSessionActive,
           (model.captureMode == .display || model.captureMode == .multipleDisplays) {
            return String(
                localized: "All applications permitted by policy",
                locale: model.outputLanguage.locale
            )
        }
        return String(localized: "None", locale: model.outputLanguage.locale)
    }

    private var connectedExtensions: String {
        joined(model.connectedBrowserExtensions.map { $0.capitalized })
    }

    private func joined<S: Sequence>(_ values: S) -> String where S.Element == String {
        let sorted = values.sorted()
        return sorted.isEmpty
            ? String(localized: "None", locale: model.outputLanguage.locale)
            : sorted.joined(separator: ", ")
    }

    private func stringRow(_ label: LocalizedStringResource, _ value: String) -> some View {
        GridRow {
            Text(label)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.callout.monospaced())
                .textSelection(.enabled)
        }
    }

    private func resourceRow(
        _ label: LocalizedStringResource,
        _ value: LocalizedStringResource
    ) -> some View {
        GridRow {
            Text(label)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.callout)
        }
    }
}
