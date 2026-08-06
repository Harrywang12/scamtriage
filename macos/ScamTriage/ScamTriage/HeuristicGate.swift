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
            HeuristicPattern("currency_amount_suffix", #"(?<![\p{L}\p{N}])\d(?:[\d \u00A0\u202F.,]*\d)?\s?(?:CA\$|CAD|USD|\$)(?![\p{L}\p{N}])"#),
            HeuristicPattern("payment_method", #"\b(?:gift\s+cards?|e-?transfers?|interac|bitcoin|cryptocurrency|crypto|wire\s+transfer)\b"#),
            HeuristicPattern("money_request", #"\b(?:pay(?:ment)?|fee|refund|deposit)\b"#),
            HeuristicPattern("payment_method_fr", #"\b(?:cartes?[- ]cadeaux?|virement(?:s)?(?:\s+Interac)?|bitcoin|cryptomonnaie)\b"#),
            HeuristicPattern("money_request_fr", #"\b(?:payer|paiement|frais|remboursement|dépôt)\b"#),
            HeuristicPattern("payment_zh", #"(?:礼品卡|禮品卡|转账|轉帳|比特币|比特幣|加密货币|加密貨幣|付款|支付|费用|費用|退款|押金)"#),
            HeuristicPattern("payment_ar", #"(?:بطاق(?:ة|ات)\s+هدايا|تحويل\s+(?:بنكي|مالي)|بيتكوين|عمل(?:ة|ات)\s+مشفرة|ادفع|الدفع|رسوم|استرداد|إيداع)"#),
            HeuristicPattern("payment_pa", #"(?:ਗਿਫਟ\s*ਕਾਰਡ|ਤੋਹਫ਼ਾ\s*ਕਾਰਡ|ਬੈਂਕ\s*ਟ੍ਰਾਂਸਫਰ|ਬਿਟਕੋਇਨ|ਕ੍ਰਿਪਟੋ|ਭੁਗਤਾਨ|ਪੈਸੇ|ਫੀਸ|ਰਿਫੰਡ)"#),
        ]
    )

    static let urgency = CategoryRule(
        category: .urgency,
        patterns: [
            HeuristicPattern("deadline_hours", #"\bwithin\s+\d+\s+hours?\b"#),
            HeuristicPattern("final_notice", #"\bfinal\s+(?:notice|warning|chance)\b"#),
            HeuristicPattern("act_now", #"\bact\s+now\b"#),
            HeuristicPattern("urgent_language", #"\b(?:immediately|urgent|expires?|suspended|deadline)\b"#),
            HeuristicPattern("deadline_hours_fr", #"\bdans\s+(?:les\s+)?\d+\s+heures?\b"#),
            HeuristicPattern("urgent_language_fr", #"\b(?:avis\s+final|avertissement\s+final|immédiatement|urgent(?:e)?|expire|suspendu(?:e)?|délai)\b"#),
            HeuristicPattern("urgent_language_zh", #"(?:\d+\s*小时内|\d+\s*小時內|最后通知|最後通知|立即|马上|馬上|紧急|緊急|暂停|暫停|截止)"#),
            HeuristicPattern("urgent_language_ar", #"(?:خلال\s+\d+\s+ساعة|إشعار\s+نهائي|تحذير\s+نهائي|فوراً|فورا|عاجل|تعليق|مهلة)"#),
            HeuristicPattern("urgent_language_pa", #"(?:\d+\s*ਘੰਟਿਆਂ?\s*(?:ਦੇ\s+)?ਵਿੱਚ|ਅੰਤਿਮ\s+ਨੋਟਿਸ|ਤੁਰੰਤ|ਹੁਣੇ|ਜ਼ਰੂਰੀ|ਮੁਅੱਤਲ|ਆਖਰੀ\s+ਮਿਤੀ)"#),
        ]
    )

    static let authority = CategoryRule(
        category: .authority,
        patterns: [
            HeuristicPattern("canadian_agency", #"\b(?:CRA|Canada\s+Revenue\s+Agency|IRCC|Immigration,?\s+Refugees\s+and\s+Citizenship\s+Canada|Service\s+Canada|CBSA|RCMP)\b"#),
            HeuristicPattern("law_enforcement", #"\b(?:police|warrant|arrest|deportation)\b"#),
            HeuristicPattern("cra_fr", #"\bARC\b"#, caseSensitive: true),
            HeuristicPattern("canadian_agency_fr", #"\b(?:Agence\s+du\s+revenu\s+du\s+Canada|Immigration,?\s+Réfugiés\s+et\s+Citoyenneté\s+Canada|Service\s+Canada|ASFC|GRC)\b"#),
            HeuristicPattern("law_enforcement_fr", #"\b(?:police|mandat|arrestation|expulsion)\b"#),
            HeuristicPattern("authority_zh", #"(?:加拿大税务局|加拿大稅務局|加拿大边境服务局|加拿大邊境服務局|加拿大皇家骑警|加拿大皇家騎警|警察|逮捕|驱逐出境|驅逐出境)"#),
            HeuristicPattern("authority_ar", #"(?:وكالة\s+الإيرادات\s+الكندية|دائرة\s+الهجرة\s+الكندية|خدمة\s+كندا|الشرطة|مذكرة\s+توقيف|اعتقال|ترحيل)"#),
            HeuristicPattern("authority_pa", #"(?:ਕੈਨੇਡਾ\s+ਰੈਵਨਿਊ\s+ਏਜੰਸੀ|ਕੈਨੇਡਾ\s+ਇਮੀਗ੍ਰੇਸ਼ਨ|ਸਰਵਿਸ\s+ਕੈਨੇਡਾ|ਪੁਲਿਸ|ਗ੍ਰਿਫ਼ਤਾਰੀ|ਦੇਸ਼\s+ਨਿਕਾਲਾ)"#),
        ]
    )

    static let credential = CategoryRule(
        category: .credential,
        patterns: [
            HeuristicPattern("credential_secret", #"\b(?:password|passcode|PIN|verification\s+code|one[- ]time\s+(?:code|password)|OTP)\b"#),
            HeuristicPattern("identity_document", #"\b(?:passport|social\s+insurance\s+number|SIN\s+(?:number|card)|void\s+cheque)\b"#),
            HeuristicPattern("standalone_sin", #"\bSIN\b"#, caseSensitive: true),
            HeuristicPattern("credential_fr", #"\b(?:mot\s+de\s+passe|code\s+d’accès|NIP|code\s+de\s+vérification|code\s+à\s+usage\s+unique|passeport|numéro\s+d’assurance\s+sociale|NAS)\b"#),
            HeuristicPattern("credential_zh", #"(?:密码|密碼|验证码|驗證碼|一次性密码|一次性密碼|护照|護照|社会保险号|社會保險號)"#),
            HeuristicPattern("credential_ar", #"(?:كلمة\s+المرور|رمز\s+التحقق|رمز\s+لمرة\s+واحدة|جواز\s+السفر|رقم\s+التأمين\s+الاجتماعي)"#),
            HeuristicPattern("credential_pa", #"(?:ਪਾਸਵਰਡ|ਪਿੰਨ|ਤਸਦੀਕ\s+ਕੋਡ|ਇੱਕ\s+ਵਾਰ\s+ਦਾ\s+ਕੋਡ|ਪਾਸਪੋਰਟ|ਸੋਸ਼ਲ\s+ਇੰਸ਼ੋਰੈਂਸ\s+ਨੰਬਰ)"#),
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
