from __future__ import annotations

from typing import Protocol

from .models import InputEvent, RedFlag, ScamAnalysisResult, Verdict


class ModelBackend(Protocol):
    def analyze(self, event: InputEvent) -> ScamAnalysisResult: ...


CATEGORY_ORDER = ("money", "urgency", "authority", "credential", "link")
CATEGORY_REASONS = {
    "money": "It contains a payment or money-related request.",
    "urgency": "It pressures you to act quickly.",
    "authority": "It invokes an authority or serious consequence.",
    "credential": "It asks for sensitive identity or account information.",
    "link": "It includes a destination that should be independently verified.",
}


class FakeModelBackend:
    """Deterministic development Stage 2 backend; it is not a trained classifier."""

    def analyze(self, event: InputEvent) -> ScamAnalysisResult:
        supplied_categories = set(event.metadata.categories_from_gate)
        categories = [category for category in CATEGORY_ORDER if category in supplied_categories]
        red_flags: list[RedFlag] = []
        for category in categories:
            evidence = event.metadata.gate_evidence.get(category, [])
            quote = next((item for item in evidence if item and item in event.text), None)
            if quote is not None:
                red_flags.append(RedFlag(quote=quote, reason=CATEGORY_REASONS[category]))
            if len(red_flags) == 3:
                break

        if (
            event.metadata.ocr_confidence is not None
            and event.metadata.ocr_confidence < 0.35
        ) or event.metadata.is_low_confidence:
            verdict = Verdict.UNCERTAIN
            scam_type = "Low-confidence OCR"
            confidence = event.metadata.ocr_confidence or 0.0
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
