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
}
