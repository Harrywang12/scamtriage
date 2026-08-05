import CryptoKit
import Foundation

nonisolated enum TextNormalizer {
    static func normalize(_ text: String) -> String {
        let unicodeNormalized = text.precomposedStringWithCanonicalMapping
        return unicodeNormalized
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }

    static func matchingText(_ text: String) -> String {
        normalize(text).lowercased(with: Locale(identifier: "en_US_POSIX"))
    }

    static func normalizedHash(_ text: String) -> String {
        SHA256.hash(data: Data(matchingText(text).utf8))
            .map { String(format: "%02x", $0) }
            .joined()
    }
}
