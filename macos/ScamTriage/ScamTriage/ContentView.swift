import AppKit
import SwiftUI

struct ContentView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            if model.monitoringSessionActive {
                monitoringBanner
            }
            if model.isAudioSessionActive {
                audioActivityBanner
            }

            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 24) {
                        controls

                        if model.showsPermissionScreen {
                            PermissionView(model: model)
                        }

                        pasteSection

                        if let preliminary = model.preliminaryResult {
                            PreliminaryResultCardView(
                                analysis: preliminary,
                                language: model.outputLanguage
                            )
                            .id("analysisOutcome")
                        } else if let result = model.result {
                            ResultCardView(
                                result: result,
                                language: model.outputLanguage,
                                onDismiss: model.dismissResult
                            )
                                .id("analysisOutcome")
                        } else if let notice = model.analysisNotice {
                            analysisNoticeView(notice)
                                .id("analysisOutcome")
                        }

                        callAnalysisSection

                        ImportedAudioView(model: model)

                        if let errorMessage = model.errorMessage {
                            errorView(errorMessage)
                        }

                        #if DEBUG
                        if let diagnostics = model.latestDiagnostics {
                            DeveloperDiagnosticsView(diagnostics: diagnostics)
                        }

                        if let diagnostics = model.latestASRDiagnostics {
                            DeveloperASRDiagnosticsView(diagnostics: diagnostics)
                        }

                        if UserDefaults.standard.bool(forKey: "showChangedRegions"),
                           let report = model.latestChangeReport {
                            ChangedRegionOverlay(report: report)
                        }
                        #endif
                    }
                    .frame(maxWidth: 760, alignment: .leading)
                    .padding(28)
                    .frame(maxWidth: .infinity)
                }
                .onChange(of: model.result) { _, result in
                    guard result != nil else { return }
                    withAnimation { proxy.scrollTo("analysisOutcome", anchor: .center) }
                }
                .onChange(of: model.analysisNotice) { _, notice in
                    guard notice != nil else { return }
                    withAnimation { proxy.scrollTo("analysisOutcome", anchor: .center) }
                }
                .onChange(of: model.preliminaryResult) { _, preliminary in
                    guard preliminary != nil else { return }
                    withAnimation { proxy.scrollTo("analysisOutcome", anchor: .center) }
                }
            }
        }
        .frame(minWidth: 680, minHeight: 560)
        .task {
            // Load the local model while the window is idle so the first
            // analysis does not pay model load plus analysis.
            await model.prewarmLocalInference()
        }
        .sheet(isPresented: $model.showsCaptureSelection) {
            CaptureSelectionView(model: model)
        }
        .sheet(isPresented: $model.showsCallConfirmation) {
            callConfirmation
        }
    }

    private var header: some View {
        HStack(spacing: 14) {
            Image(systemName: "checkmark.shield.fill")
                .font(.system(size: 30))
                .foregroundStyle(.teal)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text("Scam Triage")
                    .font(.title2.weight(.semibold))
                Text("Private, offline message review")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            statusIndicator
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 16)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private var statusIndicator: some View {
        HStack(spacing: 8) {
            Circle()
                .fill(statusColor)
                .frame(width: 9, height: 9)
                .accessibilityHidden(true)
            Text(model.status.title)
                .font(.callout.weight(.medium))
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(statusColor.opacity(0.12), in: Capsule())
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("statusIndicator")
    }

    private var controls: some View {
        HStack(spacing: 10) {
            Button {
                Task { await model.startWatching() }
            } label: {
                Label(
                    startWatchingLabel,
                    systemImage: model.capturePaused ? "play.fill" : "eye.fill"
                )
            }
            .buttonStyle(.borderedProminent)
            .tint(.teal)
            .disabled(!model.canStart)
            .accessibilityIdentifier("startWatchingButton")

            Menu {
                Button("Pause for Five Minutes") {
                    Task { await model.pauseForFiveMinutes() }
                }
                .disabled(!model.canPause)

                Button("Pause This Application") {
                    model.pauseThisApplication()
                }
                .disabled(!model.canPauseCurrentApplication)

                Button("Pause This Website") {
                    model.pauseThisWebsite()
                }
                .disabled(!model.canPauseCurrentWebsite)

                Divider()

                Button("Pause Until Resumed") {
                    Task { await model.pause() }
                }
                .disabled(!model.canPause)
            } label: {
                Label("Pause", systemImage: "pause.fill")
            }

            Button(role: .destructive) {
                Task { await model.stop() }
            } label: {
                Label("Stop Watching", systemImage: "stop.fill")
            }
            .disabled(!model.canStop)

            Button {
                model.showAnalyzeCallConfirmation()
            } label: {
                Label("Analyze a Call", systemImage: "mic.fill")
            }
            .disabled(!model.canStartMicrophoneAnalysis || model.isAudioBusy)
            .accessibilityIdentifier("analyzeCallButton")

            Spacer()

            SettingsLink {
                Label("Settings", systemImage: "gearshape")
            }
        }
        .controlSize(.large)
    }

    private var monitoringBanner: some View {
        HStack(spacing: 10) {
            Image(systemName: model.capturePaused ? "pause.circle.fill" : "eye.circle.fill")
                .font(.title2)
            VStack(alignment: .leading, spacing: 1) {
                Text(monitoringHeadline)
                    .font(.headline.weight(.heavy))
                Text(monitoringDetail)
                    .font(.caption)
            }
            Spacer()
            Button("Stop Watching", role: .destructive) {
                Task { await model.stop() }
            }
            .buttonStyle(.borderedProminent)
            .tint(.white.opacity(0.24))
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 24)
        .padding(.vertical, 11)
        .background(model.capturePaused ? Color.orange : Color.red)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("persistentWatchingIndicator")
    }

    private var audioActivityBanner: some View {
        HStack(spacing: 12) {
            Image(systemName: model.audioPrivacyDiagnostics.microphoneActive
                  ? "mic.circle.fill" : "waveform.circle.fill")
                .font(.title2)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 10) {
                    Text(audioSourceStatus)
                        .font(.headline.weight(.heavy))
                    Text(model.isLocalASRActive ? "LOCAL ASR ACTIVE" : "LOCAL ASR IDLE")
                        .font(.caption.weight(.semibold))
                    Text(model.isLocalVishingAnalysisActive ? "LOCAL VISHING ANALYSIS ACTIVE" : "LOCAL VISHING ANALYSIS IDLE")
                        .font(.caption.weight(.semibold))
                }
                Text("Local only • \(formatTime(model.audioPrivacyDiagnostics.durationSeconds))")
                    .font(.caption.monospacedDigit())
            }
            Spacer()
            Button("Stop Audio Analysis", role: .destructive) {
                model.stopAudioAnalysis()
            }
            .buttonStyle(.borderedProminent)
            .tint(.white.opacity(0.24))
            .accessibilityIdentifier("stopAudioAnalysisButton")
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 24)
        .padding(.vertical, 11)
        .background(model.audioPrivacyDiagnostics.microphoneActive ? Color.red : Color.indigo)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("persistentAudioIndicator")
    }

    private var audioSourceStatus: String {
        if model.audioSourceType == .microphone {
            return model.audioPrivacyDiagnostics.microphoneActive
                ? "MICROPHONE ACTIVE" : "MICROPHONE INACTIVE"
        }
        return model.isAudioBusy || model.isAnalyzingTranscript
            ? "IMPORTED AUDIO PROCESSING" : "IMPORTED AUDIO SESSION ACTIVE"
    }

    private var pasteSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Check pasted text")
                        .font(.title3.weight(.semibold))
                    Text("Text is analyzed only on this Mac.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Button(action: pasteFromClipboard) {
                    Label("Paste Text", systemImage: "doc.on.clipboard")
                }
                .accessibilityIdentifier("pasteTextButton")
            }

            TextEditor(text: $model.pasteText)
                .font(.body)
                .scrollContentBackground(.hidden)
                .padding(10)
                .frame(minHeight: 140)
                .background(Color(nsColor: .textBackgroundColor))
                .overlay {
                    RoundedRectangle(cornerRadius: 6)
                        .stroke(Color(nsColor: .separatorColor), lineWidth: 1)
                }
                .accessibilityLabel("Text to analyze")

            HStack {
                Text("Content is kept in memory and is not written to logs.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Button {
                    Task { await model.analyzePastedText() }
                } label: {
                    if model.status == .processing || model.status == .loadingModel {
                        ProgressView()
                            .controlSize(.small)
                    } else {
                        Label("Analyze", systemImage: "magnifyingglass")
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(!model.canAnalyzePaste)
                .accessibilityIdentifier("analyzePasteButton")
            }
        }
    }

    private var callAnalysisSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Speakerphone call analysis", systemImage: "mic.fill")
                    .font(.title3.weight(.semibold))
                Spacer()
                if model.isMicrophoneActive {
                    Text("MICROPHONE ACTIVE")
                        .font(.caption.weight(.heavy))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(.red, in: Capsule())
                        .accessibilityIdentifier("microphoneActiveIndicator")
                }
            }
            Text("Place the phone on speaker near this Mac. Scam Triage does not access telephone-call audio directly.")
                .font(.callout)
                .foregroundStyle(.secondary)

            if model.isMicrophoneActive || model.microphoneState == .failed {
                HStack {
                    Label("Processing locally", systemImage: "lock.shield.fill")
                    Spacer()
                    Text(formatTime(model.microphoneElapsedSeconds))
                        .monospacedDigit()
                    Button("Stop", role: .destructive) { model.stopMicrophoneAnalysis() }
                        .buttonStyle(.borderedProminent)
                        .accessibilityIdentifier("stopCallAnalysisButton")
                }
                Text("Transcription: \(model.microphoneTranscriptionState)")
                    .font(.callout)
                Text("Risk: \(model.microphoneRiskState)")
                    .font(.callout.weight(.medium))
                if !model.microphoneTranscript.isEmpty {
                    Text(model.microphoneTranscript.map(\.text).joined(separator: " "))
                        .textSelection(.enabled)
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 6))
                        .accessibilityIdentifier("partialMicrophoneTranscript")
                }
                if let result = model.microphoneAnalysisResult {
                    ResultCardView(result: result, language: model.outputLanguage) {
                        model.stopMicrophoneAnalysis()
                    }
                }
            }
        }
        .padding(14)
        .background(Color.secondary.opacity(0.06), in: RoundedRectangle(cornerRadius: 8))
    }

    private var callConfirmation: some View {
        VStack(alignment: .leading, spacing: 16) {
            Label("Analyze a Call", systemImage: "mic.fill")
                .font(.title2.weight(.semibold))
            Text("This captures nearby speakerphone audio through your Mac microphone. It does not access telephone-call audio directly.")
            Text("Processing remains local on this Mac. Audio is not saved by default.")
            Text("Recording and consent expectations may apply. Make sure you have the right to capture this conversation.")
                .foregroundStyle(.secondary)
            HStack {
                Spacer()
                Button("Cancel") { model.cancelMicrophoneConfirmation() }
                Button("Start Analysis") {
                    Task { await model.startMicrophoneAnalysis() }
                }
                .buttonStyle(.borderedProminent)
                .accessibilityIdentifier("startCallAnalysisButton")
            }
        }
        .padding(24)
        .frame(width: 460)
    }

    private func formatTime(_ seconds: Double) -> String {
        let total = max(0, Int(seconds.rounded(.down)))
        return String(format: "%02d:%02d", total / 60, total % 60)
    }

    private func errorView(_ message: String) -> some View {
        Label(message, systemImage: "exclamationmark.triangle.fill")
            .foregroundStyle(.red)
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.red.opacity(0.08), in: RoundedRectangle(cornerRadius: 6))
    }

    private func analysisNoticeView(_ notice: AnalysisNotice) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(notice.title(for: model.outputLanguage), systemImage: "checkmark.magnifyingglass")
                .font(.headline)
            Text(verbatim: notice.detail(for: model.outputLanguage))
                .foregroundStyle(.secondary)
            if !notice.matchedCategories.isEmpty {
                Text(verbatim: "Signals: \(notice.matchedCategories.joined(separator: ", "))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.teal.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
        .overlay {
            RoundedRectangle(cornerRadius: 8)
                .stroke(Color.teal.opacity(0.3), lineWidth: 1)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("analysisNotice")
    }

    private func pasteFromClipboard() {
        model.useClipboardText(NSPasteboard.general.string(forType: .string))
    }

    private var statusColor: Color {
        switch model.status {
        case .watching: .green
        case .paused, .requestingPermission: .orange
        case .loadingModel, .processing: .blue
        case .warning, .error: .red
        case .stopped: .secondary
        }
    }

    private var startWatchingLabel: LocalizedStringResource {
        model.capturePaused ? "Resume" : "Start Watching"
    }

    private var monitoringHeadline: LocalizedStringResource {
        model.capturePaused ? "WATCHING PAUSED" : "WATCHING"
    }

    private var monitoringDetail: LocalizedStringResource {
        model.capturePaused
            ? "Screen capture and browser analysis are paused."
            : "Screen capture and browser analysis are active."
    }
}
