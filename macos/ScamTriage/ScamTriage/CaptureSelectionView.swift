import CoreGraphics
import SwiftUI

struct CaptureSelectionView: View {
    @ObservedObject var model: AppModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack {
                Text("Choose What to Watch")
                    .font(.title2.weight(.semibold))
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
                .tint(.teal)
                .disabled(
                    model.captureMode == .multipleDisplays && model.selectedDisplayIDs.isEmpty
                )
            }
        }
        .padding(24)
        .frame(width: 480, height: model.captureMode == .multipleDisplays ? 460 : 360)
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
