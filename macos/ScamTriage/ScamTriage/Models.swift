import Foundation

enum AppStatus: String, CaseIterable, Sendable {
    case stopped
    case requestingPermission
    case watching
    case paused
    case loadingModel
    case processing
    case warning
    case error

    var title: LocalizedStringResource {
        switch self {
        case .stopped: "Stopped"
        case .requestingPermission: "Screen Recording permission needed"
        case .watching: "Watching"
        case .paused: "Paused"
        case .loadingModel: "Loading local model"
        case .processing: "Analyzing locally"
        case .warning: "Review this result"
        case .error: "Action needed"
        }
    }
}

nonisolated struct AnalysisNotice: Equatable, Sendable {
    enum Kind: Equatable, Sendable {
        case noStrongSignals
        case noReadableText
        case unchanged
        case temporarilyDeferred
        case higherPrioritySource
    }

    let kind: Kind
    let source: InputSource
    let matchedCategories: [String]

    func title(for language: AppLanguage) -> String {
        localizedText(for: language).title
    }

    func detail(for language: AppLanguage) -> String {
        localizedText(for: language).detail
    }

    private func localizedText(for language: AppLanguage) -> (title: String, detail: String) {
        switch (kind, language) {
        case (.noStrongSignals, .french):
            ("Vérification terminée", "Aucun ensemble clair de signaux d’arnaque n’a été détecté. Cela ne garantit pas que le contenu est sûr.")
        case (.noStrongSignals, .simplifiedChinese):
            ("检查完成", "未检测到明确的诈骗信号组合。这并不保证内容安全。")
        case (.noStrongSignals, .arabic):
            ("اكتمل الفحص", "لم يتم اكتشاف مجموعة واضحة من مؤشرات الاحتيال. هذا لا يضمن أن المحتوى آمن.")
        case (.noStrongSignals, .punjabi):
            ("ਜਾਂਚ ਪੂਰੀ ਹੋਈ", "ਠੱਗੀ ਦੇ ਸੰਕੇਤਾਂ ਦਾ ਕੋਈ ਸਪਸ਼ਟ ਸਮੂਹ ਨਹੀਂ ਮਿਲਿਆ। ਇਹ ਸਮੱਗਰੀ ਦੇ ਸੁਰੱਖਿਅਤ ਹੋਣ ਦੀ ਗਾਰੰਟੀ ਨਹੀਂ ਹੈ।")
        case (.noReadableText, .french):
            ("Aucun texte lisible", "La zone modifiée a été vérifiée, mais Vision n’y a trouvé aucun texte lisible.")
        case (.noReadableText, .simplifiedChinese):
            ("未发现可读文字", "已检查变化区域，但 Vision 未找到可读文字。")
        case (.noReadableText, .arabic):
            ("لم يتم العثور على نص مقروء", "تم فحص المنطقة المتغيرة، لكن Vision لم يعثر على نص مقروء.")
        case (.noReadableText, .punjabi):
            ("ਪੜ੍ਹਨਯੋਗ ਲਿਖਤ ਨਹੀਂ ਮਿਲੀ", "ਬਦਲੇ ਹੋਏ ਖੇਤਰ ਦੀ ਜਾਂਚ ਕੀਤੀ ਗਈ, ਪਰ Vision ਨੂੰ ਪੜ੍ਹਨਯੋਗ ਲਿਖਤ ਨਹੀਂ ਮਿਲੀ।")
        case (.unchanged, .french):
            ("Déjà vérifié", "Ce contenu inchangé n’a pas été analysé une seconde fois. Le résultat précédent est conservé.")
        case (.unchanged, .simplifiedChinese):
            ("已检查", "相同内容不会被重复分析。之前的结果会继续显示。")
        case (.unchanged, .arabic):
            ("تم فحصه مسبقاً", "لم تتم إعادة تحليل المحتوى نفسه. تظل النتيجة السابقة ظاهرة.")
        case (.unchanged, .punjabi):
            ("ਪਹਿਲਾਂ ਹੀ ਜਾਂਚਿਆ ਗਿਆ", "ਇੱਕੋ ਸਮੱਗਰੀ ਦਾ ਦੁਬਾਰਾ ਵਿਸ਼ਲੇਸ਼ਣ ਨਹੀਂ ਕੀਤਾ ਗਿਆ। ਪਿਛਲਾ ਨਤੀਜਾ ਦਿਖਾਈ ਦਿੰਦਾ ਰਹੇਗਾ।")
        case (.temporarilyDeferred, .french):
            ("Nouvelle vérification bientôt", "Une analyse récente vient de se terminer. Attendez quelques secondes avant de réessayer.")
        case (.temporarilyDeferred, .simplifiedChinese):
            ("请稍后重新检查", "最近一次分析刚完成。请等待几秒后重试。")
        case (.temporarilyDeferred, .arabic):
            ("أعد الفحص بعد قليل", "اكتمل تحليل حديث للتو. انتظر بضع ثوانٍ قبل المحاولة مرة أخرى.")
        case (.temporarilyDeferred, .punjabi):
            ("ਥੋੜ੍ਹੀ ਦੇਰ ਬਾਅਦ ਮੁੜ ਜਾਂਚੋ", "ਹਾਲ ਹੀ ਦਾ ਵਿਸ਼ਲੇਸ਼ਣ ਹੁਣੇ ਪੂਰਾ ਹੋਇਆ ਹੈ। ਦੁਬਾਰਾ ਕੋਸ਼ਿਸ਼ ਕਰਨ ਤੋਂ ਪਹਿਲਾਂ ਕੁਝ ਸਕਿੰਟ ਉਡੀਕੋ।")
        case (.higherPrioritySource, .french):
            ("Source plus précise utilisée", "Le même contenu provenant du navigateur a priorité sur l’OCR de l’écran.")
        case (.higherPrioritySource, .simplifiedChinese):
            ("已使用更精确的来源", "来自浏览器的相同内容优先于屏幕 OCR。")
        case (.higherPrioritySource, .arabic):
            ("تم استخدام مصدر أدق", "المحتوى نفسه من المتصفح له أولوية على التعرف الضوئي لنص الشاشة.")
        case (.higherPrioritySource, .punjabi):
            ("ਵਧੇਰੇ ਸਹੀ ਸਰੋਤ ਵਰਤਿਆ ਗਿਆ", "ਬਰਾਊਜ਼ਰ ਤੋਂ ਮਿਲੀ ਇੱਕੋ ਸਮੱਗਰੀ ਨੂੰ ਸਕ੍ਰੀਨ OCR ਉੱਤੇ ਤਰਜੀਹ ਦਿੱਤੀ ਜਾਂਦੀ ਹੈ।")
        case (.noStrongSignals, .english):
            ("Check complete", "No clear combination of scam signals was detected. This is not a guarantee that the content is safe.")
        case (.noReadableText, .english):
            ("No readable text found", "The changed area was checked, but Vision did not find readable text in it.")
        case (.unchanged, .english):
            ("Already checked", "The same content was not analyzed twice. The previous result remains visible.")
        case (.temporarilyDeferred, .english):
            ("Check again shortly", "A recent analysis just completed. Wait a few seconds before trying again.")
        case (.higherPrioritySource, .english):
            ("More precise source used", "Matching browser content takes priority over screen OCR.")
        }
    }
}

nonisolated enum InputSource: String, Codable, Sendable {
    case pastedText = "pasted_text"
    case accessibilityText = "accessibility_text"
    case screenOCR = "screen_ocr"
    case manualScan = "manual_scan"
    case browserDOMReservedForFutureUse = "browser_dom_reserved_for_future_use"
    case audioTranscriptReservedForFutureUse = "audio_transcript_reserved_for_future_use"

    var displayName: LocalizedStringResource {
        switch self {
        case .pastedText: "Pasted text"
        case .accessibilityText: "Accessibility text"
        case .screenOCR: "Screen OCR"
        case .manualScan: "Manual scan"
        case .browserDOMReservedForFutureUse: "Browser DOM"
        case .audioTranscriptReservedForFutureUse: "Imported audio transcript"
        }
    }
}

nonisolated enum BrowserContentKind: String, Codable, Equatable, Sendable {
    case visiblePage = "visible_page"
    case pdf
    case permissionDialog = "permission_dialog"
    case image
    case extensionRestrictedPage = "extension_restricted_page"
}

nonisolated enum BrowserExtensionConnection: String, Codable, Equatable, Sendable {
    case connected
    case disconnected
}

nonisolated struct InputMetadata: Codable, Equatable, Sendable {
    let ocrConfidence: Double?
    let asrConfidence: Double?
    let categoriesFromGate: [String]
    let audioStartSeconds: Double?
    let audioEndSeconds: Double?
    let isLowConfidence: Bool
    let gateEvidence: [String: [String]]
    let browserContentKind: BrowserContentKind?
    let browserExtensionConnection: BrowserExtensionConnection?
    let sourceSpecific: [String: String]

    init(
        ocrConfidence: Double? = nil,
        asrConfidence: Double? = nil,
        categoriesFromGate: [String] = [],
        audioStartSeconds: Double? = nil,
        audioEndSeconds: Double? = nil,
        isLowConfidence: Bool = false,
        gateEvidence: [String: [String]] = [:],
        browserContentKind: BrowserContentKind? = nil,
        browserExtensionConnection: BrowserExtensionConnection? = nil,
        sourceSpecific: [String: String] = [:]
    ) {
        self.ocrConfidence = ocrConfidence
        self.asrConfidence = asrConfidence
        self.categoriesFromGate = categoriesFromGate
        self.audioStartSeconds = audioStartSeconds
        self.audioEndSeconds = audioEndSeconds
        self.isLowConfidence = isLowConfidence
        self.gateEvidence = gateEvidence
        self.browserContentKind = browserContentKind
        self.browserExtensionConnection = browserExtensionConnection
        self.sourceSpecific = sourceSpecific
    }

    enum CodingKeys: String, CodingKey {
        case ocrConfidence = "ocr_confidence"
        case asrConfidence = "asr_confidence"
        case categoriesFromGate = "categories_from_gate"
        case audioStartSeconds = "audio_start_seconds"
        case audioEndSeconds = "audio_end_seconds"
        case isLowConfidence = "is_low_confidence"
        case gateEvidence = "gate_evidence"
        case browserContentKind = "browser_content_kind"
        case browserExtensionConnection = "browser_extension_connection"
        case sourceSpecific = "source_specific"
    }
}

nonisolated struct InputEvent: Codable, Equatable, Sendable {
    let schemaVersion: Int
    let requestID: UUID
    let source: InputSource
    let capturedAt: Date
    let applicationBundleID: String?
    let windowID: String?
    let windowTitle: String?
    let browserTabID: String?
    let displayID: String?
    let url: String?
    /// Original in-memory content used for evidence and display.
    let text: String
    /// Unicode-normalized, whitespace-collapsed content with original case preserved.
    let normalizedText: String
    let language: String
    let metadata: InputMetadata

    init(
        schemaVersion: Int = 1,
        requestID: UUID = UUID(),
        source: InputSource,
        capturedAt: Date = Date(),
        applicationBundleID: String? = nil,
        windowID: String? = nil,
        windowTitle: String? = nil,
        browserTabID: String? = nil,
        displayID: String? = nil,
        url: String? = nil,
        text: String,
        normalizedText: String? = nil,
        language: String = "auto",
        metadata: InputMetadata = InputMetadata()
    ) {
        self.schemaVersion = schemaVersion
        self.requestID = requestID
        self.source = source
        self.capturedAt = capturedAt
        self.applicationBundleID = applicationBundleID
        self.windowID = windowID
        self.windowTitle = windowTitle
        self.browserTabID = browserTabID
        self.displayID = displayID
        self.url = url
        self.text = text
        self.normalizedText = normalizedText ?? TextNormalizer.normalize(text)
        self.language = language
        self.metadata = metadata
    }

    enum CodingKeys: String, CodingKey {
        case schemaVersion = "schema_version"
        case requestID = "request_id"
        case source
        case capturedAt = "captured_at"
        case applicationBundleID = "application_bundle_id"
        case windowID = "window_id"
        case windowTitle = "window_title"
        case browserTabID = "browser_tab_id"
        case displayID = "display_id"
        case url
        case text
        case normalizedText = "normalized_text"
        case language
        case metadata
    }

    func normalizedForBroker() -> InputEvent {
        InputEvent(
            schemaVersion: schemaVersion,
            requestID: requestID,
            source: source,
            capturedAt: capturedAt,
            applicationBundleID: applicationBundleID,
            windowID: windowID,
            windowTitle: windowTitle,
            browserTabID: browserTabID,
            displayID: displayID,
            url: url,
            text: text,
            normalizedText: TextNormalizer.normalize(text),
            language: language,
            metadata: metadata
        )
    }

    func withGateResult(_ gateResult: GateResult, lowConfidence: Bool) -> InputEvent {
        InputEvent(
            schemaVersion: schemaVersion,
            requestID: requestID,
            source: source,
            capturedAt: capturedAt,
            applicationBundleID: applicationBundleID,
            windowID: windowID,
            windowTitle: windowTitle,
            browserTabID: browserTabID,
            displayID: displayID,
            url: url,
            text: text,
            normalizedText: normalizedText,
            language: language,
            metadata: InputMetadata(
                ocrConfidence: metadata.ocrConfidence,
                asrConfidence: metadata.asrConfidence,
                categoriesFromGate: gateResult.firedCategories.map(\.rawValue),
                audioStartSeconds: metadata.audioStartSeconds,
                audioEndSeconds: metadata.audioEndSeconds,
                isLowConfidence: lowConfidence,
                gateEvidence: gateResult.categoryEvidence.reduce(into: [:]) { result, item in
                    result[item.key.rawValue] = item.value.map(\.quote)
                },
                browserContentKind: metadata.browserContentKind,
                browserExtensionConnection: metadata.browserExtensionConnection,
                sourceSpecific: metadata.sourceSpecific
            )
        )
    }

    func withURL(_ mergedURL: String?) -> InputEvent {
        guard url == nil, let mergedURL else { return self }
        return InputEvent(
            schemaVersion: schemaVersion,
            requestID: requestID,
            source: source,
            capturedAt: capturedAt,
            applicationBundleID: applicationBundleID,
            windowID: windowID,
            windowTitle: windowTitle,
            browserTabID: browserTabID,
            displayID: displayID,
            url: mergedURL,
            text: text,
            normalizedText: normalizedText,
            language: language,
            metadata: metadata
        )
    }
}

nonisolated enum Verdict: String, Codable, Sendable {
    case scam = "SCAM"
    case suspicious = "SUSPICIOUS"
    case safe = "SAFE"
    case uncertain = "UNCERTAIN"

    var displayName: LocalizedStringResource {
        switch self {
        case .scam: "Scam"
        case .suspicious: "Suspicious"
        case .safe: "Safe"
        case .uncertain: "Uncertain"
        }
    }
}

nonisolated struct RedFlag: Codable, Equatable, Identifiable, Sendable {
    let quote: String
    let reason: String
    let reasonID: String?
    let startSeconds: Double?
    let endSeconds: Double?

    var id: String { "\(quote)|\(reason)" }

    init(
        quote: String,
        reason: String,
        reasonID: String? = nil,
        startSeconds: Double? = nil,
        endSeconds: Double? = nil
    ) {
        self.quote = quote
        self.reason = reason
        self.reasonID = reasonID
        self.startSeconds = startSeconds
        self.endSeconds = endSeconds
    }

    enum CodingKeys: String, CodingKey {
        case quote
        case reason
        case reasonID = "reason_id"
        case startSeconds = "start_seconds"
        case endSeconds = "end_seconds"
    }

    /// The reason in the reader's language, falling back to the English text the
    /// sidecar supplies when an identifier is missing or unrecognized.
    func localizedReason(for language: AppLanguage) -> String {
        guard let reasonID,
              let localized = RedFlagReason(rawValue: reasonID)?.text(for: language)
        else { return reason }
        return localized
    }
}

nonisolated struct ScamAnalysisResult: Codable, Equatable, Sendable {
    let verdict: Verdict
    let scamType: String
    let redFlags: [RedFlag]
    let nextStep: String
    let nextStepID: String?
    let language: String
    let confidence: Double
    let source: InputSource
    let gateCategories: [String]

    enum CodingKeys: String, CodingKey {
        case verdict
        case scamType = "scam_type"
        case redFlags = "red_flags"
        case nextStep = "next_step"
        case nextStepID = "next_step_id"
        case language
        case confidence
        case source
        case gateCategories = "gate_categories"
    }

    init(
        verdict: Verdict,
        scamType: String,
        redFlags: [RedFlag],
        nextStep: String,
        nextStepID: String? = nil,
        language: String,
        confidence: Double,
        source: InputSource,
        gateCategories: [String]
    ) {
        self.verdict = verdict
        self.scamType = scamType
        self.redFlags = redFlags
        self.nextStep = nextStep
        self.nextStepID = nextStepID
        self.language = language
        self.confidence = confidence
        self.source = source
        self.gateCategories = gateCategories
    }

    /// The safe next step in the reader's language.
    ///
    /// The local model chooses an identifier rather than writing advice. At this
    /// model size, generated advice came back in English whatever language was
    /// requested, and it invented specific phone numbers to call.
    func localizedNextStep(for language: AppLanguage) -> String {
        guard let nextStepID,
              let localized = NextStep(rawValue: nextStepID)?.text(for: language)
        else { return nextStep }
        return localized
    }

    var localizedScamType: LocalizedStringResource? {
        switch scamType.lowercased() {
        case "government impersonation", "authority impersonation":
            "Government impersonation"
        case "immigration fraud":
            "Immigration fraud"
        case "banking fraud":
            "Banking fraud"
        case "job fraud":
            "Job fraud"
        case "rental fraud":
            "Rental fraud"
        case "phishing or credential theft", "credential theft":
            "Phishing or credential theft"
        case "payment scam":
            "Payment scam"
        case "other scam":
            "Other scam"
        case "suspicious message":
            "Suspicious message"
        case "no strong scam indicators", "no specific scam pattern detected":
            "No strong scam indicators"
        case "insufficient evidence":
            "Insufficient evidence"
        case "low-confidence ocr":
            "Low-confidence OCR"
        case "limited warning context":
            "Limited warning context"
        default:
            nil
        }
    }
}

/// The instant first phase of a pasted-text analysis.
///
/// Built from the deterministic Stage 1 gate, which returns in microseconds, so
/// the user sees matched evidence immediately while local Stage 2 inference
/// (several seconds on CPU) refines the verdict. Quotes come from the gate and
/// therefore always occur verbatim in the input.
nonisolated struct PreliminaryAnalysis: Equatable, Sendable {
    let redFlags: [RedFlag]

    init?(gateResult: GateResult) {
        guard gateResult.escalated else { return nil }
        var flags: [RedFlag] = []
        for category in Stage1Category.allCases {
            guard let evidence = gateResult.categoryEvidence[category]?.first else { continue }
            let reasonID = category.rawValue
            flags.append(
                RedFlag(
                    quote: evidence.quote,
                    reason: RedFlagReason(rawValue: reasonID)?.text(for: .english)
                        ?? reasonID,
                    reasonID: reasonID
                )
            )
            if flags.count == 3 { break }
        }
        redFlags = flags
    }
}
