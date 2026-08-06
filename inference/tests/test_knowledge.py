import json
from datetime import UTC, datetime
from pathlib import Path
from uuid import uuid4

import pytest
from pydantic import ValidationError

from scam_triage_inference.knowledge import SUPPORTED_LANGUAGES, KnowledgePack
from scam_triage_inference.models import InputEvent, InputMetadata, InputSource


def pack_path() -> Path:
    return Path(__file__).parents[1] / "src" / "scam_triage" / "knowledge"


def event(text: str, categories: list[str], language: str = "en") -> InputEvent:
    return InputEvent(
        request_id=uuid4(),
        source=InputSource.PASTED_TEXT,
        captured_at=datetime.now(UTC),
        text=text,
        normalized_text=" ".join(text.split()),
        language=language,
        metadata=InputMetadata(categories_from_gate=categories),
    )


def test_bundled_knowledge_pack_is_valid_and_complete() -> None:
    pack = KnowledgePack.load(pack_path())

    assert pack.document.version == "1.0.0"
    assert pack.document.review_status == "official_sources_verified"
    assert len(pack.document.records) >= 7
    assert all(
        set(record.safe_action_templates) == set(SUPPORTED_LANGUAGES)
        for record in pack.document.records
    )


def test_retrieval_is_relevant_bounded_and_language_specific() -> None:
    pack = KnowledgePack.load(pack_path())

    context = pack.context_for(
        event(
            "CRA final notice: pay immediately with gift cards or you will be arrested.",
            ["money", "urgency", "authority"],
            language="fr",
        ),
        limit=2,
    )

    assert 0 < len(context) <= 2
    assert context[0]["id"] == "cra-contact-and-payment"
    assert context[0]["safe_action"].startswith("Arrêtez")
    assert "source_url" not in context[0]


def test_no_matching_record_returns_no_context() -> None:
    pack = KnowledgePack.load(pack_path())
    assert pack.context_for(event("Dinner is at six.", [])) == []


def test_loader_rejects_unofficial_or_incomplete_content(tmp_path: Path) -> None:
    source = json.loads((pack_path() / "knowledge-pack.json").read_text())
    source["records"][0]["source_url"] = "https://example.test/advice"
    source["records"][0]["safe_action_templates"].pop("pa")
    target = tmp_path / "knowledge-pack.json"
    target.write_text(json.dumps(source), encoding="utf-8")

    with pytest.raises(ValidationError):
        KnowledgePack.load(tmp_path)
