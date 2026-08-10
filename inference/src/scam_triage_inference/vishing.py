from __future__ import annotations

import logging
import math
import queue
import re
import threading
from collections.abc import Sequence
from dataclasses import dataclass
from datetime import UTC, datetime

from .backend import ModelBackend, OpenVINOModelBackend
from .models import (
    InputEvent,
    InputMetadata,
    InputSource,
    RedFlag,
    ScamAnalysisResult,
    TimestampedEvidence,
    TranscriptSegment,
    Verdict,
    VishingAnalysisRequest,
    VishingAnalysisResponse,
    VishingCategory,
    VishingGateResult,
)
from .vishing_rules import DEFAULT_VISHING_RULES, TranscriptWindow, VishingRule

LOGGER = logging.getLogger(__name__)

CATEGORY_ORDER = tuple(VishingCategory)
CATEGORY_WEIGHTS = {
    VishingCategory.IMPERSONATION: 1,
    VishingCategory.THREAT: 2,
    VishingCategory.URGENCY: 1,
    VishingCategory.PAYMENT: 2,
    VishingCategory.SECRECY: 2,
    VishingCategory.CREDENTIAL: 2,
    VishingCategory.REMOTE_ACCESS: 2,
    VishingCategory.CALLBACK_AVOIDANCE: 2,
}

# Reasons that mean the transcript itself cannot be trusted, so Stage 2 is
# skipped and the verdict is uncertain.
#
# "incomplete_transcript" is deliberately absent. A live call is always
# incomplete while it is still in progress, so treating it as blocking kept
# live voice analysis from ever reaching the model — the same message that was
# analyzed correctly when pasted returned uncertain when spoken. It still marks
# the response uncertain, which keeps a mid-call verdict labelled as
# provisional without suppressing it.
BLOCKING_UNCERTAINTY_REASONS = frozenset(
    {
        "timestamps_unavailable",
        "inconsistent_timestamps",
        "low_transcript_quality",
    }
)


def blocking_uncertainty_reasons(reasons: Sequence[str]) -> list[str]:
    return [reason for reason in reasons if reason in BLOCKING_UNCERTAINTY_REASONS]


@dataclass(frozen=True)
class VishingGateConfiguration:
    window_seconds: float = 45
    step_seconds: float = 15
    minimum_transcript_quality: float = 0.55
    # Fallback escalation thresholds, used when no named scam pattern matches.
    # Benign speech measures at one category and a score of one, so requiring
    # two categories keeps a full category of headroom while letting ordinary
    # scam phrasing ("this is the CRA, you owe back taxes, pay today") reach
    # Stage 2 instead of stopping at the gate.
    minimum_escalation_categories: int = 2
    minimum_escalation_score: int = 2

    def __post_init__(self) -> None:
        if self.window_seconds <= 0 or self.step_seconds <= 0:
            raise ValueError("vishing window and step must be positive")
        if not 0 <= self.minimum_transcript_quality <= 1:
            raise ValueError("minimum transcript quality must be between zero and one")
        if self.minimum_escalation_categories <= 0 or self.minimum_escalation_score <= 0:
            raise ValueError("minimum escalation thresholds must be positive")


@dataclass(frozen=True)
class _GateEvaluation:
    result: VishingGateResult
    escalated_segment_indices: tuple[int, ...]
    uncertainty_reasons: tuple[str, ...]


class VishingGate:
    """Stateless Stage 1 analysis scoped to the supplied AudioSession transcript."""

    def __init__(
        self,
        configuration: VishingGateConfiguration = VishingGateConfiguration(),
        rules: Sequence[VishingRule] = DEFAULT_VISHING_RULES,
    ) -> None:
        self.configuration = configuration
        self.rules = tuple(rules)
        if {rule.category for rule in self.rules} != set(VishingCategory):
            raise ValueError("exactly one or more rule components must cover every category")

    def evaluate(self, request: VishingAnalysisRequest) -> VishingGateResult:
        return self._evaluate(request).result

    def _evaluate(self, request: VishingAnalysisRequest) -> _GateEvaluation:
        quality = _transcript_quality(request)
        uncertainty_reasons = _transcript_uncertainty_reasons(
            request,
            minimum_quality=self.configuration.minimum_transcript_quality,
        )
        all_evidence: dict[tuple[object, ...], TimestampedEvidence] = {}
        maximum_score = 0
        escalated_indices: set[int] = set()

        for window in self._windows(request.segments):
            window_evidence: list[TimestampedEvidence] = []
            for rule in self.rules:
                window_evidence.extend(rule.evaluate(window))
            for item in window_evidence:
                validate_timestamped_evidence(item, request.segments)
                key = (
                    item.category,
                    item.quote,
                    item.segment_start_index,
                    item.segment_end_index,
                )
                all_evidence[key] = item

            categories = {item.category for item in window_evidence}
            score = sum(CATEGORY_WEIGHTS[category] for category in categories)
            maximum_score = max(maximum_score, score)
            window_text = " ".join(segment.text for segment in window.segments)
            if _window_escalates(
                categories,
                window_text,
                minimum_categories=self.configuration.minimum_escalation_categories,
                minimum_score=self.configuration.minimum_escalation_score,
            ):
                escalated_indices.update(window.segment_indices)

        fired = [
            category
            for category in CATEGORY_ORDER
            if any(item.category is category for item in all_evidence.values())
        ]
        low_input_confidence = bool(blocking_uncertainty_reasons(uncertainty_reasons))
        escalated = bool(escalated_indices) and not low_input_confidence
        result = VishingGateResult(
            session_id=request.session_id,
            fired_categories=fired,
            timestamped_evidence=list(all_evidence.values()),
            score=maximum_score,
            escalated=escalated,
            transcript_quality=quality,
            low_input_confidence=low_input_confidence,
        )
        return _GateEvaluation(
            result=result,
            escalated_segment_indices=tuple(sorted(escalated_indices)) if escalated else (),
            uncertainty_reasons=tuple(uncertainty_reasons),
        )

    def _windows(self, segments: Sequence[TranscriptSegment]) -> list[TranscriptWindow]:
        if not segments:
            return []
        first_start = segments[0].start_seconds
        last_end = max(segment.end_seconds for segment in segments)
        windows: list[TranscriptWindow] = []
        start = first_start
        while start <= last_end or not windows:
            end = start + self.configuration.window_seconds
            indices = [
                index
                for index, segment in enumerate(segments)
                if segment.end_seconds >= start and segment.start_seconds <= end
            ]
            if indices:
                windows.append(
                    TranscriptWindow(
                        segments=[segments[index] for index in indices],
                        segment_indices=indices,
                    )
                )
            start += self.configuration.step_seconds
        return windows


class VishingAnalyzer:
    def __init__(
        self,
        backend: ModelBackend,
        *,
        gate: VishingGate | None = None,
        model_timeout_seconds: float = 120,
    ) -> None:
        if model_timeout_seconds <= 0:
            raise ValueError("model timeout must be positive")
        self.backend = backend
        self.gate = gate or VishingGate()
        self.model_timeout_seconds = model_timeout_seconds

    def analyze(self, request: VishingAnalysisRequest) -> VishingAnalysisResponse:
        evaluation = self.gate._evaluate(request)
        gate_result = evaluation.result
        reasons = list(evaluation.uncertainty_reasons)

        if blocking_uncertainty_reasons(reasons):
            return self._response(
                request,
                gate_result,
                self._uncertain_result(request, gate_result),
                reasons,
            )
        if not gate_result.escalated:
            return self._response(request, gate_result, None, reasons)

        segments = [request.segments[index] for index in evaluation.escalated_segment_indices]
        event = self._event(request, gate_result, segments)
        result, model_error = self._run_model(event)
        if model_error is not None:
            return self._response(
                request,
                gate_result,
                self._uncertain_result(request, gate_result),
                reasons + [model_error],
            )
        assert result is not None

        if (
            isinstance(self.backend, OpenVINOModelBackend)
            and not self.backend.last_generation_valid
        ):
            return self._response(
                request,
                gate_result,
                self._uncertain_result(request, gate_result),
                reasons + ["invalid_model_output"],
            )
        try:
            validate_audio_result(result, request.segments)
        except ValueError as error:
            reason = (
                "quote_validation_failed"
                if "quote" in str(error)
                else "timestamp_validation_failed"
            )
            return self._response(
                request,
                gate_result,
                self._uncertain_result(request, gate_result),
                reasons + [reason],
            )
        return self._response(request, gate_result, result, reasons)

    def _run_model(
        self,
        event: InputEvent,
    ) -> tuple[ScamAnalysisResult | None, str | None]:
        outcomes: queue.Queue[ScamAnalysisResult | BaseException] = queue.Queue(maxsize=1)

        def work() -> None:
            try:
                outcomes.put(self.backend.analyze(event))
            except BaseException as error:
                outcomes.put(error)

        threading.Thread(target=work, name="ScamTriage-Vishing", daemon=True).start()
        try:
            outcome = outcomes.get(timeout=self.model_timeout_seconds)
        except queue.Empty:
            return None, "model_timeout"
        if isinstance(outcome, BaseException):
            return None, "model_failure"
        return outcome, None

    @staticmethod
    def _event(
        request: VishingAnalysisRequest,
        gate_result: VishingGateResult,
        segments: Sequence[TranscriptSegment],
    ) -> InputEvent:
        text = "\n".join(segment.text for segment in segments)
        return InputEvent(
            request_id=request.request_id,
            source=InputSource.AUDIO_TRANSCRIPT_RESERVED_FOR_FUTURE_USE,
            captured_at=datetime.now(UTC),
            text=text,
            normalized_text=" ".join(text.split()),
            language=request.language,
            metadata=InputMetadata(
                asr_confidence=gate_result.transcript_quality,
                categories_from_gate=[item.value for item in gate_result.fired_categories],
                audio_start_seconds=segments[0].start_seconds,
                audio_end_seconds=segments[-1].end_seconds,
                gate_evidence={
                    category.value: [
                        item.quote
                        for item in gate_result.timestamped_evidence
                        if item.category is category
                    ]
                    for category in gate_result.fired_categories
                },
                transcript_segments=list(segments),
                source_specific={"audio_session_id": str(request.session_id)},
            ),
        )

    @staticmethod
    def _uncertain_result(
        request: VishingAnalysisRequest,
        gate_result: VishingGateResult,
    ) -> ScamAnalysisResult:
        return ScamAnalysisResult(
            verdict=Verdict.UNCERTAIN,
            scam_type="insufficient evidence",
            red_flags=[],
            next_step="Review the transcript and contact the organization independently.",
            language="en" if request.language == "auto" else request.language,
            confidence=0,
            source=InputSource.AUDIO_TRANSCRIPT_RESERVED_FOR_FUTURE_USE,
            gate_categories=[item.value for item in gate_result.fired_categories],
        )

    @staticmethod
    def _response(
        request: VishingAnalysisRequest,
        gate_result: VishingGateResult,
        result: ScamAnalysisResult | None,
        uncertainty_reasons: list[str],
    ) -> VishingAnalysisResponse:
        LOGGER.info(
            "Vishing analysis completed session_present=true categories=%d score=%d "
            "escalated=%s low_input_confidence=%s model_result=%s uncertain=%s",
            len(gate_result.fired_categories),
            gate_result.score,
            gate_result.escalated,
            gate_result.low_input_confidence,
            result is not None,
            bool(uncertainty_reasons),
        )
        return VishingAnalysisResponse(
            request_id=request.request_id,
            session_id=request.session_id,
            gate_result=gate_result,
            analysis_result=result,
            uncertainty_reasons=uncertainty_reasons,
        )


def validate_timestamped_evidence(
    evidence: TimestampedEvidence,
    segments: Sequence[TranscriptSegment],
) -> None:
    if evidence.segment_end_index >= len(segments):
        raise ValueError("evidence references a missing transcript segment")
    selected = segments[evidence.segment_start_index : evidence.segment_end_index + 1]
    if not selected:
        raise ValueError("evidence segment range is empty")
    if not math.isclose(evidence.start_seconds, selected[0].start_seconds, abs_tol=0.001):
        raise ValueError("evidence start timestamp does not match its segment range")
    if not math.isclose(evidence.end_seconds, selected[-1].end_seconds, abs_tol=0.001):
        raise ValueError("evidence end timestamp does not match its segment range")
    joined = " ".join(segment.text for segment in selected)
    if evidence.quote not in joined:
        raise ValueError("evidence quote is absent from its transcript segment range")


def validate_audio_result(
    result: ScamAnalysisResult,
    segments: Sequence[TranscriptSegment],
) -> None:
    transcript = "\n".join(segment.text for segment in segments)
    for flag in result.red_flags:
        if flag.quote not in transcript:
            raise ValueError("red-flag quote is absent from the transcript")
        if flag.start_seconds is None or flag.end_seconds is None:
            raise ValueError("audio red flag is missing timestamps")
        if not _valid_segment_range(flag, segments):
            raise ValueError("audio red flag timestamps do not reference adjacent segments")


def _valid_segment_range(flag: RedFlag, segments: Sequence[TranscriptSegment]) -> bool:
    assert flag.start_seconds is not None and flag.end_seconds is not None
    for start_index, segment in enumerate(segments):
        if not math.isclose(segment.start_seconds, flag.start_seconds, abs_tol=0.001):
            continue
        for end_index in range(start_index, len(segments)):
            end_segment = segments[end_index]
            if not math.isclose(end_segment.end_seconds, flag.end_seconds, abs_tol=0.001):
                continue
            joined = " ".join(item.text for item in segments[start_index : end_index + 1])
            if flag.quote in joined:
                return True
    return False


def _transcript_quality(request: VishingAnalysisRequest) -> float:
    if request.transcript_quality is not None:
        return request.transcript_quality
    confidences = [item.confidence for item in request.segments if item.confidence is not None]
    return sum(confidences) / len(confidences) if confidences else 1.0


def _transcript_uncertainty_reasons(
    request: VishingAnalysisRequest,
    *,
    minimum_quality: float,
) -> list[str]:
    reasons: list[str] = []
    if not request.segments or not request.transcript_complete:
        reasons.append("incomplete_transcript")
    if not request.timestamp_availability:
        reasons.append("timestamps_unavailable")
    if any(not segment.text.strip() for segment in request.segments):
        reasons.append("incomplete_transcript")
    if any(
        current.start_seconds < previous.end_seconds
        for previous, current in zip(request.segments, request.segments[1:])
    ):
        reasons.append("inconsistent_timestamps")
    if _transcript_quality(request) < minimum_quality:
        reasons.append("low_transcript_quality")
    return list(dict.fromkeys(reasons))


def _window_escalates(
    categories: set[VishingCategory],
    text: str,
    *,
    minimum_categories: int = 2,
    minimum_score: int = 2,
) -> bool:
    lowered = text.casefold()
    authority = VishingCategory.IMPERSONATION in categories
    government = bool(
        re.search(r"\b(?:cra|canada revenue agency|ircc|immigration|cbsa)\b", lowered)
    )
    bank = bool(re.search(r"\b(?:your bank|the bank|bank department|fraud department)\b", lowered))
    technical_support = bool(
        re.search(r"\b(?:technical|tech|microsoft|apple|computer) support\b", lowered)
    )
    family = bool(
        re.search(
            r"\b(?:son|daughter|grandson|granddaughter|nephew|niece|family member)\b",
            lowered,
        )
    )
    gift_card_or_crypto = bool(
        re.search(r"\b(?:gift cards?|bitcoin|cryptocurrency|crypto)\b", lowered)
    )

    if authority and {
        VishingCategory.THREAT,
        VishingCategory.URGENCY,
        VishingCategory.PAYMENT,
    }.issubset(categories):
        return True
    if government and gift_card_or_crypto and VishingCategory.PAYMENT in categories:
        return True
    if bank and VishingCategory.CREDENTIAL in categories:
        return True
    if technical_support and VishingCategory.REMOTE_ACCESS in categories:
        return True
    if family and {
        VishingCategory.SECRECY,
        VishingCategory.URGENCY,
        VishingCategory.PAYMENT,
    }.issubset(categories):
        return True
    score = sum(CATEGORY_WEIGHTS[category] for category in categories)
    return len(categories) >= minimum_categories and score >= minimum_score
