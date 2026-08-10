import AppKit
import SwiftUI

private enum AppDestination: String, CaseIterable, Identifiable {
    case home
    case protect
    case analyze
    case voice
    case privacy
    case settings

    var id: String { rawValue }

    var title: String {
        switch self {
        case .home: "Home"
        case .protect: "Protect"
        case .analyze: "Analyze"
        case .voice: "Voice"
        case .privacy: "Privacy"
        case .settings: "Settings"
        }
    }

    var icon: String {
        switch self {
        case .home: "house"
        case .protect: "shield"
        case .analyze: "viewfinder"
        case .voice: "waveform"
        case .privacy: "lock"
        case .settings: "gearshape"
        }
    }
}

struct ContentView: View {
    @ObservedObject var model: AppModel
    @State private var selection: AppDestination = .home

    var body: some View {
        NavigationSplitView {
            sidebar
                .navigationSplitViewColumnWidth(min: 190, ideal: 210, max: 232)
        } detail: {
            VStack(spacing: 0) {
                globalHeader
                if model.monitoringSessionActive { monitoringBar }
                if model.isAudioSessionActive { audioBar }
                page
            }
            .background(ScamTriagePalette.canvas)
        }
        .navigationSplitViewStyle(.balanced)
        .frame(minWidth: 960, minHeight: 670)
        .task { await model.prewarmLocalInference() }
        .task { await model.requestNotificationAuthorizationIfNeeded() }
        .onReceive(NotificationCenter.default.publisher(for: .openScamTriageAnalysis)) { _ in
            navigate(.analyze)
        }
        .sheet(isPresented: $model.showsCaptureSelection) {
            CaptureSelectionView(model: model)
        }
        .sheet(isPresented: $model.showsCallConfirmation) {
            CallConfirmationView(model: model)
        }
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Circle()
                    .fill(ScamTriagePalette.brand)
                    .frame(width: 11, height: 11)
                Text("Scam Triage")
                    .font(.system(size: 15, weight: .semibold))
            }
            .padding(.horizontal, 20)
            .padding(.top, 22)
            .padding(.bottom, 26)

            VStack(spacing: 4) {
                ForEach(AppDestination.allCases.filter { $0 != .settings }) { destination in
                    sidebarButton(destination)
                }
            }
            .padding(.horizontal, 10)

            Spacer()

            Divider()
                .padding(.horizontal, 18)
                .padding(.bottom, 8)

            sidebarButton(.settings)
                .padding(.horizontal, 10)

            VStack(alignment: .leading, spacing: 3) {
                Text("ON THIS MAC")
                    .font(.caption2.weight(.semibold))
                    .tracking(0.7)
                    .foregroundStyle(.tertiary)
                Text("Local processing · No cloud")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 20)
            .padding(.top, 18)
            .padding(.bottom, 18)
        }
        .background(ScamTriagePalette.sidebar)
    }

    private func sidebarButton(_ destination: AppDestination) -> some View {
        Button {
            withAnimation(.easeOut(duration: 0.14)) { selection = destination }
        } label: {
            HStack(spacing: 11) {
                Image(systemName: destination.icon)
                    .font(.system(size: 14, weight: .medium))
                    .frame(width: 19)
                    .foregroundStyle(selection == destination ? ScamTriagePalette.brand : .secondary)
                Text(destination.title)
                    .font(.callout.weight(selection == destination ? .semibold : .regular))
                Spacer()
            }
            .foregroundStyle(selection == destination ? .primary : .secondary)
            .padding(.horizontal, 11)
            .frame(height: 38)
            .background(
                selection == destination ? ScamTriagePalette.brand.opacity(0.09) : .clear,
                in: RoundedRectangle(cornerRadius: 8)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(destination.title)
    }

    private var globalHeader: some View {
        HStack(spacing: 14) {
            StatusPill(statusTitle, color: statusColor)
                .accessibilityIdentifier("statusIndicator")

            if model.monitoringSessionActive {
                Text(selectionSummary)
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
            }

            Spacer()

            Text("Offline")
                .font(.caption)
                .foregroundStyle(.tertiary)

            Divider().frame(height: 16)

            Menu {
                Picker("Explanation language", selection: $model.outputLanguage) {
                    ForEach(AppLanguage.allCases) { language in
                        Text(language.displayName).tag(language)
                    }
                }
            } label: {
                HStack(spacing: 5) {
                    Text(model.outputLanguage.displayName)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 8, weight: .semibold))
                }
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .accessibilityLabel("Language")
        }
        .padding(.horizontal, 24)
        .frame(height: 52)
        .background(ScamTriagePalette.canvas)
        .overlay(alignment: .bottom) { Divider() }
    }

    @ViewBuilder
    private var page: some View {
        switch selection {
        case .home: HomePage(model: model, navigate: navigate)
        case .protect: ProtectPage(model: model, selection: $selection)
        case .analyze: AnalyzePage(model: model)
        case .voice: VoicePage(model: model)
        case .privacy: PrivacyPage(model: model)
        case .settings: SettingsDashboardView(model: model)
        }
    }

    private var monitoringBar: some View {
        HStack(spacing: 10) {
            Circle()
                .fill(model.capturePaused ? ScamTriagePalette.warning : ScamTriagePalette.safe)
                .frame(width: 7, height: 7)
            Text(model.capturePaused ? "Protection paused" : "Protection active")
                .font(.caption.weight(.semibold))
            Text(model.capturePaused ? "Screen capture is stopped." : selectionSummary)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Spacer()
            if model.capturePaused {
                Button("Resume") { Task { await model.startWatching() } }
                    .buttonStyle(.borderless)
            } else {
                Button("Pause") { Task { await model.pause() } }
                    .buttonStyle(.borderless)
            }
            Button("Stop", role: .destructive) { Task { await model.stop() } }
                .buttonStyle(.borderless)
        }
        .padding(.horizontal, 24)
        .frame(height: 38)
        .background(ScamTriagePalette.quietFill)
        .overlay(alignment: .bottom) { Divider() }
        .accessibilityIdentifier("persistentWatchingIndicator")
    }

    private var audioBar: some View {
        HStack(spacing: 10) {
            Circle()
                .fill(model.audioPrivacyDiagnostics.microphoneActive ? ScamTriagePalette.danger : ScamTriagePalette.brand)
                .frame(width: 7, height: 7)
            Text(model.audioPrivacyDiagnostics.microphoneActive ? "Microphone active" : "Voice analysis active")
                .font(.caption.weight(.semibold))
            Text("Local · \(formatTime(model.audioPrivacyDiagnostics.durationSeconds))")
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
            Spacer()
            Button("Stop audio", role: .destructive) { model.stopAudioAnalysis() }
                .buttonStyle(.borderless)
                .accessibilityIdentifier("stopAudioAnalysisButton")
        }
        .padding(.horizontal, 24)
        .frame(height: 38)
        .background(ScamTriagePalette.quietFill)
        .overlay(alignment: .bottom) { Divider() }
        .accessibilityIdentifier("persistentAudioIndicator")
    }

    private func navigate(_ destination: AppDestination) {
        withAnimation(.easeOut(duration: 0.14)) { selection = destination }
    }

    private var statusTitle: String {
        switch model.status {
        case .stopped: "Stopped"
        case .requestingPermission: "Permission needed"
        case .watching: "Watching"
        case .paused: "Paused"
        case .loadingModel: "Loading local AI"
        case .processing: "Analyzing locally"
        case .warning: "Review result"
        case .error: "Action needed"
        }
    }

    private var statusColor: Color {
        switch model.status {
        case .watching: ScamTriagePalette.safe
        case .paused, .requestingPermission: ScamTriagePalette.warning
        case .loadingModel, .processing: ScamTriagePalette.brand
        case .warning, .error: ScamTriagePalette.danger
        case .stopped: ScamTriagePalette.uncertain
        }
    }

    private var selectionSummary: String {
        let names = model.captureSelection.applicationNames
            + model.captureSelection.windowTitles
            + model.captureSelection.displayNames
        return names.isEmpty ? "Selected content only" : names.joined(separator: ", ")
    }

    private func formatTime(_ seconds: Double) -> String {
        let total = max(0, Int(seconds.rounded(.down)))
        return String(format: "%02d:%02d", total / 60, total % 60)
    }
}

private struct PageContainer<Content: View>: View {
    let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        ScrollView {
            content
                .frame(maxWidth: 1050, alignment: .leading)
                .padding(.horizontal, 36)
                .padding(.vertical, 32)
                .frame(maxWidth: .infinity)
        }
        .scrollContentBackground(.hidden)
    }
}

private struct HomePage: View {
    @ObservedObject var model: AppModel
    let navigate: (AppDestination) -> Void

    var body: some View {
        PageContainer {
            VStack(alignment: .leading, spacing: 26) {
                PageHero(
                    "Scam Triage",
                    detail: protectionTitle,
                    artwork: .home,
                    eyebrow: protectionDialValue
                ) {
                    VStack(alignment: .leading, spacing: 14) {
                        protectionButton
                        Text("Selected content only  ·  Nothing saved")
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.65))
                    }
                }

                SurfaceCard(padding: 0) {
                    HStack(spacing: 0) {
                        actionRow("Paste text") { navigate(.analyze) }
                            .accessibilityIdentifier("homePasteTextAction")
                        Divider().frame(height: 34)
                        actionRow("Scan screen") { navigate(.protect) }
                        Divider().frame(height: 34)
                        actionRow("Voice message") { navigate(.voice) }
                            .accessibilityIdentifier("homeVoiceMessageAction")
                        Divider().frame(height: 34)
                        actionRow("Analyze call") {
                            navigate(.voice)
                            model.showAnalyzeCallConfirmation()
                        }
                        .accessibilityIdentifier("analyzeCallButton")
                    }
                }

                privacySummary

                if model.result != nil || model.preliminaryResult != nil || model.analysisNotice != nil {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Text("Latest check")
                                .font(.headline)
                            Spacer()
                            Button("Open in Analyze") { navigate(.analyze) }
                                .buttonStyle(.borderless)
                        }
                        AnalysisOutcomeView(model: model)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var protectionButton: some View {
        if !model.monitoringSessionActive || model.capturePaused {
            Button(model.capturePaused ? "Resume Protection" : "Start Protection") {
                Task { await model.startWatching() }
            }
            .buttonStyle(.borderedProminent)
            .tint(.white)
            .foregroundStyle(ScamTriagePalette.brand)
            .controlSize(.large)
            .disabled(!model.canStart)
            .accessibilityIdentifier("startWatchingButton")
        } else {
            HStack(spacing: 10) {
                Button("Pause") { Task { await model.pause() } }
                    .buttonStyle(.borderedProminent)
                    .tint(.white)
                    .foregroundStyle(ScamTriagePalette.brand)
                    .controlSize(.large)
                Button("Manage") { navigate(.protect) }
                    .controlSize(.large)
                    .buttonStyle(.bordered)
                    .tint(.white)
                    .foregroundStyle(.white)
            }
        }
    }

    private func actionRow(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Text(title)
                    .font(.callout.weight(.medium))
                    .foregroundStyle(.primary)
                Image(systemName: "chevron.right")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, minHeight: 60)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var privacySummary: some View {
        HStack(spacing: 0) {
            QuietMetric(label: "Network", value: "Offline")
            Divider().frame(height: 36).padding(.horizontal, 22)
            QuietMetric(label: "Analysis history", value: "Off")
            Divider().frame(height: 36).padding(.horizontal, 22)
            QuietMetric(label: "Content retention", value: "None")
        }
        .padding(.horizontal, 4)
    }

    private var protectionDialValue: String {
        if model.capturePaused { return "Paused" }
        return model.isWatchingActive ? "Active" : "Ready"
    }

    private var protectionTitle: String {
        if model.capturePaused { return "Protection is paused" }
        return model.isWatchingActive ? "Protection is active" : "Ready to protect your screen"
    }

    private var protectionDetail: String {
        if model.capturePaused { return "Resume when you want Scam Triage to continue checking selected content." }
        return model.isWatchingActive
            ? "Scam Triage is watching only what you selected and will notify you when suspicious content appears."
            : "Monitoring stays off until you choose what the app may watch."
    }
}

private enum ProtectTab: Hashable { case overview, selection }

private struct ProtectPage: View {
    @ObservedObject var model: AppModel
    @Binding var selection: AppDestination
    @State private var tab: ProtectTab = .overview

    var body: some View {
        PageContainer {
            VStack(alignment: .leading, spacing: 24) {
                PageHero(
                    "Protection",
                    detail: "Control exactly what Scam Triage watches.",
                    artwork: .protect
                )
                UnderlineTabPicker(selection: $tab, tabs: [
                    UnderlineTab(value: .overview, title: "Overview"),
                    UnderlineTab(value: .selection, title: "What to watch"),
                ])

                if tab == .overview { overview } else { selectionView }

                if model.showsPermissionScreen { PermissionView(model: model) }
                if let message = model.errorMessage { ErrorNotice(message: message) }
            }
        }
    }

    private var overview: some View {
        VStack(alignment: .leading, spacing: 22) {
            if showsNotificationBanner {
                notificationPermissionBanner
            }

            if let result = reviewableResult {
                reviewResultBanner(result)
            }

            SurfaceCard {
                HStack(spacing: 20) {
                    VStack(alignment: .leading, spacing: 5) {
                        StatusPill(stateTitle, color: stateColor)
                        Text(stateDetail)
                            .font(.callout)
                            .foregroundStyle(.secondary)
                        if model.isWatchingActive, let lastScan = model.lastScreenScanAt {
                            Text("Last scan \(Text(lastScan, style: .relative)) ago")
                                .font(.caption)
                                .foregroundStyle(.tertiary)
                                .accessibilityIdentifier("lastScreenScanLabel")
                        }
                    }
                    Spacer()
                    protectionControls
                }
            }

            VStack(alignment: .leading, spacing: 12) {
                Text("Currently selected")
                    .font(.headline)

                SurfaceCard(padding: 0) {
                    if selectedItems.isEmpty {
                        VStack(alignment: .leading, spacing: 5) {
                            Text("Nothing selected")
                                .font(.callout.weight(.medium))
                            Text("Choose applications, windows, or displays before starting protection.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .padding(20)
                    } else {
                        VStack(spacing: 0) {
                            ForEach(Array(selectedItems.enumerated()), id: \.offset) { item in
                                if item.offset > 0 { Divider() }
                                HStack {
                                    Text(item.element)
                                        .font(.callout.weight(.medium))
                                    Spacer()
                                    Text(model.isWatchingActive ? "Watching" : "Selected")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                .padding(.horizontal, 20)
                                .frame(height: 50)
                            }
                        }
                    }
                }
            }

            Text("Scam Triage compares screen changes at a low rate and reads only meaningful changed areas.")
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
    }

    private var showsNotificationBanner: Bool {
        model.monitoringSessionActive
            && (model.notificationPermissionState == .denied
                || model.lastNotificationDeliveryFailure != nil)
    }

    private var notificationPermissionBanner: some View {
        SurfaceCard {
            HStack(spacing: 16) {
                Image(systemName: "bell.slash.fill")
                    .font(.system(size: 21, weight: .semibold))
                    .foregroundStyle(ScamTriagePalette.danger)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Alerts are off")
                        .font(.callout.weight(.semibold))
                    Text(notificationBannerDetail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 16)
                Button("Open System Settings") { model.openNotificationSettings() }
                    .buttonStyle(.bordered)
                    .accessibilityIdentifier("openNotificationSettingsButton")
            }
        }
        .accessibilityIdentifier("notificationPermissionBanner")
    }

    private var notificationBannerDetail: String {
        if let failure = model.lastNotificationDeliveryFailure {
            return failure
        }
        return String(
            localized: "Enable notifications for Scam Triage in System Settings to be alerted when suspicious content is detected."
        )
    }

    private func reviewResultBanner(_ result: ScamAnalysisResult) -> some View {
        HStack(spacing: 22) {
            ZStack {
                Circle()
                    .fill(ScamTriagePalette.danger.opacity(0.12))
                    .frame(width: 58, height: 58)
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 25, weight: .semibold))
                    .foregroundStyle(ScamTriagePalette.danger)
            }
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 6) {
                Text(result.verdict.displayName)
                    .font(.system(size: 24, weight: .semibold))
                Text("Review this result")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 16)

            Button {
                withAnimation(.easeOut(duration: 0.14)) {
                    selection = .analyze
                }
            } label: {
                Label("Open in Analyze", systemImage: "arrow.right")
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .tint(ScamTriagePalette.danger)
            .accessibilityIdentifier("protectionReviewResultButton")
        }
        .padding(26)
        .frame(maxWidth: .infinity, minHeight: 126, alignment: .leading)
        .background(
            ScamTriagePalette.danger.opacity(0.055),
            in: RoundedRectangle(cornerRadius: 14)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 14)
                .stroke(ScamTriagePalette.danger.opacity(0.35), lineWidth: 1)
                .allowsHitTesting(false)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("protectionReviewResultBanner")
    }

    private var selectionView: some View {
        SurfaceCard(padding: 0) {
            VStack(spacing: 0) {
                ForEach(Array(CaptureMode.allCases.enumerated()), id: \.element.id) { item in
                    if item.offset > 0 { Divider().padding(.leading, 20) }
                    Button {
                        model.captureMode = item.element
                    } label: {
                        HStack(spacing: 14) {
                            Circle()
                                .stroke(model.captureMode == item.element ? ScamTriagePalette.brand : ScamTriagePalette.hairline, lineWidth: 1.5)
                                .background {
                                    if model.captureMode == item.element {
                                        Circle().fill(ScamTriagePalette.brand).padding(4)
                                    }
                                }
                                .frame(width: 16, height: 16)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(item.element.title)
                                    .font(.callout.weight(.medium))
                                Text(captureModeDetail(item.element))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                        }
                        .padding(.horizontal, 20)
                        .frame(minHeight: 62)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }

                Divider()

                HStack {
                    Text("macOS will ask you to confirm the selected content.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Choose Content") { Task { await model.startWatching() } }
                        .buttonStyle(.borderedProminent)
                        .tint(ScamTriagePalette.brand)
                }
                .padding(20)
            }
        }
    }

    @ViewBuilder
    private var protectionControls: some View {
        HStack(spacing: 8) {
            if !model.monitoringSessionActive || model.capturePaused {
                Button(model.capturePaused ? "Resume" : "Start") { Task { await model.startWatching() } }
                    .buttonStyle(.borderedProminent)
                    .tint(ScamTriagePalette.brand)
                    .disabled(!model.canStart)
                    .accessibilityIdentifier("startWatchingButton")
            } else {
                Menu("Pause") {
                    Button("Pause for Five Minutes") { Task { await model.pauseForFiveMinutes() } }
                    Button("Pause This Application") { model.pauseThisApplication() }
                        .disabled(!model.canPauseCurrentApplication)
                    Button("Pause This Website") { model.pauseThisWebsite() }
                        .disabled(!model.canPauseCurrentWebsite)
                    Divider()
                    Button("Pause Until Resumed") { Task { await model.pause() } }
                }
                Button("Stop", role: .destructive) { Task { await model.stop() } }
            }
        }
    }

    private var selectedItems: [String] {
        model.captureSelection.applicationNames
            + model.captureSelection.windowTitles
            + model.captureSelection.displayNames
    }

    private var reviewableResult: ScamAnalysisResult? {
        guard let result = model.result,
              result.verdict == .scam || result.verdict == .suspicious
        else { return nil }
        return result
    }

    private var stateColor: Color {
        if model.capturePaused { return ScamTriagePalette.warning }
        return model.isWatchingActive ? ScamTriagePalette.safe : ScamTriagePalette.uncertain
    }

    private var stateTitle: String {
        if model.capturePaused { return "Paused" }
        return model.isWatchingActive ? "Protection active" : "Protection off"
    }

    private var stateDetail: String {
        if model.capturePaused { return "No screen content is being captured." }
        return model.isWatchingActive ? "A visible indicator remains on while monitoring is active." : "Nothing on your screen is being captured."
    }

    private func captureModeDetail(_ mode: CaptureMode) -> String {
        switch mode {
        case .applications: "Recommended · limits exposure to selected apps"
        case .windows: "Watch one or more specific windows"
        case .display: "Watch a single display"
        case .multipleDisplays: "Watch selected displays with separate streams"
        }
    }
}

private enum AnalyzeMode: Hashable { case screen, paste, browser }

private struct AnalyzePage: View {
    @ObservedObject var model: AppModel
    @State private var mode: AnalyzeMode = .paste

    var body: some View {
        PageContainer {
            VStack(alignment: .leading, spacing: 24) {
                PageHero(
                    "Analyze",
                    detail: "Run a one-time check from the source you have.",
                    artwork: .analyze
                )
                UnderlineTabPicker(selection: $mode, tabs: [
                    UnderlineTab(value: .screen, title: "Screen"),
                    UnderlineTab(value: .paste, title: "Paste text"),
                    UnderlineTab(value: .browser, title: "Browser"),
                ])

                switch mode {
                case .screen: screenView
                case .paste: PasteAnalysisView(model: model)
                case .browser: browserView
                }

                if model.result != nil || model.preliminaryResult != nil || model.analysisNotice != nil {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Result").font(.headline)
                        AnalysisOutcomeView(model: model)
                    }
                }

                if let message = model.errorMessage { ErrorNotice(message: message) }
            }
        }
    }

    private var screenView: some View {
        SurfaceCard {
            VStack(alignment: .leading, spacing: 13) {
                Text("Choose visible screen content")
                    .font(.headline)
                Text("Select the application, window, or display containing the message. The captured frame stays in memory and is never saved.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Button("Choose Screen Content") { Task { await model.startWatching() } }
                    .buttonStyle(.borderedProminent)
                    .tint(ScamTriagePalette.brand)
                    .padding(.top, 3)
            }
        }
    }

    private var browserView: some View {
        SurfaceCard(padding: 0) {
            VStack(spacing: 0) {
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Browser connections")
                            .font(.headline)
                        Text("Only visible page text and link destinations are shared.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    StatusPill(
                        model.connectedBrowserExtensions.isEmpty ? "Not connected" : "Connected",
                        color: model.connectedBrowserExtensions.isEmpty ? ScamTriagePalette.uncertain : ScamTriagePalette.safe
                    )
                }
                .padding(20)

                Divider()
                browserRow("Safari", key: "safari")
                Divider().padding(.leading, 20)
                browserRow("Chrome / Chromium", key: "chrome")
            }
        }
    }

    private func browserRow(_ name: String, key: String) -> some View {
        HStack {
            Text(name).font(.callout.weight(.medium))
            Spacer()
            Text(browserConnected(key) ? "Connected" : "Waiting")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 20)
        .frame(height: 50)
    }

    private func browserConnected(_ key: String) -> Bool {
        model.connectedBrowserExtensions.contains { $0.localizedCaseInsensitiveContains(key) }
    }
}

private struct PasteAnalysisView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        SurfaceCard {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Message text")
                            .font(.headline)
                        Text("Paste an email, message, or social post.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Paste from Clipboard") {
                        model.useClipboardText(NSPasteboard.general.string(forType: .string))
                    }
                    .buttonStyle(.borderless)
                    .accessibilityIdentifier("pasteTextButton")
                }

                ZStack(alignment: .topLeading) {
                    TextEditor(text: $model.pasteText)
                        .font(.body)
                        .scrollContentBackground(.hidden)
                        .padding(10)
                        .frame(minHeight: 190)
                        .background(ScamTriagePalette.elevatedCard)
                        .overlay { Rectangle().stroke(ScamTriagePalette.hairline.opacity(0.7), lineWidth: 0.5) }
                        .accessibilityLabel("Text to analyze")
                    if model.pasteText.isEmpty {
                        Text("Paste the message here…")
                            .foregroundStyle(.tertiary)
                            .padding(.horizontal, 15)
                            .padding(.vertical, 17)
                            .allowsHitTesting(false)
                    }
                }

                HStack {
                    Text("Kept in memory · Never written to logs")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                    Spacer()
                    Button {
                        Task { await model.analyzePastedText() }
                    } label: {
                        if model.status == .processing || model.status == .loadingModel {
                            HStack(spacing: 7) {
                                ProgressView().controlSize(.small)
                                Text("Analyzing…")
                            }
                        } else {
                            Text("Analyze")
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(ScamTriagePalette.brand)
                    .disabled(!model.canAnalyzePaste)
                    .accessibilityIdentifier("analyzePasteButton")
                }
            }
        }
    }
}

private enum VoiceMode: Hashable { case importRecording, analyzeCall }

private struct VoicePage: View {
    @ObservedObject var model: AppModel
    @State private var mode: VoiceMode = .importRecording

    var body: some View {
        PageContainer {
            VStack(alignment: .leading, spacing: 24) {
                PageHero(
                    "Voice",
                    detail: "Review a recording or a user-started speakerphone call.",
                    artwork: .voice
                )
                UnderlineTabPicker(selection: $mode, tabs: [
                    UnderlineTab(value: .importRecording, title: "Import recording"),
                    UnderlineTab(value: .analyzeCall, title: "Analyze a call"),
                ])

                if mode == .importRecording {
                    ImportedAudioView(model: model)
                } else {
                    CallAnalysisView(model: model)
                }
            }
        }
    }
}

private struct CallAnalysisView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            content
            if !model.isMicrophoneActive, let result = model.lastCallAnalysisResult {
                previousResultCard(result)
            }
        }
    }

    private func previousResultCard(_ result: ScamAnalysisResult) -> some View {
        SurfaceCard {
            VStack(alignment: .leading, spacing: 12) {
                Text("LAST CALL ANALYSIS")
                    .font(.caption2.weight(.semibold))
                    .tracking(0.7)
                    .foregroundStyle(.tertiary)
                Text("From the session you stopped. The transcript and audio were cleared.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                ResultCardView(result: result, language: model.outputLanguage) {
                    model.clearLastCallAnalysis()
                }
            }
        }
        .accessibilityIdentifier("previousCallAnalysisCard")
    }

    @ViewBuilder
    private var content: some View {
        if model.isMicrophoneActive {
            SurfaceCard {
                VStack(alignment: .leading, spacing: 20) {
                    HStack {
                        StatusPill(
                            model.microphoneState == .starting
                                ? "Starting microphone"
                                : "Microphone active",
                            color: model.microphoneState == .starting
                                ? ScamTriagePalette.warning
                                : ScamTriagePalette.danger
                        )
                            .accessibilityIdentifier("microphoneActiveIndicator")
                        Spacer()
                        if model.microphoneState == .starting {
                            ProgressView()
                                .controlSize(.small)
                        } else {
                            Text(formatTime(model.microphoneElapsedSeconds))
                                .font(.callout.monospacedDigit().weight(.medium))
                                .accessibilityIdentifier("microphoneElapsedTime")
                        }
                        Button("Stop", role: .destructive) { model.stopMicrophoneAnalysis() }
                            .accessibilityIdentifier("stopCallAnalysisButton")
                    }

                    Divider()

                    HStack(alignment: .top, spacing: 34) {
                        VStack(alignment: .leading, spacing: 5) {
                            Text("RISK STATE")
                                .font(.caption2.weight(.semibold))
                                .tracking(0.7)
                                .foregroundStyle(.tertiary)
                            Text(model.microphoneRiskState)
                                .font(.headline)
                            Text(model.microphoneTranscriptionState)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .frame(width: 210, alignment: .leading)

                        VStack(alignment: .leading, spacing: 8) {
                            Text("LIVE TRANSCRIPT")
                                .font(.caption2.weight(.semibold))
                                .tracking(0.7)
                                .foregroundStyle(.tertiary)
                            if model.microphoneTranscript.isEmpty {
                                Text("Listening for speech…")
                                    .foregroundStyle(.tertiary)
                            } else {
                                Text(model.microphoneTranscript.map(\.text).joined(separator: " "))
                                    .textSelection(.enabled)
                                    .accessibilityIdentifier("partialMicrophoneTranscript")
                            }
                        }
                        .frame(maxWidth: .infinity, minHeight: 120, alignment: .topLeading)
                    }

                    if let result = model.microphoneAnalysisResult {
                        ResultCardView(result: result, language: model.outputLanguage) {
                            model.stopMicrophoneAnalysis()
                        }
                    }
                }
            }
        } else if model.microphoneState == .failed {
            SurfaceCard {
                VStack(alignment: .leading, spacing: 15) {
                    StatusPill("Call analysis stopped", color: ScamTriagePalette.danger)
                    Text(model.audioErrorMessage ?? "Microphone analysis could not start.")
                        .font(.callout)
                        .foregroundStyle(ScamTriagePalette.danger)
                        .accessibilityIdentifier("microphoneAnalysisError")
                    Text("No audio or transcript was retained.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    if model.microphoneLastError == .permissionDenied {
                        Text("Microphone access is denied for Scam Triage. Allow it in System Settings, then try again.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        HStack(spacing: 10) {
                            Button("Open System Settings") { model.openMicrophoneSettings() }
                                .buttonStyle(.bordered)
                                .accessibilityIdentifier("openMicrophoneSettingsButton")
                            Button("Try Again") { model.showAnalyzeCallConfirmation() }
                                .buttonStyle(.borderedProminent)
                                .tint(ScamTriagePalette.brand)
                                .accessibilityIdentifier("retryCallAnalysisButton")
                        }
                    } else {
                        Button("Try Again") { model.showAnalyzeCallConfirmation() }
                            .buttonStyle(.borderedProminent)
                            .tint(ScamTriagePalette.brand)
                            .accessibilityIdentifier("retryCallAnalysisButton")
                    }
                }
            }
        } else {
            SurfaceCard {
                VStack(alignment: .leading, spacing: 15) {
                    Text("Analyze a speakerphone call")
                        .font(.headline)
                    Text("Place your phone near this Mac. The microphone starts only after you confirm and remains visible for the entire session.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    VStack(alignment: .leading, spacing: 7) {
                        plainCheck("Audio stays on this Mac")
                        plainCheck("Audio is not saved")
                        plainCheck("You can stop at any time")
                    }
                    Text("Scam Triage detects suspicious language. It cannot verify the caller’s identity.")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                    Button("Start Call Analysis") { model.showAnalyzeCallConfirmation() }
                        .buttonStyle(.borderedProminent)
                        .tint(ScamTriagePalette.brand)
                        .disabled(!model.canStartMicrophoneAnalysis || model.isAudioBusy)
                        .accessibilityIdentifier("analyzeCallButton")
                }
            }
        }
    }

    private func plainCheck(_ text: String) -> some View {
        HStack(spacing: 8) {
            Text("✓").foregroundStyle(ScamTriagePalette.safe)
            Text(text).font(.callout)
        }
    }

    private func formatTime(_ seconds: Double) -> String {
        let total = max(0, Int(seconds.rounded(.down)))
        return String(format: "%02d:%02d", total / 60, total % 60)
    }
}

private enum PrivacyTab: Hashable { case overview, exclusions }

private struct PrivacyPage: View {
    @ObservedObject var model: AppModel
    @State private var tab: PrivacyTab = .overview
    @State private var newExclusion = ""

    var body: some View {
        PageContainer {
            VStack(alignment: .leading, spacing: 24) {
                PageHero(
                    "Privacy",
                    detail: "See what is active and what the app retains.",
                    artwork: .privacy
                )
                UnderlineTabPicker(selection: $tab, tabs: [
                    UnderlineTab(value: .overview, title: "Overview"),
                    UnderlineTab(value: .exclusions, title: "Exclusions"),
                ])

                if tab == .overview { overview } else { exclusions }
            }
        }
    }

    private var overview: some View {
        VStack(alignment: .leading, spacing: 24) {
            HStack(spacing: 0) {
                QuietMetric(label: "Screen", value: model.monitoringSessionActive ? "In use" : "Off", color: model.monitoringSessionActive ? ScamTriagePalette.safe : .primary)
                Divider().frame(height: 42).padding(.horizontal, 24)
                QuietMetric(label: "Microphone", value: model.isMicrophoneActive ? "Active" : "Off", color: model.isMicrophoneActive ? ScamTriagePalette.danger : .primary)
                Divider().frame(height: 42).padding(.horizontal, 24)
                QuietMetric(label: "Retention", value: model.retentionState == .cleared ? "None" : "Memory only")
                Divider().frame(height: 42).padding(.horizontal, 24)
                QuietMetric(label: "Local AI", value: "Ready")
            }
            .padding(.horizontal, 4)

            SurfaceCard(padding: 0) {
                VStack(spacing: 0) {
                    privacyRow("Screenshots", value: "Never saved")
                    Divider().padding(.leading, 20)
                    privacyRow("OCR and transcripts", value: "Cleared with the session")
                    Divider().padding(.leading, 20)
                    privacyRow("Analysis history", value: "Off")
                    Divider().padding(.leading, 20)
                    privacyRow("Network", value: "No cloud fallback")
                    Divider().padding(.leading, 20)
                    privacyRow("Browser connections", value: model.connectedBrowserExtensions.isEmpty ? "None" : "Connected")
                }
            }

            Text("Scam Triage itself, Keychain Access, and common password managers are excluded by default.")
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
    }

    private var exclusions: some View {
        SurfaceCard(padding: 0) {
            VStack(spacing: 0) {
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Application exclusions").font(.headline)
                        Text("Excluded applications are never captured.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    TextField("Bundle identifier", text: $newExclusion)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 220)
                    Button("Add") {
                        model.addDeniedApplication(newExclusion)
                        newExclusion = ""
                    }
                    .disabled(newExclusion.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                .padding(20)

                Divider()

                ForEach(Array(model.applicationDenylist.sorted().enumerated()), id: \.element) { item in
                    if item.offset > 0 { Divider().padding(.leading, 20) }
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(model.applicationDisplayName(item.element))
                                .font(.callout.weight(.medium))
                            Text(item.element)
                                .font(.caption.monospaced())
                                .foregroundStyle(.tertiary)
                        }
                        Spacer()
                        if model.isMandatoryDeniedApplication(item.element) {
                            Text("Default")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        } else {
                            Button("Remove", role: .destructive) {
                                model.removeDeniedApplication(item.element)
                            }
                            .buttonStyle(.borderless)
                        }
                    }
                    .padding(.horizontal, 20)
                    .frame(minHeight: 54)
                }
            }
        }
    }

    private func privacyRow(_ label: String, value: String) -> some View {
        HStack {
            Text(label).font(.callout.weight(.medium))
            Spacer()
            Text(value).font(.caption).foregroundStyle(.secondary)
        }
        .padding(.horizontal, 20)
        .frame(height: 50)
    }
}

struct CallConfirmationView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Analyze a Call")
                .font(.title2.weight(.semibold))
            Text("Your microphone remains off until you start.")
                .foregroundStyle(.secondary)

            Divider()

            VStack(alignment: .leading, spacing: 8) {
                confirmationLine("Audio stays on this Mac")
                confirmationLine("Audio is not saved")
                confirmationLine("Stop is always available")
            }

            Text("Place your phone on speaker near this Mac. Scam Triage detects suspicious language; it cannot verify the caller’s identity.")
                .font(.callout)
            Text("Recording and consent expectations may apply.")
                .font(.caption)
                .foregroundStyle(.tertiary)

            HStack {
                Spacer()
                Button("Cancel") { model.cancelMicrophoneConfirmation() }
                Button("Start Analysis") { Task { await model.startMicrophoneAnalysis() } }
                    .buttonStyle(.borderedProminent)
                    .tint(ScamTriagePalette.brand)
                    .accessibilityIdentifier("startCallAnalysisButton")
            }
        }
        .padding(26)
        .frame(width: 470)
    }

    private func confirmationLine(_ text: String) -> some View {
        HStack(spacing: 9) {
            Text("✓").foregroundStyle(ScamTriagePalette.safe)
            Text(text)
        }
        .font(.callout)
    }
}

private struct AnalysisOutcomeView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        if let preliminary = model.preliminaryResult {
            PreliminaryResultCardView(analysis: preliminary, language: model.outputLanguage)
        } else if let result = model.result {
            ResultCardView(result: result, language: model.outputLanguage, onDismiss: model.dismissResult)
        } else if let notice = model.analysisNotice {
            SurfaceCard {
                HStack(alignment: .top, spacing: 16) {
                    Rectangle()
                        .fill(ScamTriagePalette.safe)
                        .frame(width: 3)
                    VStack(alignment: .leading, spacing: 5) {
                        Text(notice.title(for: model.outputLanguage))
                            .font(.headline)
                        Text(notice.detail(for: model.outputLanguage))
                            .font(.callout)
                            .foregroundStyle(.secondary)
                        if !notice.matchedCategories.isEmpty {
                            Text("Signals checked: \(notice.matchedCategories.joined(separator: ", "))")
                                .font(.caption)
                                .foregroundStyle(.tertiary)
                        }
                    }
                }
            }
            .accessibilityIdentifier("analysisNotice")
        }
    }
}

private struct ErrorNotice: View {
    let message: String

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Rectangle()
                .fill(ScamTriagePalette.danger)
                .frame(width: 3)
            Text(message)
                .font(.callout)
                .foregroundStyle(.primary)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(ScamTriagePalette.card, in: RoundedRectangle(cornerRadius: 10))
    }
}
