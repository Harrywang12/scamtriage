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

            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    controls

                    if model.showsPermissionScreen {
                        PermissionView(model: model)
                    }

                    pasteSection

                    ImportedAudioView(model: model)

                    if let result = model.result {
                        ResultCardView(result: result, onDismiss: model.dismissResult)
                    }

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
        }
        .frame(minWidth: 680, minHeight: 560)
        .sheet(isPresented: $model.showsCaptureSelection) {
            CaptureSelectionView(model: model)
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

    private func errorView(_ message: String) -> some View {
        Label(message, systemImage: "exclamationmark.triangle.fill")
            .foregroundStyle(.red)
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.red.opacity(0.08), in: RoundedRectangle(cornerRadius: 6))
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
