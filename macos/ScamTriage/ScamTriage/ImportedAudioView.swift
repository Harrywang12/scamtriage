import SwiftUI
import UniformTypeIdentifiers

struct ImportedAudioView: View {
    @ObservedObject var model: AppModel
    @State private var dropIsTargeted = false

    var body: some View {
        SurfaceCard(padding: 22) {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Imported recording")
                            .font(.title3.weight(.semibold))
                        Text("Audio is decoded and transcribed only on this Mac.")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button {
                        model.selectAudioFile()
                    } label: {
                        Label("Import Voice Message", systemImage: "waveform.badge.plus")
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(ScamTriagePalette.brand)
                    .disabled(model.isAudioBusy)
                    .accessibilityIdentifier("importVoiceMessageButton")
                }

                dropZone

                if let session = model.importedAudioSession {
                    sessionView(session)
                } else if model.audioLifecycleState == .failed
                            || model.audioLifecycleState == .cancelled {
                    Label(
                        "No transcript was retained; the result is uncertain.",
                        systemImage: "exclamationmark.triangle.fill"
                    )
                    .font(.callout)
                    .foregroundStyle(ScamTriagePalette.warning)
                }

                if let error = model.audioErrorMessage {
                    Label(error, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(ScamTriagePalette.danger)
                        .accessibilityIdentifier("audioImportError")
                }
            }
        }
        .fileImporter(
            isPresented: $model.showsAudioImporter,
            allowedContentTypes: [.wav, .mpeg4Audio, .mp3],
            allowsMultipleSelection: false
        ) { result in
            guard case .success(let urls) = result, let url = urls.first else { return }
            model.importAudio(from: url)
        }
    }

    private var dropZone: some View {
        VStack(spacing: 9) {
            Image(systemName: "headphones")
                .font(.system(size: 28, weight: .medium))
                .foregroundStyle(ScamTriagePalette.brand)
            Text("Drop a voice message here")
                .font(.headline)
            Text("M4A • MP3 • WAV  ·  Processed entirely locally")
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(importLimitsDescription)
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
        .frame(maxWidth: .infinity, minHeight: 132)
        .background(
            dropIsTargeted ? ScamTriagePalette.brand.opacity(0.12) : ScamTriagePalette.elevatedCard,
            in: RoundedRectangle(cornerRadius: 14)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 14)
                .strokeBorder(
                    dropIsTargeted ? ScamTriagePalette.brand : ScamTriagePalette.hairline,
                    style: StrokeStyle(lineWidth: 1, dash: [6])
                )
        }
        .dropDestination(for: URL.self) { urls, _ in
            guard !model.isAudioBusy, let url = urls.first, url.isFileURL else { return false }
            model.importAudio(from: url)
            return true
        } isTargeted: { targeted in
            dropIsTargeted = targeted
        }
        .accessibilityIdentifier("audioDropZone")
    }

    private func sessionView(_ session: ImportedAudioSession) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Grid(alignment: .leading, horizontalSpacing: 18, verticalSpacing: 6) {
                GridRow {
                    Text("Source file").foregroundStyle(.secondary)
                    Text(session.sourceFileName).textSelection(.enabled)
                }
                if session.durationSeconds > 0 {
                    GridRow {
                        Text("Duration").foregroundStyle(.secondary)
                        Text(formatTime(session.durationSeconds))
                    }
                }
                GridRow {
                    Text("Processing state").foregroundStyle(.secondary)
                    Text(model.audioLifecycleState.displayName)
                }
                if let language = session.detectedLanguage {
                    GridRow {
                        Text("Detected language").foregroundStyle(.secondary)
                        Text(language)
                    }
                }
            }

            if model.isAudioBusy {
                ProgressView(value: model.audioProgress)
                    .accessibilityIdentifier("audioImportProgress")
            }

            if session.uncertain, model.audioLifecycleState == .completed {
                Label(
                    "The transcription is uncertain. Review and correct it before relying on it.",
                    systemImage: "exclamationmark.triangle.fill"
                )
                .font(.callout)
                .foregroundStyle(.orange)
            }

            if !session.segments.isEmpty {
                Text("Timestamped transcript")
                    .font(.headline)
                ForEach(Array(session.segments.enumerated()), id: \.element.id) { index, segment in
                    HStack(alignment: .top, spacing: 10) {
                        Text("\(formatTime(segment.startSeconds))–\(formatTime(segment.endSeconds))")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                            .frame(width: 90, alignment: .leading)
                        TextEditor(text: Binding(
                            get: {
                                model.importedAudioSession?.segments.first {
                                    $0.id == segment.id
                                }?.text ?? ""
                            },
                            set: { model.updateTranscriptSegment(id: segment.id, text: $0) }
                        ))
                        .frame(minHeight: 52)
                        .padding(5)
                        .background(
                            isSuspiciousSegment(index, in: session)
                                ? Color.orange.opacity(0.18)
                                : Color(nsColor: .textBackgroundColor)
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 5))
                        .accessibilityIdentifier("transcriptSegment-\(index)")
                    }
                }
            }

            if let gate = session.vishingGateResult {
                VStack(alignment: .leading, spacing: 7) {
                    Text("Fired vishing categories")
                        .font(.headline)
                    if gate.firedCategories.isEmpty {
                        Text("No deterministic vishing categories fired.")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    } else {
                        ScrollView(.horizontal) {
                            HStack(spacing: 6) {
                                ForEach(gate.firedCategories, id: \.self) { category in
                                    Text(category.displayName)
                                        .font(.caption.weight(.medium))
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 4)
                                        .background(Color.orange.opacity(0.14), in: Capsule())
                                }
                            }
                        }
                    }
                }
                .accessibilityIdentifier("vishingCategories")

                if !gate.escalated, session.analysisResult == nil {
                    Label(
                        "Stage 1 did not escalate this transcript, so it did not produce a final verdict.",
                        systemImage: "info.circle"
                    )
                    .font(.callout)
                    .foregroundStyle(.secondary)
                }
            }

            if !session.analysisUncertaintyReasons.isEmpty {
                Label(
                    "The transcript or local model was inadequate for a confident result.",
                    systemImage: "questionmark.diamond.fill"
                )
                .font(.callout)
                .foregroundStyle(.orange)
            }

            if let result = session.analysisResult {
                ResultCardView(result: result, language: model.outputLanguage) {
                    model.dismissImportedTranscriptResult()
                }
            }

            Text(
                "Transcript analysis finds conversational risk patterns; it does not verify a caller or a voice."
            )
            .font(.caption)
            .foregroundStyle(.secondary)

            HStack {
                Button("Analyze Transcript") {
                    model.analyzeImportedTranscript()
                }
                    .disabled(!model.canAnalyzeTranscript)
                    .accessibilityIdentifier("analyzeTranscriptButton")
                if model.isAnalyzingTranscript {
                    ProgressView()
                        .controlSize(.small)
                        .accessibilityIdentifier("vishingAnalysisProgress")
                }
                Spacer()
                if model.isAudioBusy {
                    Button("Cancel", role: .destructive) {
                        model.cancelAudioImport()
                    }
                    .accessibilityIdentifier("cancelAudioImportButton")
                }
                Button("Close Session") {
                    model.closeAudioSession()
                }
                .accessibilityIdentifier("closeAudioSessionButton")
            }
        }
        .padding(16)
        .background(ScamTriagePalette.canvas.opacity(0.7), in: RoundedRectangle(cornerRadius: 12))
    }

    private func formatTime(_ seconds: Double) -> String {
        let totalSeconds = max(0, Int(seconds.rounded(.down)))
        return String(format: "%02d:%02d", totalSeconds / 60, totalSeconds % 60)
    }

    private var importLimitsDescription: String {
        let megabytes = Double(model.audioPrivacyLimits.maximumImportedFileBytes) / 1_048_576
        let minutes = model.audioPrivacyLimits.maximumImportedDurationSeconds / 60
        return "Maximum \(megabytes.formatted()) MB and \(minutes.formatted()) minutes"
    }

    private func isSuspiciousSegment(_ index: Int, in session: ImportedAudioSession) -> Bool {
        session.isSuspiciousSegment(at: index)
    }
}
