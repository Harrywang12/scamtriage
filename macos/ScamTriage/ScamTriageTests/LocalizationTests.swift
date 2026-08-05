import Foundation
import SwiftUI
import XCTest
@testable import ScamTriage

final class LocalizationTests: XCTestCase {
    private let translatedLocales = ["fr", "zh-Hans", "ar", "pa"]

    func testNativeStringCatalogIsCompleteForInitialLanguages() throws {
        let catalog = try loadCatalog()
        let strings = try XCTUnwrap(catalog["strings"] as? [String: Any])
        XCTAssertFalse(strings.isEmpty)

        for (key, rawEntry) in strings {
            let entry = try XCTUnwrap(rawEntry as? [String: Any], "Invalid entry for \(key)")
            let localizations = try XCTUnwrap(
                entry["localizations"] as? [String: Any],
                "No localizations for \(key)"
            )
            for locale in translatedLocales {
                let localization = try XCTUnwrap(
                    localizations[locale] as? [String: Any],
                    "Missing \(locale) translation for \(key)"
                )
                let unit = try XCTUnwrap(
                    localization["stringUnit"] as? [String: Any],
                    "Missing string unit for \(key) in \(locale)"
                )
                XCTAssertEqual(unit["state"] as? String, "translated", "\(key) in \(locale)")
                XCTAssertFalse(
                    (unit["value"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
                        .isEmpty ?? true,
                    "Empty \(locale) translation for \(key)"
                )
            }
        }
    }

    func testNativeCatalogCoversRequiredInterfaceStrings() throws {
        let strings = try XCTUnwrap(loadCatalog()["strings"] as? [String: Any])
        let requiredKeys: Set<String> = [
            "Scam Triage", "Private, offline message review", "Start Watching", "Resume",
            "Pause", "Stop", "Settings", "Check pasted text", "Paste Text", "Analyze",
            "Allow Screen Recording", "Request Access", "Open System Settings",
            "Choose What to Watch", "Capture source", "Choose Content", "Red flags",
            "Next step", "Source", "Confidence", "Language", "Explanation language",
            "English", "French", "Simplified Chinese", "Arabic", "Punjabi", "Privacy",
            "Processing", "Transport", "Developer", "Localization Diagnostics",
            "A language is not marked supported until every validation gate passes.",
            "Interface", "OCR", "Model output", "Native review", "Claim", "Not validated",
            "WATCHING", "WATCHING PAUSED", "Pause for Five Minutes",
            "Pause This Application", "Pause This Website", "Stop Watching",
            "Application allowlist", "Application denylist", "Privacy Diagnostics",
            "Capture state", "Selected displays", "Selected applications",
            "Connected browser extensions", "Retention state", "Inference backend",
            "Screenshot retention", "OCR text retention", "Analysis history",
            "Voice message", "Import Voice Message", "Close Session", "Analyze Transcript",
            "Timestamped transcript", "Detected language", "Processing state",
            "Audio is decoded and transcribed only on this Mac.",
            "Imported audio transcript", "Fired vishing categories", "Impersonation",
            "Threat", "Urgency", "Payment", "Secrecy", "Credential request",
            "Remote access", "Callback avoidance",
            "Transcript analysis finds conversational risk patterns; it does not verify a caller or a voice.",
        ]

        XCTAssertEqual(requiredKeys.subtracting(strings.keys), [])
    }

    func testEnglishIsTheSourceFallbackAndNoLanguageIsOverclaimed() throws {
        let catalog = try loadCatalog()
        XCTAssertEqual(catalog["sourceLanguage"] as? String, "en")
        XCTAssertTrue(AppLanguage.allCases.allSatisfy { !$0.qualification.mayClaimSupported })
        XCTAssertFalse(AppLanguage.punjabi.qualification.ocrBehaviorTested)
    }

    func testNativeCatalogUsesEnglishSourceWhenALocaleIsMissing() throws {
        let catalog = try loadCatalog()
        let strings = try XCTUnwrap(catalog["strings"] as? [String: Any])
        let settings = try XCTUnwrap(strings["Settings"] as? [String: Any])
        let localizations = try XCTUnwrap(settings["localizations"] as? [String: Any])

        XCTAssertEqual(catalog["sourceLanguage"] as? String, "en")
        XCTAssertNil(localizations["es"])
        let spanishValue = ((localizations["es"] as? [String: Any])?["stringUnit"]
            as? [String: Any])?["value"] as? String ?? "Settings"
        let frenchValue = try XCTUnwrap(
            ((localizations["fr"] as? [String: Any])?["stringUnit"]
                as? [String: Any])?["value"] as? String
        )
        XCTAssertEqual(spanishValue, "Settings")
        XCTAssertEqual(frenchValue, "Réglages")
    }

    private func loadCatalog() throws -> [String: Any] {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appending(path: "ScamTriage/Localizable.xcstrings")
        let data = try Data(contentsOf: url)
        return try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
    }
}
