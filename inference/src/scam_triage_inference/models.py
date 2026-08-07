from __future__ import annotations

from datetime import datetime
from enum import StrEnum
from typing import Literal
from uuid import UUID

from pydantic import BaseModel, ConfigDict, Field, model_validator


class ProtocolModel(BaseModel):
    model_config = ConfigDict(extra="forbid")


class InputSource(StrEnum):
    PASTED_TEXT = "pasted_text"
    ACCESSIBILITY_TEXT = "accessibility_text"
    SCREEN_OCR = "screen_ocr"
    MANUAL_SCAN = "manual_scan"
    BROWSER_DOM_RESERVED_FOR_FUTURE_USE = "browser_dom_reserved_for_future_use"
    AUDIO_TRANSCRIPT_RESERVED_FOR_FUTURE_USE = "audio_transcript_reserved_for_future_use"


class BrowserContentKind(StrEnum):
    VISIBLE_PAGE = "visible_page"
    PDF = "pdf"
    PERMISSION_DIALOG = "permission_dialog"
    IMAGE = "image"
    EXTENSION_RESTRICTED_PAGE = "extension_restricted_page"


class BrowserExtensionConnection(StrEnum):
    CONNECTED = "connected"
    DISCONNECTED = "disconnected"


class TranscriptSegment(ProtocolModel):
    text: str = Field(min_length=1)
    start_seconds: float = Field(ge=0)
    end_seconds: float = Field(ge=0)
    confidence: float | None = Field(default=None, ge=0, le=1)
    detected_language: str | None = Field(default=None, min_length=1)

    @model_validator(mode="after")
    def transcript_timestamps_are_ordered(self) -> TranscriptSegment:
        if self.end_seconds < self.start_seconds:
            raise ValueError("segment end_seconds must not precede start_seconds")
        return self


class InputMetadata(ProtocolModel):
    ocr_confidence: float | None = Field(default=None, ge=0, le=1)
    asr_confidence: float | None = Field(default=None, ge=0, le=1)
    categories_from_gate: list[str] = Field(default_factory=list)
    audio_start_seconds: float | None = Field(default=None, ge=0)
    audio_end_seconds: float | None = Field(default=None, ge=0)
    is_low_confidence: bool = False
    gate_evidence: dict[str, list[str]] = Field(default_factory=dict)
    browser_content_kind: BrowserContentKind | None = None
    browser_extension_connection: BrowserExtensionConnection | None = None
    transcript_segments: list[TranscriptSegment] | None = None
    source_specific: dict[str, str] = Field(default_factory=dict)

    @model_validator(mode="after")
    def timestamps_are_ordered(self) -> InputMetadata:
        if (
            self.audio_start_seconds is not None
            and self.audio_end_seconds is not None
            and self.audio_end_seconds < self.audio_start_seconds
        ):
            raise ValueError("audio_end_seconds must not precede audio_start_seconds")
        return self


class InputEvent(ProtocolModel):
    schema_version: int = Field(default=1, frozen=True)
    request_id: UUID
    source: InputSource
    captured_at: datetime
    application_bundle_id: str | None = None
    window_id: str | None = None
    window_title: str | None = None
    browser_tab_id: str | None = None
    display_id: str | None = None
    url: str | None = None
    text: str = Field(min_length=1)
    normalized_text: str = Field(min_length=1)
    language: str = Field(default="auto", min_length=1)
    metadata: InputMetadata = Field(default_factory=InputMetadata)

    @model_validator(mode="after")
    def supported_schema_version(self) -> InputEvent:
        if self.schema_version != 1:
            raise ValueError("unsupported schema_version")
        if not self.text.strip():
            raise ValueError("text must contain non-whitespace content")
        if not self.normalized_text.strip():
            raise ValueError("normalized_text must contain non-whitespace content")
        return self


class Verdict(StrEnum):
    SCAM = "SCAM"
    SUSPICIOUS = "SUSPICIOUS"
    SAFE = "SAFE"
    UNCERTAIN = "UNCERTAIN"


class RedFlag(ProtocolModel):
    quote: str = Field(min_length=1)
    reason: str = Field(min_length=1)
    # Stable identifier for the reason, so the app can render it in the user's
    # language. `reason` carries the English text as a fallback for consumers
    # that have no catalog entry. The local model is not asked to write prose in
    # the explanation language: at this model size it answers in English
    # regardless, which is what made Arabic and Punjabi fail outright.
    reason_id: str | None = Field(default=None, min_length=1, max_length=64)
    start_seconds: float | None = Field(default=None, ge=0)
    end_seconds: float | None = Field(default=None, ge=0)

    @model_validator(mode="after")
    def timestamps_are_ordered(self) -> RedFlag:
        if (
            self.start_seconds is not None
            and self.end_seconds is not None
            and self.end_seconds < self.start_seconds
        ):
            raise ValueError("end_seconds must not precede start_seconds")
        return self


class ScamAnalysisResult(ProtocolModel):
    verdict: Verdict
    scam_type: str = Field(min_length=1)
    red_flags: list[RedFlag] = Field(max_length=3)
    next_step: str = Field(min_length=1)
    next_step_id: str | None = Field(default=None, min_length=1, max_length=64)
    language: str = Field(min_length=1)
    confidence: float = Field(ge=0, le=1)
    source: InputSource
    gate_categories: list[str] = Field(default_factory=list)


ASR_SCHEMA_VERSION = 1


class ASRLifecycleState(StrEnum):
    UNLOADED = "unloaded"
    LOADING = "loading"
    READY = "ready"
    DECODING = "decoding"
    TRANSFERRING = "transferring"
    TRANSCRIBING = "transcribing"
    COMPLETED = "completed"
    CANCELLED = "cancelled"
    FAILED = "failed"


class AudioSampleFormat(StrEnum):
    FLOAT32_LE = "float32_le"


class ASRMessage(ProtocolModel):
    schema_version: int = Field(default=ASR_SCHEMA_VERSION, frozen=True)
    request_id: UUID
    session_id: UUID
    issued_at_unix_ms: int = Field(default=0, ge=0)

    @model_validator(mode="after")
    def supported_asr_schema_version(self) -> ASRMessage:
        if self.schema_version != ASR_SCHEMA_VERSION:
            raise ValueError("unsupported ASR schema_version")
        return self


class AudioSessionStart(ASRMessage):
    type: Literal["audio_session_start"]
    sample_rate: int = Field(ge=1)
    channel_count: int = Field(ge=1)
    sample_format: AudioSampleFormat
    total_samples: int = Field(ge=1)
    duration_seconds: float = Field(gt=0)


class AudioChunk(ASRMessage):
    type: Literal["audio_chunk"]
    session_token: UUID = UUID(int=0)
    chunk_index: int = Field(ge=0)
    sample_rate: int = Field(ge=1)
    channel_count: int = Field(ge=1)
    sample_format: AudioSampleFormat
    decoded_byte_count: int = Field(ge=1)
    final_chunk: bool
    payload: str = Field(min_length=1)


class AudioSessionFinish(ASRMessage):
    type: Literal["audio_session_finish"]
    session_token: UUID = UUID(int=0)


class AudioSessionCancel(ASRMessage):
    type: Literal["audio_session_cancel"]
    session_token: UUID = UUID(int=0)


class AudioSessionAck(ASRMessage):
    type: Literal["audio_session_ack"] = "audio_session_ack"
    lifecycle_state: ASRLifecycleState
    session_token: UUID = UUID(int=0)
    next_chunk_index: int = Field(ge=0)


class ASRDiagnostics(ProtocolModel):
    backend: str = Field(min_length=1)
    lifecycle_state: ASRLifecycleState
    model_load_seconds: float | None = Field(default=None, ge=0)
    transcription_seconds: float | None = Field(default=None, ge=0)
    audio_duration_seconds: float = Field(ge=0)
    chunk_count: int = Field(ge=0)
    cancelled: bool = False
    timed_out: bool = False


class TranscriptionResult(ASRMessage):
    type: Literal["transcription_result"] = "transcription_result"
    lifecycle_state: ASRLifecycleState = ASRLifecycleState.COMPLETED
    session_token: UUID = UUID(int=0)
    segments: list[TranscriptSegment]
    detected_language: str | None = Field(default=None, min_length=1)
    timestamp_availability: bool
    uncertain: bool
    uncertainty_reasons: list[str] = Field(default_factory=list)
    diagnostics: ASRDiagnostics


class TranscriptionError(ASRMessage):
    type: Literal["transcription_error"] = "transcription_error"
    lifecycle_state: ASRLifecycleState
    error_code: str = Field(min_length=1)
    message: str = Field(min_length=1)
    uncertain: bool = True
    diagnostics: ASRDiagnostics


VISHING_SCHEMA_VERSION = 1


class VishingCategory(StrEnum):
    IMPERSONATION = "impersonation"
    THREAT = "threat"
    URGENCY = "urgency"
    PAYMENT = "payment"
    SECRECY = "secrecy"
    CREDENTIAL = "credential"
    REMOTE_ACCESS = "remote_access"
    CALLBACK_AVOIDANCE = "callback_avoidance"


class TimestampedEvidence(ProtocolModel):
    category: VishingCategory
    quote: str = Field(min_length=1)
    start_seconds: float = Field(ge=0)
    end_seconds: float = Field(ge=0)
    segment_start_index: int = Field(ge=0)
    segment_end_index: int = Field(ge=0)

    @model_validator(mode="after")
    def evidence_range_is_ordered(self) -> TimestampedEvidence:
        if self.end_seconds < self.start_seconds:
            raise ValueError("evidence end_seconds must not precede start_seconds")
        if self.segment_end_index < self.segment_start_index:
            raise ValueError("evidence segment range must be ordered")
        return self


class VishingGateResult(ProtocolModel):
    schema_version: int = Field(default=VISHING_SCHEMA_VERSION, frozen=True)
    session_id: UUID
    fired_categories: list[VishingCategory]
    timestamped_evidence: list[TimestampedEvidence]
    score: int = Field(ge=0)
    escalated: bool
    transcript_quality: float = Field(ge=0, le=1)
    low_input_confidence: bool

    @model_validator(mode="after")
    def supported_vishing_schema_version(self) -> VishingGateResult:
        if self.schema_version != VISHING_SCHEMA_VERSION:
            raise ValueError("unsupported vishing schema_version")
        return self


class VishingAnalysisRequest(ASRMessage):
    type: Literal["vishing_analyze"]
    session_token: UUID = UUID(int=0)
    segments: list[TranscriptSegment]
    language: str = Field(default="auto", min_length=1, max_length=32)
    timestamp_availability: bool
    transcript_complete: bool = True
    transcript_quality: float | None = Field(default=None, ge=0, le=1)


class VishingAnalysisResponse(ASRMessage):
    type: Literal["vishing_analysis_result"] = "vishing_analysis_result"
    gate_result: VishingGateResult
    analysis_result: ScamAnalysisResult | None
    uncertainty_reasons: list[str] = Field(default_factory=list)
