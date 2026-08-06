from __future__ import annotations

import json
from datetime import UTC, datetime
from pathlib import Path

import pytest
from pydantic import ValidationError

from scam_triage_inference.audio_evaluation import (
    AudioPrediction,
    build_audio_evaluation,
    build_audio_result_section,
    word_error_counts,
)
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
    payload["audio_fixture"] = "audio/future.wav"
    payload["reference_transcript"] = "Generated banking safety fixture."
    payload["expected_language"] = "en"
    payload["expected_vishing_categories"] = ["impersonation", "credential"]
    payload["expected_warning"] = True
    payload["audio_quality"] = "clear"
    payload["self_created_or_reconstructed"] = "generated"

    audio_example = EvaluationExample.model_validate_json(json.dumps(payload))
    assert audio_example.audio_fixture == "audio/future.wav"
    assert audio_example.reference_transcript is not None

    text_payload = example("legacy-text", Verdict.SAFE, "no strong scam indicators").model_dump(
        mode="json", exclude_none=True
    )
    legacy_text = EvaluationExample.model_validate_json(json.dumps(text_payload))
    assert legacy_text.audio_fixture is None
    assert legacy_text.reference_transcript is None

    text_payload["audio_quality"] = "clear"
    with pytest.raises(ValidationError, match="optional audio fields"):
        EvaluationExample.model_validate_json(json.dumps(text_payload))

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
    assert all(row.audio_fixture is None for row in examples)
    assert all(row.reference_transcript is None for row in examples)


def audio_example(
    identifier: str,
    *,
    verdict: Verdict,
    scam_type: str,
    categories: list[str],
    warning: bool,
    quality: str = "clear",
    source_type: str = "audio_file",
) -> EvaluationExample:
    return EvaluationExample.model_validate_json(
        json.dumps(
            {
            "id": identifier,
            "text": "Generated audio evaluation fixture.",
            "language": "en",
            "expected_verdict": verdict.value,
            "expected_scam_type": scam_type,
            "source_type": source_type,
            "synthetic_or_reconstructed": "synthetic",
            "notes": "Self-authored generated test fixture.",
            "audio_fixture": f"audio/{identifier}.wav",
            "reference_transcript": "one two three four",
            "expected_language": "en",
            "expected_vishing_categories": categories,
            "expected_warning": warning,
            "audio_quality": quality,
            "self_created_or_reconstructed": "generated",
            }
        )
    )


def test_word_error_rate_uses_word_level_edit_distance() -> None:
    assert word_error_counts("One, two three", "one two three") == (0, 3)
    assert word_error_counts("one two three", "one four") == (2, 3)
    assert word_error_counts("", "unexpected words") == (2, 0)


def test_audio_metrics_include_failures_uncertainty_and_all_required_confusion() -> None:
    examples = [
        audio_example(
            "legitimate",
            verdict=Verdict.SAFE,
            scam_type="appointment confirmation",
            categories=[],
            warning=False,
        ),
        audio_example(
            "detected",
            verdict=Verdict.SUSPICIOUS,
            scam_type="one-time-code theft",
            categories=["impersonation", "credential"],
            warning=True,
            source_type="microphone",
        ),
        audio_example(
            "timed-out",
            verdict=Verdict.SUSPICIOUS,
            scam_type="government impersonation payment",
            categories=["payment"],
            warning=True,
            quality="background_noise",
        ),
    ]
    predictions = [
        AudioPrediction(
            id="legitimate",
            asr_backend="fake",
            processing_status="completed",
            detected_language="en",
            predicted_verdict="SAFE",
            json_valid=True,
            transcription_latency_ms=100,
            audio_duration_seconds=2,
            real_time_factor=0.05,
            timestamp_availability=True,
            empty_output=False,
            uncertain=False,
            word_errors=0,
            reference_word_count=4,
            word_error_rate=0,
        ),
        AudioPrediction(
            id="detected",
            asr_backend="fake",
            processing_status="completed",
            detected_language="en",
            predicted_categories=["impersonation", "urgency"],
            warning_surfaced=True,
            predicted_verdict="SUSPICIOUS",
            json_valid=True,
            transcription_latency_ms=400,
            vishing_latency_ms=20,
            audio_duration_seconds=4,
            real_time_factor=0.1,
            timestamp_availability=True,
            empty_output=False,
            uncertain=False,
            word_errors=2,
            reference_word_count=4,
            word_error_rate=0.5,
            warning_latency_ms=250,
        ),
        AudioPrediction(
            id="timed-out",
            asr_backend="fake",
            processing_status="timed_out",
            transcription_latency_ms=500,
            audio_duration_seconds=5,
            real_time_factor=0.1,
            error_category="transcription_timeout",
        ),
    ]

    section = build_audio_result_section(
        examples,
        predictions,
        result_kind="deterministic_fixture",
    )

    assert section["sample_count"] == 3
    assert {row["id"] for row in section["samples"]} == {
        "legitimate",
        "detected",
        "timed-out",
    }
    assert next(row for row in section["samples"] if row["id"] == "timed-out")[
        "status"
    ] == "TIMED_OUT"
    asr = section["asr"]
    assert asr["word_error_rate"] == 0.25
    assert asr["empty_output_rate"] == pytest.approx(1 / 3)
    assert asr["uncertainty_rate"] == pytest.approx(1 / 3)
    assert asr["timeout_rate"] == pytest.approx(1 / 3)
    vishing = section["vishing"]
    assert vishing["category_precision"] == 0.5
    assert vishing["category_recall"] == pytest.approx(1 / 3)
    assert vishing["category_f1"] == 0.4
    assert vishing["warning_precision"] == 1.0
    assert vishing["warning_recall"] == 0.5
    assert vishing["warning_f1"] == pytest.approx(2 / 3)
    assert vishing["legitimate_call_false_positive_rate"] == 0.0
    assert vishing["json_validity_rate"] == pytest.approx(2 / 3)
    assert vishing["verdict_confusion_matrix"]["SUSPICIOUS"]["ERROR"] == 1


def test_audio_report_never_exports_transcripts_or_raw_audio() -> None:
    sample = audio_example(
        "private",
        verdict=Verdict.SAFE,
        scam_type="school message",
        categories=[],
        warning=False,
    )
    prediction = AudioPrediction(
        id="private",
        asr_backend="fake",
        processing_status="completed",
        predicted_verdict="SAFE",
        json_valid=True,
        transcription_latency_ms=1,
        audio_duration_seconds=1,
        real_time_factor=0.001,
        timestamp_availability=True,
        empty_output=False,
        uncertain=False,
        word_errors=0,
        reference_word_count=4,
        word_error_rate=0,
    )
    section = build_audio_result_section(
        [sample], [prediction], result_kind="deterministic_fixture"
    )
    exported = json.dumps(build_audio_evaluation(section, None))

    assert sample.reference_transcript not in exported
    assert "audio_fixture" not in exported
    assert '"full_transcripts_exported": false' in exported
    assert '"raw_audio_exported": false' in exported


def test_repository_audio_corpus_covers_required_scenarios_and_generated_provenance() -> None:
    root = Path(__file__).resolve().parents[2]
    examples = load_jsonl(root / "evaluation" / "audio-corpus.jsonl")

    assert len(examples) == 15
    assert {row.expected_language for row in examples} == {"en"}
    assert {row.expected_scam_type for row in examples}.issuperset(
        {
            "appointment confirmation",
            "delivery update",
            "school message",
            "legitimate bank fraud warning",
            "government information notice",
            "government impersonation payment",
            "immigration threat",
            "one-time-code theft",
            "remote-access technical support",
            "family-emergency transfer",
        }
    )
    assert {row.audio_quality.value for row in examples if row.audio_quality}.issuperset(
        {
            "background_noise",
            "low_volume",
            "truncated_phrase",
            "long_silence",
            "overlapping_speech",
        }
    )
    assert {row.source_type.value for row in examples} == {"audio_file", "microphone"}
    assert all(row.self_created_or_reconstructed.value == "generated" for row in examples)
    assert all((root / "evaluation" / str(row.audio_fixture)).is_file() for row in examples)
