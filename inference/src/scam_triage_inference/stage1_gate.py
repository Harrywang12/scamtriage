"""Deterministic Stage 1 heuristic gate.

A faithful Python port of the Swift gate that ships in the macOS app:

* ``macos/ScamTriage/ScamTriage/HeuristicGate.swift``
* ``macos/ScamTriage/ScamTriage/TextNormalization.swift``

The Swift copy stays the source of truth. This module exists so the evaluation
harness and the inference sidecar can reproduce Stage 1 on a machine without
Xcode, and so the quoted red flags the product shows a user can be regenerated
off a Mac. Behaviour is matched deliberately, including the parts that look
redundant; see the notes on ``CategoryRule.evidence``.

Known divergences from the Swift original, all argued in the porting notes:

1. Swift's ``\\p{L}`` / ``\\p{N}`` are unavailable in stdlib ``re``. Both
   occurrences are inside the character class ``[\\p{L}\\p{N}]``, replaced with
   ``[^\\W_]`` (a Unicode word character that is not an underscore).
2. ``String.prefix(80)`` counts extended grapheme clusters; ``str[:80]`` counts
   code points. The two agree unless a match longer than 80 units contains a
   combining mark. Every literal alternative in the rule table is at most 14
   characters, so passing 80 needs a long ``\\d+`` or ``\\s+`` run, and digits
   and whitespace are one cluster per code point. Contrived input (an Indic
   literal padded with a 70-space run) can still diverge; realistic input
   cannot. Over ``evaluation/corpus.jsonl`` the single truncation that fires is
   on an ASCII URL, where the two counts are identical.
3. Foundation's ``.whitespacesAndNewlines`` is spelled out explicitly here
   rather than relying on ``str.split()``, which additionally treats
   U+001C-U+001F as whitespace.
"""

from __future__ import annotations

import hashlib
import re
import unicodedata
from dataclasses import dataclass, field
from enum import StrEnum

QUOTE_CHARACTER_LIMIT = 80

# Foundation's CharacterSet.whitespacesAndNewlines: Unicode general categories
# Zs/Zl/Zp, plus U+0009-U+000D and U+0085. Python's bare str.split() also
# consumes U+001C-U+001F, which Foundation does not, so the set is explicit.
_WHITESPACE_AND_NEWLINES = re.compile(
    r"[\t\n\u000b\f\r\u0085\u0020\u00a0\u1680\u2000-\u200a\u2028\u2029\u202f\u205f\u3000]+"
)


class Stage1Category(StrEnum):
    """Mirrors the Swift ``Stage1Category``. Declaration order is load-bearing."""

    MONEY = "money"
    URGENCY = "urgency"
    AUTHORITY = "authority"
    CREDENTIAL = "credential"
    LINK = "link"


@dataclass(frozen=True)
class CategoryEvidence:
    """Mirrors the Swift ``CategoryEvidence``; ``rule_id`` is its ``CodingKeys`` name."""

    quote: str
    rule_id: str

    def to_json(self) -> dict[str, str]:
        return {"quote": self.quote, "rule_id": self.rule_id}


@dataclass
class GateResult:
    """Mirrors the Swift ``GateResult``. Field names match its ``CodingKeys``."""

    fired_categories: list[Stage1Category]
    category_evidence: dict[Stage1Category, list[CategoryEvidence]]
    score: int
    escalated: bool
    normalized_text_hash: str

    def to_json(self) -> dict[str, object]:
        return {
            "fired_categories": [category.value for category in self.fired_categories],
            "category_evidence": {
                category.value: [evidence.to_json() for evidence in evidences]
                for category, evidences in self.category_evidence.items()
            },
            "score": self.score,
            "escalated": self.escalated,
            "normalized_text_hash": self.normalized_text_hash,
        }


@dataclass(frozen=True)
class HeuristicPattern:
    """Mirrors the Swift ``HeuristicPattern``."""

    id: str
    expression: str
    case_sensitive: bool = False


@dataclass(frozen=True)
class CategoryRule:
    """Mirrors the Swift ``CategoryRule``."""

    category: Stage1Category
    patterns: tuple[HeuristicPattern, ...]

    def evidence(self, original_text: str, normalized_text: str) -> list[CategoryEvidence]:
        """Return at most one evidence item, from the first pattern that produces one.

        The Swift original is replicated step for step: a pattern that fails to
        compile, fails to match the normalized text, fails to match the original
        text, or whose truncated quote is not contained in the original text
        falls through to the *next* pattern rather than ending the search. The
        first pattern that survives all four checks returns immediately.
        """
        for pattern in self.patterns:
            flags = 0 if pattern.case_sensitive else re.IGNORECASE
            try:
                regex = re.compile(pattern.expression, flags)
            except re.error:
                continue
            if regex.search(normalized_text) is None:
                continue
            match = regex.search(original_text)
            if match is None:
                continue
            quote = match.group(0)[:QUOTE_CHARACTER_LIMIT]
            if quote not in original_text:
                continue
            return [CategoryEvidence(quote=quote, rule_id=pattern.id)]
        return []


def normalize(text: str) -> str:
    """Port of ``TextNormalizer.normalize``: NFC, then collapse whitespace runs."""
    precomposed = unicodedata.normalize("NFC", text)
    return " ".join(part for part in _WHITESPACE_AND_NEWLINES.split(precomposed) if part)


def matching_text(text: str) -> str:
    """Port of ``TextNormalizer.matchingText``: normalized text, lowercased."""
    return normalize(text).lower()


def normalized_hash(text: str) -> str:
    """Port of ``TextNormalizer.normalizedHash``: SHA-256 hex of the matching text."""
    return hashlib.sha256(matching_text(text).encode("utf-8")).hexdigest()


MONEY_RULE = CategoryRule(
    category=Stage1Category.MONEY,
    patterns=(
        HeuristicPattern(
            "currency_amount",
            r"(?<![^\W_])(?:CA\$|CAD|USD|\$)\s?\d[\d,]*(?:\.\d{1,2})?",
        ),
        HeuristicPattern(
            "currency_amount_suffix",
            r"(?<![^\W_])\d(?:[\d \u00A0\u202F.,]*\d)?\s?(?:CA\$|CAD|USD|\$)(?![^\W_])",
        ),
        HeuristicPattern(
            "payment_method",
            r"\b(?:gift\s+cards?|e-?transfers?|interac|bitcoin|cryptocurrency|crypto"
            r"|wire\s+transfer)\b",
        ),
        HeuristicPattern(
            "money_request",
            r"\b(?:pay(?:ment)?|fee|refund|deposit)\b",
        ),
        HeuristicPattern(
            "payment_method_fr",
            r"\b(?:cartes?[- ]cadeaux?|virement(?:s)?(?:\s+Interac)?|bitcoin|cryptomonnaie)\b",
        ),
        HeuristicPattern(
            "money_request_fr",
            r"\b(?:payer|paiement|frais|remboursement|dépôt)\b",
        ),
        HeuristicPattern(
            "payment_zh",
            r"(?:礼品卡|禮品卡|转账|轉帳|比特币|比特幣|加密货币|加密貨幣|付款|支付|费用|費用|退款|押金)",
        ),
        HeuristicPattern(
            "payment_ar",
            r"(?:بطاق(?:ة|ات)\s+هدايا|تحويل\s+(?:بنكي|مالي)|بيتكوين|عمل(?:ة|ات)\s+مشفرة"
            r"|ادفع|الدفع|رسوم|استرداد|إيداع)",
        ),
        HeuristicPattern(
            "payment_pa",
            r"(?:ਗਿਫਟ\s*ਕਾਰਡ|ਤੋਹਫ਼ਾ\s*ਕਾਰਡ|ਬੈਂਕ\s*ਟ੍ਰਾਂਸਫਰ|ਬਿਟਕੋਇਨ|ਕ੍ਰਿਪਟੋ|ਭੁਗਤਾਨ|ਪੈਸੇ|ਫੀਸ|ਰਿਫੰਡ)",
        ),
    ),
)

URGENCY_RULE = CategoryRule(
    category=Stage1Category.URGENCY,
    patterns=(
        HeuristicPattern(
            "deadline_hours",
            r"\bwithin\s+\d+\s+hours?\b",
        ),
        HeuristicPattern(
            "final_notice",
            r"\bfinal\s+(?:notice|warning|chance)\b",
        ),
        HeuristicPattern(
            "act_now",
            r"\bact\s+now\b",
        ),
        HeuristicPattern(
            "urgent_language",
            r"\b(?:immediately|urgent|expires?|suspended|deadline)\b",
        ),
        HeuristicPattern(
            "deadline_hours_fr",
            r"\bdans\s+(?:les\s+)?\d+\s+heures?\b",
        ),
        HeuristicPattern(
            "urgent_language_fr",
            r"\b(?:avis\s+final|avertissement\s+final|immédiatement|urgent(?:e)?|expire"
            r"|suspendu(?:e)?|délai)\b",
        ),
        HeuristicPattern(
            "urgent_language_zh",
            r"(?:\d+\s*小时内|\d+\s*小時內|最后通知|最後通知|立即|马上|馬上|紧急|緊急|暂停|暫停|截止)",
        ),
        HeuristicPattern(
            "urgent_language_ar",
            r"(?:خلال\s+\d+\s+ساعة|إشعار\s+نهائي|تحذير\s+نهائي|فوراً|فورا|عاجل|تعليق|مهلة)",
        ),
        HeuristicPattern(
            "urgent_language_pa",
            r"(?:\d+\s*ਘੰਟਿਆਂ?\s*(?:ਦੇ\s+)?ਵਿੱਚ|ਅੰਤਿਮ\s+ਨੋਟਿਸ|ਤੁਰੰਤ|ਹੁਣੇ|ਜ਼ਰੂਰੀ|ਮੁਅੱਤਲ|ਆਖਰੀ\s+ਮਿਤੀ)",
        ),
    ),
)

AUTHORITY_RULE = CategoryRule(
    category=Stage1Category.AUTHORITY,
    patterns=(
        HeuristicPattern(
            "canadian_agency",
            r"\b(?:CRA|Canada\s+Revenue\s+Agency|IRCC"
            r"|Immigration,?\s+Refugees\s+and\s+Citizenship\s+Canada"
            r"|Service\s+Canada|CBSA|RCMP)\b",
        ),
        HeuristicPattern(
            "law_enforcement",
            r"\b(?:police|warrant|arrest|deportation)\b",
        ),
        HeuristicPattern(
            "cra_fr",
            r"\bARC\b",
            case_sensitive=True,
        ),
        HeuristicPattern(
            "canadian_agency_fr",
            r"\b(?:Agence\s+du\s+revenu\s+du\s+Canada"
            r"|Immigration,?\s+Réfugiés\s+et\s+Citoyenneté\s+Canada"
            r"|Service\s+Canada|ASFC|GRC)\b",
        ),
        HeuristicPattern(
            "law_enforcement_fr",
            r"\b(?:police|mandat|arrestation|expulsion)\b",
        ),
        HeuristicPattern(
            "authority_zh",
            r"(?:加拿大税务局|加拿大稅務局|加拿大边境服务局|加拿大邊境服務局"
            r"|加拿大皇家骑警|加拿大皇家騎警|警察|逮捕|驱逐出境|驅逐出境)",
        ),
        HeuristicPattern(
            "authority_ar",
            r"(?:وكالة\s+الإيرادات\s+الكندية|دائرة\s+الهجرة\s+الكندية|خدمة\s+كندا"
            r"|الشرطة|مذكرة\s+توقيف|اعتقال|ترحيل)",
        ),
        HeuristicPattern(
            "authority_pa",
            r"(?:ਕੈਨੇਡਾ\s+ਰੈਵਨਿਊ\s+ਏਜੰਸੀ|ਕੈਨੇਡਾ\s+ਇਮੀਗ੍ਰੇਸ਼ਨ|ਸਰਵਿਸ\s+ਕੈਨੇਡਾ"
            r"|ਪੁਲਿਸ|ਗ੍ਰਿਫ਼ਤਾਰੀ|ਦੇਸ਼\s+ਨਿਕਾਲਾ)",
        ),
    ),
)

CREDENTIAL_RULE = CategoryRule(
    category=Stage1Category.CREDENTIAL,
    patterns=(
        HeuristicPattern(
            "credential_secret",
            r"\b(?:password|passcode|PIN|verification\s+code"
            r"|one[- ]time\s+(?:code|password)|OTP)\b",
        ),
        HeuristicPattern(
            "identity_document",
            r"\b(?:passport|social\s+insurance\s+number|SIN\s+(?:number|card)|void\s+cheque)\b",
        ),
        HeuristicPattern(
            "standalone_sin",
            r"\bSIN\b",
            case_sensitive=True,
        ),
        HeuristicPattern(
            "credential_fr",
            r"\b(?:mot\s+de\s+passe|code\s+d’accès|NIP|code\s+de\s+vérification"
            r"|code\s+à\s+usage\s+unique|passeport|numéro\s+d’assurance\s+sociale|NAS)\b",
        ),
        HeuristicPattern(
            "credential_zh",
            r"(?:密码|密碼|验证码|驗證碼|一次性密码|一次性密碼|护照|護照|社会保险号|社會保險號)",
        ),
        HeuristicPattern(
            "credential_ar",
            r"(?:كلمة\s+المرور|رمز\s+التحقق|رمز\s+لمرة\s+واحدة|جواز\s+السفر"
            r"|رقم\s+التأمين\s+الاجتماعي)",
        ),
        HeuristicPattern(
            "credential_pa",
            r"(?:ਪਾਸਵਰਡ|ਪਿੰਨ|ਤਸਦੀਕ\s+ਕੋਡ|ਇੱਕ\s+ਵਾਰ\s+ਦਾ\s+ਕੋਡ|ਪਾਸਪੋਰਟ"
            r"|ਸੋਸ਼ਲ\s+ਇੰਸ਼ੋਰੈਂਸ\s+ਨੰਬਰ)",
        ),
    ),
)

LINK_RULE = CategoryRule(
    category=Stage1Category.LINK,
    patterns=(
        HeuristicPattern(
            "url",
            r"""\bhttps?://[^\s<>\"']+""",
        ),
        HeuristicPattern(
            "www_url",
            r"""\bwww\.[^\s<>\"']+""",
        ),
        HeuristicPattern(
            "bare_domain",
            r"""\b(?:[a-z0-9-]+\.)+"""
            r"""(?:ca|com|net|org|info|co|xyz|top|online|site|click|support)"""
            r"""(?:/[^\s<>\"']*)?""",
        ),
    ),
)

ALL_RULES: tuple[CategoryRule, ...] = (
    MONEY_RULE,
    URGENCY_RULE,
    AUTHORITY_RULE,
    CREDENTIAL_RULE,
    LINK_RULE,
)


@dataclass(frozen=True)
class DeterministicHeuristicGate:
    """Port of the Swift ``DeterministicHeuristicGate``."""

    rules: tuple[CategoryRule, ...] = field(default=ALL_RULES)

    def evaluate(self, text: str, normalized_text: str | None = None) -> GateResult:
        """Evaluate one input.

        ``text`` is the original captured content and ``normalized_text`` is the
        Unicode-normalized, whitespace-collapsed form **with case preserved** —
        the same thing ``InputEvent.normalizedText`` holds (``Models.swift:232``).
        Case is preserved deliberately: the ``cra_fr`` and ``standalone_sin``
        patterns are case-sensitive and match against this string.
        """
        normalized = normalize(text) if normalized_text is None else normalized_text
        category_evidence: dict[Stage1Category, list[CategoryEvidence]] = {}
        for rule in self.rules:
            evidence = rule.evidence(text, normalized)
            if evidence:
                category_evidence[rule.category] = evidence
        # Swift filters Stage1Category.allCases, so output order is declaration
        # order, not rule-evaluation or dict-insertion order.
        fired = [category for category in Stage1Category if category in category_evidence]
        return GateResult(
            fired_categories=fired,
            category_evidence=category_evidence,
            score=len(fired),
            escalated=len(fired) >= 2,
            normalized_text_hash=normalized_hash(text),
        )
