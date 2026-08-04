from __future__ import annotations

from dataclasses import dataclass
from typing import Protocol

from .models import InputEvent, InputSource, RedFlag, ScamAnalysisResult, Verdict


class ModelBackend(Protocol):
    def analyze(self, event: InputEvent) -> ScamAnalysisResult: ...


@dataclass(frozen=True)
class Signal:
    category: str
    phrases: tuple[str, ...]
    reason: str


SIGNALS = (
    Signal(
        "money",
        ("gift card", "e-transfer", "bitcoin", "pay a fee"),
        "It requests an unusual payment.",
    ),
    Signal(
        "urgency",
        ("act now", "within 24 hours", "final notice", "immediately"),
        "It pressures you to act quickly.",
    ),
    Signal(
        "authority",
        ("cra", "ircc", "service canada", "police", "arrest"),
        "It invokes an authority or serious consequence.",
    ),
    Signal(
        "credential",
        ("password", "verification code", "passport", "sin number", "pin"),
        "It asks for sensitive identity or account information.",
    ),
    Signal(
        "link",
        ("http://", "https://", "www."),
        "It directs you to a link that should be independently verified.",
    ),
)


class FakeModelBackend:
    """Deterministic Phase 1 backend; it is not a trained scam classifier."""

    def analyze(self, event: InputEvent) -> ScamAnalysisResult:
        lowered = event.text.lower()
        matches: list[tuple[Signal, str]] = []

        for signal in SIGNALS:
            for phrase in signal.phrases:
                start = lowered.find(phrase)
                if start >= 0:
                    quote = event.text[start : start + len(phrase)]
                    matches.append((signal, quote))
                    break

        categories = [signal.category for signal, _ in matches]
        red_flags = [
            RedFlag(quote=quote, reason=signal.reason) for signal, quote in matches[:3]
        ]

        if (
            event.source == InputSource.SCREEN
            and event.metadata.ocr_confidence is not None
            and event.metadata.ocr_confidence < 0.35
        ):
            verdict = Verdict.UNCERTAIN
            scam_type = "Low-confidence OCR"
            confidence = event.metadata.ocr_confidence
            next_step = "Check the original message or paste its text before taking action."
        elif len(categories) >= 2:
            verdict = Verdict.SUSPICIOUS
            scam_type = self._scam_type(categories)
            confidence = min(0.55 + 0.08 * len(categories), 0.87)
            next_step = "Contact the organization using a phone number from its official website."
        elif categories:
            verdict = Verdict.UNCERTAIN
            scam_type = "Limited warning context"
            confidence = 0.45
            next_step = "Verify the request independently before taking action."
        else:
            verdict = Verdict.SAFE
            scam_type = "No specific scam pattern detected"
            confidence = 0.55
            next_step = "Verify unexpected requests independently before taking action."

        return ScamAnalysisResult(
            verdict=verdict,
            scam_type=scam_type,
            red_flags=red_flags,
            next_step=next_step,
            language="en" if event.language == "auto" else event.language,
            confidence=confidence,
            source=event.source,
            gate_categories=categories,
        )

    @staticmethod
    def _scam_type(categories: list[str]) -> str:
        if "authority" in categories:
            return "Authority impersonation"
        if "credential" in categories:
            return "Credential theft"
        if "money" in categories:
            return "Payment scam"
        return "Suspicious message"
