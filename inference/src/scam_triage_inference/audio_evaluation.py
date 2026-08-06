from __future__ import annotations

import base64
import math
import re
import statistics
import struct
import time
import unicodedata
import wave
from collections import defaultdict
from collections.abc import Sequence
from pathlib import Path
from typing import Any, Literal
from uuid import uuid4

from pydantic import BaseModel, ConfigDict, Field

from .asr import (
    ASR_SAMPLE_RATE,
    MAX_DECODED_CHUNK_BYTES,
    ASRBackend,
    ASRSessionError,
    ASRSessionManager,
    FakeASRBackend,
)
from .backend import FakeModelBackend, ModelBackend
from .evaluation import EvaluationExample, SourceType
from .models import (
    AudioChunk,
    AudioSampleFormat,
    AudioSessionStart,
    TranscriptionResult,
    Verdict,
    VishingAnalysisRequest,
    VishingAnalysisResponse,
)
from .vishing import VishingAnalyzer, VishingGate


class AudioPrediction(BaseModel):
    """Transcript-free per-fixture measurements safe to include in reports."""

    model_config = ConfigDict(extra="forbid", strict=True)

    id: str
    asr_backend: str
    processing_status: Literal["completed", "failed", "timed_out"]
    detected_language: str | None = None
    predicted_categories: list[str] = Field(default_factory=list)
    warning_surfaced: bool = False
    predicted_verdict: str = "ERROR"
    json_valid: bool = False
    transcription_latency_ms: float | None = Field(default=None, ge=0)
    vishing_latency_ms: float | None = Field(default=None, ge=0)
    audio_duration_seconds: float | None = Field(default=None, ge=0)
    real_time_factor: float | None = Field(default=None, ge=0)
    timestamp_availability: bool = False
    empty_output: bool = True
    uncertain: bool = True
    word_errors: int | None = Field(default=None, ge=0)
    reference_word_count: int | None = Field(default=None, ge=0)
    word_error_rate: float | None = Field(default=None, ge=0)
    warning_latency_ms: float | None = Field(default=None, ge=0)
    error_category: str | None = None


def evaluate_audio_examples(
    examples: Sequence[EvaluationExample],
    *,
    dataset_path: Path,
    asr_backend: ASRBackend | None,
    vishing_backend: ModelBackend | None = None,
    transcription_timeout_seconds: float = 1_800,
) -> list[AudioPrediction]:
    """Evaluate every audio row, retaining failures and excluding transcript content."""

    shared_asr = asr_backend
    predictions: list[AudioPrediction] = []
    for example in examples:
        backend = shared_asr or FakeASRBackend(
            text=example.reference_transcript or "",
            detected_language=example.expected_language or example.language,
        )
        predictions.append(
            _evaluate_audio_example(
                example,
                dataset_path=dataset_path,
                asr_backend=backend,
                vishing_backend=vishing_backend or FakeModelBackend(),
                transcription_timeout_seconds=transcription_timeout_seconds,
            )
        )
    return predictions


def build_audio_result_section(
    examples: Sequence[EvaluationExample],
    predictions: Sequence[AudioPrediction],
    *,
    result_kind: Literal["deterministic_fixture", "real_openvino"],
) -> dict[str, Any]:
    if len(examples) != len(predictions):
        raise ValueError("audio examples and predictions must have equal lengths")
    if [item.id for item in examples] != [item.id for item in predictions]:
        raise ValueError("audio evaluator omitted or reordered samples")

    pairs = list(zip(examples, predictions, strict=True))
    samples = [_sanitized_sample(example, prediction) for example, prediction in pairs]
    return {
        "status": "completed",
        "result_kind": result_kind,
        "asr_backend": _single_backend(predictions),
        "sample_count": len(pairs),
        "failed_sample_count": sum(not row["passed"] for row in samples),
        "asr": _asr_metrics(pairs),
        "vishing": _vishing_metrics(pairs),
        "by_language": _audio_groups(pairs, "language"),
        "by_scam_type": _audio_groups(pairs, "scam_type"),
        "by_audio_quality": _audio_groups(pairs, "audio_quality"),
        "by_source_type": _audio_groups(pairs, "source_type"),
        "samples": samples,
        "failed_samples": [row for row in samples if not row["passed"]],
    }


def build_audio_evaluation(
    deterministic: dict[str, Any],
    real_openvino: dict[str, Any] | None,
) -> dict[str, Any]:
    real = real_openvino or {
        "status": "not_run",
        "reason": "No explicit real-ASR flag and local model path were supplied.",
    }
    by_backend = {
        deterministic["asr_backend"]: _backend_summary(deterministic)
    }
    if real.get("status") == "completed":
        by_backend[str(real["asr_backend"])] = _backend_summary(real)
    return {
        "deterministic_fixture_results": deterministic,
        "real_openvino_model_results": real,
        "by_asr_backend": by_backend,
        "privacy": {
            "full_transcripts_exported": False,
            "raw_audio_exported": False,
        },
        "warning_latency_definition": (
            "Elapsed fixture-pipeline time from the end of the first transcript prefix that "
            "clearly satisfies the production vishing gate until the warning response. "
            "Microphone fixtures include the remaining fixture playback timeline; imported "
            "fixtures begin with the full local file available."
        ),
    }


def _backend_summary(section: dict[str, Any]) -> dict[str, Any]:
    return {
        "result_kind": section["result_kind"],
        "sample_count": section["sample_count"],
        "failed_sample_count": section["failed_sample_count"],
        "asr": section["asr"],
        "vishing": section["vishing"],
    }


def word_error_counts(reference: str, hypothesis: str) -> tuple[int, int]:
    reference_words = _normalized_words(reference)
    hypothesis_words = _normalized_words(hypothesis)
    previous = list(range(len(hypothesis_words) + 1))
    for ref_word in reference_words:
        current = [previous[0] + 1]
        for index, hypothesis_word in enumerate(hypothesis_words, start=1):
            current.append(
                min(
                    current[-1] + 1,
                    previous[index] + 1,
                    previous[index - 1] + (ref_word != hypothesis_word),
                )
            )
        previous = current
    return previous[-1], len(reference_words)


def _evaluate_audio_example(
    example: EvaluationExample,
    *,
    dataset_path: Path,
    asr_backend: ASRBackend,
    vishing_backend: ModelBackend,
    transcription_timeout_seconds: float,
) -> AudioPrediction:
    audio_duration: float | None = None
    transcription_latency_ms: float | None = None
    backend_label = type(asr_backend).__name__
    try:
        fixture = _fixture_path(example, dataset_path)
        samples, audio_duration = _read_pcm_wave(fixture)
        transcription, transcription_latency_ms = _transcribe(
            samples,
            audio_duration=audio_duration,
            backend=asr_backend,
            timeout_seconds=transcription_timeout_seconds,
        )
        transcript = " ".join(segment.text for segment in transcription.segments).strip()
        word_errors: int | None = None
        reference_words: int | None = None
        wer: float | None = None
        if example.reference_transcript is not None:
            word_errors, reference_words = word_error_counts(
                example.reference_transcript,
                transcript,
            )
            wer = _ratio(word_errors, reference_words)

        request = VishingAnalysisRequest(
            type="vishing_analyze",
            request_id=transcription.request_id,
            session_id=transcription.session_id,
            session_token=transcription.session_token,
            segments=transcription.segments,
            language=example.expected_language or example.language,
            timestamp_availability=transcription.timestamp_availability,
            transcript_complete=not transcription.uncertain,
            transcript_quality=None,
        )
        vishing_started = time.perf_counter()
        response = VishingAnalyzer(vishing_backend).analyze(request)
        vishing_latency_ms = (time.perf_counter() - vishing_started) * 1_000
        VishingAnalysisResponse.model_validate_json(response.model_dump_json())
        result = response.analysis_result
        predicted_verdict = result.verdict.value if result is not None else Verdict.SAFE.value
        warning_surfaced = (
            response.gate_result.escalated
            and predicted_verdict in {Verdict.SCAM.value, Verdict.SUSPICIOUS.value}
        )
        warning_latency_ms = _warning_latency_ms(
            example,
            request,
            response,
            audio_duration=audio_duration,
            transcription_latency_ms=transcription_latency_ms,
            vishing_latency_ms=vishing_latency_ms,
        )
        timed_out = any("timeout" in reason for reason in response.uncertainty_reasons)
        return AudioPrediction(
            id=example.id,
            asr_backend=backend_label,
            processing_status="timed_out" if timed_out else "completed",
            detected_language=transcription.detected_language,
            predicted_categories=[item.value for item in response.gate_result.fired_categories],
            warning_surfaced=warning_surfaced,
            predicted_verdict=predicted_verdict,
            json_valid=not timed_out,
            transcription_latency_ms=transcription_latency_ms,
            vishing_latency_ms=vishing_latency_ms,
            audio_duration_seconds=audio_duration,
            real_time_factor=_ratio(transcription_latency_ms / 1_000, audio_duration),
            timestamp_availability=transcription.timestamp_availability,
            empty_output=not bool(transcript),
            uncertain=transcription.uncertain
            or bool(response.uncertainty_reasons)
            or predicted_verdict == Verdict.UNCERTAIN.value,
            word_errors=word_errors,
            reference_word_count=reference_words,
            word_error_rate=wer,
            warning_latency_ms=warning_latency_ms,
            error_category="model_timeout" if timed_out else None,
        )
    except ASRSessionError as error:
        diagnostics = error.diagnostics
        latency = (
            diagnostics.transcription_seconds * 1_000
            if diagnostics is not None and diagnostics.transcription_seconds is not None
            else transcription_latency_ms
        )
        duration = (
            diagnostics.audio_duration_seconds
            if diagnostics is not None and diagnostics.audio_duration_seconds > 0
            else audio_duration
        )
        timed_out = error.code in {"transcription_timeout", "session_timeout"}
        return _failed_prediction(
            example.id,
            backend_label,
            duration,
            latency,
            timed_out=timed_out,
            error_category=error.code,
        )
    except Exception as error:
        return _failed_prediction(
            example.id,
            backend_label,
            audio_duration,
            transcription_latency_ms,
            timed_out=False,
            error_category=type(error).__name__,
        )


def _transcribe(
    samples: Sequence[float],
    *,
    audio_duration: float,
    backend: ASRBackend,
    timeout_seconds: float,
) -> tuple[TranscriptionResult, float]:
    manager = ASRSessionManager(
        backend,
        max_duration_seconds=max(1.0, audio_duration + 0.1),
        session_timeout_seconds=120,
        transcription_timeout_seconds=timeout_seconds,
    )
    request_id, session_id, owner_id = uuid4(), uuid4(), uuid4()
    start = manager.start(
        AudioSessionStart(
            type="audio_session_start",
            request_id=request_id,
            session_id=session_id,
            sample_rate=ASR_SAMPLE_RATE,
            channel_count=1,
            sample_format=AudioSampleFormat.FLOAT32_LE,
            total_samples=len(samples),
            duration_seconds=audio_duration,
        ),
        owner_id,
    )
    samples_per_chunk = MAX_DECODED_CHUNK_BYTES // 4
    for chunk_index, offset in enumerate(range(0, len(samples), samples_per_chunk)):
        chunk = samples[offset : offset + samples_per_chunk]
        payload = struct.pack(f"<{len(chunk)}f", *chunk)
        manager.add_chunk(
            AudioChunk(
                type="audio_chunk",
                request_id=request_id,
                session_id=session_id,
                session_token=start.session_token,
                chunk_index=chunk_index,
                sample_rate=ASR_SAMPLE_RATE,
                channel_count=1,
                sample_format=AudioSampleFormat.FLOAT32_LE,
                decoded_byte_count=len(payload),
                final_chunk=offset + len(chunk) == len(samples),
                payload=base64.b64encode(payload).decode("ascii"),
            ),
            owner_id,
        )
    started = time.perf_counter()
    result = manager.finish(session_id, request_id, owner_id, start.session_token)
    return result, (time.perf_counter() - started) * 1_000


def _fixture_path(example: EvaluationExample, dataset_path: Path) -> Path:
    if example.audio_fixture is None:
        raise ValueError("audio_fixture is missing")
    dataset_directory = dataset_path.resolve().parent
    fixture = (dataset_directory / example.audio_fixture).resolve()
    if not fixture.is_relative_to(dataset_directory):
        raise ValueError("audio_fixture escapes the evaluation directory")
    if not fixture.is_file():
        raise FileNotFoundError("audio fixture is unavailable")
    return fixture


def _read_pcm_wave(path: Path) -> tuple[list[float], float]:
    with wave.open(str(path), "rb") as source:
        if source.getnchannels() != 1 or source.getframerate() != ASR_SAMPLE_RATE:
            raise ValueError("audio fixture must be 16 kHz mono PCM")
        if source.getsampwidth() != 2 or source.getcomptype() != "NONE":
            raise ValueError("audio fixture must be uncompressed signed 16-bit PCM")
        frame_count = source.getnframes()
        if frame_count <= 0:
            raise ValueError("audio fixture is empty")
        raw = source.readframes(frame_count)
    integer_samples = struct.unpack(f"<{frame_count}h", raw)
    return [sample / 32_768 for sample in integer_samples], frame_count / ASR_SAMPLE_RATE


def _warning_latency_ms(
    example: EvaluationExample,
    request: VishingAnalysisRequest,
    response: VishingAnalysisResponse,
    *,
    audio_duration: float,
    transcription_latency_ms: float,
    vishing_latency_ms: float,
) -> float | None:
    if not response.gate_result.escalated:
        return None
    first_trigger_seconds = _first_escalating_prefix_seconds(request)
    if first_trigger_seconds is None:
        return None
    source_availability_seconds = (
        audio_duration if example.source_type is SourceType.MICROPHONE else 0.0
    )
    warning_surface_seconds = (
        source_availability_seconds
        + transcription_latency_ms / 1_000
        + vishing_latency_ms / 1_000
    )
    return max(0.0, warning_surface_seconds - first_trigger_seconds) * 1_000


def _first_escalating_prefix_seconds(request: VishingAnalysisRequest) -> float | None:
    for end_index in range(1, len(request.segments) + 1):
        prefix = request.model_copy(update={"segments": request.segments[:end_index]})
        if VishingGate().evaluate(prefix).escalated:
            return request.segments[end_index - 1].end_seconds
    return None


def _failed_prediction(
    identifier: str,
    backend_name: str,
    audio_duration: float | None,
    transcription_latency_ms: float | None,
    *,
    timed_out: bool,
    error_category: str,
) -> AudioPrediction:
    return AudioPrediction(
        id=identifier,
        asr_backend=backend_name,
        processing_status="timed_out" if timed_out else "failed",
        transcription_latency_ms=transcription_latency_ms,
        audio_duration_seconds=audio_duration,
        real_time_factor=(
            _ratio(transcription_latency_ms / 1_000, audio_duration)
            if transcription_latency_ms is not None and audio_duration is not None
            else None
        ),
        error_category=error_category,
    )


def _asr_metrics(
    pairs: Sequence[tuple[EvaluationExample, AudioPrediction]],
) -> dict[str, Any]:
    predictions = [prediction for _, prediction in pairs]
    latencies = [
        prediction.transcription_latency_ms
        for prediction in predictions
        if prediction.transcription_latency_ms is not None
    ]
    durations = [
        prediction.audio_duration_seconds
        for prediction in predictions
        if prediction.audio_duration_seconds is not None
    ]
    word_errors = sum(
        prediction.word_errors or 0
        for prediction in predictions
        if prediction.reference_word_count is not None
    )
    reference_words = sum(
        prediction.reference_word_count or 0
        for prediction in predictions
        if prediction.reference_word_count is not None
    )
    total_transcription_seconds = sum(latencies) / 1_000
    total_audio_seconds = sum(durations)
    sample_count = len(predictions)
    return {
        "sample_count": sample_count,
        "reference_transcript_count": sum(
            prediction.reference_word_count is not None for prediction in predictions
        ),
        "word_error_count": word_errors,
        "reference_word_count": reference_words,
        "word_error_rate": _ratio(word_errors, reference_words),
        "median_transcription_latency_ms": _median(latencies),
        "p95_transcription_latency_ms": _percentile_nearest_rank(latencies, 0.95),
        "total_audio_duration_seconds": total_audio_seconds,
        "real_time_factor": _ratio(total_transcription_seconds, total_audio_seconds),
        "timestamp_availability_rate": _ratio(
            sum(prediction.timestamp_availability for prediction in predictions),
            sample_count,
        ),
        "empty_output_rate": _ratio(
            sum(prediction.empty_output for prediction in predictions), sample_count
        ),
        "uncertainty_rate": _ratio(
            sum(prediction.uncertain for prediction in predictions), sample_count
        ),
        "failure_rate": _ratio(
            sum(prediction.processing_status == "failed" for prediction in predictions),
            sample_count,
        ),
        "timeout_rate": _ratio(
            sum(prediction.processing_status == "timed_out" for prediction in predictions),
            sample_count,
        ),
    }


def _vishing_metrics(
    pairs: Sequence[tuple[EvaluationExample, AudioPrediction]],
) -> dict[str, Any]:
    category_tp = category_fp = category_fn = 0
    warning_tp = warning_fp = warning_tn = warning_fn = 0
    legitimate_count = legitimate_warning_count = 0
    warning_latencies: list[float] = []
    for example, prediction in pairs:
        expected_categories = set(example.expected_vishing_categories or [])
        predicted_categories = set(prediction.predicted_categories)
        category_tp += len(expected_categories & predicted_categories)
        category_fp += len(predicted_categories - expected_categories)
        category_fn += len(expected_categories - predicted_categories)

        expected_warning = bool(example.expected_warning)
        if expected_warning and prediction.warning_surfaced:
            warning_tp += 1
        elif not expected_warning and prediction.warning_surfaced:
            warning_fp += 1
        elif not expected_warning and not prediction.warning_surfaced:
            warning_tn += 1
        else:
            warning_fn += 1
        if prediction.warning_latency_ms is not None:
            warning_latencies.append(prediction.warning_latency_ms)
        if example.expected_verdict is Verdict.SAFE:
            legitimate_count += 1
            legitimate_warning_count += prediction.warning_surfaced

    category_precision, category_recall, category_f1 = _precision_recall_f1(
        category_tp, category_fp, category_fn
    )
    warning_precision, warning_recall, warning_f1 = _precision_recall_f1(
        warning_tp, warning_fp, warning_fn
    )
    return {
        "sample_count": len(pairs),
        "category_confusion": {
            "true_positive": category_tp,
            "false_positive": category_fp,
            "false_negative": category_fn,
        },
        "category_precision": category_precision,
        "category_recall": category_recall,
        "category_f1": category_f1,
        "warning_confusion_matrix": {
            "true_positive": warning_tp,
            "false_positive": warning_fp,
            "true_negative": warning_tn,
            "false_negative": warning_fn,
        },
        "warning_precision": warning_precision,
        "warning_recall": warning_recall,
        "warning_f1": warning_f1,
        "legitimate_call_false_positive_rate": _ratio(
            legitimate_warning_count, legitimate_count
        ),
        "verdict_confusion_matrix": _verdict_confusion(pairs),
        "json_validity_rate": _ratio(
            sum(prediction.json_valid for _, prediction in pairs), len(pairs)
        ),
        "median_warning_latency_ms": _median(warning_latencies),
        "p95_warning_latency_ms": _percentile_nearest_rank(warning_latencies, 0.95),
    }


def _audio_groups(
    pairs: Sequence[tuple[EvaluationExample, AudioPrediction]],
    key: Literal["language", "scam_type", "audio_quality", "source_type"],
) -> dict[str, Any]:
    grouped: dict[str, list[tuple[EvaluationExample, AudioPrediction]]] = defaultdict(list)
    for example, prediction in pairs:
        group = {
            "language": example.expected_language or example.language,
            "scam_type": example.expected_scam_type,
            "audio_quality": (
                example.audio_quality.value if example.audio_quality else "unspecified"
            ),
            "source_type": example.source_type.value,
        }[key]
        grouped[group].append((example, prediction))
    return {
        group: {
            "sample_count": len(items),
            "asr": _asr_metrics(items),
            "vishing": _vishing_metrics(items),
        }
        for group, items in sorted(grouped.items())
    }


def _sanitized_sample(
    example: EvaluationExample,
    prediction: AudioPrediction,
) -> dict[str, Any]:
    categories_match = set(example.expected_vishing_categories or []) == set(
        prediction.predicted_categories
    )
    warning_match = bool(example.expected_warning) == prediction.warning_surfaced
    verdict_match = example.expected_verdict.value == prediction.predicted_verdict
    passed = (
        prediction.processing_status == "completed"
        and not prediction.uncertain
        and prediction.json_valid
        and categories_match
        and warning_match
        and verdict_match
    )
    if passed:
        status = "PASS"
    elif prediction.processing_status == "timed_out":
        status = "TIMED_OUT"
    elif prediction.processing_status == "failed":
        status = "FAILED"
    elif not prediction.json_valid:
        status = "INVALID"
    elif prediction.uncertain:
        status = "UNCERTAIN"
    else:
        status = "FAIL"
    return {
        "id": example.id,
        "status": status,
        "passed": passed,
        "provenance": (
            example.self_created_or_reconstructed.value
            if example.self_created_or_reconstructed is not None
            else "unspecified"
        ),
        "expected_language": example.expected_language or example.language,
        "scam_type": example.expected_scam_type,
        "audio_quality": example.audio_quality.value if example.audio_quality else "unspecified",
        "source_type": example.source_type.value,
        "asr_backend": prediction.asr_backend,
        "processing_status": prediction.processing_status,
        "expected_categories": example.expected_vishing_categories or [],
        "predicted_categories": prediction.predicted_categories,
        "expected_warning": example.expected_warning,
        "warning_surfaced": prediction.warning_surfaced,
        "expected_verdict": example.expected_verdict.value,
        "predicted_verdict": prediction.predicted_verdict,
        "word_error_rate": prediction.word_error_rate,
        "transcription_latency_ms": prediction.transcription_latency_ms,
        "audio_duration_seconds": prediction.audio_duration_seconds,
        "real_time_factor": prediction.real_time_factor,
        "timestamp_availability": prediction.timestamp_availability,
        "empty_output": prediction.empty_output,
        "uncertain": prediction.uncertain,
        "warning_latency_ms": prediction.warning_latency_ms,
        "json_valid": prediction.json_valid,
        "error_category": prediction.error_category,
    }


def _verdict_confusion(
    pairs: Sequence[tuple[EvaluationExample, AudioPrediction]],
) -> dict[str, dict[str, int]]:
    expected_labels = [item.value for item in Verdict]
    predicted_labels = [*expected_labels, "ERROR"]
    matrix = {
        expected: {predicted: 0 for predicted in predicted_labels}
        for expected in expected_labels
    }
    for example, prediction in pairs:
        predicted = (
            prediction.predicted_verdict
            if prediction.predicted_verdict in predicted_labels
            else "ERROR"
        )
        matrix[example.expected_verdict.value][predicted] += 1
    return matrix


def _precision_recall_f1(
    true_positive: int,
    false_positive: int,
    false_negative: int,
) -> tuple[float | None, float | None, float | None]:
    precision = _ratio(true_positive, true_positive + false_positive)
    recall = _ratio(true_positive, true_positive + false_negative)
    f1 = (
        _ratio(2 * precision * recall, precision + recall)
        if precision is not None and recall is not None
        else None
    )
    return precision, recall, f1


def _normalized_words(value: str) -> list[str]:
    normalized = unicodedata.normalize("NFKC", value).casefold()
    return re.findall(r"[^\W_]+(?:['’][^\W_]+)?", normalized, flags=re.UNICODE)


def _single_backend(predictions: Sequence[AudioPrediction]) -> str:
    names = {prediction.asr_backend for prediction in predictions}
    if len(names) != 1:
        raise ValueError("one audio result section must use exactly one ASR backend")
    return next(iter(names))


def _ratio(numerator: float, denominator: float) -> float | None:
    return numerator / denominator if denominator else None


def _median(values: Sequence[float]) -> float | None:
    return statistics.median(values) if values else None


def _percentile_nearest_rank(values: Sequence[float], percentile: float) -> float | None:
    if not values:
        return None
    ordered = sorted(values)
    index = max(0, math.ceil(percentile * len(ordered)) - 1)
    return ordered[index]
