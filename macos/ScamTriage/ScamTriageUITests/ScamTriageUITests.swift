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
            "-outputLanguage", "en",
        ]
        app.launch()

        let startWatchingButton = app.buttons["startWatchingButton"]
        if !startWatchingButton.waitForExistence(timeout: 3) {
            // XCUI can launch into another full-screen Space while the app's
            // restored window remains open elsewhere. Bring that window to the
            // foreground before creating a replacement.
            app.activate()
            app.menuBars.menuBarItems["Window"].click()
            let mainWindowItem = app.menuItems["Scam Triage"]
            if mainWindowItem.exists {
                mainWindowItem.click()
            }
        }

        if !startWatchingButton.waitForExistence(timeout: 3) {
            app.menuBars.menuBarItems["File"].click()
            app.menuItems["New Scam Triage Window"].click()
        }

        XCTAssertTrue(startWatchingButton.waitForExistence(timeout: 3))
        XCTAssertTrue(app.buttons["pasteTextButton"].waitForExistence(timeout: 3))
        XCTAssertTrue(
            app.descendants(matching: .any)["statusIndicator"].waitForExistence(timeout: 3)
        )
    }
}
