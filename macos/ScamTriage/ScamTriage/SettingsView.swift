import SwiftUI

struct SettingsView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        SettingsDashboardView(model: model, standalone: true)
            .frame(width: 720, height: 720)
    }
}

struct SettingsDashboardView: View {
    @ObservedObject var model: AppModel
    var standalone = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showsPrivacyDiagnostics = false
    #if DEBUG
    @AppStorage("showChangedRegions") private var showChangedRegions = false
    @State private var showsLocalizationDiagnostics = false
    #endif

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                PageHeading(
                    "Settings",
                    detail: "Set your language and protection defaults. Technical details stay tucked away under Developer.",
                    eyebrow: "Preferences"
                )

                SurfaceCard {
                    VStack(alignment: .leading, spacing: 18) {
                        settingsHeading("Language", icon: "globe")
                        HStack {
                            VStack(alignment: .leading, spacing: 3) {
                                Text("Explanation language")
                                    .font(.callout.weight(.semibold))
                                Text("The entire interface follows Arabic right-to-left layout when selected.")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Picker("Explanation language", selection: $model.outputLanguage) {
                                ForEach(AppLanguage.allCases) { language in
                                    Text(language.displayName).tag(language)
                                }
                            }
                            .labelsHidden()
                            .pickerStyle(.menu)
                            .frame(width: 190)
                        }
                    }
                }

                SurfaceCard {
                    VStack(alignment: .leading, spacing: 18) {
                        settingsHeading("Protection defaults", icon: "shield.fill")
                        HStack {
                            VStack(alignment: .leading, spacing: 3) {
                                Text("Default mode")
                                    .font(.callout.weight(.semibold))
                                Text("Selected applications is recommended to minimize screen exposure.")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Picker("Default mode", selection: $model.captureMode) {
                                ForEach(CaptureMode.allCases) { mode in
                                    Label(mode.title, systemImage: mode.systemImage).tag(mode)
                                }
                            }
                            .labelsHidden()
                            .pickerStyle(.menu)
                            .frame(width: 190)
                        }
                    }
                }

                SurfaceCard {
                    VStack(alignment: .leading, spacing: 16) {
                        settingsHeading("Browser integrations", icon: "safari.fill")
                        browserRow(name: "Safari", key: "safari", icon: "safari.fill")
                        Divider()
                        browserRow(name: "Chrome / Chromium", key: "chrome", icon: "globe")
                        Text("Extensions extract visible text, page title, current URL, and visible link destinations. They never read passwords, card values, cookies, or history.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                SurfaceCard {
                    VStack(alignment: .leading, spacing: 16) {
                        settingsHeading("Accessibility", icon: "accessibility")
                        InformationRow(
                            icon: "textformat.size",
                            title: "Text and contrast",
                            detail: "Uses native macOS typography and system appearance",
                            trailing: "System"
                        )
                        Divider()
                        InformationRow(
                            icon: "figure.walk.motion",
                            title: "Reduce motion",
                            detail: "Follows your macOS Accessibility setting",
                            trailing: reduceMotion ? "On" : "Off"
                        )
                    }
                }

                SurfaceCard {
                    VStack(alignment: .leading, spacing: 15) {
                        settingsHeading("Local AI", icon: "cpu.fill")
                        InformationRow(icon: "text.viewfinder", title: "Text analysis", detail: "OpenVINO local inference", tint: ScamTriagePalette.safe, trailing: "Ready")
                        InformationRow(icon: "waveform", title: "Speech recognition", detail: "Offline multilingual transcription", tint: ScamTriagePalette.safe, trailing: "Ready")
                        InformationRow(icon: "wifi.slash", title: "Network", detail: "No cloud fallback", tint: ScamTriagePalette.safe, trailing: "Offline")
                    }
                }

                DisclosureGroup {
                    VStack(alignment: .leading, spacing: 14) {
                        Text("Engineering information is intentionally separated from the everyday safety interface.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Button("Privacy Diagnostics…") { showsPrivacyDiagnostics = true }
                        #if DEBUG
                        Toggle("Show changed-region overlay", isOn: $showChangedRegions)
                        Button("Localization Diagnostics…") { showsLocalizationDiagnostics = true }
                        if let diagnostics = model.latestDiagnostics {
                            DeveloperDiagnosticsView(diagnostics: diagnostics)
                        }
                        if let diagnostics = model.latestASRDiagnostics {
                            DeveloperASRDiagnosticsView(diagnostics: diagnostics)
                        }
                        #endif
                    }
                    .padding(.top, 12)
                } label: {
                    Label("Developer diagnostics", systemImage: "wrench.and.screwdriver.fill")
                        .font(.headline)
                }
                .padding(20)
                .background(ScamTriagePalette.card, in: RoundedRectangle(cornerRadius: 16))
                .overlay { RoundedRectangle(cornerRadius: 16).stroke(ScamTriagePalette.hairline.opacity(0.7)) }
            }
            .frame(maxWidth: 880, alignment: .leading)
            .padding(.horizontal, standalone ? 26 : 32)
            .padding(.vertical, 30)
            .frame(maxWidth: .infinity)
        }
        .background(ScamTriagePalette.canvas)
        .navigationTitle(standalone ? "Settings" : "")
        .sheet(isPresented: $showsPrivacyDiagnostics) {
            PrivacyDiagnosticsView(model: model)
        }
        #if DEBUG
        .sheet(isPresented: $showsLocalizationDiagnostics) {
            LocalizationDiagnosticsView()
        }
        #endif
    }

    private func settingsHeading(_ title: String, icon: String) -> some View {
        Label(title, systemImage: icon)
            .font(.headline)
            .foregroundStyle(.primary)
    }

    private func browserRow(name: String, key: String, icon: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .foregroundStyle(ScamTriagePalette.brand)
                .frame(width: 28)
            Text(name)
                .font(.callout.weight(.medium))
            Spacer()
            StatusPill(
                isBrowserConnected(key) ? "Connected" : "Not connected",
                color: isBrowserConnected(key) ? ScamTriagePalette.safe : ScamTriagePalette.uncertain
            )
        }
    }

    private func isBrowserConnected(_ key: String) -> Bool {
        model.connectedBrowserExtensions.contains { $0.localizedCaseInsensitiveContains(key) }
    }
}
