import SwiftUI

struct SettingsView: View {
    @ObservedObject var model: AppModel
    @State private var showsPrivacyDiagnostics = false
    @State private var newAllowedBundleIdentifier = ""
    @State private var newDeniedBundleIdentifier = ""
    #if DEBUG
    @AppStorage("showChangedRegions") private var showChangedRegions = false
    @State private var showsLocalizationDiagnostics = false
    #endif

    var body: some View {
        Form {
            Section("Analysis") {
                Picker("Explanation language", selection: $model.outputLanguage) {
                    ForEach(AppLanguage.allCases) { language in
                        Text(language.displayName).tag(language)
                    }
                }
                .pickerStyle(.menu)

                Text("Explanations request this language from the local model. Validation status is available in developer diagnostics.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Privacy") {
                LabeledContent("Processing", value: "On device")
                LabeledContent("Transport", value: "Private Unix socket")
                LabeledContent("Analysis history", value: "Off")
                Text("Screenshots and pasted text are not saved by Scam Triage.")
                    .foregroundStyle(.secondary)
                Button("Privacy Diagnostics…") {
                    showsPrivacyDiagnostics = true
                }
            }

            Section("Application allowlist") {
                Text("When the allowlist is empty, every application except denied applications may be watched.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                ForEach(model.applicationAllowlist.sorted(), id: \.self) { identifier in
                    applicationRow(identifier) {
                        model.removeAllowedApplication(identifier)
                    }
                }
                HStack {
                    TextField("Bundle identifier", text: $newAllowedBundleIdentifier)
                    Button("Add") {
                        model.addAllowedApplication(newAllowedBundleIdentifier)
                        newAllowedBundleIdentifier = ""
                    }
                    .disabled(newAllowedBundleIdentifier.isEmpty)
                }
            }

            Section("Application denylist") {
                Text("Scam Triage, Keychain Access, and common password managers are always excluded.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                ForEach(model.applicationDenylist.sorted(), id: \.self) { identifier in
                    applicationRow(identifier) {
                        model.removeDeniedApplication(identifier)
                    }
                }
                HStack {
                    TextField("Bundle identifier", text: $newDeniedBundleIdentifier)
                    Button("Add") {
                        model.addDeniedApplication(newDeniedBundleIdentifier)
                        newDeniedBundleIdentifier = ""
                    }
                    .disabled(newDeniedBundleIdentifier.isEmpty)
                }
            }

            #if DEBUG
            Section("Developer") {
                Toggle("Show changed-region overlay", isOn: $showChangedRegions)
                Button("Localization Diagnostics…") {
                    showsLocalizationDiagnostics = true
                }
            }
            #endif
        }
        .formStyle(.grouped)
        .frame(width: 620, height: 680)
        .navigationTitle("Settings")
        .sheet(isPresented: $showsPrivacyDiagnostics) {
            PrivacyDiagnosticsView(model: model)
        }
        #if DEBUG
        .sheet(isPresented: $showsLocalizationDiagnostics) {
            LocalizationDiagnosticsView()
        }
        #endif
    }

    private func applicationRow(
        _ identifier: String,
        remove: @escaping () -> Void
    ) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(model.applicationDisplayName(identifier))
                Text(identifier)
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if model.isMandatoryDeniedApplication(identifier) {
                Text("Default exclusion")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                Button("Remove", role: .destructive, action: remove)
                    .buttonStyle(.borderless)
            }
        }
    }
}
