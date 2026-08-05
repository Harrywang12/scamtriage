import SwiftUI

struct SettingsView: View {
    @ObservedObject var model: AppModel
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
                Text("Screenshots and pasted text are not saved by Scam Triage.")
                    .foregroundStyle(.secondary)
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
        .frame(width: 460, height: 340)
        .navigationTitle("Settings")
        #if DEBUG
        .sheet(isPresented: $showsLocalizationDiagnostics) {
            LocalizationDiagnosticsView()
        }
        #endif
    }
}
