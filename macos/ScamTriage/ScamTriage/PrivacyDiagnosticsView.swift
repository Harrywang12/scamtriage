import SwiftUI

struct PrivacyDiagnosticsView: View {
    @ObservedObject var model: AppModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Privacy Diagnostics")
                        .font(.title2.weight(.semibold))
                    Text("Audio privacy state only. Transcript, prompt, file-name, and audio content are never shown.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("Done", action: dismiss.callAsFunction)
            }

            let diagnostics = model.audioPrivacyDiagnostics
            Grid(alignment: .leading, horizontalSpacing: 24, verticalSpacing: 10) {
                stringRow("Audio source type", diagnostics.sourceType.rawValue)
                stringRow("Session", diagnostics.sessionActive ? "active" : "inactive")
                stringRow("Microphone", diagnostics.microphoneActive ? "active" : "inactive")
                stringRow("Duration", "\(diagnostics.durationSeconds.formatted()) s")
                stringRow("Chunk count", String(diagnostics.chunkCount))
                stringRow("Imported file size limit", String(diagnostics.limits.maximumImportedFileBytes))
                stringRow("Imported duration limit", "\(diagnostics.limits.maximumImportedDurationSeconds.formatted()) s")
                stringRow("Microphone duration limit", "\(diagnostics.limits.maximumMicrophoneDurationSeconds.formatted()) s")
                stringRow("Ring-buffer limit", "\(diagnostics.limits.ringBufferSamples) samples")
                stringRow("PCM chunk limit", "\(diagnostics.limits.pcmChunkBytes) bytes")
                stringRow("Queued chunk limit", String(diagnostics.limits.maximumQueuedChunks))
                stringRow("Transcript window limit", "\(diagnostics.limits.transcriptWindowSeconds.formatted()) s")
                stringRow("Pending ASR request limit", String(diagnostics.limits.maximumPendingASRRequests))
                stringRow("Backend", diagnostics.backend)
                stringRow("Local only", diagnostics.localOnly ? "yes" : "no")
            }

            Spacer()
        }
        .padding(24)
        .frame(minWidth: 720, minHeight: 470)
    }

    private func stringRow(_ label: LocalizedStringResource, _ value: String) -> some View {
        GridRow {
            Text(label)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.callout.monospaced())
                .textSelection(.enabled)
        }
    }

}
