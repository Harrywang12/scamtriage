import CoreGraphics
import SwiftUI

struct CaptureSelectionView: View {
    @ObservedObject var model: AppModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Choose What to Watch")
                        .font(.title2.weight(.bold))
                    Text("Select the smallest useful area to protect your privacy.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                }
                .buttonStyle(.plain)
                .help("Close")
            }

            Picker("Capture source", selection: $model.captureMode) {
                ForEach(CaptureMode.allCases) { mode in
                    Label(mode.title, systemImage: mode.systemImage).tag(mode)
                }
            }
            .pickerStyle(.radioGroup)
            .padding(16)
            .background(ScamTriagePalette.card, in: RoundedRectangle(cornerRadius: 14))
            .overlay { RoundedRectangle(cornerRadius: 14).stroke(ScamTriagePalette.hairline) }

            if model.captureMode == .multipleDisplays {
                displayList
            } else {
                Text("macOS will open its content-sharing picker for this selection.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }

            HStack {
                Spacer()
                Button("Cancel") {
                    dismiss()
                }
                Button {
                    Task { await model.confirmCaptureSelection() }
                } label: {
                    Label("Choose Content", systemImage: "rectangle.on.rectangle")
                }
                .buttonStyle(.borderedProminent)
                .tint(ScamTriagePalette.brand)
                .disabled(
                    model.captureMode == .multipleDisplays && model.selectedDisplayIDs.isEmpty
                )
            }
        }
        .padding(26)
        .frame(width: 540, height: model.captureMode == .multipleDisplays ? 500 : 390)
        .background(ScamTriagePalette.canvas)
        .task(id: model.captureMode) {
            if model.captureMode == .multipleDisplays {
                await model.loadAvailableDisplays()
            }
        }
    }

    private var displayList: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(model.availableDisplays) { display in
                    Toggle(isOn: displayBinding(display.id)) {
                        HStack {
                            Image(systemName: "display")
                            Text(display.name)
                            Spacer()
                            Text("\(display.width) x \(display.height)")
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                        }
                    }
                    .toggleStyle(.checkbox)
                    .padding(.vertical, 4)
                }
            }
        }
        .frame(maxHeight: 180)
    }

    private func displayBinding(_ id: CGDirectDisplayID) -> Binding<Bool> {
        Binding(
            get: { model.selectedDisplayIDs.contains(id) },
            set: { isSelected in
                if isSelected {
                    model.selectedDisplayIDs.insert(id)
                } else {
                    model.selectedDisplayIDs.remove(id)
                }
            }
        )
    }
}
