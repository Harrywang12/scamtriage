import SwiftUI

struct SettingsView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        SettingsDashboardView(model: model, standalone: true)
            .frame(width: 720, height: 720)
    }
}

private enum SettingsSection: String, CaseIterable, Identifiable {
    case general
    case integrations
    case accessibility
    case developer

    var id: Self { self }

    var title: String {
        switch self {
        case .general: "General"
        case .integrations: "Integrations"
        case .accessibility: "Accessibility"
        case .developer: "Developer"
        }
    }
}

struct SettingsDashboardView: View {
    @ObservedObject var model: AppModel
    var standalone = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var section: SettingsSection = .general
    @State private var showsPrivacyDiagnostics = false
    #if DEBUG
    @AppStorage("showChangedRegions") private var showChangedRegions = false
    @State private var showsLocalizationDiagnostics = false
    #endif

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                PageHero(
                    "Settings",
                    detail: "Language, protection defaults, and local integrations.",
                    artwork: .settings,
                    eyebrow: "Preferences"
                )

                UnderlineTabPicker(selection: $section, tabs: SettingsSection.allCases.map {
                    UnderlineTab(value: $0, title: $0.title)
                })

                Group {
                    switch section {
                    case .general:
                        generalSettings
                    case .integrations:
                        integrationSettings
                    case .accessibility:
                        accessibilitySettings
                    case .developer:
                        developerSettings
                    }
                }
            }
            .frame(maxWidth: 880, alignment: .leading)
            .padding(.horizontal, standalone ? 26 : 32)
            .padding(.vertical, 30)
            .frame(maxWidth: .infinity)
        }
        .background(ScamTriagePalette.canvas)
        // The empty case is verbatim so string extraction does not add an
        // untranslatable "" key to the catalog.
        .navigationTitle(standalone ? Text("Settings") : Text(verbatim: ""))
        .sheet(isPresented: $showsPrivacyDiagnostics) {
            PrivacyDiagnosticsView(model: model)
        }
        #if DEBUG
        .sheet(isPresented: $showsLocalizationDiagnostics) {
            LocalizationDiagnosticsView()
        }
        #endif
    }

    private var generalSettings: some View {
        settingsPanel {
            settingRow(
                title: "Explanation language",
                detail: "The interface follows right-to-left layout when Arabic is selected."
            ) {
                Picker("Explanation language", selection: $model.outputLanguage) {
                    ForEach(AppLanguage.allCases) { language in
                        Text(language.displayName).tag(language)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .frame(width: 190)
            }

            Divider()

            settingRow(
                title: "Default protection mode",
                detail: "Selected applications minimizes unnecessary screen exposure."
            ) {
                Picker("Default mode", selection: $model.captureMode) {
                    ForEach(CaptureMode.allCases) { mode in
                        Text(mode.title).tag(mode)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .frame(width: 190)
            }

            Divider()

            settingRow(
                title: "Processing",
                detail: "Text and speech analysis stay on this Mac."
            ) {
                Text("Local")
                    .font(.callout.weight(.medium))
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var integrationSettings: some View {
        settingsPanel {
            browserRow(name: "Safari", key: "safari")
            Divider()
            browserRow(name: "Chrome / Chromium", key: "chrome")
            Divider()
            settingRow(
                title: "Extension access",
                detail: "Visible page text, title, current URL, and visible link destinations only."
            ) {
                Text("Restricted")
                    .font(.callout.weight(.medium))
                    .foregroundStyle(.secondary)
            }

            Text("Scam Triage never reads passwords, payment values, cookies, or browsing history.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.top, 4)
        }
    }

    private var accessibilitySettings: some View {
        settingsPanel {
            settingRow(
                title: "Text and contrast",
                detail: "Uses native macOS typography and system appearance."
            ) {
                Text("System")
                    .font(.callout.weight(.medium))
                    .foregroundStyle(.secondary)
            }
            Divider()
            settingRow(
                title: "Reduce motion",
                detail: "Follows the macOS Accessibility setting."
            ) {
                Text(reduceMotion ? "On" : "Off")
                    .font(.callout.weight(.medium))
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var developerSettings: some View {
        settingsPanel {
            Text("Engineering information is separated from the everyday safety interface.")
                .font(.callout)
                .foregroundStyle(.secondary)

            HStack(spacing: 12) {
                Button("Privacy Diagnostics…") { showsPrivacyDiagnostics = true }
                #if DEBUG
                Button("Localization Diagnostics…") { showsLocalizationDiagnostics = true }
                #endif
            }

            #if DEBUG
            Divider()
            Toggle("Show changed-region overlay", isOn: $showChangedRegions)
            if let diagnostics = model.latestDiagnostics {
                DeveloperDiagnosticsView(diagnostics: diagnostics)
            }
            if let diagnostics = model.latestASRDiagnostics {
                DeveloperASRDiagnosticsView(diagnostics: diagnostics)
            }
            #endif
        }
    }

    private func settingsPanel<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        SurfaceCard(padding: 22) {
            VStack(alignment: .leading, spacing: 18) {
                content()
            }
        }
    }

    private func settingRow<Trailing: View>(
        title: LocalizedStringResource,
        detail: LocalizedStringResource,
        @ViewBuilder trailing: () -> Trailing
    ) -> some View {
        HStack(alignment: .center, spacing: 24) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.callout.weight(.medium))
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 20)
            trailing()
        }
    }

    private func browserRow(name: String, key: String) -> some View {
        settingRow(
            title: LocalizedStringResource(stringLiteral: name),
            detail: isBrowserConnected(key) ? "Extension is available" : "Extension has not connected"
        ) {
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
