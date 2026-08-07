import Foundation

/// Explanation text the app renders for an analysis result.
///
/// Stage 2 returns identifiers, not prose. The local model is small enough that
/// asking it to write the explanation produced English text whatever language
/// was requested, which made Arabic and Punjabi results unusable, and it
/// invented concrete details such as phone numbers to call. Holding the wording
/// here keeps every supported language equally good and removes that risk.
///
/// These translations have not yet had native-speaker review, which is tracked
/// by `LanguageQualification.nativeSpeakerReviewed`.

/// A safe next step. Raw values match the sidecar's `next_step_id`.
nonisolated enum NextStep: String, CaseIterable, Sendable {
    case verifyWithOfficialContact = "verify_with_official_contact"
    case doNotPayOrSendMoney = "do_not_pay_or_send_money"
    case doNotShareCredentials = "do_not_share_credentials"
    case doNotOpenLink = "do_not_open_link"
    case endCallAndVerify = "end_call_and_verify"
    case checkOriginalMessage = "check_original_message"
    case verifyIndependently = "verify_independently"
    case noActionNeeded = "no_action_needed"

    func text(for language: AppLanguage) -> String {
        switch language {
        case .english: english
        case .french: french
        case .simplifiedChinese: simplifiedChinese
        case .arabic: arabic
        case .punjabi: punjabi
        }
    }

    private var english: String {
        switch self {
        case .verifyWithOfficialContact:
            "Contact the organization using a phone number from its official website."
        case .doNotPayOrSendMoney:
            "Do not pay or send money, and verify the request independently first."
        case .doNotShareCredentials:
            "Do not share passwords, codes, or identity documents in reply."
        case .doNotOpenLink:
            "Do not open the link. Reach the organization through its official website."
        case .endCallAndVerify:
            "End the call and contact the organization using an official number."
        case .checkOriginalMessage:
            "Check the original message or paste its text before taking action."
        case .verifyIndependently:
            "Verify the request independently before taking action."
        case .noActionNeeded:
            "No action needed. Verify unexpected requests independently."
        }
    }

    private var french: String {
        switch self {
        case .verifyWithOfficialContact:
            "Communiquez avec l’organisation au numéro indiqué sur son site officiel."
        case .doNotPayOrSendMoney:
            "Ne payez pas et n’envoyez pas d’argent. Vérifiez d’abord la demande de façon indépendante."
        case .doNotShareCredentials:
            "Ne communiquez pas de mots de passe, de codes ni de pièces d’identité en réponse."
        case .doNotOpenLink:
            "N’ouvrez pas le lien. Accédez à l’organisation par son site officiel."
        case .endCallAndVerify:
            "Mettez fin à l’appel et communiquez avec l’organisation à un numéro officiel."
        case .checkOriginalMessage:
            "Vérifiez le message d’origine ou collez son texte avant d’agir."
        case .verifyIndependently:
            "Vérifiez la demande de façon indépendante avant d’agir."
        case .noActionNeeded:
            "Aucune action requise. Vérifiez toute demande inattendue de façon indépendante."
        }
    }

    private var simplifiedChinese: String {
        switch self {
        case .verifyWithOfficialContact:
            "请使用该机构官方网站上的电话号码与其联系。"
        case .doNotPayOrSendMoney:
            "不要付款或转账，请先独立核实该请求。"
        case .doNotShareCredentials:
            "不要在回复中提供密码、验证码或身份证件。"
        case .doNotOpenLink:
            "不要打开该链接。请通过该机构的官方网站访问。"
        case .endCallAndVerify:
            "请结束通话，并使用官方号码与该机构联系。"
        case .checkOriginalMessage:
            "在采取行动前，请查看原始消息或粘贴其文本。"
        case .verifyIndependently:
            "在采取行动前，请独立核实该请求。"
        case .noActionNeeded:
            "无需采取行动。如遇意外请求，请独立核实。"
        }
    }

    private var arabic: String {
        switch self {
        case .verifyWithOfficialContact:
            "اتصل بالمؤسسة باستخدام رقم هاتف من موقعها الرسمي."
        case .doNotPayOrSendMoney:
            "لا تدفع ولا ترسل أموالاً، وتحقق من الطلب بشكل مستقل أولاً."
        case .doNotShareCredentials:
            "لا تشارك كلمات المرور أو الرموز أو وثائق الهوية في الرد."
        case .doNotOpenLink:
            "لا تفتح الرابط. تواصل مع المؤسسة عبر موقعها الرسمي."
        case .endCallAndVerify:
            "أنهِ المكالمة واتصل بالمؤسسة على رقم رسمي."
        case .checkOriginalMessage:
            "راجع الرسالة الأصلية أو الصق نصها قبل اتخاذ أي إجراء."
        case .verifyIndependently:
            "تحقق من الطلب بشكل مستقل قبل اتخاذ أي إجراء."
        case .noActionNeeded:
            "لا حاجة لاتخاذ إجراء. تحقق من الطلبات غير المتوقعة بشكل مستقل."
        }
    }

    private var punjabi: String {
        switch self {
        case .verifyWithOfficialContact:
            "ਸੰਸਥਾ ਦੀ ਅਧਿਕਾਰਤ ਵੈੱਬਸਾਈਟ ਉੱਤੇ ਦਿੱਤੇ ਨੰਬਰ ’ਤੇ ਉਸ ਨਾਲ ਸੰਪਰਕ ਕਰੋ।"
        case .doNotPayOrSendMoney:
            "ਭੁਗਤਾਨ ਨਾ ਕਰੋ ਅਤੇ ਪੈਸੇ ਨਾ ਭੇਜੋ। ਪਹਿਲਾਂ ਬੇਨਤੀ ਦੀ ਸੁਤੰਤਰ ਤੌਰ ’ਤੇ ਪੁਸ਼ਟੀ ਕਰੋ।"
        case .doNotShareCredentials:
            "ਜਵਾਬ ਵਿੱਚ ਪਾਸਵਰਡ, ਕੋਡ ਜਾਂ ਪਛਾਣ ਦਸਤਾਵੇਜ਼ ਸਾਂਝੇ ਨਾ ਕਰੋ।"
        case .doNotOpenLink:
            "ਲਿੰਕ ਨਾ ਖੋਲ੍ਹੋ। ਸੰਸਥਾ ਤੱਕ ਉਸ ਦੀ ਅਧਿਕਾਰਤ ਵੈੱਬਸਾਈਟ ਰਾਹੀਂ ਪਹੁੰਚੋ।"
        case .endCallAndVerify:
            "ਕਾਲ ਬੰਦ ਕਰੋ ਅਤੇ ਅਧਿਕਾਰਤ ਨੰਬਰ ’ਤੇ ਸੰਸਥਾ ਨਾਲ ਸੰਪਰਕ ਕਰੋ।"
        case .checkOriginalMessage:
            "ਕੋਈ ਕਦਮ ਚੁੱਕਣ ਤੋਂ ਪਹਿਲਾਂ ਅਸਲ ਸੁਨੇਹਾ ਦੇਖੋ ਜਾਂ ਉਸ ਦੀ ਲਿਖਤ ਪੇਸਟ ਕਰੋ।"
        case .verifyIndependently:
            "ਕੋਈ ਕਦਮ ਚੁੱਕਣ ਤੋਂ ਪਹਿਲਾਂ ਬੇਨਤੀ ਦੀ ਸੁਤੰਤਰ ਤੌਰ ’ਤੇ ਪੁਸ਼ਟੀ ਕਰੋ।"
        case .noActionNeeded:
            "ਕਿਸੇ ਕਦਮ ਦੀ ਲੋੜ ਨਹੀਂ। ਅਣਕਿਆਸੀਆਂ ਬੇਨਤੀਆਂ ਦੀ ਸੁਤੰਤਰ ਤੌਰ ’ਤੇ ਪੁਸ਼ਟੀ ਕਰੋ।"
        }
    }
}

/// Why a quoted phrase was flagged. Raw values match the sidecar's `reason_id`,
/// which is the Stage 1 gate category that matched the phrase.
nonisolated enum RedFlagReason: String, CaseIterable, Sendable {
    case money
    case urgency
    case authority
    case credential
    case link
    case impersonation
    case threat
    case payment
    case secrecy
    case remoteAccess = "remote_access"
    case callbackAvoidance = "callback_avoidance"

    func text(for language: AppLanguage) -> String {
        switch language {
        case .english: english
        case .french: french
        case .simplifiedChinese: simplifiedChinese
        case .arabic: arabic
        case .punjabi: punjabi
        }
    }

    private var english: String {
        switch self {
        case .money: "It contains a payment or money-related request."
        case .urgency: "It pressures you to act quickly."
        case .authority: "It invokes an authority or serious consequence."
        case .credential: "It asks for sensitive identity or account information."
        case .link: "It includes a destination that should be independently verified."
        case .impersonation: "The caller claims a trusted identity or relationship."
        case .threat: "The caller threatens a serious consequence."
        case .payment: "The caller requests money or an unusual payment method."
        case .secrecy: "The caller asks you to keep the request secret."
        case .remoteAccess: "The caller requests access to or control of a device."
        case .callbackAvoidance: "The caller discourages independent verification."
        }
    }

    private var french: String {
        switch self {
        case .money: "Le message contient une demande de paiement ou d’argent."
        case .urgency: "Le message vous presse d’agir rapidement."
        case .authority: "Le message invoque une autorité ou une conséquence grave."
        case .credential: "Le message demande des renseignements d’identité ou de compte sensibles."
        case .link: "Le message contient une destination à vérifier de façon indépendante."
        case .impersonation: "L’appelant prétend avoir une identité ou un lien de confiance."
        case .threat: "L’appelant menace d’une conséquence grave."
        case .payment: "L’appelant demande de l’argent ou un mode de paiement inhabituel."
        case .secrecy: "L’appelant vous demande de garder la demande secrète."
        case .remoteAccess: "L’appelant demande l’accès à un appareil ou son contrôle."
        case .callbackAvoidance: "L’appelant décourage toute vérification indépendante."
        }
    }

    private var simplifiedChinese: String {
        switch self {
        case .money: "其中包含付款或与钱有关的要求。"
        case .urgency: "它施压要求你尽快行动。"
        case .authority: "它搬出某个权威机构或严重后果。"
        case .credential: "它索取敏感的身份或账户信息。"
        case .link: "其中包含应当独立核实的网址。"
        case .impersonation: "来电者声称具有可信的身份或关系。"
        case .threat: "来电者威胁会造成严重后果。"
        case .payment: "来电者要求付款或使用异常的付款方式。"
        case .secrecy: "来电者要求你对此事保密。"
        case .remoteAccess: "来电者要求访问或控制设备。"
        case .callbackAvoidance: "来电者阻止你进行独立核实。"
        }
    }

    private var arabic: String {
        switch self {
        case .money: "تحتوي الرسالة على طلب دفع أو طلب متعلق بالمال."
        case .urgency: "تضغط عليك الرسالة للتصرف بسرعة."
        case .authority: "تستند الرسالة إلى جهة رسمية أو تهدد بعواقب خطيرة."
        case .credential: "تطلب الرسالة معلومات هوية أو حساب حساسة."
        case .link: "تتضمن الرسالة وجهة ينبغي التحقق منها بشكل مستقل."
        case .impersonation: "يدّعي المتصل هوية أو علاقة موثوقة."
        case .threat: "يهدد المتصل بعواقب خطيرة."
        case .payment: "يطلب المتصل أموالاً أو طريقة دفع غير معتادة."
        case .secrecy: "يطلب منك المتصل إبقاء الأمر سراً."
        case .remoteAccess: "يطلب المتصل الوصول إلى جهاز أو التحكم فيه."
        case .callbackAvoidance: "يثني المتصل عن التحقق المستقل."
        }
    }

    private var punjabi: String {
        switch self {
        case .money: "ਇਸ ਵਿੱਚ ਭੁਗਤਾਨ ਜਾਂ ਪੈਸੇ ਨਾਲ ਸਬੰਧਤ ਬੇਨਤੀ ਹੈ।"
        case .urgency: "ਇਹ ਤੁਹਾਡੇ ’ਤੇ ਜਲਦੀ ਕਦਮ ਚੁੱਕਣ ਦਾ ਦਬਾਅ ਪਾਉਂਦਾ ਹੈ।"
        case .authority: "ਇਹ ਕਿਸੇ ਅਧਿਕਾਰੀ ਜਾਂ ਗੰਭੀਰ ਨਤੀਜੇ ਦਾ ਹਵਾਲਾ ਦਿੰਦਾ ਹੈ।"
        case .credential: "ਇਹ ਸੰਵੇਦਨਸ਼ੀਲ ਪਛਾਣ ਜਾਂ ਖਾਤੇ ਦੀ ਜਾਣਕਾਰੀ ਮੰਗਦਾ ਹੈ।"
        case .link: "ਇਸ ਵਿੱਚ ਅਜਿਹਾ ਪਤਾ ਹੈ ਜਿਸ ਦੀ ਸੁਤੰਤਰ ਤੌਰ ’ਤੇ ਪੁਸ਼ਟੀ ਹੋਣੀ ਚਾਹੀਦੀ ਹੈ।"
        case .impersonation: "ਕਾਲ ਕਰਨ ਵਾਲਾ ਭਰੋਸੇਯੋਗ ਪਛਾਣ ਜਾਂ ਰਿਸ਼ਤੇ ਦਾ ਦਾਅਵਾ ਕਰਦਾ ਹੈ।"
        case .threat: "ਕਾਲ ਕਰਨ ਵਾਲਾ ਗੰਭੀਰ ਨਤੀਜੇ ਦੀ ਧਮਕੀ ਦਿੰਦਾ ਹੈ।"
        case .payment: "ਕਾਲ ਕਰਨ ਵਾਲਾ ਪੈਸੇ ਜਾਂ ਅਸਾਧਾਰਨ ਭੁਗਤਾਨ ਤਰੀਕਾ ਮੰਗਦਾ ਹੈ।"
        case .secrecy: "ਕਾਲ ਕਰਨ ਵਾਲਾ ਤੁਹਾਨੂੰ ਇਹ ਗੱਲ ਗੁਪਤ ਰੱਖਣ ਲਈ ਕਹਿੰਦਾ ਹੈ।"
        case .remoteAccess: "ਕਾਲ ਕਰਨ ਵਾਲਾ ਡਿਵਾਈਸ ਤੱਕ ਪਹੁੰਚ ਜਾਂ ਕੰਟਰੋਲ ਮੰਗਦਾ ਹੈ।"
        case .callbackAvoidance: "ਕਾਲ ਕਰਨ ਵਾਲਾ ਸੁਤੰਤਰ ਪੁਸ਼ਟੀ ਤੋਂ ਰੋਕਦਾ ਹੈ।"
        }
    }
}
