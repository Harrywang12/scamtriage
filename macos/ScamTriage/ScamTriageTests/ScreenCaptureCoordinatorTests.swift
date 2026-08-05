import ScreenCaptureKit
import XCTest
@testable import ScamTriage

@MainActor
final class ScreenCaptureCoordinatorTests: XCTestCase {
    func testPickerExcludesOwnBundleWithoutInvalidWindowIDs() {
        let configuration = ScreenCaptureCoordinator.pickerConfiguration(
            for: .windows,
            bundleIdentifier: "com.example.ScamTriage"
        )

        XCTAssertEqual(configuration.excludedBundleIDs, ["com.example.ScamTriage"])
        XCTAssertTrue(configuration.excludedWindowIDs.isEmpty)
        XCTAssertTrue(configuration.allowedPickerModes.contains(.singleWindow))
        XCTAssertTrue(configuration.allowedPickerModes.contains(.multipleWindows))
        XCTAssertFalse(configuration.allowsChangingSelectedContent)
    }

    func testPickerExcludesTheConfiguredPrivacyDenylist() {
        let configuration = ScreenCaptureCoordinator.pickerConfiguration(
            for: .applications,
            bundleIdentifier: "harrisonwang.ScamTriage",
            deniedBundleIdentifiers: [
                "com.apple.keychainaccess",
                "com.1password.1password",
            ]
        )

        XCTAssertEqual(
            Set(configuration.excludedBundleIDs),
            [
                "harrisonwang.ScamTriage",
                "com.apple.keychainaccess",
                "com.1password.1password",
            ]
        )
    }

    func testPickerActivatesOnlyWhenPresented() {
        let picker = RecordingContentSharingPicker()
        let coordinator = ScreenCaptureCoordinator(picker: picker)

        XCTAssertFalse(picker.isActive)
        XCTAssertEqual(picker.actions, [.observerAdded])

        coordinator.presentSystemPicker(for: .windows)

        XCTAssertEqual(
            picker.actions,
            [
                .observerAdded,
                .active(false),
                .maximumStreamCount(8),
                .configurationChanged,
                .active(true),
                .presented(.window),
            ]
        )
    }
}

@MainActor
private final class RecordingContentSharingPicker: ContentSharingPicking {
    enum Action: Equatable {
        case observerAdded
        case active(Bool)
        case maximumStreamCount(Int?)
        case configurationChanged
        case presented(SCShareableContentStyle)
    }

    var actions: [Action] = []
    var defaultConfiguration = SCContentSharingPickerConfiguration() {
        didSet { actions.append(.configurationChanged) }
    }
    var isActive = false {
        didSet { actions.append(.active(isActive)) }
    }
    var maximumStreamCount: Int? {
        didSet { actions.append(.maximumStreamCount(maximumStreamCount)) }
    }

    func add(_ observer: any SCContentSharingPickerObserver) {
        actions.append(.observerAdded)
    }

    nonisolated func remove(_ observer: any SCContentSharingPickerObserver) {}

    func present(using contentStyle: SCShareableContentStyle) {
        actions.append(.presented(contentStyle))
    }
}
