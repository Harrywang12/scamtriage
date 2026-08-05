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
        app.launchArguments += [
            "-ApplePersistenceIgnoreState", "YES",
            "-NSQuitAlwaysKeepsWindows", "NO",
            "-outputLanguage", "en",
        ]
        app.launch()

        // Always open a fresh WindowGroup scene. XCUI can briefly expose a
        // restored window from another full-screen Space while replacing the
        // prior app process, which makes a conditional existence check racy.
        // Keyboard navigation avoids clicking an off-screen menu item's frame.
        app.activate()
        app.menuBars.menuBarItems["File"].click()
        app.typeKey(XCUIKeyboardKey.downArrow.rawValue, modifierFlags: [])
        app.typeKey(XCUIKeyboardKey.return.rawValue, modifierFlags: [])

        let startWatchingButton = app.buttons["startWatchingButton"]
        XCTAssertTrue(startWatchingButton.waitForExistence(timeout: 3))
        XCTAssertTrue(app.buttons["pasteTextButton"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.buttons["importVoiceMessageButton"].waitForExistence(timeout: 3))
        XCTAssertTrue(
            app.descendants(matching: .any)["audioDropZone"].waitForExistence(timeout: 3)
        )
        XCTAssertTrue(
            app.descendants(matching: .any)["statusIndicator"].waitForExistence(timeout: 3)
        )
    }
}
