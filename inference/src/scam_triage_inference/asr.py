from __future__ import annotations

import base64
import binascii
import logging
import math
import queue
import sys
import threading
import time
from array import array
from collections.abc import Callable, Sequence
from dataclasses import dataclass, field
from pathlib import Path
from typing import Any, Protocol
from uuid import UUID, uuid4

from .configuration import DEFAULT_OV_DEVICE
from .models import (
    ASRDiagnostics,
    ASRLifecycleState,
    AudioChunk,
    AudioSampleFormat,
    AudioSessionAck,
    AudioSessionStart,
    TranscriptionResult,
    TranscriptSegment,
)

LOGGER = logging.getLogger(__name__)

ASR_SAMPLE_RATE = 16_000
ASR_CHANNEL_COUNT = 1
BYTES_PER_FLOAT32_SAMPLE = 4
MAX_DECODED_CHUNK_BYTES = 49_152
MAX_ASR_MESSAGE_BYTES = 131_072


@dataclass(frozen=True, slots=True)
class BackendTranscription:
    segments: list[TranscriptSegment]
    detected_language: str | None = None
    timestamp_availability: bool = False


class ASRBackend(Protocol):
    @property
    def name(self) -> str: ...

    @property
    def lifecycle_state(self) -> ASRLifecycleState: ...

    @property
    def model_load_seconds(self) -> float | None: ...

    def transcribe(
        self,
        samples: Sequence[float],
        *,
        sample_rate: int,
        cancellation_event: threading.Event,
    ) -> BackendTranscription: ...


class FakeASRBackend:
    """Deterministic ASR test backend. It never imports or loads OpenVINO."""

    def __init__(
        self,
        *,
        text: str = "This is a generated offline transcription fixture.",
        detected_language: str | None = "en",
        delay_seconds: float = 0,
        failure: Exception | None = None,
    ) -> None:
        self.text = text
        self.detected_language = detected_language
        self.delay_seconds = delay_seconds
        self.failure = failure
        self._state = ASRLifecycleState.READY

    @property
    def name(self) -> str:
        return "fake"

    @property
    def lifecycle_state(self) -> ASRLifecycleState:
        return self._state

    @property
    def model_load_seconds(self) -> float:
        return 0.0

    def transcribe(
        self,
        samples: Sequence[float],
        *,
        sample_rate: int,
        cancellation_event: threading.Event,
    ) -> BackendTranscription:
        if sample_rate != ASR_SAMPLE_RATE:
            raise ValueError("fake ASR requires 16 kHz audio")
        self._state = ASRLifecycleState.TRANSCRIBING
        deadline = time.monotonic() + self.delay_seconds
        while time.monotonic() < deadline:
            if cancellation_event.wait(timeout=min(0.01, deadline - time.monotonic())):
                self._state = ASRLifecycleState.CANCELLED
                raise ASRCancelledError("transcription cancelled")
        if cancellation_event.is_set():
            self._state = ASRLifecycleState.CANCELLED
            raise ASRCancelledError("transcription cancelled")
        if self.failure is not None:
            self._state = ASRLifecycleState.FAILED
            raise self.failure
        duration = len(samples) / sample_rate
        segments = []
        if self.text.strip():
            segments.append(
                TranscriptSegment(
                    text=self.text.strip(),
                    start_seconds=0,
                    end_seconds=duration,
                    detected_language=self.detected_language,
                )
            )
        self._state = ASRLifecycleState.READY
        return BackendTranscription(
            segments=segments,
            detected_language=self.detected_language,
            timestamp_availability=bool(segments),
        )


class OpenVINOWhisperBackend:
    """One lazily loaded, reusable WhisperPipeline using only local artifacts."""

    REQUIRED_FILES = (
        "openvino_encoder_model.xml",
        "openvino_encoder_model.bin",
        "openvino_decoder_model.xml",
        "openvino_decoder_model.bin",
        "openvino_tokenizer.xml",
        "openvino_detokenizer.xml",
        "generation_config.json",
    )

    def __init__(
        self,
        model_path: Path,
        *,
        device: str = DEFAULT_OV_DEVICE,
        cache_dir: Path | None = None,
        pipeline_factory: Callable[..., Any] | None = None,
    ) -> None:
        self.model_path = model_path.resolve()
        self.device = device
        self.cache_dir = cache_dir
        self._pipeline_factory = pipeline_factory
        self._pipeline: Any | None = None
        self._state = ASRLifecycleState.UNLOADED
        self._model_load_seconds: float | None = None
        self._lock = threading.Lock()

    @property
    def name(self) -> str:
        return "openvino_whisper"

    @property
    def lifecycle_state(self) -> ASRLifecycleState:
        return self._state

    @property
    def model_load_seconds(self) -> float | None:
        return self._model_load_seconds

    def load(self) -> None:
        with self._lock:
            self._load_pipeline()

    def transcribe(
        self,
        samples: Sequence[float],
        *,
        sample_rate: int,
        cancellation_event: threading.Event,
    ) -> BackendTranscription:
        if sample_rate != ASR_SAMPLE_RATE:
            raise ValueError("WhisperPipeline requires 16 kHz audio")
        if cancellation_event.is_set():
            raise ASRCancelledError("transcription cancelled")

        with self._lock:
            pipeline = self._load_pipeline()
            if cancellation_event.is_set():
                raise ASRCancelledError("transcription cancelled")
            self._state = ASRLifecycleState.TRANSCRIBING
            try:
                config = pipeline.get_generation_config()
                config.task = "transcribe"
                config.return_timestamps = True
                config.word_timestamps = False
                decoded = pipeline.generate(samples, config)
            except Exception:
                self._state = ASRLifecycleState.FAILED
                raise
            finally:
                if self._state is ASRLifecycleState.TRANSCRIBING:
                    self._state = ASRLifecycleState.READY

        if cancellation_event.is_set():
            raise ASRCancelledError("transcription cancelled")
        language = _nonempty_string(getattr(decoded, "language", None))
        chunks = getattr(decoded, "chunks", None)
        segments: list[TranscriptSegment] = []
        if chunks:
            for chunk in chunks:
                text = str(chunk.text).strip()
                if text:
                    segments.append(
                        TranscriptSegment(
                            text=text,
                            start_seconds=float(chunk.start_ts),
                            end_seconds=float(chunk.end_ts),
                            confidence=None,
                            detected_language=language,
                        )
                    )
        timestamp_availability = bool(segments)
        if not segments:
            texts = getattr(decoded, "texts", None) or []
            text = str(texts[0]).strip() if texts else ""
            if text:
                segments.append(
                    TranscriptSegment(
                        text=text,
                        start_seconds=0,
                        end_seconds=len(samples) / sample_rate,
                        confidence=None,
                        detected_language=language,
                    )
                )
        return BackendTranscription(
            segments=segments,
            detected_language=language,
            timestamp_availability=timestamp_availability,
        )

    def _load_pipeline(self) -> Any:
        if self._pipeline is not None:
            return self._pipeline
        self._state = ASRLifecycleState.LOADING
        missing = [name for name in self.REQUIRED_FILES if not (self.model_path / name).is_file()]
        if missing:
            self._state = ASRLifecycleState.FAILED
            raise FileNotFoundError(
                f"local ASR model is incomplete; missing: {', '.join(missing)}"
            )
        started = time.perf_counter()
        # An empty mapping expands to nothing, so the default CPU path is the
        # same call it has always been.
        config = {"CACHE_DIR": str(self.cache_dir)} if self.cache_dir is not None else {}
        if self._pipeline_factory is None:
            import openvino_genai as ov_genai  # type: ignore[import-untyped]

            pipeline = ov_genai.WhisperPipeline(self.model_path, self.device, **config)
        else:
            pipeline = self._pipeline_factory(self.model_path, self.device, **config)
        self._pipeline = pipeline
        self._model_load_seconds = time.perf_counter() - started
        self._state = ASRLifecycleState.READY
        LOGGER.info(
            "ASR model loaded backend=%s device=%s cache_dir=%s load_seconds=%.3f",
            self.name,
            self.device,
            config.get("CACHE_DIR", "none"),
            self._model_load_seconds,
        )
        return pipeline


class ASRCancelledError(RuntimeError):
    pass


class ASRSessionError(RuntimeError):
    def __init__(
        self,
        code: str,
        message: str,
        *,
        lifecycle_state: ASRLifecycleState = ASRLifecycleState.FAILED,
        diagnostics: ASRDiagnostics | None = None,
    ) -> None:
        super().__init__(message)
        self.code = code
        self.safe_message = message
        self.lifecycle_state = lifecycle_state
        self.diagnostics = diagnostics


@dataclass(slots=True)
class _AudioSession:
    request_id: UUID
    session_id: UUID
    owner_id: UUID
    session_token: UUID
    total_samples: int
    duration_seconds: float
    samples: array[float] = field(default_factory=lambda: array("f"))
    next_chunk_index: int = 0
    chunk_count: int = 0
    received_final_chunk: bool = False
    last_activity: float = field(default_factory=time.monotonic)
    state: ASRLifecycleState = ASRLifecycleState.TRANSFERRING
    cancellation_event: threading.Event = field(default_factory=threading.Event)


class ASRSessionManager:
    def __init__(
        self,
        backend: ASRBackend,
        *,
        max_duration_seconds: float,
        session_timeout_seconds: float,
        transcription_timeout_seconds: float,
        max_pending_requests: int = 2,
        max_decoded_chunk_bytes: int = MAX_DECODED_CHUNK_BYTES,
    ) -> None:
        self.backend = backend
        self.max_duration_seconds = max_duration_seconds
        self.max_total_samples = math.floor(max_duration_seconds * ASR_SAMPLE_RATE)
        self.session_timeout_seconds = session_timeout_seconds
        self.transcription_timeout_seconds = transcription_timeout_seconds
        if max_pending_requests <= 0:
            raise ValueError("maximum pending ASR requests must be positive")
        self.max_pending_requests = max_pending_requests
        if not 0 < max_decoded_chunk_bytes <= MAX_DECODED_CHUNK_BYTES:
            raise ValueError("decoded PCM chunk limit is outside the protocol limit")
        self.max_decoded_chunk_bytes = max_decoded_chunk_bytes
        self._sessions: dict[UUID, _AudioSession] = {}
        self._authorizations: dict[UUID, tuple[UUID, UUID, float]] = {}
        self._lock = threading.Lock()

    @property
    def active_session_count(self) -> int:
        with self._lock:
            return len(self._sessions)

    def start(self, message: AudioSessionStart, owner_id: UUID) -> AudioSessionAck:
        self._purge_expired()
        if message.sample_rate != ASR_SAMPLE_RATE:
            raise ASRSessionError("unsupported_sample_rate", "audio must be 16 kHz")
        if message.channel_count != ASR_CHANNEL_COUNT:
            raise ASRSessionError("unsupported_channel_count", "audio must be mono")
        if message.sample_format is not AudioSampleFormat.FLOAT32_LE:
            raise ASRSessionError("unsupported_sample_format", "audio must be Float32 PCM")
        if message.total_samples > self.max_total_samples:
            raise ASRSessionError("audio_too_long", "audio exceeds the duration limit")
        expected_duration = message.total_samples / ASR_SAMPLE_RATE
        if message.duration_seconds > self.max_duration_seconds or not math.isclose(
            message.duration_seconds, expected_duration, abs_tol=0.02
        ):
            raise ASRSessionError("invalid_audio_duration", "audio duration is inconsistent")
        with self._lock:
            if message.session_id in self._sessions:
                raise ASRSessionError("duplicate_session", "audio session already exists")
            if len(self._sessions) >= self.max_pending_requests:
                raise ASRSessionError(
                    "queue_backpressure",
                    "pending speech recognition request limit reached",
                )
            session_token = uuid4()
            self._sessions[message.session_id] = _AudioSession(
                request_id=message.request_id,
                session_id=message.session_id,
                owner_id=owner_id,
                session_token=session_token,
                total_samples=message.total_samples,
                duration_seconds=message.duration_seconds,
            )
        return AudioSessionAck(
            request_id=message.request_id,
            session_id=message.session_id,
            session_token=session_token,
            lifecycle_state=ASRLifecycleState.TRANSFERRING,
            next_chunk_index=0,
        )

    def add_chunk(self, message: AudioChunk, owner_id: UUID) -> AudioSessionAck:
        if message.decoded_byte_count > self.max_decoded_chunk_bytes:
            raise ASRSessionError("oversized_chunk", "audio chunk exceeds the decoded limit")
        if len(message.payload) > 65_536:
            raise ASRSessionError("oversized_chunk", "audio chunk exceeds the encoded limit")
        if message.sample_rate != ASR_SAMPLE_RATE or message.channel_count != ASR_CHANNEL_COUNT:
            raise ASRSessionError("inconsistent_audio_format", "audio chunk format changed")
        if message.sample_format is not AudioSampleFormat.FLOAT32_LE:
            raise ASRSessionError("inconsistent_audio_format", "audio chunk format changed")
        try:
            decoded = base64.b64decode(message.payload, validate=True)
        except (binascii.Error, ValueError) as error:
            raise ASRSessionError("malformed_base64", "audio chunk payload is invalid") from error
        if len(decoded) != message.decoded_byte_count or len(decoded) % 4 != 0:
            raise ASRSessionError("invalid_chunk_size", "decoded audio chunk size is inconsistent")

        with self._lock:
            session = self._required_session(
                message.session_id,
                message.request_id,
                owner_id,
                message.session_token,
            )
            self._ensure_not_expired(session)
            if session.received_final_chunk:
                raise ASRSessionError(
                    "chunk_after_final",
                    "audio session already received its final chunk",
                )
            if message.chunk_index != session.next_chunk_index:
                code = (
                    "duplicate_chunk"
                    if message.chunk_index < session.next_chunk_index
                    else "out_of_order_chunk"
                )
                raise ASRSessionError(code, "audio chunks must be unique and ordered")
            incoming_samples = len(decoded) // BYTES_PER_FLOAT32_SAMPLE
            if len(session.samples) + incoming_samples > session.total_samples:
                raise ASRSessionError("too_many_samples", "audio exceeds its declared sample count")
            values = array("f")
            values.frombytes(decoded)
            if sys.byteorder != "little":
                values.byteswap()
            session.samples.extend(values)
            values = array("f")
            session.next_chunk_index += 1
            session.chunk_count += 1
            session.received_final_chunk = message.final_chunk
            session.last_activity = time.monotonic()
            next_index = session.next_chunk_index
        return AudioSessionAck(
            request_id=message.request_id,
            session_id=message.session_id,
            session_token=session.session_token,
            lifecycle_state=ASRLifecycleState.TRANSFERRING,
            next_chunk_index=next_index,
        )

    def finish(
        self,
        session_id: UUID,
        request_id: UUID,
        owner_id: UUID,
        session_token: UUID = UUID(int=0),
    ) -> TranscriptionResult:
        with self._lock:
            session = self._required_session(session_id, request_id, owner_id, session_token)
            self._ensure_not_expired(session)
            if not session.received_final_chunk:
                raise ASRSessionError("missing_final_chunk", "audio transfer is incomplete")
            if len(session.samples) != session.total_samples:
                raise ASRSessionError("sample_count_mismatch", "audio transfer is incomplete")
            session.state = ASRLifecycleState.TRANSCRIBING
            samples = session.samples
            session.samples = array("f")

        started = time.perf_counter()
        try:
            if not _samples_are_normalized_finite_pcm(samples):
                raise ASRSessionError(
                    "invalid_audio_samples",
                    "decoded audio samples are invalid",
                    diagnostics=self._diagnostics(
                        session,
                        lifecycle_state=ASRLifecycleState.FAILED,
                        transcription_seconds=time.perf_counter() - started,
                    ),
                )
            if _is_mostly_silence(samples):
                result = BackendTranscription(segments=[], timestamp_availability=False)
                uncertainty_reasons = ["mostly_silence"]
            else:
                result = self._run_backend(session, samples)
                uncertainty_reasons = _validate_transcription(result, session.duration_seconds)
        except BaseException:
            self._remove_session(session_id)
            raise
        finally:
            _wipe_float_array(samples)
        transcription_seconds = time.perf_counter() - started
        diagnostics = self._diagnostics(
            session,
            lifecycle_state=ASRLifecycleState.COMPLETED,
            transcription_seconds=transcription_seconds,
        )
        response = TranscriptionResult(
            request_id=request_id,
            session_id=session_id,
            session_token=session.session_token,
            segments=result.segments,
            detected_language=result.detected_language,
            timestamp_availability=result.timestamp_availability,
            uncertain=bool(uncertainty_reasons),
            uncertainty_reasons=uncertainty_reasons,
            diagnostics=diagnostics,
        )
        self._authorize_completed_session(session)
        self._remove_session(session_id)
        LOGGER.info(
            "ASR completed backend=%s state=completed model_load_seconds=%s "
            "transcription_seconds=%.3f audio_duration_seconds=%.3f chunk_count=%d "
            "cancelled=false timed_out=false uncertain=%s",
            self.backend.name,
            self.backend.model_load_seconds,
            transcription_seconds,
            session.duration_seconds,
            session.chunk_count,
            response.uncertain,
        )
        return response

    def cancel(
        self,
        session_id: UUID,
        request_id: UUID,
        session_token: UUID = UUID(int=0),
    ) -> ASRDiagnostics:
        with self._lock:
            session = self._sessions.get(session_id)
            if session is None:
                authorization = self._authorizations.get(session_id)
                if authorization is None or authorization[:2] != (request_id, session_token):
                    raise ASRSessionError("unknown_session", "audio session does not exist")
                self._authorizations.pop(session_id, None)
                return ASRDiagnostics(
                    backend=self.backend.name,
                    lifecycle_state=ASRLifecycleState.CANCELLED,
                    model_load_seconds=self.backend.model_load_seconds,
                    audio_duration_seconds=0,
                    chunk_count=0,
                    cancelled=True,
                )
            if session.request_id != request_id or (
                session_token.int != 0 and session.session_token != session_token
            ):
                raise ASRSessionError("session_mismatch", "audio session context does not match")
            session.cancellation_event.set()
            _wipe_float_array(session.samples)
            session.samples = array("f")
            session.state = ASRLifecycleState.CANCELLED
            diagnostics = self._diagnostics(
                session,
                lifecycle_state=ASRLifecycleState.CANCELLED,
                cancelled=True,
            )
            self._sessions.pop(session_id, None)
        LOGGER.info(
            "ASR ended backend=%s state=cancelled audio_duration_seconds=%.3f "
            "chunk_count=%d cancelled=true timed_out=false",
            self.backend.name,
            diagnostics.audio_duration_seconds,
            diagnostics.chunk_count,
        )
        return diagnostics

    def disconnect(self, owner_id: UUID) -> None:
        with self._lock:
            session_ids = [
                session_id
                for session_id, session in self._sessions.items()
                if session.owner_id == owner_id
            ]
            for session_id in session_ids:
                session = self._sessions.pop(session_id)
                session.cancellation_event.set()
                _wipe_float_array(session.samples)
                session.samples = array("f")

    def authorizes(self, session_id: UUID, session_token: UUID) -> bool:
        self._purge_expired()
        with self._lock:
            authorization = self._authorizations.get(session_id)
            if authorization is not None and authorization[1] == session_token:
                self._authorizations[session_id] = (
                    authorization[0],
                    authorization[1],
                    time.monotonic(),
                )
                return True
            session = self._sessions.get(session_id)
            return session is not None and session.session_token == session_token

    def diagnostics_for_error(
        self,
        session_id: UUID,
        *,
        lifecycle_state: ASRLifecycleState,
        cancelled: bool = False,
        timed_out: bool = False,
    ) -> ASRDiagnostics:
        with self._lock:
            session = self._sessions.get(session_id)
            if session is None:
                return ASRDiagnostics(
                    backend=self.backend.name,
                    lifecycle_state=lifecycle_state,
                    model_load_seconds=self.backend.model_load_seconds,
                    audio_duration_seconds=0,
                    chunk_count=0,
                    cancelled=cancelled,
                    timed_out=timed_out,
                )
            return self._diagnostics(
                session,
                lifecycle_state=lifecycle_state,
                cancelled=cancelled,
                timed_out=timed_out,
            )

    def fail_and_remove(self, session_id: UUID) -> None:
        self._remove_session(session_id)

    def _run_backend(
        self,
        session: _AudioSession,
        samples: Sequence[float],
    ) -> BackendTranscription:
        started = time.perf_counter()
        outcomes: queue.Queue[BackendTranscription | BaseException] = queue.Queue(maxsize=1)

        def work() -> None:
            try:
                outcomes.put(
                    self.backend.transcribe(
                        samples,
                        sample_rate=ASR_SAMPLE_RATE,
                        cancellation_event=session.cancellation_event,
                    )
                )
            except BaseException as error:
                outcomes.put(error)

        threading.Thread(target=work, name="ScamTriage-ASR", daemon=True).start()
        deadline = time.monotonic() + self.transcription_timeout_seconds
        while True:
            if session.cancellation_event.is_set():
                raise ASRSessionError(
                    "cancelled",
                    "audio transcription was cancelled",
                    lifecycle_state=ASRLifecycleState.CANCELLED,
                    diagnostics=self._diagnostics(
                        session,
                        lifecycle_state=ASRLifecycleState.CANCELLED,
                        transcription_seconds=time.perf_counter() - started,
                        cancelled=True,
                    ),
                )
            remaining = deadline - time.monotonic()
            if remaining <= 0:
                session.cancellation_event.set()
                raise ASRSessionError(
                    "transcription_timeout",
                    "audio transcription timed out",
                    diagnostics=self._diagnostics(
                        session,
                        lifecycle_state=ASRLifecycleState.FAILED,
                        transcription_seconds=time.perf_counter() - started,
                        timed_out=True,
                    ),
                )
            try:
                outcome = outcomes.get(timeout=min(0.05, remaining))
            except queue.Empty:
                continue
            if isinstance(outcome, BaseException):
                transcription_seconds = time.perf_counter() - started
                if isinstance(outcome, ASRCancelledError):
                    raise ASRSessionError(
                        "cancelled",
                        "audio transcription was cancelled",
                        lifecycle_state=ASRLifecycleState.CANCELLED,
                        diagnostics=self._diagnostics(
                            session,
                            lifecycle_state=ASRLifecycleState.CANCELLED,
                            transcription_seconds=transcription_seconds,
                            cancelled=True,
                        ),
                    ) from outcome
                code, message = _classify_backend_failure(outcome)
                diagnostics = self._diagnostics(
                    session,
                    lifecycle_state=ASRLifecycleState.FAILED,
                    transcription_seconds=transcription_seconds,
                )
                LOGGER.error(
                    "ASR failed backend=%s state=failed failure_category=%s "
                    "failure_type=%s model_load_seconds=%s transcription_seconds=%.3f "
                    "audio_duration_seconds=%.3f chunk_count=%d cancelled=false "
                    "timed_out=false",
                    self.backend.name,
                    code,
                    type(outcome).__name__,
                    self.backend.model_load_seconds,
                    transcription_seconds,
                    session.duration_seconds,
                    session.chunk_count,
                )
                raise ASRSessionError(
                    code,
                    message,
                    diagnostics=diagnostics,
                ) from outcome
            return outcome

    def _required_session(
        self,
        session_id: UUID,
        request_id: UUID,
        owner_id: UUID,
        session_token: UUID,
    ) -> _AudioSession:
        session = self._sessions.get(session_id)
        if session is None:
            raise ASRSessionError("unknown_session", "audio session does not exist")
        if (
            session.request_id != request_id
            or session.owner_id != owner_id
            or (session_token.int != 0 and session.session_token != session_token)
        ):
            raise ASRSessionError("session_mismatch", "audio session context does not match")
        return session

    def _ensure_not_expired(self, session: _AudioSession) -> None:
        if time.monotonic() - session.last_activity > self.session_timeout_seconds:
            session.cancellation_event.set()
            _wipe_float_array(session.samples)
            session.samples = array("f")
            self._sessions.pop(session.session_id, None)
            raise ASRSessionError("session_timeout", "audio session timed out")

    def _purge_expired(self) -> None:
        now = time.monotonic()
        with self._lock:
            expired = [
                session_id
                for session_id, session in self._sessions.items()
                if now - session.last_activity > self.session_timeout_seconds
            ]
            for session_id in expired:
                session = self._sessions.pop(session_id)
                session.cancellation_event.set()
                _wipe_float_array(session.samples)
                session.samples = array("f")
            expired_authorizations = [
                session_id
                for session_id, (_, _, last_activity) in self._authorizations.items()
                if now - last_activity > self.session_timeout_seconds
            ]
            for session_id in expired_authorizations:
                self._authorizations.pop(session_id, None)

    def _remove_session(self, session_id: UUID) -> None:
        with self._lock:
            session = self._sessions.pop(session_id, None)
            if session is not None:
                _wipe_float_array(session.samples)
                session.samples = array("f")

    def fail_and_remove_authorized(
        self,
        session_id: UUID,
        request_id: UUID,
        session_token: UUID | None,
        owner_id: UUID,
    ) -> None:
        with self._lock:
            session = self._sessions.get(session_id)
            if session is None:
                return
            if (
                session.request_id != request_id
                or session.owner_id != owner_id
                or session_token != session.session_token
            ):
                return
            self._sessions.pop(session_id, None)
            session.cancellation_event.set()
            _wipe_float_array(session.samples)
            session.samples = array("f")

    def _authorize_completed_session(self, session: _AudioSession) -> None:
        with self._lock:
            self._authorizations[session.session_id] = (
                session.request_id,
                session.session_token,
                time.monotonic(),
            )

    def _diagnostics(
        self,
        session: _AudioSession,
        *,
        lifecycle_state: ASRLifecycleState,
        transcription_seconds: float | None = None,
        cancelled: bool = False,
        timed_out: bool = False,
    ) -> ASRDiagnostics:
        return ASRDiagnostics(
            backend=self.backend.name,
            lifecycle_state=lifecycle_state,
            model_load_seconds=self.backend.model_load_seconds,
            transcription_seconds=transcription_seconds,
            audio_duration_seconds=session.duration_seconds,
            chunk_count=session.chunk_count,
            cancelled=cancelled,
            timed_out=timed_out,
        )


def _is_mostly_silence(samples: Sequence[float]) -> bool:
    if not samples:
        return True
    active = sum(1 for sample in samples if abs(float(sample)) >= 0.01)
    return active / len(samples) < 0.02


def _wipe_float_array(samples: array[float]) -> None:
    for index in range(len(samples)):
        samples[index] = 0.0


def _samples_are_normalized_finite_pcm(samples: Sequence[float]) -> bool:
    for sample in samples:
        value = float(sample)
        if not math.isfinite(value) or value < -1.0 or value > 1.0:
            return False
    return True


def _classify_backend_failure(error: BaseException) -> tuple[str, str]:
    if isinstance(error, FileNotFoundError):
        return "asr_model_unavailable", "offline speech recognition model is unavailable"
    if isinstance(error, ImportError):
        return "asr_runtime_unavailable", "offline speech recognition runtime is unavailable"
    if isinstance(error, (TypeError, ValueError)):
        return "asr_backend_rejected_audio", "offline speech recognition rejected the audio"
    if isinstance(error, RuntimeError):
        return "asr_backend_runtime_failure", "offline speech recognition runtime failed"
    return "transcription_failed", "offline speech recognition failed"


def _validate_transcription(
    transcription: BackendTranscription,
    audio_duration_seconds: float,
) -> list[str]:
    reasons: list[str] = []
    previous_end = 0.0
    for segment in transcription.segments:
        if (
            segment.start_seconds < previous_end
            or segment.end_seconds < segment.start_seconds
            or segment.end_seconds > audio_duration_seconds + 0.5
        ):
            reasons.append("inconsistent_timestamps")
            break
        previous_end = segment.end_seconds
    if not transcription.segments:
        reasons.append("empty_transcription_for_nonsilent_audio")
    if not transcription.timestamp_availability and transcription.segments:
        reasons.append("timestamps_unavailable")
    return reasons


def _nonempty_string(value: object) -> str | None:
    if value is None:
        return None
    text = str(value).strip()
    return text or None
