from __future__ import annotations

import json
import math
import statistics
import subprocess
import time
from collections import Counter, defaultdict
from collections.abc import Sequence
from datetime import UTC, datetime
from enum import StrEnum
from pathlib import Path
from typing import Any
from uuid import uuid4

from pydantic import BaseModel, ConfigDict, Field, model_validator

from .backend import FakeModelBackend, ModelBackend, OpenVINOModelBackend
from .models import (
    InputEvent,
    InputMetadata,
    InputSource,
    ScamAnalysisResult,
    Verdict,
    VishingCategory,
)


class SourceType(StrEnum):
    PASTED_TEXT = "pasted_text"
    SCREEN_OCR = "screen_ocr"
    BROWSER_URL_METADATA = "browser_url_metadata"
    BROWSER_OCR_ONLY = "browser_ocr_only"
    AUDIO_FILE = "audio_file"
    MICROPHONE = "microphone"


class ExampleProvenance(StrEnum):
    SYNTHETIC = "synthetic"
    RECONSTRUCTED = "reconstructed"


class AudioQuality(StrEnum):
    CLEAR = "clear"
    BACKGROUND_NOISE = "background_noise"
    LOW_VOLUME = "low_volume"
    TRUNCATED_PHRASE = "truncated_phrase"
    LONG_SILENCE = "long_silence"
    OVERLAPPING_SPEECH = "overlapping_speech"


class AudioFixtureProvenance(StrEnum):
    SELF_CREATED = "self_created"
    GENERATED = "generated"
    RECONSTRUCTED = "reconstructed"
    PROPERLY_LICENSED = "properly_licensed"


class EvaluationExample(BaseModel):
    """One strict record in the Phase 12 JSONL evaluation format."""

    model_config = ConfigDict(extra="forbid", strict=True)

    id: str = Field(min_length=1, max_length=160, pattern=r"^[A-Za-z0-9][A-Za-z0-9._-]*$")
    text: str = Field(min_length=1, max_length=50_000)
    language: str = Field(min_length=1, max_length=32)
    expected_verdict: Verdict
    expected_scam_type: str = Field(min_length=1, max_length=160)
    source_type: SourceType
    synthetic_or_reconstructed: ExampleProvenance
    notes: str = Field(min_length=1, max_length=1_000)
    audio_fixture: str | None = Field(default=None, min_length=1, max_length=1_000)
    reference_transcript: str | None = Field(default=None, min_length=1, max_length=50_000)
    expected_language: str | None = Field(default=None, min_length=1, max_length=32)
    expected_vishing_categories: list[VishingCategory] | None = Field(default=None, max_length=8)
    expected_warning: bool | None = None
    audio_quality: AudioQuality | None = None
    self_created_or_reconstructed: AudioFixtureProvenance | None = None

    @model_validator(mode="after")
    def audio_fields_match_source(self) -> EvaluationExample:
        is_audio = self.source_type in {SourceType.AUDIO_FILE, SourceType.MICROPHONE}
        audio_fields = (
            self.audio_fixture,
            self.reference_transcript,
            self.expected_language,
            self.expected_vishing_categories,
            self.expected_warning,
            self.audio_quality,
            self.self_created_or_reconstructed,
        )
        if not is_audio and any(value is not None for value in audio_fields):
            raise ValueError("optional audio fields are only valid for audio examples")
        return self


class Stage1Prediction(BaseModel):
    model_config = ConfigDict(extra="forbid")

    id: str
    escalated: bool
    fired_categories: list[str]
    category_evidence: dict[str, list[str]]
    latency_ms: float = Field(ge=0)


class FinalPrediction(BaseModel):
    model_config = ConfigDict(extra="forbid")

    id: str
    predicted_verdict: str
    predicted_scam_type: str | None
    json_valid: bool
    latency_ms: float = Field(ge=0)
    generation_attempts: int = Field(ge=0)
    error: str | None = None


def load_jsonl(path: Path) -> list[EvaluationExample]:
    examples: list[EvaluationExample] = []
    seen_ids: set[str] = set()
    with path.open(encoding="utf-8") as handle:
        for line_number, raw_line in enumerate(handle, start=1):
            line = raw_line.strip()
            if not line:
                continue
            example = EvaluationExample.model_validate_json(line)
            if example.id in seen_ids:
                raise ValueError(f"duplicate evaluation id at line {line_number}: {example.id}")
            seen_ids.add(example.id)
            examples.append(example)
    if not examples:
        raise ValueError("evaluation dataset is empty")
    return examples


def run_stage1(
    runner_path: Path,
    dataset_path: Path,
    examples: Sequence[EvaluationExample],
) -> list[Stage1Prediction]:
    completed = subprocess.run(
        [str(runner_path), "stage1", str(dataset_path)],
        check=True,
        capture_output=True,
        text=True,
    )
    predictions = [
        Stage1Prediction.model_validate_json(line)
        for line in completed.stdout.splitlines()
        if line.strip()
    ]
    expected_ids = [example.id for example in examples]
    actual_ids = [prediction.id for prediction in predictions]
    if actual_ids != expected_ids:
        raise ValueError(
            "Stage 1 runner omitted or reordered examples: "
            f"expected={expected_ids!r} actual={actual_ids!r}"
        )
    return predictions


def run_screen_benchmarks(runner_path: Path) -> dict[str, Any]:
    completed = subprocess.run(
        [str(runner_path), "screen"],
        check=True,
        capture_output=True,
        text=True,
    )
    return dict(json.loads(completed.stdout))


def evaluate_final_model(
    examples: Sequence[EvaluationExample],
    stage1: Sequence[Stage1Prediction],
    backend: ModelBackend,
) -> list[FinalPrediction]:
    predictions: list[FinalPrediction] = []
    for example, gate in zip(examples, stage1, strict=True):
        event = _input_event(example, gate)
        started = time.perf_counter()
        try:
            result = backend.analyze(event)
            elapsed_ms = (time.perf_counter() - started) * 1_000
            serialized = result.model_dump_json()
            ScamAnalysisResult.model_validate_json(serialized)
            generation_valid, attempts = _generation_metadata(backend)
            predictions.append(
                FinalPrediction(
                    id=example.id,
                    predicted_verdict=result.verdict.value,
                    predicted_scam_type=result.scam_type,
                    json_valid=generation_valid,
                    latency_ms=elapsed_ms,
                    generation_attempts=attempts,
                )
            )
        except Exception as error:  # Keep every failed sample in the report.
            elapsed_ms = (time.perf_counter() - started) * 1_000
            predictions.append(
                FinalPrediction(
                    id=example.id,
                    predicted_verdict="ERROR",
                    predicted_scam_type=None,
                    json_valid=False,
                    latency_ms=elapsed_ms,
                    generation_attempts=_generation_metadata(backend)[1],
                    error=f"{type(error).__name__}: {error}",
                )
            )
    return predictions


def build_report(
    *,
    examples: Sequence[EvaluationExample],
    stage1: Sequence[Stage1Prediction],
    final: Sequence[FinalPrediction],
    screen_benchmarks: dict[str, Any],
    backend_name: str,
    dataset_path: Path,
    audio_evaluation: dict[str, Any] | None = None,
    generated_at: datetime | None = None,
) -> dict[str, Any]:
    generated = generated_at or datetime.now(UTC)
    details = _example_details(examples, stage1, final)
    stage1_rows = [
        _stage1_metric_row(example, prediction)
        for example, prediction in zip(examples, stage1, strict=True)
    ]
    final_rows = [
        _final_metric_row(example, prediction)
        for example, prediction in zip(examples, final, strict=True)
    ]

    report: dict[str, Any] = {
        "schema_version": 2,
        "generated_at": generated.isoformat(),
        "dataset": str(Path("evaluation") / dataset_path.name),
        "dataset_size": len(examples),
        "backend": backend_name,
        "provenance_counts": dict(
            sorted(
                Counter(
                    example.synthetic_or_reconstructed.value for example in examples
                ).items()
            )
        ),
        "stage1": _section(stage1_rows, include_json_validity=False),
        "final_model": {
            **_section(final_rows, include_json_validity=True),
            "verdict_confusion_matrix": _multiclass_confusion(final_rows),
            "scam_type_accuracy": _scam_type_accuracy(final_rows),
        },
        "browser_url_metadata_vs_ocr_only": _browser_comparison(
            stage1_rows,
            final_rows,
        ),
        "screen_processing_benchmarks": screen_benchmarks,
        "examples": details,
        "failed_examples": [row for row in details if not row["passed"]],
        "limitations": [
            "Every corpus row is synthetic or reconstructed; this is not a field or user study.",
            "The corpus is small and was authored alongside the taxonomy, so its "
            "estimates have wide uncertainty and may be circular.",
            "Screen-processing benchmarks use deterministic synthetic frames rather "
            "than a live desktop capture.",
            "OpenVINO timings are device-specific and include generation but not "
            "application startup or screen OCR.",
            "UNCERTAIN and ERROR are treated as negative for binary scam-detection metrics.",
        ],
    }
    if audio_evaluation is not None:
        report["audio_evaluation"] = audio_evaluation
        report["limitations"].extend(
            [
                "Audio fixtures use generated macOS system voices and self-authored or "
                "reconstructed scripts; they are not native-speaker validation.",
                "Only languages listed in each audio result's tested-language groups were "
                "evaluated; no broader ASR language support is claimed.",
                "Warning latency is a fixture-pipeline measurement, not a human-call or "
                "end-to-end UI latency measurement.",
            ]
        )
    return report


def write_reports(report: dict[str, Any], output_directory: Path) -> tuple[Path, Path]:
    output_directory.mkdir(parents=True, exist_ok=True)
    json_path = output_directory / "evaluation-report.json"
    markdown_path = output_directory / "evaluation-report.md"
    json_path.write_text(
        json.dumps(report, ensure_ascii=False, indent=2, sort_keys=True) + "\n",
        encoding="utf-8",
    )
    markdown_path.write_text(render_markdown(report), encoding="utf-8")
    return json_path, markdown_path


def render_markdown(report: dict[str, Any]) -> str:
    stage1 = report["stage1"]
    final = report["final_model"]
    lines = [
        "# Scam Triage quantitative evaluation",
        "",
        f"Generated: `{report['generated_at']}`",
        f"Dataset: `{report['dataset']}` ({report['dataset_size']} examples)",
        f"Final backend: `{report['backend']}`",
        "",
        "> All examples are synthetic or reconstructed. These measurements are not "
        "field-validation results.",
        "",
        "## Stage 1 metrics",
        "",
        _metric_table(stage1["overall"]),
        "",
        "### Stage 1 confusion matrix",
        "",
        _binary_confusion_table(stage1["overall"]["confusion_matrix"]),
        "",
        "### Stage 1 by language",
        "",
        _group_table(stage1["by_language"]),
        "",
        "### Stage 1 by scam type",
        "",
        _group_table(stage1["by_scam_type"]),
        "",
        "## Final-model metrics",
        "",
        _metric_table(final["overall"]),
        "",
        "### Final binary confusion matrix",
        "",
        _binary_confusion_table(final["overall"]["confusion_matrix"]),
        "",
        "### Final verdict confusion matrix",
        "",
        _multiclass_confusion_table(final["verdict_confusion_matrix"]),
        "",
        "### Final model by language",
        "",
        _group_table(final["by_language"]),
        "",
        "### Final model by scam type",
        "",
        _group_table(final["by_scam_type"]),
        "",
        "## Browser URL metadata versus OCR-only",
        "",
        "### Stage 1",
        "",
        _group_table(report["browser_url_metadata_vs_ocr_only"]["stage1"]),
        "",
        "### Final model",
        "",
        _group_table(report["browser_url_metadata_vs_ocr_only"]["final_model"]),
        "",
        "## Screen-processing benchmarks",
        "",
        "| Metric | Value |",
        "|---|---:|",
    ]
    for key, value in report["screen_processing_benchmarks"].items():
        displayed = _percentage(value) if key.endswith("_rate") else _display(value)
        lines.append(f"| {key.replace('_', ' ')} | {displayed} |")

    if "audio_evaluation" in report:
        lines.extend(_audio_markdown(report["audio_evaluation"]))

    lines.extend(
        [
            "",
            "## All examples (including failures)",
            "",
            "| Status | ID | Provenance | Language | Source | Expected | Stage 1 | "
            "Final | Expected type | Predicted type | JSON valid | Latency ms |",
            "|---|---|---|---|---|---|---|---|---|---|---:|---:|",
        ]
    )
    for row in report["examples"]:
        status = "PASS" if row["passed"] else "FAIL"
        lines.append(
            "| "
            + " | ".join(
                _escape_markdown(str(value))
                for value in (
                    status,
                    row["id"],
                    row["synthetic_or_reconstructed"],
                    row["language"],
                    row["source_type"],
                    row["expected_verdict"],
                    "ESCALATE" if row["stage1_escalated"] else "NO",
                    row["final_predicted_verdict"],
                    row["expected_scam_type"],
                    row["final_predicted_scam_type"] or "—",
                    row["json_valid"],
                    f"{row['final_latency_ms']:.3f}",
                )
            )
            + " |"
        )

    lines.extend(["", "## Limitations", ""])
    lines.extend(f"- {item}" for item in report["limitations"])
    lines.append("")
    return "\n".join(lines)


def _input_event(example: EvaluationExample, gate: Stage1Prediction) -> InputEvent:
    source = {
        SourceType.PASTED_TEXT: InputSource.PASTED_TEXT,
        SourceType.SCREEN_OCR: InputSource.SCREEN_OCR,
        SourceType.BROWSER_URL_METADATA: InputSource.BROWSER_DOM_RESERVED_FOR_FUTURE_USE,
        SourceType.BROWSER_OCR_ONLY: InputSource.SCREEN_OCR,
    }[example.source_type]
    return InputEvent(
        request_id=uuid4(),
        source=source,
        captured_at=datetime.now(UTC),
        application_bundle_id=(
            "com.apple.Safari"
            if example.source_type in {SourceType.BROWSER_URL_METADATA, SourceType.BROWSER_OCR_ONLY}
            else None
        ),
        text=example.text,
        normalized_text=" ".join(example.text.split()),
        language=example.language,
        metadata=InputMetadata(
            categories_from_gate=gate.fired_categories,
            gate_evidence=gate.category_evidence,
        ),
    )


def _audio_markdown(audio: dict[str, Any]) -> list[str]:
    lines = [
        "",
        "## Audio and vishing evaluation",
        "",
        "> Reports contain fixture identifiers and aggregate measurements only. Full "
        "transcripts and raw audio are excluded.",
    ]
    for key, title in (
        ("deterministic_fixture_results", "Deterministic fixture results"),
        ("real_openvino_model_results", "Real OpenVINO ASR results"),
    ):
        section = audio[key]
        lines.extend(["", f"### {title}", ""])
        if section["status"] != "completed":
            lines.append(f"Status: `{section['status']}` — {section['reason']}")
            continue
        lines.extend(
            [
                f"ASR backend: `{section['asr_backend']}`",
                f"Samples: {section['sample_count']} "
                f"({section['failed_sample_count']} failed)",
                "",
                "#### ASR metrics",
                "",
                _audio_asr_table(section["asr"]),
                "",
                "#### Vishing metrics",
                "",
                _audio_vishing_table(section["vishing"]),
                "",
                "#### Final-verdict confusion matrix",
                "",
                _multiclass_confusion_table(section["vishing"]["verdict_confusion_matrix"]),
            ]
        )
        for group_key, group_title in (
            ("by_language", "tested language"),
            ("by_scam_type", "scam type"),
            ("by_audio_quality", "audio quality"),
            ("by_source_type", "imported file versus microphone fixture"),
        ):
            lines.extend(
                [
                    "",
                    f"#### By {group_title}",
                    "",
                    _audio_group_table(section[group_key]),
                ]
            )
        lines.extend(
            [
                "",
                "#### All audio samples (including failures)",
                "",
                "| Status | ID | Provenance | Language | Scam type | Quality | Source | "
                "Expected warning | Warning | Expected verdict | Verdict | WER | JSON valid |",
                "|---|---|---|---|---|---|---|---:|---:|---|---|---:|---:|",
            ]
        )
        for row in section["samples"]:
            lines.append(
                "| "
                + " | ".join(
                    _escape_markdown(str(value))
                    for value in (
                        row["status"],
                        row["id"],
                        row["provenance"],
                        row["expected_language"],
                        row["scam_type"],
                        row["audio_quality"],
                        row["source_type"],
                        row["expected_warning"],
                        row["warning_surfaced"],
                        row["expected_verdict"],
                        row["predicted_verdict"],
                        _display(row["word_error_rate"]),
                        row["json_valid"],
                    )
                )
                + " |"
            )
    return lines


def _audio_asr_table(metrics: dict[str, Any]) -> str:
    return "\n".join(
        [
            "| N | WER | Median transcription ms | p95 transcription ms | Audio seconds | "
            "RTF | Timestamps | Empty output | Uncertain | Failed | Timed out |",
            "|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|",
            "| "
            + " | ".join(
                [
                    str(metrics["sample_count"]),
                    _percentage(metrics["word_error_rate"]),
                    _milliseconds(metrics["median_transcription_latency_ms"]),
                    _milliseconds(metrics["p95_transcription_latency_ms"]),
                    _display(metrics["total_audio_duration_seconds"]),
                    _display(metrics["real_time_factor"]),
                    _percentage(metrics["timestamp_availability_rate"]),
                    _percentage(metrics["empty_output_rate"]),
                    _percentage(metrics["uncertainty_rate"]),
                    _percentage(metrics["failure_rate"]),
                    _percentage(metrics["timeout_rate"]),
                ]
            )
            + " |",
        ]
    )


def _audio_vishing_table(metrics: dict[str, Any]) -> str:
    return "\n".join(
        [
            "| Category precision | Category recall | Category F1 | Warning precision | "
            "Warning recall | Warning F1 | Legitimate-call FPR | JSON validity | "
            "Median warning ms | p95 warning ms |",
            "|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|",
            "| "
            + " | ".join(
                [
                    _percentage(metrics["category_precision"]),
                    _percentage(metrics["category_recall"]),
                    _percentage(metrics["category_f1"]),
                    _percentage(metrics["warning_precision"]),
                    _percentage(metrics["warning_recall"]),
                    _percentage(metrics["warning_f1"]),
                    _percentage(metrics["legitimate_call_false_positive_rate"]),
                    _percentage(metrics["json_validity_rate"]),
                    _milliseconds(metrics["median_warning_latency_ms"]),
                    _milliseconds(metrics["p95_warning_latency_ms"]),
                ]
            )
            + " |",
        ]
    )


def _audio_group_table(groups: dict[str, dict[str, Any]]) -> str:
    lines = [
        "| Group | N | WER | RTF | Empty | Uncertain | Category F1 | Warning F1 | FPR | "
        "JSON valid |",
        "|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|",
    ]
    for group, values in groups.items():
        asr = values["asr"]
        vishing = values["vishing"]
        lines.append(
            "| "
            + " | ".join(
                [
                    _escape_markdown(group),
                    str(values["sample_count"]),
                    _percentage(asr["word_error_rate"]),
                    _display(asr["real_time_factor"]),
                    _percentage(asr["empty_output_rate"]),
                    _percentage(asr["uncertainty_rate"]),
                    _percentage(vishing["category_f1"]),
                    _percentage(vishing["warning_f1"]),
                    _percentage(vishing["legitimate_call_false_positive_rate"]),
                    _percentage(vishing["json_validity_rate"]),
                ]
            )
            + " |"
        )
    return "\n".join(lines)


def _generation_metadata(backend: ModelBackend) -> tuple[bool, int]:
    if isinstance(backend, OpenVINOModelBackend):
        return bool(backend.last_generation_valid), backend.last_generation_attempts
    if isinstance(backend, FakeModelBackend):
        return True, 1
    return True, 1


def _is_positive(verdict: str) -> bool:
    return verdict in {Verdict.SCAM.value, Verdict.SUSPICIOUS.value}


def _stage1_metric_row(
    example: EvaluationExample,
    prediction: Stage1Prediction,
) -> dict[str, Any]:
    return {
        "id": example.id,
        "language": example.language,
        "scam_type": example.expected_scam_type,
        "source_type": example.source_type.value,
        "expected_verdict": example.expected_verdict.value,
        "predicted_verdict": "SUSPICIOUS" if prediction.escalated else "SAFE",
        "latency_ms": prediction.latency_ms,
        "json_valid": None,
        "expected_scam_type": example.expected_scam_type,
        "predicted_scam_type": None,
    }


def _final_metric_row(
    example: EvaluationExample,
    prediction: FinalPrediction,
) -> dict[str, Any]:
    return {
        "id": example.id,
        "language": example.language,
        "scam_type": example.expected_scam_type,
        "source_type": example.source_type.value,
        "expected_verdict": example.expected_verdict.value,
        "predicted_verdict": prediction.predicted_verdict,
        "latency_ms": prediction.latency_ms,
        "json_valid": prediction.json_valid,
        "expected_scam_type": example.expected_scam_type,
        "predicted_scam_type": prediction.predicted_scam_type,
    }


def _section(rows: Sequence[dict[str, Any]], *, include_json_validity: bool) -> dict[str, Any]:
    return {
        "overall": _metrics(rows, include_json_validity=include_json_validity),
        "by_language": _group_metrics(rows, "language", include_json_validity),
        "by_scam_type": _group_metrics(rows, "scam_type", include_json_validity),
        "by_source_type": _group_metrics(rows, "source_type", include_json_validity),
    }


def _metrics(
    rows: Sequence[dict[str, Any]],
    *,
    include_json_validity: bool,
) -> dict[str, Any]:
    tp = fp = tn = fn = 0
    for row in rows:
        expected = _is_positive(str(row["expected_verdict"]))
        predicted = _is_positive(str(row["predicted_verdict"]))
        if expected and predicted:
            tp += 1
        elif not expected and predicted:
            fp += 1
        elif not expected and not predicted:
            tn += 1
        else:
            fn += 1
    precision = _ratio(tp, tp + fp)
    recall = _ratio(tp, tp + fn)
    f1 = (
        _ratio(2 * precision * recall, precision + recall)
        if precision is not None and recall is not None
        else None
    )
    latencies = [float(row["latency_ms"]) for row in rows]
    json_values = [bool(row["json_valid"]) for row in rows] if include_json_validity else []
    return {
        "example_count": len(rows),
        "confusion_matrix": {
            "true_positive": tp,
            "false_positive": fp,
            "true_negative": tn,
            "false_negative": fn,
        },
        "precision": precision,
        "recall": recall,
        "f1": f1,
        "false_positive_rate": _ratio(fp, fp + tn),
        "json_validity_rate": _ratio(sum(json_values), len(json_values)) if json_values else None,
        "median_latency_ms": statistics.median(latencies) if latencies else None,
        "p95_latency_ms": _percentile_nearest_rank(latencies, 0.95),
    }


def _group_metrics(
    rows: Sequence[dict[str, Any]],
    key: str,
    include_json_validity: bool,
) -> dict[str, Any]:
    grouped: dict[str, list[dict[str, Any]]] = defaultdict(list)
    for row in rows:
        grouped[str(row[key])].append(row)
    return {
        group: _metrics(items, include_json_validity=include_json_validity)
        for group, items in sorted(grouped.items())
    }


def _multiclass_confusion(rows: Sequence[dict[str, Any]]) -> dict[str, dict[str, int]]:
    labels = [verdict.value for verdict in Verdict] + ["ERROR"]
    matrix = {expected: {predicted: 0 for predicted in labels} for expected in labels[:-1]}
    for row in rows:
        expected = str(row["expected_verdict"])
        predicted = str(row["predicted_verdict"])
        if predicted not in labels:
            predicted = "ERROR"
        matrix[expected][predicted] += 1
    return matrix


def _scam_type_accuracy(rows: Sequence[dict[str, Any]]) -> float | None:
    if not rows:
        return None
    matches = sum(
        str(row["expected_scam_type"]).casefold()
        == str(row["predicted_scam_type"] or "").casefold()
        for row in rows
    )
    return matches / len(rows)


def _browser_comparison(
    stage1_rows: Sequence[dict[str, Any]],
    final_rows: Sequence[dict[str, Any]],
) -> dict[str, Any]:
    def browser_rows(rows: Sequence[dict[str, Any]]) -> list[dict[str, Any]]:
        return [
            row
            for row in rows
            if row["source_type"]
            in {SourceType.BROWSER_URL_METADATA.value, SourceType.BROWSER_OCR_ONLY.value}
        ]

    stage1_browser_rows = browser_rows(stage1_rows)
    final_browser_rows = browser_rows(final_rows)
    return {
        "stage1": _group_metrics(stage1_browser_rows, "source_type", False),
        "final_model": _group_metrics(final_browser_rows, "source_type", True),
        "example_ids": [row["id"] for row in final_browser_rows],
    }


def _example_details(
    examples: Sequence[EvaluationExample],
    stage1: Sequence[Stage1Prediction],
    final: Sequence[FinalPrediction],
) -> list[dict[str, Any]]:
    rows: list[dict[str, Any]] = []
    for example, gate, prediction in zip(examples, stage1, final, strict=True):
        verdict_match = prediction.predicted_verdict == example.expected_verdict.value
        scam_type_match = (
            (prediction.predicted_scam_type or "").casefold()
            == example.expected_scam_type.casefold()
        )
        rows.append(
            {
                **example.model_dump(mode="json", exclude_none=True),
                "stage1_escalated": gate.escalated,
                "stage1_fired_categories": gate.fired_categories,
                "stage1_latency_ms": gate.latency_ms,
                "final_predicted_verdict": prediction.predicted_verdict,
                "final_predicted_scam_type": prediction.predicted_scam_type,
                "final_latency_ms": prediction.latency_ms,
                "json_valid": prediction.json_valid,
                "generation_attempts": prediction.generation_attempts,
                "verdict_match": verdict_match,
                "scam_type_match": scam_type_match,
                "passed": verdict_match and scam_type_match and prediction.json_valid,
                "error": prediction.error,
            }
        )
    return rows


def _ratio(numerator: float, denominator: float) -> float | None:
    return numerator / denominator if denominator else None


def _percentile_nearest_rank(values: Sequence[float], percentile: float) -> float | None:
    if not values:
        return None
    ordered = sorted(values)
    index = max(0, math.ceil(percentile * len(ordered)) - 1)
    return ordered[index]


def _metric_table(metrics: dict[str, Any]) -> str:
    return "\n".join(
        [
            "| Examples | Precision | Recall | F1 | False-positive rate | JSON validity | "
            "Median latency | p95 latency |",
            "|---:|---:|---:|---:|---:|---:|---:|---:|",
            "| "
            + " | ".join(
                [
                    str(metrics["example_count"]),
                    _percentage(metrics["precision"]),
                    _percentage(metrics["recall"]),
                    _percentage(metrics["f1"]),
                    _percentage(metrics["false_positive_rate"]),
                    _percentage(metrics["json_validity_rate"]),
                    _milliseconds(metrics["median_latency_ms"]),
                    _milliseconds(metrics["p95_latency_ms"]),
                ]
            )
            + " |",
        ]
    )


def _binary_confusion_table(matrix: dict[str, int]) -> str:
    return "\n".join(
        [
            "| | Predicted positive | Predicted negative |",
            "|---|---:|---:|",
            f"| Actual positive | {matrix['true_positive']} | {matrix['false_negative']} |",
            f"| Actual negative | {matrix['false_positive']} | {matrix['true_negative']} |",
        ]
    )


def _multiclass_confusion_table(matrix: dict[str, dict[str, int]]) -> str:
    labels = [verdict.value for verdict in Verdict] + ["ERROR"]
    lines = [
        "| Actual \\ Predicted | " + " | ".join(labels) + " |",
        "|---|" + "---:|" * len(labels),
    ]
    for expected, values in matrix.items():
        lines.append(f"| {expected} | " + " | ".join(str(values[label]) for label in labels) + " |")
    return "\n".join(lines)


def _group_table(groups: dict[str, dict[str, Any]]) -> str:
    lines = [
        "| Group | N | Precision | Recall | F1 | FPR | JSON valid | Median ms | p95 ms |",
        "|---|---:|---:|---:|---:|---:|---:|---:|---:|",
    ]
    for group, metrics in groups.items():
        lines.append(
            "| "
            + " | ".join(
                [
                    _escape_markdown(group),
                    str(metrics["example_count"]),
                    _percentage(metrics["precision"]),
                    _percentage(metrics["recall"]),
                    _percentage(metrics["f1"]),
                    _percentage(metrics["false_positive_rate"]),
                    _percentage(metrics["json_validity_rate"]),
                    _milliseconds(metrics["median_latency_ms"]),
                    _milliseconds(metrics["p95_latency_ms"]),
                ]
            )
            + " |"
        )
    return "\n".join(lines)


def _percentage(value: Any) -> str:
    return "N/A" if value is None else f"{float(value) * 100:.1f}%"


def _milliseconds(value: Any) -> str:
    return "N/A" if value is None else f"{float(value):.3f}"


def _display(value: Any) -> str:
    if isinstance(value, float):
        return f"{value:.6f}"
    return str(value)


def _escape_markdown(value: str) -> str:
    return value.replace("|", "\\|").replace("\n", " ")
