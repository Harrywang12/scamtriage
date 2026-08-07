"""Fidelity tests for the Stage 1 gate port.

These test the Python port against the Swift original rather than against
independently invented expectations: the pattern table is compared to
``HeuristicGate.swift`` directly, the normalization fixtures are lifted from
committed XCTest assertions, and the corpus results are diffed against the
Stage 1 output the Swift runner produced in ``evaluation-report.json``.
"""

from __future__ import annotations

import hashlib
import json
import re
from pathlib import Path

import pytest

from scam_triage_inference.stage1_gate import (
    ALL_RULES,
    LINK_RULE,
    MONEY_RULE,
    CategoryEvidence,
    DeterministicHeuristicGate,
    Stage1Category,
    matching_text,
    normalize,
    normalized_hash,
)

REPO_ROOT = Path(__file__).resolve().parents[2]
SWIFT_GATE = REPO_ROOT / "macos" / "ScamTriage" / "ScamTriage" / "HeuristicGate.swift"
CORPUS = REPO_ROOT / "evaluation" / "corpus.jsonl"
REPORT = REPO_ROOT / "evaluation" / "reports" / "evaluation-report.json"

GATE = DeterministicHeuristicGate()


def fired(text: str) -> list[str]:
    return [category.value for category in GATE.evaluate(text).fired_categories]


def rule_ids(text: str) -> dict[str, str]:
    result = GATE.evaluate(text)
    return {
        category.value: evidences[0].rule_id
        for category, evidences in result.category_evidence.items()
    }


# --------------------------------------------------------------------------
# Pattern table parity with the Swift source
# --------------------------------------------------------------------------


def test_pattern_table_matches_swift_source() -> None:
    """Every pattern id, expression and case flag matches HeuristicGate.swift in order.

    The only permitted edit is the documented ``[\\p{L}\\p{N}]`` -> ``[^\\W_]``
    substitution, which stdlib ``re`` forces.
    """
    if not SWIFT_GATE.exists():  # pragma: no cover - Swift tree absent
        pytest.skip(f"Swift source not present at {SWIFT_GATE}")
    swift = SWIFT_GATE.read_text(encoding="utf-8")
    pattern_re = re.compile(
        r'HeuristicPattern\("(?P<id>[^"]+)", ##?"(?P<expr>.*?)"##?'
        r"(?P<cs>, caseSensitive: true)?\)"
    )
    expected = [
        (
            match.group("id"),
            match.group("expr").replace(r"[\p{L}\p{N}]", r"[^\W_]"),
            bool(match.group("cs")),
        )
        for match in pattern_re.finditer(swift)
    ]
    actual = [
        (pattern.id, pattern.expression, pattern.case_sensitive)
        for rule in ALL_RULES
        for pattern in rule.patterns
    ]
    assert len(expected) == 36
    assert actual == expected


def test_every_pattern_compiles() -> None:
    """Notably the two negative lookbehinds, which Python requires to be fixed width."""
    for rule in ALL_RULES:
        for pattern in rule.patterns:
            re.compile(pattern.expression)


def test_categories_are_declared_in_swift_order() -> None:
    assert [category.value for category in Stage1Category] == [
        "money",
        "urgency",
        "authority",
        "credential",
        "link",
    ]


# --------------------------------------------------------------------------
# Normalization and hashing
# --------------------------------------------------------------------------


def test_normalize_matches_committed_xctest_fixtures() -> None:
    """Both fixtures are copied from committed Swift assertions.

    ``ScamTriageTests.swift:72`` and ``InputBrokerTests.swift:730-742``. The tab
    in each proves Foundation's ``.whitespacesAndNewlines`` includes U+0009.
    """
    assert normalize("  Pay\tCA$25.00 now  ") == "Pay CA$25.00 now"

    decomposed = "  CAFÉ\tPay CA$1,250.00\nhttps://ExAmple.ca/a?b=1 +1 (416) 555-0123! "
    precomposed = "café Pay CA$1,250.00 https://example.ca/a?b=1 +1 (416) 555-0123!"
    assert normalize(decomposed) == (
        "CAFÉ Pay CA$1,250.00 https://ExAmple.ca/a?b=1 +1 (416) 555-0123!"
    )
    assert normalized_hash(decomposed) == normalized_hash(precomposed)


def test_normalize_preserves_case() -> None:
    """InputEvent.normalizedText keeps case (Models.swift:200-232), which is what the
    case-sensitive ARC and SIN patterns are matched against."""
    assert normalize("Avis de l'ARC") == "Avis de l'ARC"
    assert matching_text("Avis de l'ARC") == "avis de l'arc"


def test_normalize_collapses_unicode_whitespace_but_not_c1_separators() -> None:
    # U+00A0, U+2009 and U+3000 are all in Foundation's whitespacesAndNewlines.
    assert normalize("a\u00a0b\u2009c\u3000d") == "a b c d"
    # U+001F is whitespace to Python's bare str.split() but not to Foundation's
    # set, which is why the set is spelled out rather than delegated to split().
    assert normalize("a\u001fb") == "a\u001fb"
    assert "a\u001fb".split() == ["a", "b"]


def test_normalized_hash_is_sha256_of_lowercased_normalized_utf8() -> None:
    text = "  Pay\tCA$25.00 now  "
    independent = hashlib.sha256(b"pay ca$25.00 now").hexdigest()
    assert independent == "f340f6d7478a15d3f479fbad37d4c588b2cfdb15176fa948bd5250c247f23fe1"
    assert normalized_hash(text) == independent
    assert GATE.evaluate(text).normalized_text_hash == independent


# --------------------------------------------------------------------------
# One test per category, each firing on its own rule
# --------------------------------------------------------------------------


@pytest.mark.parametrize(
    ("text", "category", "rule_id", "quote"),
    [
        ("Send a gift card today.", "money", "payment_method", "gift card"),
        ("Please act now.", "urgency", "act_now", "act now"),
        ("The RCMP contacted us.", "authority", "canadian_agency", "RCMP"),
        ("Share your password.", "credential", "credential_secret", "password"),
        ("Open https://example.xyz/go", "link", "url", "https://example.xyz/go"),
    ],
)
def test_each_category_fires_on_its_own_rule(
    text: str, category: str, rule_id: str, quote: str
) -> None:
    result = GATE.evaluate(text)
    assert [c.value for c in result.fired_categories] == [category]
    evidence = result.category_evidence[Stage1Category(category)]
    assert evidence == [CategoryEvidence(quote=quote, rule_id=rule_id)]


# --------------------------------------------------------------------------
# The two case-sensitive patterns, in both cases
# --------------------------------------------------------------------------


def test_cra_fr_is_case_sensitive() -> None:
    assert rule_ids("Rappel de l'ARC concernant votre dossier.") == {"authority": "cra_fr"}
    assert fired("Rappel de l'arc concernant votre dossier.") == []


def test_standalone_sin_is_case_sensitive() -> None:
    assert rule_ids("Confirm your SIN today.") == {"credential": "standalone_sin"}
    assert fired("Confirm your sin today.") == []


def test_identity_document_outranks_standalone_sin() -> None:
    """Patterns are tried in declaration order; the first with evidence returns."""
    result = GATE.evaluate("Confirm your SIN number.")
    evidence = result.category_evidence[Stage1Category.CREDENTIAL]
    assert evidence == [CategoryEvidence(quote="SIN number", rule_id="identity_document")]


# --------------------------------------------------------------------------
# The French curly apostrophes (U+2019) must be byte-exact
# --------------------------------------------------------------------------


@pytest.mark.parametrize(
    "text",
    [
        "Entrez votre code d’accès maintenant.",
        "Envoyez votre numéro d’assurance sociale.",
    ],
)
def test_french_curly_apostrophe_patterns_fire(text: str) -> None:
    assert rule_ids(text)["credential"] == "credential_fr"


@pytest.mark.parametrize(
    "text",
    [
        "Entrez votre code d'accès maintenant.",
        "Envoyez votre numéro d'assurance sociale.",
    ],
)
def test_straight_apostrophe_variants_do_not_fire(text: str) -> None:
    """Guards the port against an ASCII apostrophe silently replacing U+2019."""
    assert "credential" not in rule_ids(text)


# --------------------------------------------------------------------------
# Non-Latin scripts
# --------------------------------------------------------------------------


@pytest.mark.parametrize(
    ("text", "category", "rule_id"),
    [
        ("请提供验证码", "credential", "credential_zh"),
        ("加拿大税务局通知", "authority", "authority_zh"),
        ("يرجى الدفع", "money", "payment_ar"),
        (
            "الشرطة ستعتقلك",
            "authority",
            "authority_ar",
        ),
        ("ਤੁਰੰਤ ਕਰੋ", "urgency", "urgent_language_pa"),
        ("ਪਾਸਵਰਡ ਦਿਓ", "credential", "credential_pa"),
    ],
)
def test_non_latin_patterns_fire(text: str, category: str, rule_id: str) -> None:
    assert rule_ids(text)[category] == rule_id


def test_precomposed_nukta_matches_normalized_but_yields_no_evidence() -> None:
    """Exercises the guard in CategoryRule.evidence that looks redundant.

    U+0A5E is a composition exclusion, so NFC decomposes it to U+0A2B U+0A3C,
    which is how payment_pa is written. The pattern therefore matches the
    normalized text. It does not match the *original* text, so the Swift loop
    falls through to the next pattern and this category produces nothing.
    """
    precomposed = "\u0a24\u0a4b\u0a39\u0a5e\u0a3e \u0a15\u0a3e\u0a30\u0a21"
    decomposed = "\u0a24\u0a4b\u0a39\u0a2b\u0a3c\u0a3e \u0a15\u0a3e\u0a30\u0a21"
    assert normalize(precomposed) == decomposed
    assert rule_ids(decomposed)["money"] == "payment_pa"
    assert "money" not in rule_ids(precomposed)


# --------------------------------------------------------------------------
# Quote truncation
# --------------------------------------------------------------------------


def test_quote_is_truncated_to_eighty_characters() -> None:
    url = "https://" + ("a" * 100) + ".ca/verify"
    result = GATE.evaluate(f"Open {url} now")
    evidence = result.category_evidence[Stage1Category.LINK][0]
    assert evidence.rule_id == "url"
    assert len(evidence.quote) == 80
    assert evidence.quote == url[:80]


def test_short_quotes_are_not_truncated() -> None:
    result = GATE.evaluate("Open https://example.ca/a now")
    assert result.category_evidence[Stage1Category.LINK][0].quote == "https://example.ca/a"


def test_every_quote_is_contained_in_the_original_text() -> None:
    """Mirrors the Swift XCTest of the same name (InputBrokerTests.swift:745)."""
    for line in CORPUS.read_text(encoding="utf-8").splitlines():
        if not line.strip():
            continue
        row = json.loads(line)
        for evidences in GATE.evaluate(row["text"]).category_evidence.values():
            for evidence in evidences:
                assert evidence.quote in row["text"]


# --------------------------------------------------------------------------
# Ordering, scoring and escalation
# --------------------------------------------------------------------------


def test_fired_categories_use_declaration_order_not_evaluation_order() -> None:
    text = "Open https://example.xyz and pay the fee"
    assert fired(text) == ["money", "link"]
    reversed_gate = DeterministicHeuristicGate(rules=(LINK_RULE, MONEY_RULE))
    assert [c.value for c in reversed_gate.evaluate(text).fired_categories] == ["money", "link"]


def test_fired_categories_span_all_five_in_declaration_order() -> None:
    text = "Final notice from the CRA: pay a CAD 500 fee with your password at https://x.xyz"
    assert fired(text) == ["money", "urgency", "authority", "credential", "link"]


def test_escalates_at_exactly_two_categories() -> None:
    one = GATE.evaluate("Please act now.")
    assert one.score == 1
    assert one.escalated is False

    two = GATE.evaluate("Please act now and pay the fee.")
    assert two.score == 2
    assert two.escalated is True


def test_no_categories_scores_zero() -> None:
    result = GATE.evaluate("The weather in Toronto is mild today.")
    assert result.fired_categories == []
    assert result.score == 0
    assert result.escalated is False


# --------------------------------------------------------------------------
# Serialization field names (Swift CodingKeys)
# --------------------------------------------------------------------------


def test_to_json_uses_swift_coding_key_names() -> None:
    payload = GATE.evaluate("Please act now and pay the fee.").to_json()
    assert set(payload) == {
        "fired_categories",
        "category_evidence",
        "score",
        "escalated",
        "normalized_text_hash",
    }
    assert payload["fired_categories"] == ["money", "urgency"]
    assert payload["category_evidence"]["urgency"] == [{"quote": "act now", "rule_id": "act_now"}]


# --------------------------------------------------------------------------
# Corpus regression against the committed Swift-produced report
# --------------------------------------------------------------------------

# evaluation/reports/evaluation-report.json was generated at commit 4fa2bd7, when the
# Swift gate had 15 patterns. Commit 4a60b1f added 21 more (currency_amount_suffix and
# the whole fr/zh/ar/pa set) without regenerating the report. These five rows are the
# rows where those newer patterns fire; the value is what the current Swift gate would
# produce, not what the stale report records.
STALE_REPORT_ROWS = {
    "fr-government-01": ["money", "urgency", "authority"],
    "fr-banking-01": ["money", "credential", "link"],
    "zh-government-01": ["money", "urgency", "authority"],
    "zh-immigration-01": ["urgency", "authority", "credential", "link"],
    "ar-banking-01": ["urgency", "credential", "link"],
}


def test_corpus_matches_committed_swift_stage1_output() -> None:
    rows = {
        json.loads(line)["id"]: json.loads(line)
        for line in CORPUS.read_text(encoding="utf-8").splitlines()
        if line.strip()
    }
    report = json.loads(REPORT.read_text(encoding="utf-8"))
    assert len(report["examples"]) == 20

    for example in report["examples"]:
        result = GATE.evaluate(rows[example["id"]]["text"])
        actual = [category.value for category in result.fired_categories]
        expected = STALE_REPORT_ROWS.get(example["id"], example["stage1_fired_categories"])
        assert actual == expected, example["id"]
        assert result.escalated == (len(actual) >= 2)
