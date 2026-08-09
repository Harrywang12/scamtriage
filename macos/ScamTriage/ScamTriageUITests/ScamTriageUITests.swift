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
        let app = launchFreshApp()

        XCTAssertTrue(app.descendants(matching: .any)["pageHero-home"].firstMatch.waitForExistence(timeout: 5))

        let startWatchingButton = app.buttons["startWatchingButton"].firstMatch
        XCTAssertTrue(startWatchingButton.waitForExistence(timeout: 5))

        app.buttons["Analyze"].firstMatch.click()
        XCTAssertTrue(app.descendants(matching: .any)["pageHero-analyze"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["pasteTextButton"].firstMatch.waitForExistence(timeout: 5))
        let editor = app.textViews["Text to analyze"].firstMatch
        XCTAssertTrue(editor.waitForExistence(timeout: 5))
        editor.click()
        editor.typeText("Lunch is at noon tomorrow.")

        app.buttons["analyzePasteButton"].firstMatch.click()

        let notice = app.descendants(matching: .any)["analysisNotice"].firstMatch
        XCTAssertTrue(notice.waitForExistence(timeout: 5))
        XCTAssertTrue(notice.exists)

        app.buttons["Voice"].firstMatch.click()
        XCTAssertTrue(app.descendants(matching: .any)["pageHero-voice"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(
            app.buttons["importVoiceMessageButton"].firstMatch.waitForExistence(timeout: 5)
        )
    }

    @MainActor
    func testEveryPrimaryPageHasItsOwnArtworkStage() throws {
        let app = launchFreshApp()

        let pages = [
            (button: "Home", artwork: "home"),
            (button: "Protect", artwork: "protect"),
            (button: "Analyze", artwork: "analyze"),
            (button: "Voice", artwork: "voice"),
            (button: "Privacy", artwork: "privacy"),
            (button: "Settings", artwork: "settings"),
        ]

        for page in pages {
            app.buttons[page.button].firstMatch.click()
            XCTAssertTrue(
                app.descendants(matching: .any)["pageHero-\(page.artwork)"]
                    .firstMatch.waitForExistence(timeout: 5),
                "Missing artwork stage for \(page.button)"
            )
            let screenshot = XCTAttachment(screenshot: app.screenshot())
            screenshot.name = "Page artwork - \(page.button)"
            screenshot.lifetime = .keepAlways
            add(screenshot)
        }
    }

    @MainActor
    func testProtectionReviewBannerOpensAnalyzeResult() throws {
        let app = launchFreshApp()

        app.buttons["Analyze"].firstMatch.click()
        let editor = app.textViews["Text to analyze"].firstMatch
        XCTAssertTrue(editor.waitForExistence(timeout: 5))
        editor.click()
        editor.typeText("CRA final notice: pay a $500 fee immediately.")
        app.buttons["analyzePasteButton"].firstMatch.click()
        XCTAssertTrue(
            app.descendants(matching: .any)["analysisResultCard"]
                .firstMatch.waitForExistence(timeout: 10)
        )

        app.buttons["Protect"].firstMatch.click()
        XCTAssertTrue(
            app.descendants(matching: .any)["protectionReviewResultBanner"]
                .firstMatch.waitForExistence(timeout: 5)
        )

        app.buttons["protectionReviewResultButton"].firstMatch.click()
        XCTAssertTrue(
            app.descendants(matching: .any)["pageHero-analyze"]
                .firstMatch.waitForExistence(timeout: 5)
        )
        XCTAssertTrue(app.descendants(matching: .any)["analysisResultCard"].firstMatch.exists)
    }

    @MainActor
    private func launchFreshApp() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += [
            "-outputLanguage", "en",
        ]
        app.launchEnvironment["SCAM_TRIAGE_MODEL_BACKEND"] = "fake"
        app.launchEnvironment["SCAM_TRIAGE_ASR_BACKEND"] = "fake"
        app.launch()
        app.activate()
        app.typeKey("n", modifierFlags: .command)
        return app
    }
}
