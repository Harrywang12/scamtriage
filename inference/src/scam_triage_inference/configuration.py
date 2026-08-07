from __future__ import annotations

import os
from dataclasses import dataclass
from enum import StrEnum
from pathlib import Path

# The fixed prompt carries worked examples, which cost roughly 500 tokens. The
# input budget is raised to keep the same room for message text as before.
DEFAULT_MAX_INPUT_TOKENS = 3_072
# The model now emits four short enum/number fields rather than prose, so it
# needs a fraction of the output budget it previously had. Generation is the
# dominant cost of an analysis, and this is most of the speed-up.
DEFAULT_MAX_OUTPUT_TOKENS = 64
DEFAULT_ASR_MODEL_PATH = (
    Path(__file__).resolve().parents[3]
    / "models"
    / "whisper-base-fp16-ov"
)
DEFAULT_ASR_MAX_DURATION_SECONDS = 1_800.0
DEFAULT_ASR_SESSION_TIMEOUT_SECONDS = 120.0
DEFAULT_ASR_TRANSCRIPTION_TIMEOUT_SECONDS = 1_800.0
DEFAULT_ASR_MAX_PENDING_REQUESTS = 2
DEFAULT_AUDIO_PCM_CHUNK_BYTES = 49_152
DEFAULT_AUDIO_PROTOCOL_TTL_SECONDS = 30.0
DEFAULT_AUDIO_TRANSCRIPT_WINDOW_SECONDS = 45.0
DEFAULT_MODEL_PATH = (
    Path(__file__).resolve().parents[3]
    / "models"
    / "Qwen2.5-1.5B-Instruct-int4-ov"
)
DEFAULT_KNOWLEDGE_PATH = (
    Path(__file__).resolve().parents[1]
    / "scam_triage"
    / "knowledge"
)
# OpenVINO device string. "CPU" keeps every existing deployment byte-identical;
# "GPU.0" targets an integrated Intel GPU, "NPU" an Intel NPU.
DEFAULT_OV_DEVICE = "CPU"


class BackendKind(StrEnum):
    FAKE = "fake"
    OPENVINO = "openvino"


class ASRBackendKind(StrEnum):
    FAKE = "fake"
    OPENVINO = "openvino"


@dataclass(frozen=True, slots=True)
class InferenceConfiguration:
    backend: BackendKind = BackendKind.FAKE
    model_path: Path = DEFAULT_MODEL_PATH
    knowledge_path: Path = DEFAULT_KNOWLEDGE_PATH
    max_input_tokens: int = DEFAULT_MAX_INPUT_TOKENS
    max_output_tokens: int = DEFAULT_MAX_OUTPUT_TOKENS
    asr_backend: ASRBackendKind = ASRBackendKind.FAKE
    asr_model_path: Path = DEFAULT_ASR_MODEL_PATH
    asr_max_duration_seconds: float = DEFAULT_ASR_MAX_DURATION_SECONDS
    asr_session_timeout_seconds: float = DEFAULT_ASR_SESSION_TIMEOUT_SECONDS
    asr_transcription_timeout_seconds: float = DEFAULT_ASR_TRANSCRIPTION_TIMEOUT_SECONDS
    asr_max_pending_requests: int = DEFAULT_ASR_MAX_PENDING_REQUESTS
    audio_pcm_chunk_bytes: int = DEFAULT_AUDIO_PCM_CHUNK_BYTES
    audio_protocol_ttl_seconds: float = DEFAULT_AUDIO_PROTOCOL_TTL_SECONDS
    audio_transcript_window_seconds: float = DEFAULT_AUDIO_TRANSCRIPT_WINDOW_SECONDS
    device: str = DEFAULT_OV_DEVICE
    cache_dir: Path | None = None

    def __post_init__(self) -> None:
        if not self.device.strip():
            raise ValueError("device must not be empty")
        if self.max_input_tokens <= 0:
            raise ValueError("max_input_tokens must be positive")
        if self.max_output_tokens <= 0:
            raise ValueError("max_output_tokens must be positive")
        if self.asr_max_duration_seconds <= 0:
            raise ValueError("asr_max_duration_seconds must be positive")
        if self.asr_session_timeout_seconds <= 0:
            raise ValueError("asr_session_timeout_seconds must be positive")
        if self.asr_transcription_timeout_seconds <= 0:
            raise ValueError("asr_transcription_timeout_seconds must be positive")
        if self.asr_max_pending_requests <= 0:
            raise ValueError("asr_max_pending_requests must be positive")
        if not 0 < self.audio_pcm_chunk_bytes <= DEFAULT_AUDIO_PCM_CHUNK_BYTES:
            raise ValueError("audio_pcm_chunk_bytes is outside the protocol limit")
        if self.audio_protocol_ttl_seconds <= 0:
            raise ValueError("audio_protocol_ttl_seconds must be positive")
        if self.audio_transcript_window_seconds <= 0:
            raise ValueError("audio_transcript_window_seconds must be positive")

    @classmethod
    def from_environment(cls) -> InferenceConfiguration:
        cache_dir = os.environ.get("SCAM_TRIAGE_OV_CACHE_DIR")
        return cls(
            backend=BackendKind(os.environ.get("SCAM_TRIAGE_MODEL_BACKEND", "fake")),
            model_path=Path(
                os.environ.get("SCAM_TRIAGE_MODEL_PATH", str(DEFAULT_MODEL_PATH))
            ).expanduser(),
            knowledge_path=Path(
                os.environ.get("SCAM_TRIAGE_KNOWLEDGE_PATH", str(DEFAULT_KNOWLEDGE_PATH))
            ).expanduser(),
            max_input_tokens=int(
                os.environ.get("SCAM_TRIAGE_MAX_INPUT_TOKENS", DEFAULT_MAX_INPUT_TOKENS)
            ),
            max_output_tokens=int(
                os.environ.get("SCAM_TRIAGE_MAX_OUTPUT_TOKENS", DEFAULT_MAX_OUTPUT_TOKENS)
            ),
            asr_backend=ASRBackendKind(
                os.environ.get("SCAM_TRIAGE_ASR_BACKEND", "fake")
            ),
            asr_model_path=Path(
                os.environ.get("SCAM_TRIAGE_ASR_MODEL_PATH", str(DEFAULT_ASR_MODEL_PATH))
            ).expanduser(),
            asr_max_duration_seconds=float(
                os.environ.get(
                    "SCAM_TRIAGE_ASR_MAX_DURATION_SECONDS",
                    DEFAULT_ASR_MAX_DURATION_SECONDS,
                )
            ),
            asr_session_timeout_seconds=float(
                os.environ.get(
                    "SCAM_TRIAGE_ASR_SESSION_TIMEOUT_SECONDS",
                    DEFAULT_ASR_SESSION_TIMEOUT_SECONDS,
                )
            ),
            asr_transcription_timeout_seconds=float(
                os.environ.get(
                    "SCAM_TRIAGE_ASR_TRANSCRIPTION_TIMEOUT_SECONDS",
                    DEFAULT_ASR_TRANSCRIPTION_TIMEOUT_SECONDS,
                )
            ),
            asr_max_pending_requests=int(
                os.environ.get(
                    "SCAM_TRIAGE_AUDIO_MAX_PENDING_ASR",
                    DEFAULT_ASR_MAX_PENDING_REQUESTS,
                )
            ),
            audio_pcm_chunk_bytes=int(
                os.environ.get(
                    "SCAM_TRIAGE_AUDIO_PCM_CHUNK_BYTES",
                    DEFAULT_AUDIO_PCM_CHUNK_BYTES,
                )
            ),
            audio_protocol_ttl_seconds=float(
                os.environ.get(
                    "SCAM_TRIAGE_AUDIO_PROTOCOL_TTL_SECONDS",
                    DEFAULT_AUDIO_PROTOCOL_TTL_SECONDS,
                )
            ),
            audio_transcript_window_seconds=float(
                os.environ.get(
                    "SCAM_TRIAGE_AUDIO_TRANSCRIPT_WINDOW_SECONDS",
                    DEFAULT_AUDIO_TRANSCRIPT_WINDOW_SECONDS,
                )
            ),
            device=os.environ.get("SCAM_TRIAGE_OV_DEVICE", DEFAULT_OV_DEVICE),
            cache_dir=Path(cache_dir).expanduser() if cache_dir else None,
        )
