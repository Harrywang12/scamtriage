from datetime import UTC, datetime
from uuid import uuid4

from scam_triage_inference.backend import FakeModelBackend
from scam_triage_inference.models import (
    BrowserContentKind,
    BrowserExtensionConnection,
    InputEvent,
    InputMetadata,
    InputSource,
    Verdict,
)


def make_event(
    text: str,
    categories: list[str] | None = None,
    evidence: dict[str, list[str]] | None = None,
) -> InputEvent:
    return InputEvent(
        request_id=uuid4(),
        source=InputSource.PASTED_TEXT,
        captured_at=datetime.now(UTC),
        text=text,
        normalized_text=" ".join(text.split()),
        metadata=InputMetadata(
            categories_from_gate=categories or [],
            gate_evidence=evidence or {},
        ),
    )


def test_fake_backend_returns_evidence_from_input() -> None:
    text = "CRA final notice: pay a fee immediately using a gift card."

    result = FakeModelBackend().analyze(
        make_event(
            text,
            categories=["money", "urgency", "authority"],
            evidence={
                "money": ["gift card"],
                "urgency": ["final notice"],
                "authority": ["CRA"],
            },
        )
    )

    assert result.verdict is Verdict.SUSPICIOUS
    assert 0 < len(result.red_flags) <= 3
    assert all(flag.quote in text for flag in result.red_flags)
    assert set(result.gate_categories) >= {"money", "urgency", "authority"}


def test_fake_backend_is_deterministic() -> None:
    event = make_event("Your appointment is tomorrow at 10.")
    backend = FakeModelBackend()

    first = backend.analyze(event)
    second = backend.analyze(event)

    assert first == second
    assert first.verdict is Verdict.SAFE
    assert "not guaranteed" not in first.scam_type.lower()
    assert first.next_step


def test_fake_backend_preserves_uncertainty_for_one_signal() -> None:
    result = FakeModelBackend().analyze(
        make_event(
            "Please act now.",
            categories=["urgency"],
            evidence={"urgency": ["act now"]},
        )
    )

    assert result.verdict is Verdict.UNCERTAIN
    assert result.red_flags[0].quote == "act now"


def test_fake_backend_marks_very_low_confidence_screen_ocr_uncertain() -> None:
    event = InputEvent(
        request_id=uuid4(),
        source=InputSource.SCREEN_OCR,
        captured_at=datetime.now(UTC),
        text="CRA final notice: pay a fee immediately.",
        normalized_text="CRA final notice: pay a fee immediately.",
        metadata=InputMetadata(
            ocr_confidence=0.20,
            is_low_confidence=True,
            categories_from_gate=["money", "urgency", "authority"],
        ),
    )

    result = FakeModelBackend().analyze(event)

    assert result.verdict is Verdict.UNCERTAIN
    assert result.scam_type == "Low-confidence OCR"
    assert result.confidence == 0.20


def test_common_event_accepts_accessibility_and_browser_coordination_metadata() -> None:
    event = InputEvent(
        request_id=uuid4(),
        source=InputSource.ACCESSIBILITY_TEXT,
        captured_at=datetime.now(UTC),
        application_bundle_id="com.apple.Safari",
        window_id="window-1",
        browser_tab_id="tab-1",
        url="https://fixture.example.test",
        text="CRA final notice: pay $500 immediately.",
        normalized_text="CRA final notice: pay $500 immediately.",
        metadata=InputMetadata(
            browser_content_kind=BrowserContentKind.VISIBLE_PAGE,
            browser_extension_connection=BrowserExtensionConnection.CONNECTED,
        ),
    )

    assert event.source is InputSource.ACCESSIBILITY_TEXT
    assert event.metadata.browser_content_kind is BrowserContentKind.VISIBLE_PAGE
    assert event.metadata.browser_extension_connection is BrowserExtensionConnection.CONNECTED
