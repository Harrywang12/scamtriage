import SwiftUI

struct PermissionView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        HStack(spacing: 0) {
            Rectangle()
                .fill(ScamTriagePalette.warning)
                .frame(width: 3)
            VStack(alignment: .leading, spacing: 8) {
                Text("Allow Screen Recording")
                    .font(.headline)
                Text("macOS requires Screen Recording access before watching can start. Scam Triage will process future captures locally.")
                .foregroundStyle(.secondary)

                HStack(spacing: 10) {
                    Button("Request Access") {
                        Task { await model.requestScreenRecordingAccess() }
                    }
                        .buttonStyle(.borderedProminent)
                        .tint(ScamTriagePalette.warning)
                    Button("Open System Settings", action: model.openScreenRecordingSettings)
                }
                .padding(.top, 4)
            }
            .padding(18)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(ScamTriagePalette.card)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(ScamTriagePalette.hairline, lineWidth: 0.5)
        }
        .accessibilityIdentifier("screenRecordingPermissionView")
    }
}
