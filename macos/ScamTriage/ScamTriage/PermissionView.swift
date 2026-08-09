import SwiftUI

struct PermissionView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            Image(systemName: "rectangle.inset.filled.and.person.filled")
                .font(.system(size: 28))
                .foregroundStyle(ScamTriagePalette.warning)
                .frame(width: 36)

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
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(ScamTriagePalette.warning.opacity(0.08), in: RoundedRectangle(cornerRadius: 14))
        .overlay { RoundedRectangle(cornerRadius: 14).stroke(ScamTriagePalette.warning.opacity(0.25)) }
        .accessibilityIdentifier("screenRecordingPermissionView")
    }
}
