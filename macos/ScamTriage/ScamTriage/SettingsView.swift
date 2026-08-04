import SwiftUI

struct SettingsView: View {
    @AppStorage("outputLanguage") private var outputLanguage = "auto"
    #if DEBUG
    @AppStorage("showChangedRegions") private var showChangedRegions = false
    #endif

    var body: some View {
        Form {
            Section("Analysis") {
                Picker("Output language", selection: $outputLanguage) {
                    Text("Automatic").tag("auto")
                    Text("English").tag("en")
                }
                .pickerStyle(.menu)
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
            }
            #endif
        }
        .formStyle(.grouped)
        .frame(width: 460, height: 340)
        .navigationTitle("Settings")
    }
}
