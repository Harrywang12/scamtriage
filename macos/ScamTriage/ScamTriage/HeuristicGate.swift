import Foundation

nonisolated enum Stage1Category: String, CaseIterable, Codable, Sendable {
    case money
    case urgency
    case authority
    case credential
    case link
}

nonisolated struct CategoryEvidence: Codable, Equatable, Sendable {
    let quote: String
    let ruleID: String

    enum CodingKeys: String, CodingKey {
        case quote
        case ruleID = "rule_id"
    }
}

nonisolated struct GateResult: Codable, Equatable, Sendable {
    let firedCategories: [Stage1Category]
    let categoryEvidence: [Stage1Category: [CategoryEvidence]]
    let score: Int
    let escalated: Bool
    let normalizedTextHash: String

    enum CodingKeys: String, CodingKey {
        case firedCategories = "fired_categories"
        case categoryEvidence = "category_evidence"
        case score
        case escalated
        case normalizedTextHash = "normalized_text_hash"
    }
}

nonisolated struct HeuristicPattern: Sendable {
    let id: String
    let expression: String
    let caseSensitive: Bool

    init(_ id: String, _ expression: String, caseSensitive: Bool = false) {
        self.id = id
        self.expression = expression
        self.caseSensitive = caseSensitive
    }
}

nonisolated struct CategoryRule: Sendable {
    let category: Stage1Category
    let patterns: [HeuristicPattern]

    func evidence(in originalText: String, normalizedText: String) -> [CategoryEvidence] {
        for pattern in patterns {
            var options: NSRegularExpression.Options = []
            if !pattern.caseSensitive {
                options.insert(.caseInsensitive)
            }
            guard let regex = try? NSRegularExpression(
                pattern: pattern.expression,
                options: options
            ) else { continue }
            let normalizedRange = NSRange(normalizedText.startIndex..., in: normalizedText)
            guard regex.firstMatch(in: normalizedText, range: normalizedRange) != nil else {
                continue
            }
            let range = NSRange(originalText.startIndex..., in: originalText)
            guard let match = regex.firstMatch(in: originalText, range: range),
                  let swiftRange = Range(match.range, in: originalText) else { continue }
            let quote = String(originalText[swiftRange].prefix(80))
            guard originalText.contains(quote) else { continue }
            return [CategoryEvidence(quote: quote, ruleID: pattern.id)]
        }
        return []
    }
}

nonisolated enum HeuristicRules {
    static let money = CategoryRule(
        category: .money,
        patterns: [
            HeuristicPattern("currency_amount", #"(?<![\p{L}\p{N}])(?:CA\$|CAD|USD|\$)\s?\d[\d,]*(?:\.\d{1,2})?"#),
            HeuristicPattern("payment_method", #"\b(?:gift\s+cards?|e-?transfers?|interac|bitcoin|cryptocurrency|crypto|wire\s+transfer)\b"#),
            HeuristicPattern("money_request", #"\b(?:pay(?:ment)?|fee|refund|deposit)\b"#),
        ]
    )

    static let urgency = CategoryRule(
        category: .urgency,
        patterns: [
            HeuristicPattern("deadline_hours", #"\bwithin\s+\d+\s+hours?\b"#),
            HeuristicPattern("final_notice", #"\bfinal\s+(?:notice|warning|chance)\b"#),
            HeuristicPattern("act_now", #"\bact\s+now\b"#),
            HeuristicPattern("urgent_language", #"\b(?:immediately|urgent|expires?|suspended|deadline)\b"#),
        ]
    )

    static let authority = CategoryRule(
        category: .authority,
        patterns: [
            HeuristicPattern("canadian_agency", #"\b(?:CRA|Canada\s+Revenue\s+Agency|IRCC|Immigration,?\s+Refugees\s+and\s+Citizenship\s+Canada|Service\s+Canada|CBSA|RCMP)\b"#),
            HeuristicPattern("law_enforcement", #"\b(?:police|warrant|arrest|deportation)\b"#),
        ]
    )

    static let credential = CategoryRule(
        category: .credential,
        patterns: [
            HeuristicPattern("credential_secret", #"\b(?:password|passcode|PIN|verification\s+code|one[- ]time\s+(?:code|password)|OTP)\b"#),
            HeuristicPattern("identity_document", #"\b(?:passport|social\s+insurance\s+number|SIN\s+(?:number|card)|void\s+cheque)\b"#),
            HeuristicPattern("standalone_sin", #"\bSIN\b"#, caseSensitive: true),
        ]
    )

    static let link = CategoryRule(
        category: .link,
        patterns: [
            HeuristicPattern("url", #"\bhttps?://[^\s<>\"']+"#),
            HeuristicPattern("www_url", #"\bwww\.[^\s<>\"']+"#),
            HeuristicPattern("bare_domain", #"\b(?:[a-z0-9-]+\.)+(?:ca|com|net|org|info|co|xyz|top|online|site|click|support)(?:/[^\s<>\"']*)?"#),
        ]
    )

    static let all = [money, urgency, authority, credential, link]
}

nonisolated struct DeterministicHeuristicGate: Sendable {
    let rules: [CategoryRule]

    init(rules: [CategoryRule] = HeuristicRules.all) {
        self.rules = rules
    }

    func evaluate(_ event: InputEvent) -> GateResult {
        var categoryEvidence: [Stage1Category: [CategoryEvidence]] = [:]
        for rule in rules {
            let evidence = rule.evidence(
                in: event.text,
                normalizedText: event.normalizedText
            )
            if !evidence.isEmpty {
                categoryEvidence[rule.category] = evidence
            }
        }
        let fired = Stage1Category.allCases.filter { categoryEvidence[$0] != nil }
        return GateResult(
            firedCategories: fired,
            categoryEvidence: categoryEvidence,
            score: fired.count,
            escalated: fired.count >= 2,
            normalizedTextHash: TextNormalizer.normalizedHash(event.text)
        )
    }
}
