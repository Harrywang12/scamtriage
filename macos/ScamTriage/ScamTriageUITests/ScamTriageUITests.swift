//
//  ScamTriageUITests.swift
//  ScamTriageUITests
//
//  Created by Harrison Wang on 2026-08-04.
//

import XCTest

final class ScamTriageUITests: XCTestCase {

    override func setUpWithError() throws {
        // Put setup code here. This method is called before the invocation of each test method in the class.

        // In UI tests it is usually best to stop immediately when a failure occurs.
        continueAfterFailure = false

        // In UI tests it’s important to set the initial state - such as interface orientation - required for your tests before they run. The setUp method is a good place to do this.
    }

    override func tearDownWithError() throws {
        // Put teardown code here. This method is called after the invocation of each test method in the class.
    }

    @MainActor
    func testMainWindowContainsPhaseOneControls() throws {
        let app = XCUIApplication()
        app.launchArguments += ["-ApplePersistenceIgnoreState", "YES"]
        app.launch()

        XCTAssertTrue(app.buttons["startWatchingButton"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.buttons["pasteTextButton"].exists)
        XCTAssertTrue(app.descendants(matching: .any)["statusIndicator"].exists)
    }
}
