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

    var title: LocalizedStringResource {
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
        case .home: "house.fill"
        case .protect: "shield.lefthalf.filled"
        case .analyze: "viewfinder"
        case .voice: "waveform"
        case .privacy: "lock.shield.fill"
        case .settings: "gearshape.fill"
        }
    }
}

struct ContentView: View {
    @ObservedObject var model: AppModel
    @State private var selection: AppDestination? = .home

    var body: some View {
        NavigationSplitView {
            sidebar
                .navigationSplitViewColumnWidth(min: 202, ideal: 224, max: 260)
        } detail: {
            VStack(spacing: 0) {
                globalHeader
                if model.monitoringSessionActive {
                    monitoringBanner
                }
                if model.isAudioSessionActive {
                    audioActivityBanner
                }
                page
            }
            .background(ScamTriagePalette.canvas)
        }
        .navigationSplitViewStyle(.balanced)
        .frame(minWidth: 980, minHeight: 680)
        .task { await model.prewarmLocalInference() }
        .sheet(isPresented: $model.showsCaptureSelection) {
            CaptureSelectionView(model: model)
        }
        .sheet(isPresented: $model.showsCallConfirmation) {
            CallConfirmationView(model: model)
        }
    }

    private var sidebar: some View {
        VStack(spacing: 0) {
            HStack(spacing: 11) {
                Image(systemName: "checkmark.shield.fill")
                    .font(.system(size: 23, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 38, height: 38)
                    .background(ScamTriagePalette.brand.gradient, in: RoundedRectangle(cornerRadius: 11))
                VStack(alignment: .leading, spacing: 1) {
                    Text("Scam Triage")
                        .font(.headline)
                    Text("On-device safety")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }
            .padding(.horizontal, 16)
            .padding(.top, 18)
            .padding(.bottom, 16)

            List(selection: $selection) {
                Section {
                    ForEach(AppDestination.allCases.filter { $0 != .settings }) { destination in
                        NavigationLink(value: destination) {
                            Label(destination.title, systemImage: destination.icon)
                                .font(.callout.weight(.medium))
                                .padding(.vertical, 5)
                        }
                    }
                }

                Section {
                    NavigationLink(value: AppDestination.settings) {
                        Label(AppDestination.settings.title, systemImage: AppDestination.settings.icon)
                            .font(.callout.weight(.medium))
                            .padding(.vertical, 5)
                    }
                }
            }
            .listStyle(.sidebar)

            VStack(alignment: .leading, spacing: 9) {
                Label("Local AI ready", systemImage: "cpu.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(ScamTriagePalette.safe)
                Text("OpenVINO • No cloud\nNothing saved by default")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineSpacing(2)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(ScamTriagePalette.safe.opacity(0.07), in: RoundedRectangle(cornerRadius: 12))
            .padding(12)
        }
        .background(ScamTriagePalette.sidebar)
    }

    private var globalHeader: some View {
        HStack(spacing: 14) {
            StatusPill(
                statusTitle,
                color: statusColor,
                systemImage: model.isWatchingActive ? "eye.fill" : nil
            )
            .accessibilityIdentifier("statusIndicator")

            if model.monitoringSessionActive {
                Text(selectionSummary)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer()

            Menu {
                Picker("Explanation language", selection: $model.outputLanguage) {
                    ForEach(AppLanguage.allCases) { language in
                        Text(language.displayName).tag(language)
                    }
                }
            } label: {
                Label(model.outputLanguage.displayName, systemImage: "globe")
                    .font(.callout.weight(.medium))
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .accessibilityLabel("Language")

            Text("Offline")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(.secondary.opacity(0.08), in: Capsule())
        }
        .padding(.horizontal, 24)
        .frame(height: 58)
        .background(ScamTriagePalette.canvas)
        .overlay(alignment: .bottom) { Divider() }
    }

    @ViewBuilder
    private var page: some View {
        switch selection ?? .home {
        case .home:
            HomePage(model: model, navigate: navigate)
        case .protect:
            ProtectPage(model: model)
        case .analyze:
            AnalyzePage(model: model)
        case .voice:
            VoicePage(model: model)
        case .privacy:
            PrivacyPage(model: model)
        case .settings:
            SettingsDashboardView(model: model)
        }
    }

    private var monitoringBanner: some View {
        HStack(spacing: 10) {
            Image(systemName: model.capturePaused ? "pause.circle.fill" : "eye.circle.fill")
                .font(.title3)
            VStack(alignment: .leading, spacing: 1) {
                Text(model.capturePaused ? "Protection paused" : "Screen protection is active")
                    .font(.callout.weight(.semibold))
                Text(model.capturePaused ? "No screen content is being captured." : selectionSummary)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if model.capturePaused {
                Button("Resume") { Task { await model.startWatching() } }
            } else {
                Button("Pause") { Task { await model.pause() } }
            }
            Button("Stop", role: .destructive) { Task { await model.stop() } }
        }
        .padding(.horizontal, 24)
        .frame(height: 50)
        .background((model.capturePaused ? ScamTriagePalette.warning : ScamTriagePalette.safe).opacity(0.09))
        .overlay(alignment: .bottom) { Divider() }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("persistentWatchingIndicator")
    }

    private var audioActivityBanner: some View {
        HStack(spacing: 10) {
            Circle()
                .fill(model.audioPrivacyDiagnostics.microphoneActive ? ScamTriagePalette.danger : ScamTriagePalette.brand)
                .frame(width: 9, height: 9)
            VStack(alignment: .leading, spacing: 1) {
                Text(model.audioPrivacyDiagnostics.microphoneActive ? "Microphone active" : "Voice analysis active")
                    .font(.callout.weight(.semibold))
                Text("Processed locally • \(formatTime(model.audioPrivacyDiagnostics.durationSeconds))")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button("Stop audio", role: .destructive) { model.stopAudioAnalysis() }
                .accessibilityIdentifier("stopAudioAnalysisButton")
        }
        .padding(.horizontal, 24)
        .frame(height: 50)
        .background(ScamTriagePalette.danger.opacity(0.08))
        .overlay(alignment: .bottom) { Divider() }
        .accessibilityIdentifier("persistentAudioIndicator")
    }

    private func navigate(_ destination: AppDestination) {
        withAnimation(.easeInOut(duration: 0.18)) { selection = destination }
    }

    private var statusTitle: String {
        switch model.status {
        case .stopped: "Stopped"
        case .requestingPermission: "Permission needed"
        case .watching: "Watching"
        case .paused: "Paused"
        case .loadingModel: "Loading local AI"
        case .processing: "Analyzing locally"
        case .warning: "Review this result"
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
        return names.isEmpty ? "Selected content is monitored locally" : names.joined(separator: ", ")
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
                .frame(maxWidth: 980, alignment: .leading)
                .padding(.horizontal, 32)
                .padding(.vertical, 30)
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
            VStack(alignment: .leading, spacing: 24) {
                PageHeading(
                    greeting,
                    detail: "Check messages, webpages, voice notes, and calls without sending private content off your Mac.",
                    eyebrow: "Private protection"
                )

                protectionHero

                Text("Check something now")
                    .font(.title3.weight(.semibold))

                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 14) {
                    FeatureActionCard(
                        title: "Scan screen",
                        detail: "Choose an app, window, or display to watch.",
                        systemImage: "viewfinder",
                        tint: ScamTriagePalette.brand
                    ) { navigate(.protect) }
                    .accessibilityIdentifier("startWatchingButton")

                    FeatureActionCard(
                        title: "Paste text",
                        detail: "Check a message you copied from anywhere.",
                        systemImage: "doc.on.clipboard.fill",
                        tint: ScamTriagePalette.safe
                    ) { navigate(.analyze) }
                    .accessibilityIdentifier("homePasteTextAction")

                    FeatureActionCard(
                        title: "Voice message",
                        detail: "Import a recording for local transcription.",
                        systemImage: "waveform.badge.plus",
                        tint: ScamTriagePalette.warning
                    ) { navigate(.voice) }
                    .accessibilityIdentifier("homeVoiceMessageAction")
                }

                HStack(alignment: .top, spacing: 14) {
                    SurfaceCard {
                        VStack(alignment: .leading, spacing: 14) {
                            HStack {
                                Label("Analyze a call", systemImage: "phone.badge.waveform")
                                    .font(.headline)
                                Spacer()
                                StatusPill("User-started", color: ScamTriagePalette.brand)
                            }
                            Text("Put your phone on speaker. The microphone starts only after you confirm and stops immediately when you ask.")
                                .font(.callout)
                                .foregroundStyle(.secondary)
                            Button("Analyze a Call") {
                                navigate(.voice)
                                model.showAnalyzeCallConfirmation()
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(ScamTriagePalette.brand)
                            .accessibilityIdentifier("analyzeCallButton")
                        }
                    }

                    localPromise
                }

                if model.result != nil || model.preliminaryResult != nil || model.analysisNotice != nil {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Text("Latest check")
                                .font(.title3.weight(.semibold))
                            Spacer()
                            Button("Open in Analyze") { navigate(.analyze) }
                        }
                        AnalysisOutcomeView(model: model)
                    }
                }
            }
        }
    }

    private var protectionHero: some View {
        SurfaceCard(padding: 24) {
            HStack(spacing: 24) {
                ZStack {
                    Circle()
                        .fill(protectionColor.opacity(0.1))
                        .frame(width: 84, height: 84)
                    Image(systemName: protectionIcon)
                        .font(.system(size: 38, weight: .medium))
                        .foregroundStyle(protectionColor)
                }

                VStack(alignment: .leading, spacing: 7) {
                    Text(protectionTitle)
                        .font(.system(size: 22, weight: .bold, design: .rounded))
                    Text(protectionDetail)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                    Label("Screens and text stay in memory", systemImage: "lock.fill")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(ScamTriagePalette.safe)
                }

                Spacer()

                VStack(alignment: .trailing, spacing: 9) {
                    if !model.monitoringSessionActive || model.capturePaused {
                        Button(model.capturePaused ? "Resume Protection" : "Start Protection") {
                            Task { await model.startWatching() }
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)
                        .tint(ScamTriagePalette.brand)
                        .disabled(!model.canStart)
                        .accessibilityIdentifier("startWatchingButton")
                    } else {
                        Button("Pause Protection") { Task { await model.pause() } }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.large)
                            .tint(ScamTriagePalette.warning)
                        Button("Manage protection") { navigate(.protect) }
                            .buttonStyle(.link)
                    }
                }
            }
        }
    }

    private var localPromise: some View {
        SurfaceCard {
            VStack(alignment: .leading, spacing: 14) {
                Label("Private by design", systemImage: "hand.raised.fill")
                    .font(.headline)
                InformationRow(icon: "wifi.slash", title: "Works offline", detail: "No internet connection required", tint: ScamTriagePalette.safe)
                InformationRow(icon: "externaldrive.fill", title: "Nothing retained", detail: "Content clears when sessions end", tint: ScamTriagePalette.safe)
                InformationRow(icon: "cpu.fill", title: "Local AI", detail: "Vision and OpenVINO on this Mac", tint: ScamTriagePalette.safe)
            }
        }
        .frame(maxWidth: 380)
    }

    private var greeting: String {
        let hour = Calendar.current.component(.hour, from: Date())
        if hour < 12 { return "Good morning" }
        if hour < 18 { return "Good afternoon" }
        return "Good evening"
    }

    private var protectionColor: Color {
        if model.capturePaused { return ScamTriagePalette.warning }
        return model.isWatchingActive ? ScamTriagePalette.safe : ScamTriagePalette.brand
    }

    private var protectionIcon: String {
        if model.capturePaused { return "pause.shield.fill" }
        return model.isWatchingActive ? "checkmark.shield.fill" : "shield.fill"
    }

    private var protectionTitle: String {
        if model.capturePaused { return "Protection is paused" }
        return model.isWatchingActive ? "Protection is active" : "Ready when you are"
    }

    private var protectionDetail: String {
        if model.capturePaused { return "Resume whenever you want Scam Triage to continue checking selected content." }
        return model.isWatchingActive
            ? "Scam Triage is checking only the apps, windows, or displays you selected."
            : "Monitoring is off by default. You decide exactly what Scam Triage may watch."
    }
}

private struct ProtectPage: View {
    @ObservedObject var model: AppModel

    var body: some View {
        PageContainer {
            VStack(alignment: .leading, spacing: 24) {
                PageHeading("Protection", detail: "Choose the smallest useful area to monitor. You can pause or stop instantly.", eyebrow: "Screen monitoring")

                SurfaceCard(padding: 24) {
                    HStack(spacing: 18) {
                        Image(systemName: stateIcon)
                            .font(.system(size: 30, weight: .semibold))
                            .foregroundStyle(stateColor)
                            .frame(width: 58, height: 58)
                            .background(stateColor.opacity(0.1), in: RoundedRectangle(cornerRadius: 15))
                        VStack(alignment: .leading, spacing: 4) {
                            Text(stateTitle)
                                .font(.title3.weight(.bold))
                            Text(stateDetail)
                                .font(.callout)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        controls
                    }
                }

                if model.showsPermissionScreen {
                    PermissionView(model: model)
                }

                HStack(alignment: .top, spacing: 14) {
                    SurfaceCard {
                        VStack(alignment: .leading, spacing: 16) {
                            HStack {
                                Label("Currently watching", systemImage: "eye.fill")
                                    .font(.headline)
                                Spacer()
                                if model.isWatchingActive {
                                    StatusPill("Live", color: ScamTriagePalette.safe)
                                }
                            }
                            if selectedItems.isEmpty {
                                ContentUnavailableView(
                                    "Nothing selected",
                                    systemImage: "rectangle.dashed",
                                    description: Text("Start protection to choose applications, windows, or displays.")
                                )
                                .frame(minHeight: 145)
                            } else {
                                VStack(spacing: 12) {
                                    ForEach(selectedItems, id: \.self) { item in
                                        InformationRow(icon: "checkmark.circle.fill", title: item, detail: "Watching locally", tint: ScamTriagePalette.safe)
                                    }
                                }
                            }

                            Button {
                                Task { await model.startWatching() }
                            } label: {
                                Label("Choose Apps or Displays", systemImage: "plus")
                            }
                            .disabled(model.monitoringSessionActive && !model.capturePaused)
                        }
                    }

                    SurfaceCard {
                        VStack(alignment: .leading, spacing: 16) {
                            Label("Recommended mode", systemImage: "sparkles")
                                .font(.headline)
                            Text("Selected applications")
                                .font(.title3.weight(.semibold))
                            Text("This limits exposure to only the places where you receive messages, such as Mail or Messages.")
                                .font(.callout)
                                .foregroundStyle(.secondary)
                            Divider()
                            InformationRow(icon: "cursorarrow.motionlines", title: "Low-rate comparison", detail: "Only meaningful changes are checked")
                            InformationRow(icon: "text.viewfinder", title: "Changed-region OCR", detail: "Vision reads changed areas only")
                            InformationRow(icon: "eye.slash.fill", title: "Sensitive apps excluded", detail: "Password managers stay out by default")
                        }
                    }
                    .frame(maxWidth: 420)
                }

                if let message = model.errorMessage {
                    ErrorNotice(message: message)
                }
            }
        }
    }

    @ViewBuilder
    private var controls: some View {
        HStack(spacing: 8) {
            if !model.monitoringSessionActive || model.capturePaused {
                Button(model.capturePaused ? "Resume" : "Start") {
                    Task { await model.startWatching() }
                }
                .buttonStyle(.borderedProminent)
                .tint(ScamTriagePalette.brand)
                .disabled(!model.canStart)
                .accessibilityIdentifier("startWatchingButton")
            } else {
                Menu {
                    Button("Pause for Five Minutes") { Task { await model.pauseForFiveMinutes() } }
                    Button("Pause This Application") { model.pauseThisApplication() }
                        .disabled(!model.canPauseCurrentApplication)
                    Button("Pause This Website") { model.pauseThisWebsite() }
                        .disabled(!model.canPauseCurrentWebsite)
                    Divider()
                    Button("Pause Until Resumed") { Task { await model.pause() } }
                } label: {
                    Label("Pause", systemImage: "pause.fill")
                }
                Button("Stop", role: .destructive) { Task { await model.stop() } }
                    .disabled(!model.canStop)
            }
        }
        .controlSize(.large)
    }

    private var selectedItems: [String] {
        model.captureSelection.applicationNames
            + model.captureSelection.windowTitles
            + model.captureSelection.displayNames
    }

    private var stateColor: Color {
        if model.capturePaused { return ScamTriagePalette.warning }
        return model.isWatchingActive ? ScamTriagePalette.safe : ScamTriagePalette.uncertain
    }

    private var stateIcon: String {
        if model.capturePaused { return "pause.shield.fill" }
        return model.isWatchingActive ? "checkmark.shield.fill" : "shield"
    }

    private var stateTitle: String {
        if model.capturePaused { return "Watching paused" }
        return model.isWatchingActive ? "Watching selected content" : "Protection is off"
    }

    private var stateDetail: String {
        if model.capturePaused { return "Screen capture and browser analysis are paused." }
        return model.isWatchingActive ? "A visible indicator stays on while monitoring is active." : "Nothing on your screen is being captured."
    }
}

private enum AnalyzeMode: String, CaseIterable, Identifiable {
    case screen = "Screen region"
    case paste = "Paste"
    case browser = "Browser"
    var id: String { rawValue }
}

private struct AnalyzePage: View {
    @ObservedObject var model: AppModel
    @State private var mode: AnalyzeMode = .paste

    var body: some View {
        PageContainer {
            VStack(alignment: .leading, spacing: 24) {
                PageHeading("Analyze something", detail: "Choose the source you have. Every path stays on this Mac.", eyebrow: "One-time check")

                Picker("Analysis source", selection: $mode) {
                    ForEach(AnalyzeMode.allCases) { mode in Text(mode.rawValue).tag(mode) }
                }
                .pickerStyle(.segmented)
                .frame(maxWidth: 520)

                switch mode {
                case .screen: screenCard
                case .paste: PasteAnalysisCard(model: model)
                case .browser: browserCard
                }

                if model.result != nil || model.preliminaryResult != nil || model.analysisNotice != nil {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Result")
                            .font(.title3.weight(.semibold))
                        AnalysisOutcomeView(model: model)
                    }
                }

                if let message = model.errorMessage {
                    ErrorNotice(message: message)
                }
            }
        }
    }

    private var screenCard: some View {
        SurfaceCard(padding: 24) {
            HStack(alignment: .top, spacing: 22) {
                Image(systemName: "viewfinder")
                    .font(.system(size: 34, weight: .medium))
                    .foregroundStyle(ScamTriagePalette.brand)
                    .frame(width: 68, height: 68)
                    .background(ScamTriagePalette.brand.opacity(0.1), in: RoundedRectangle(cornerRadius: 16))
                VStack(alignment: .leading, spacing: 9) {
                    Text("Scan visible screen content")
                        .font(.title3.weight(.semibold))
                    Text("Use the macOS content picker to select the window, application, or display containing the message you want to check.")
                        .foregroundStyle(.secondary)
                    Label("The captured frame is processed in memory and never saved.", systemImage: "lock.fill")
                        .font(.caption)
                        .foregroundStyle(ScamTriagePalette.safe)
                    Button("Choose Screen Content") {
                        Task { await model.startWatching() }
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(ScamTriagePalette.brand)
                    .controlSize(.large)
                    .padding(.top, 5)
                }
            }
        }
    }

    private var browserCard: some View {
        SurfaceCard(padding: 24) {
            VStack(alignment: .leading, spacing: 18) {
                HStack {
                    VStack(alignment: .leading, spacing: 5) {
                        Text("Browser analysis")
                            .font(.title3.weight(.semibold))
                        Text("The extension sends only visible page text and link destinations to this app.")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    StatusPill(model.connectedBrowserExtensions.isEmpty ? "Not connected" : "Connected", color: model.connectedBrowserExtensions.isEmpty ? ScamTriagePalette.uncertain : ScamTriagePalette.safe)
                }

                Divider()
                InformationRow(icon: "safari.fill", title: "Safari", detail: "Native extension", trailing: browserStatus("safari"))
                InformationRow(icon: "globe", title: "Chrome / Chromium", detail: "Manifest V3 extension", trailing: browserStatus("chrome"))
                Label("Full explanations always open in Scam Triage, not on top of the webpage.", systemImage: "info.circle")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func browserStatus(_ browser: String) -> String {
        model.connectedBrowserExtensions.contains { $0.localizedCaseInsensitiveContains(browser) }
            ? "Connected" : "Waiting"
    }
}

private struct PasteAnalysisCard: View {
    @ObservedObject var model: AppModel

    var body: some View {
        SurfaceCard(padding: 22) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Check pasted text")
                            .font(.title3.weight(.semibold))
                        Text("Best for messages, emails, and social posts.")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button {
                        model.useClipboardText(NSPasteboard.general.string(forType: .string))
                    } label: {
                        Label("Paste Text", systemImage: "doc.on.clipboard")
                    }
                    .accessibilityIdentifier("pasteTextButton")
                }

                ZStack(alignment: .topLeading) {
                    TextEditor(text: $model.pasteText)
                        .font(.body)
                        .scrollContentBackground(.hidden)
                        .padding(12)
                        .frame(minHeight: 190)
                        .background(ScamTriagePalette.elevatedCard, in: RoundedRectangle(cornerRadius: 12))
                        .overlay {
                            RoundedRectangle(cornerRadius: 12)
                                .stroke(ScamTriagePalette.hairline, lineWidth: 1)
                        }
                        .accessibilityLabel("Text to analyze")
                    if model.pasteText.isEmpty {
                        Text("Paste the message here…")
                            .foregroundStyle(.tertiary)
                            .padding(.horizontal, 18)
                            .padding(.vertical, 20)
                            .allowsHitTesting(false)
                    }
                }

                HStack {
                    Label("Kept in memory • Never written to logs", systemImage: "lock.fill")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button {
                        Task { await model.analyzePastedText() }
                    } label: {
                        if model.status == .processing || model.status == .loadingModel {
                            HStack(spacing: 8) {
                                ProgressView().controlSize(.small)
                                Text("Analyzing locally…")
                            }
                        } else {
                            Label("Analyze", systemImage: "sparkle.magnifyingglass")
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(ScamTriagePalette.brand)
                    .controlSize(.large)
                    .disabled(!model.canAnalyzePaste)
                    .accessibilityIdentifier("analyzePasteButton")
                }
            }
        }
    }
}

private enum VoiceMode: String, CaseIterable, Identifiable {
    case importRecording = "Import recording"
    case analyzeCall = "Analyze a Call"
    var id: String { rawValue }
}

private struct VoicePage: View {
    @ObservedObject var model: AppModel
    @State private var mode: VoiceMode = .importRecording

    var body: some View {
        PageContainer {
            VStack(alignment: .leading, spacing: 24) {
                PageHeading("Voice safety", detail: "Transcribe a recording or listen to a speakerphone call—with deliberate controls and no cloud processing.", eyebrow: "Offline speech analysis")

                Picker("Voice source", selection: $mode) {
                    ForEach(VoiceMode.allCases) { mode in Text(mode.rawValue).tag(mode) }
                }
                .pickerStyle(.segmented)
                .frame(maxWidth: 520)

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
        if model.isMicrophoneActive || model.microphoneState == .failed {
            SurfaceCard(padding: 24) {
                VStack(alignment: .leading, spacing: 20) {
                    HStack {
                        StatusPill("Microphone active", color: ScamTriagePalette.danger, systemImage: "mic.fill")
                            .accessibilityIdentifier("microphoneActiveIndicator")
                        Spacer()
                        Text(formatTime(model.microphoneElapsedSeconds))
                            .font(.title3.monospacedDigit().weight(.semibold))
                        Button("Stop", role: .destructive) { model.stopMicrophoneAnalysis() }
                            .buttonStyle(.borderedProminent)
                            .tint(ScamTriagePalette.danger)
                            .accessibilityIdentifier("stopCallAnalysisButton")
                    }

                    HStack(spacing: 12) {
                        riskPanel
                        transcriptPanel
                    }

                    if let result = model.microphoneAnalysisResult {
                        ResultCardView(result: result, language: model.outputLanguage) {
                            model.stopMicrophoneAnalysis()
                        }
                    }
                }
            }
        } else {
            SurfaceCard(padding: 26) {
                HStack(alignment: .top, spacing: 24) {
                    Image(systemName: "phone.badge.waveform")
                        .font(.system(size: 36, weight: .medium))
                        .foregroundStyle(ScamTriagePalette.brand)
                        .frame(width: 76, height: 76)
                        .background(ScamTriagePalette.brand.opacity(0.1), in: RoundedRectangle(cornerRadius: 18))
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Use your Mac’s microphone while your phone is on speaker")
                            .font(.title3.weight(.semibold))
                        VStack(alignment: .leading, spacing: 8) {
                            Label("Audio stays on this Mac", systemImage: "checkmark.circle.fill")
                            Label("Audio is not saved", systemImage: "checkmark.circle.fill")
                            Label("You can stop at any time", systemImage: "checkmark.circle.fill")
                        }
                        .font(.callout)
                        .foregroundStyle(ScamTriagePalette.safe)
                        Text("Scam Triage analyzes suspicious language. It cannot verify who the caller really is.")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                        Button("Start Call Analysis") { model.showAnalyzeCallConfirmation() }
                            .buttonStyle(.borderedProminent)
                            .tint(ScamTriagePalette.brand)
                            .controlSize(.large)
                            .disabled(!model.canStartMicrophoneAnalysis || model.isAudioBusy)
                            .accessibilityIdentifier("analyzeCallButton")
                    }
                }
            }
        }
    }

    private var riskPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Risk state")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            Text(model.microphoneRiskState)
                .font(.title3.weight(.semibold))
            Text("Transcription: \(model.microphoneTranscriptionState)")
                .font(.caption)
                .foregroundStyle(.secondary)
            Spacer()
        }
        .padding(16)
        .frame(maxWidth: 280, minHeight: 170, alignment: .leading)
        .background(ScamTriagePalette.warning.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
    }

    private var transcriptPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Live transcript")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            if model.microphoneTranscript.isEmpty {
                Text("Listening for speech…")
                    .foregroundStyle(.tertiary)
            } else {
                ScrollView {
                    Text(model.microphoneTranscript.map(\.text).joined(separator: " "))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .textSelection(.enabled)
                }
                .accessibilityIdentifier("partialMicrophoneTranscript")
            }
            Spacer()
        }
        .padding(16)
        .frame(maxWidth: .infinity, minHeight: 170, alignment: .leading)
        .background(ScamTriagePalette.elevatedCard, in: RoundedRectangle(cornerRadius: 12))
        .overlay { RoundedRectangle(cornerRadius: 12).stroke(ScamTriagePalette.hairline) }
    }

    private func formatTime(_ seconds: Double) -> String {
        let total = max(0, Int(seconds.rounded(.down)))
        return String(format: "%02d:%02d", total / 60, total % 60)
    }
}

private struct PrivacyPage: View {
    @ObservedObject var model: AppModel
    @State private var newExclusion = ""

    var body: some View {
        PageContainer {
            VStack(alignment: .leading, spacing: 24) {
                PageHeading("Privacy", detail: "See exactly what Scam Triage can access, what is active now, and what is retained.", eyebrow: "Your control")

                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 14) {
                    summaryCard(icon: "rectangle.inset.filled.and.person.filled", title: "Screen Recording", detail: model.monitoringSessionActive ? "In use for selected content" : "Not currently in use", color: model.monitoringSessionActive ? ScamTriagePalette.safe : ScamTriagePalette.uncertain)
                    summaryCard(icon: "mic.fill", title: "Microphone", detail: model.isMicrophoneActive ? "Active now" : "Off", color: model.isMicrophoneActive ? ScamTriagePalette.danger : ScamTriagePalette.safe)
                    summaryCard(icon: "externaldrive.fill", title: "Retention", detail: retentionLabel, color: ScamTriagePalette.safe)
                    summaryCard(icon: "cpu.fill", title: "Local AI", detail: "OpenVINO ready • On this Mac", color: ScamTriagePalette.brand)
                }

                HStack(alignment: .top, spacing: 14) {
                    SurfaceCard {
                        VStack(alignment: .leading, spacing: 16) {
                            Text("Current monitoring")
                                .font(.headline)
                            InformationRow(icon: "eye.fill", title: model.isWatchingActive ? "Screen protection active" : "Screen protection off", detail: currentMonitoringDetail, tint: model.isWatchingActive ? ScamTriagePalette.safe : ScamTriagePalette.uncertain)
                            InformationRow(icon: "globe", title: "Browser connections", detail: model.connectedBrowserExtensions.isEmpty ? "No extension connected" : model.connectedBrowserExtensions.sorted().joined(separator: ", "), tint: model.connectedBrowserExtensions.isEmpty ? ScamTriagePalette.uncertain : ScamTriagePalette.safe)
                            InformationRow(icon: "waveform", title: "Voice session", detail: model.isAudioSessionActive ? "Temporary in-memory session active" : "No voice session", tint: model.isAudioSessionActive ? ScamTriagePalette.warning : ScamTriagePalette.safe)
                        }
                    }

                    SurfaceCard {
                        VStack(alignment: .leading, spacing: 16) {
                            Text("Data handling")
                                .font(.headline)
                            InformationRow(icon: "photo", title: "Screenshots", detail: "Never written to disk", tint: ScamTriagePalette.safe)
                            InformationRow(icon: "text.alignleft", title: "OCR and transcripts", detail: "Cleared when the session ends", tint: ScamTriagePalette.safe)
                            InformationRow(icon: "clock.arrow.circlepath", title: "Analysis history", detail: "Off", tint: ScamTriagePalette.safe)
                        }
                    }
                }

                SurfaceCard {
                    VStack(alignment: .leading, spacing: 14) {
                        HStack {
                            VStack(alignment: .leading, spacing: 3) {
                                Text("Application exclusions")
                                    .font(.headline)
                                Text("Scam Triage, Keychain Access, and common password managers are always excluded.")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            TextField("Bundle identifier", text: $newExclusion)
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 240)
                            Button("Add") {
                                model.addDeniedApplication(newExclusion)
                                newExclusion = ""
                            }
                            .disabled(newExclusion.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        }

                        Divider()

                        ForEach(model.applicationDenylist.sorted(), id: \.self) { identifier in
                            HStack {
                                Image(systemName: "eye.slash.fill")
                                    .foregroundStyle(ScamTriagePalette.safe)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(model.applicationDisplayName(identifier))
                                    Text(identifier).font(.caption.monospaced()).foregroundStyle(.secondary)
                                }
                                Spacer()
                                if model.isMandatoryDeniedApplication(identifier) {
                                    StatusPill("Default exclusion", color: ScamTriagePalette.safe)
                                } else {
                                    Button("Remove", role: .destructive) { model.removeDeniedApplication(identifier) }
                                        .buttonStyle(.borderless)
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    private func summaryCard(icon: String, title: String, detail: String, color: Color) -> some View {
        SurfaceCard {
            HStack(spacing: 14) {
                Image(systemName: icon)
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(color)
                    .frame(width: 42, height: 42)
                    .background(color.opacity(0.1), in: RoundedRectangle(cornerRadius: 11))
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(.headline)
                    Text(detail).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
            }
        }
    }

    private var retentionLabel: String {
        model.retentionState == .cleared ? "Nothing retained" : "Temporary memory only"
    }

    private var currentMonitoringDetail: String {
        let names = model.captureSelection.applicationNames + model.captureSelection.windowTitles + model.captureSelection.displayNames
        return names.isEmpty ? "No selected content" : names.joined(separator: ", ")
    }
}

struct CallConfirmationView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(alignment: .top, spacing: 15) {
                Image(systemName: "mic.badge.plus")
                    .font(.system(size: 25, weight: .semibold))
                    .foregroundStyle(ScamTriagePalette.brand)
                    .frame(width: 48, height: 48)
                    .background(ScamTriagePalette.brand.opacity(0.1), in: RoundedRectangle(cornerRadius: 12))
                VStack(alignment: .leading, spacing: 4) {
                    Text("Analyze a Call")
                        .font(.title2.weight(.bold))
                    Text("Your microphone remains off until you start.")
                        .foregroundStyle(.secondary)
                }
            }

            SurfaceCard(padding: 16) {
                VStack(alignment: .leading, spacing: 10) {
                    Label("Audio stays on this Mac", systemImage: "checkmark.circle.fill")
                    Label("Audio is not saved", systemImage: "checkmark.circle.fill")
                    Label("Stop is always available", systemImage: "checkmark.circle.fill")
                }
                .foregroundStyle(ScamTriagePalette.safe)
            }

            Text("Place your phone on speaker near this Mac. Scam Triage detects suspicious language; it cannot verify the caller’s identity.")
            Text("Recording and consent expectations may apply. Make sure you have the right to capture this conversation.")
                .font(.callout)
                .foregroundStyle(.secondary)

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
        .frame(width: 500)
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
                HStack(alignment: .top, spacing: 13) {
                    Image(systemName: "checkmark.magnifyingglass")
                        .font(.title3)
                        .foregroundStyle(ScamTriagePalette.safe)
                    VStack(alignment: .leading, spacing: 5) {
                        Text(notice.title(for: model.outputLanguage))
                            .font(.headline)
                        Text(notice.detail(for: model.outputLanguage))
                            .font(.callout)
                            .foregroundStyle(.secondary)
                        if !notice.matchedCategories.isEmpty {
                            Text("Signals checked: \(notice.matchedCategories.joined(separator: ", "))")
                                .font(.caption)
                                .foregroundStyle(.secondary)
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
        Label(message, systemImage: "exclamationmark.triangle.fill")
            .foregroundStyle(ScamTriagePalette.danger)
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(ScamTriagePalette.danger.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
            .overlay { RoundedRectangle(cornerRadius: 12).stroke(ScamTriagePalette.danger.opacity(0.25)) }
    }
}
