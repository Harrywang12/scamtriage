from __future__ import annotations

from datetime import datetime
from enum import StrEnum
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
    language: str = Field(min_length=1)
    confidence: float = Field(ge=0, le=1)
    source: InputSource
    gate_categories: list[str] = Field(default_factory=list)
