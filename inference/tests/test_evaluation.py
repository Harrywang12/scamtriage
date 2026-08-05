from __future__ import annotations

import json
from datetime import UTC, datetime
from pathlib import Path

import pytest
from pydantic import ValidationError

from scam_triage_inference.evaluation import (
    EvaluationExample,
    FinalPrediction,
    Stage1Prediction,
    build_report,
    load_jsonl,
    write_reports,
)
from scam_triage_inference.models import Verdict


def example(
    identifier: str,
    verdict: Verdict,
    scam_type: str,
    *,
    language: str = "en",
    source_type: str = "pasted_text",
) -> EvaluationExample:
    return EvaluationExample.model_validate_json(
        json.dumps(
            {
            "id": identifier,
            "text": "Test message with no private content.",
            "language": language,
            "expected_verdict": verdict.value,
            "expected_scam_type": scam_type,
            "source_type": source_type,
            "synthetic_or_reconstructed": "synthetic",
            "notes": "Synthetic unit-test fixture.",
            }
        )
    )


def stage1(identifier: str, escalated: bool, latency_ms: float) -> Stage1Prediction:
    return Stage1Prediction(
        id=identifier,
        escalated=escalated,
        fired_categories=["money", "urgency"] if escalated else [],
        category_evidence={},
        latency_ms=latency_ms,
    )


def final(
    identifier: str,
    verdict: str,
    scam_type: str | None,
    *,
    valid: bool = True,
    latency_ms: float = 10,
) -> FinalPrediction:
    return FinalPrediction(
        id=identifier,
        predicted_verdict=verdict,
        predicted_scam_type=scam_type,
        json_valid=valid,
        latency_ms=latency_ms,
        generation_attempts=1,
    )


def test_jsonl_schema_is_strict_and_requires_explicit_provenance() -> None:
    payload = example("valid", Verdict.SAFE, "no strong scam indicators").model_dump(
        mode="json"
    )
    payload["unexpected"] = True
    with pytest.raises(ValidationError):
        EvaluationExample.model_validate(payload)

    payload.pop("unexpected")
    payload["synthetic_or_reconstructed"] = "real"
    with pytest.raises(ValidationError):
        EvaluationExample.model_validate(payload)


def test_phase_12e_audio_schema_is_available_without_changing_text_rows() -> None:
    payload = example("future-audio", Verdict.SUSPICIOUS, "banking fraud").model_dump(
        mode="json"
    )
    payload["source_type"] = "audio_file"
    payload["audio"] = {
        "fixture_path": "evaluation/audio/future.wav",
        "quality": "clear",
        "expected_vishing_categories": ["impersonation", "credential"],
    }

    audio_example = EvaluationExample.model_validate_json(json.dumps(payload))
    assert audio_example.audio is not None
    assert audio_example.audio.fixture_path.endswith("future.wav")

    payload.pop("audio")
    with pytest.raises(ValidationError, match="audio metadata"):
        EvaluationExample.model_validate_json(json.dumps(payload))

def test_load_jsonl_rejects_duplicate_ids(tmp_path: Path) -> None:
    row = example("duplicate", Verdict.SAFE, "no strong scam indicators")
    dataset = tmp_path / "dataset.jsonl"
    dataset.write_text(f"{row.model_dump_json()}\n{row.model_dump_json()}\n", encoding="utf-8")

    with pytest.raises(ValueError, match="duplicate evaluation id"):
        load_jsonl(dataset)


def test_report_keeps_every_failure_and_computes_required_metrics(tmp_path: Path) -> None:
    examples = [
        example("true-positive", Verdict.SCAM, "government impersonation"),
        example("false-negative", Verdict.SUSPICIOUS, "phishing or credential theft"),
        example("true-negative", Verdict.SAFE, "no strong scam indicators"),
        example("false-positive", Verdict.SAFE, "no strong scam indicators"),
    ]
    stage_predictions = [
        stage1("true-positive", True, 1),
        stage1("false-negative", False, 2),
        stage1("true-negative", False, 3),
        stage1("false-positive", True, 4),
    ]
    final_predictions = [
        final("true-positive", "SCAM", "government impersonation", latency_ms=10),
        final("false-negative", "SAFE", "no strong scam indicators", latency_ms=20),
        final("true-negative", "SAFE", "no strong scam indicators", latency_ms=30),
        final(
            "false-positive",
            "SUSPICIOUS",
            "other scam",
            valid=False,
            latency_ms=40,
        ),
    ]

    report = build_report(
        examples=examples,
        stage1=stage_predictions,
        final=final_predictions,
        screen_benchmarks={"idle_frame_rejection_rate": 1.0},
        backend_name="test",
        dataset_path=Path("evaluation/test.jsonl"),
        generated_at=datetime(2026, 8, 5, tzinfo=UTC),
    )

    assert len(report["examples"]) == 4
    assert {row["id"] for row in report["failed_examples"]} == {
        "false-negative",
        "false-positive",
    }
    metrics = report["final_model"]["overall"]
    assert metrics["confusion_matrix"] == {
        "true_positive": 1,
        "false_positive": 1,
        "true_negative": 1,
        "false_negative": 1,
    }
    assert metrics["precision"] == 0.5
    assert metrics["recall"] == 0.5
    assert metrics["f1"] == 0.5
    assert metrics["false_positive_rate"] == 0.5
    assert metrics["json_validity_rate"] == 0.75
    assert metrics["median_latency_ms"] == 25
    assert metrics["p95_latency_ms"] == 40

    json_path, markdown_path = write_reports(report, tmp_path)
    exported = json.loads(json_path.read_text(encoding="utf-8"))
    markdown = markdown_path.read_text(encoding="utf-8")
    assert len(exported["examples"]) == 4
    assert "false-negative" in markdown
    assert "false-positive" in markdown
    assert markdown.count("| FAIL |") == 2


def test_repository_corpus_covers_languages_sources_and_provenance() -> None:
    corpus = Path(__file__).resolve().parents[2] / "evaluation" / "corpus.jsonl"
    examples = load_jsonl(corpus)

    assert {row.language for row in examples} == {"en", "fr", "zh-Hans", "ar", "pa"}
    assert {row.synthetic_or_reconstructed.value for row in examples} == {
        "synthetic",
        "reconstructed",
    }
    assert {row.source_type.value for row in examples}.issuperset(
        {"browser_url_metadata", "browser_ocr_only", "screen_ocr"}
    )
    assert all(row.notes.strip() for row in examples)
