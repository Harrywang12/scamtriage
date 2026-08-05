from datetime import UTC, datetime
from uuid import uuid4

import pytest
from pydantic import ValidationError

from scam_triage_inference.models import InputEvent, InputSource, ScamAnalysisResult


def event_json(**overrides: object) -> dict[str, object]:
    value: dict[str, object] = {
        "schema_version": 1,
        "request_id": str(uuid4()),
        "source": "pasted_text",
        "captured_at": datetime.now(UTC).isoformat(),
        "text": "A normal message",
        "normalized_text": "A normal message",
        "language": "auto",
        "metadata": {},
    }
    value.update(overrides)
    return value


def test_input_event_accepts_protocol_shape() -> None:
    event = InputEvent.model_validate(event_json())

    assert event.source is InputSource.PASTED_TEXT
    assert event.schema_version == 1


@pytest.mark.parametrize("overrides", [{"schema_version": 2}, {"text": "   "}])
def test_input_event_rejects_unsupported_or_empty_content(overrides: dict[str, object]) -> None:
    with pytest.raises(ValidationError):
        InputEvent.model_validate(event_json(**overrides))


def test_result_limits_red_flags_and_confidence() -> None:
    with pytest.raises(ValidationError):
        ScamAnalysisResult.model_validate(
            {
                "verdict": "SCAM",
                "scam_type": "test",
                "red_flags": [
                    {"quote": str(index), "reason": "reason"} for index in range(4)
                ],
                "next_step": "Stop",
                "language": "en",
                "confidence": 1.1,
                "source": "pasted_text",
                "gate_categories": [],
            }
        )
