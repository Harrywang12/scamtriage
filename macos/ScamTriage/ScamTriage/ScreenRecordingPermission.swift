import AppKit
import CoreGraphics

protocol ScreenRecordingPermissionProviding {
    func hasAccess() -> Bool
    func requestAccess() -> Bool
    func openSettings()
}

struct ScreenRecordingPermission: ScreenRecordingPermissionProviding {
    func hasAccess() -> Bool {
        CGPreflightScreenCaptureAccess()
    }

    func requestAccess() -> Bool {
        CGRequestScreenCaptureAccess()
    }

    func openSettings() {
        guard let url = URL(
            string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture"
        ) else { return }
        NSWorkspace.shared.open(url)
    }
}
