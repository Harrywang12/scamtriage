import Foundation
import SwiftUI

enum AppLanguage: String, CaseIterable, Identifiable, Sendable {
    case english = "en"
    case french = "fr"
    case simplifiedChinese = "zh-Hans"
    case arabic = "ar"
    case punjabi = "pa"

    static let storageKey = "outputLanguage"

    var id: String { rawValue }

    var displayName: LocalizedStringResource {
        switch self {
        case .english: "English"
        case .french: "French"
        case .simplifiedChinese: "Simplified Chinese"
        case .arabic: "Arabic"
        case .punjabi: "Punjabi"
        }
    }

    var locale: Locale {
        Locale(identifier: rawValue)
    }

    var layoutDirection: LayoutDirection {
        self == .arabic ? .rightToLeft : .leftToRight
    }

    static func saved(in defaults: UserDefaults = .standard) -> AppLanguage {
        guard let value = defaults.string(forKey: storageKey),
              let language = AppLanguage(rawValue: value) else {
            return .english
        }
        return language
    }

    var qualification: LanguageQualification {
        LanguageQualification(
            interfaceStringsComplete: true,
            ocrBehaviorTested: self != .punjabi,
            modelOutputContractTested: true,
            nativeSpeakerReviewed: false
        )
    }
}

struct LanguageQualification: Equatable, Sendable {
    let interfaceStringsComplete: Bool
    let ocrBehaviorTested: Bool
    let modelOutputContractTested: Bool
    let nativeSpeakerReviewed: Bool

    var mayClaimSupported: Bool {
        interfaceStringsComplete
            && ocrBehaviorTested
            && modelOutputContractTested
            && nativeSpeakerReviewed
    }
}
