from __future__ import annotations

import base64
import logging
import struct
import threading
import time
from pathlib import Path
from uuid import UUID, uuid4

import pytest

from scam_triage_inference.asr import (
    ASR_SAMPLE_RATE,
    MAX_DECODED_CHUNK_BYTES,
    ASRSessionError,
    ASRSessionManager,
    FakeASRBackend,
    OpenVINOWhisperBackend,
)
from scam_triage_inference.models import AudioChunk, AudioSessionStart


def manager(backend: FakeASRBackend | None = None) -> ASRSessionManager:
    return ASRSessionManager(
        backend or FakeASRBackend(),
        max_duration_seconds=10,
        session_timeout_seconds=0.05,
        transcription_timeout_seconds=1,
    )


def start_message(
    request_id: UUID,
    session_id: UUID,
    *,
    total_samples: int = 1_600,
) -> AudioSessionStart:
    return AudioSessionStart(
        type="audio_session_start",
        request_id=request_id,
        session_id=session_id,
        sample_rate=ASR_SAMPLE_RATE,
        channel_count=1,
        sample_format="float32_le",
        total_samples=total_samples,
        duration_seconds=total_samples / ASR_SAMPLE_RATE,
    )


def chunk_message(
    request_id: UUID,
    session_id: UUID,
    samples: list[float],
    *,
    index: int = 0,
    final: bool = True,
    payload: str | None = None,
    decoded_byte_count: int | None = None,
) -> AudioChunk:
    data = struct.pack(f"<{len(samples)}f", *samples)
    return AudioChunk(
        type="audio_chunk",
        request_id=request_id,
        session_id=session_id,
        chunk_index=index,
        sample_rate=ASR_SAMPLE_RATE,
        channel_count=1,
        sample_format="float32_le",
        decoded_byte_count=len(data) if decoded_byte_count is None else decoded_byte_count,
        final_chunk=final,
        payload=payload if payload is not None else base64.b64encode(data).decode("ascii"),
    )


def started_session(
    service: ASRSessionManager,
    *,
    total_samples: int = 1_600,
) -> tuple[UUID, UUID, UUID]:
    request_id, session_id, owner_id = uuid4(), uuid4(), uuid4()
    service.start(
        start_message(request_id, session_id, total_samples=total_samples),
        owner_id,
    )
    return request_id, session_id, owner_id


def test_fake_asr_transcribes_without_loading_real_model() -> None:
    service = manager(FakeASRBackend(text="Generated fixture", detected_language="en"))
    request_id, session_id, owner_id = started_session(service)
    samples = [0.25] * 1_600
    service.add_chunk(chunk_message(request_id, session_id, samples), owner_id)

    result = service.finish(session_id, request_id, owner_id)

    assert result.segments[0].text == "Generated fixture"
    assert result.detected_language == "en"
    assert result.segments[0].confidence is None
    assert result.timestamp_availability is True
    assert result.uncertain is False
    assert service.active_session_count == 0


def test_silence_is_uncertain_and_skips_backend() -> None:
    backend = FakeASRBackend(failure=AssertionError("backend must not run for silence"))
    service = manager(backend)
    request_id, session_id, owner_id = started_session(service)
    service.add_chunk(chunk_message(request_id, session_id, [0.0] * 1_600), owner_id)

    result = service.finish(session_id, request_id, owner_id)

    assert result.segments == []
    assert result.uncertain is True
    assert result.uncertainty_reasons == ["mostly_silence"]
    assert service.active_session_count == 0


def test_malformed_chunk_is_rejected() -> None:
    service = manager()
    request_id, session_id, owner_id = started_session(service)

    with pytest.raises(ASRSessionError, match="payload is invalid") as captured:
        service.add_chunk(
            chunk_message(
                request_id,
                session_id,
                [0.25],
                payload="not valid base64!",
            ),
            owner_id,
        )

    assert captured.value.code == "malformed_base64"


def test_oversized_chunk_is_rejected_before_base64_decode() -> None:
    service = manager()
    request_id, session_id, owner_id = started_session(service)

    with pytest.raises(ASRSessionError) as captured:
        service.add_chunk(
            chunk_message(
                request_id,
                session_id,
                [0.25],
                decoded_byte_count=MAX_DECODED_CHUNK_BYTES + 4,
            ),
            owner_id,
        )

    assert captured.value.code == "oversized_chunk"


def test_duplicate_chunk_is_rejected() -> None:
    service = manager()
    request_id, session_id, owner_id = started_session(service, total_samples=4)
    first = chunk_message(request_id, session_id, [0.2, 0.2], final=False)
    service.add_chunk(first, owner_id)

    with pytest.raises(ASRSessionError) as captured:
        service.add_chunk(first, owner_id)

    assert captured.value.code == "duplicate_chunk"


def test_out_of_order_chunk_is_rejected() -> None:
    service = manager()
    request_id, session_id, owner_id = started_session(service, total_samples=4)

    with pytest.raises(ASRSessionError) as captured:
        service.add_chunk(
            chunk_message(request_id, session_id, [0.2, 0.2], index=1, final=False),
            owner_id,
        )

    assert captured.value.code == "out_of_order_chunk"


def test_unknown_session_is_rejected() -> None:
    service = manager()

    with pytest.raises(ASRSessionError) as captured:
        service.add_chunk(chunk_message(uuid4(), uuid4(), [0.2]), uuid4())

    assert captured.value.code == "unknown_session"


def test_cancelled_transcription_cleans_session() -> None:
    service = manager(FakeASRBackend(delay_seconds=0.5))
    request_id, session_id, owner_id = started_session(service)
    service.add_chunk(chunk_message(request_id, session_id, [0.25] * 1_600), owner_id)
    outcome: list[BaseException] = []

    def finish() -> None:
        try:
            service.finish(session_id, request_id, owner_id)
        except BaseException as error:
            outcome.append(error)

    thread = threading.Thread(target=finish)
    thread.start()
    time.sleep(0.03)
    diagnostics = service.cancel(session_id, request_id)
    thread.join(timeout=1)

    assert diagnostics.cancelled is True
    assert outcome and isinstance(outcome[0], ASRSessionError)
    assert service.active_session_count == 0


def test_model_unavailable_fails_without_importing_runtime(tmp_path: Path) -> None:
    backend = OpenVINOWhisperBackend(tmp_path)

    with pytest.raises(FileNotFoundError, match="local ASR model is incomplete"):
        backend.transcribe(
            [0.2] * 100,
            sample_rate=ASR_SAMPLE_RATE,
            cancellation_event=threading.Event(),
        )


def test_openvino_backend_reuses_pipeline_requests_timestamps_and_preserves_language(
    tmp_path: Path,
) -> None:
    for name in OpenVINOWhisperBackend.REQUIRED_FILES:
        (tmp_path / name).touch()
    created: list[tuple[Path, str]] = []

    class Config:
        task: str | None = None
        return_timestamps = False
        word_timestamps = True

    class Chunk:
        text = " Bonjour"
        start_ts = 0.1
        end_ts = 0.8

    class Decoded:
        language = "fr"
        chunks = [Chunk()]
        texts = [" Bonjour"]

    class Pipeline:
        config = Config()

        def get_generation_config(self) -> Config:
            return self.config

        def generate(self, samples: object, config: Config) -> Decoded:
            assert config.task == "transcribe"
            assert config.return_timestamps is True
            assert config.word_timestamps is False
            return Decoded()

    pipeline = Pipeline()

    def factory(path: Path, device: str) -> Pipeline:
        created.append((path, device))
        return pipeline

    backend = OpenVINOWhisperBackend(tmp_path, pipeline_factory=factory)
    first = backend.transcribe(
        [0.2] * 16_000,
        sample_rate=16_000,
        cancellation_event=threading.Event(),
    )
    second = backend.transcribe(
        [0.2] * 16_000,
        sample_rate=16_000,
        cancellation_event=threading.Event(),
    )

    assert created == [(tmp_path.resolve(), "CPU")]
    assert first.detected_language == "fr"
    assert first.segments[0].confidence is None
    assert first.segments[0].detected_language == "fr"
    assert second.timestamp_availability is True


def test_failure_preserves_safe_diagnostics_and_cleans_session(
    caplog: pytest.LogCaptureFixture,
) -> None:
    private_failure_detail = "private backend failure detail 9f7a"
    service = manager(FakeASRBackend(failure=RuntimeError(private_failure_detail)))
    request_id, session_id, owner_id = started_session(service)
    service.add_chunk(chunk_message(request_id, session_id, [0.25] * 1_600), owner_id)

    with caplog.at_level(logging.ERROR), pytest.raises(ASRSessionError) as captured:
        service.finish(session_id, request_id, owner_id)

    assert captured.value.code == "asr_backend_runtime_failure"
    assert captured.value.safe_message == "offline speech recognition runtime failed"
    assert captured.value.diagnostics is not None
    assert captured.value.diagnostics.audio_duration_seconds == 0.1
    assert captured.value.diagnostics.chunk_count == 1
    assert captured.value.diagnostics.transcription_seconds is not None
    assert "failure_category=asr_backend_runtime_failure" in caplog.text
    assert "failure_type=RuntimeError" in caplog.text
    assert private_failure_detail not in caplog.text
    assert service.active_session_count == 0


@pytest.mark.parametrize("invalid_sample", [float("nan"), float("inf"), 1.01, -1.01])
def test_invalid_pcm_samples_are_rejected_before_backend(invalid_sample: float) -> None:
    backend = FakeASRBackend(failure=AssertionError("backend must not receive invalid PCM"))
    service = manager(backend)
    request_id, session_id, owner_id = started_session(service)
    samples = [0.25] * 1_600
    samples[800] = invalid_sample
    service.add_chunk(chunk_message(request_id, session_id, samples), owner_id)

    with pytest.raises(ASRSessionError) as captured:
        service.finish(session_id, request_id, owner_id)

    assert captured.value.code == "invalid_audio_samples"
    assert captured.value.diagnostics is not None
    assert captured.value.diagnostics.audio_duration_seconds == 0.1
    assert captured.value.diagnostics.chunk_count == 1
    assert captured.value.diagnostics.transcription_seconds is not None
    assert backend.lifecycle_state.value == "ready"
    assert service.active_session_count == 0


def test_disconnect_and_timeout_clear_transfers() -> None:
    service = manager()
    request_id, session_id, owner_id = started_session(service)
    service.add_chunk(
        chunk_message(request_id, session_id, [0.25] * 10, final=False),
        owner_id,
    )
    service.disconnect(owner_id)
    assert service.active_session_count == 0

    _, _, _ = started_session(service)
    time.sleep(0.07)
    service.start(start_message(uuid4(), uuid4()), uuid4())
    assert service.active_session_count == 1


def test_transcription_timeout_is_uncertain_and_cleans_session() -> None:
    service = ASRSessionManager(
        FakeASRBackend(delay_seconds=0.5),
        max_duration_seconds=10,
        session_timeout_seconds=1,
        transcription_timeout_seconds=0.02,
    )
    request_id, session_id, owner_id = started_session(service)
    service.add_chunk(chunk_message(request_id, session_id, [0.2] * 1_600), owner_id)

    with pytest.raises(ASRSessionError) as captured:
        service.finish(session_id, request_id, owner_id)

    assert captured.value.code == "transcription_timeout"
    assert captured.value.diagnostics is not None
    assert captured.value.diagnostics.timed_out is True
    assert service.active_session_count == 0


def test_asr_logs_contain_diagnostics_but_no_audio_or_transcript(
    caplog: pytest.LogCaptureFixture,
) -> None:
    private_transcript = "private transcript fixture 9f7a"
    service = manager(FakeASRBackend(text=private_transcript))
    request_id, session_id, owner_id = started_session(service)
    samples = [0.234567] * 1_600
    encoded_audio = base64.b64encode(struct.pack("<1600f", *samples)).decode("ascii")
    service.add_chunk(chunk_message(request_id, session_id, samples), owner_id)

    with caplog.at_level(logging.INFO):
        service.finish(session_id, request_id, owner_id)

    assert private_transcript not in caplog.text
    assert encoded_audio not in caplog.text
    assert "0.234567" not in caplog.text
    assert "backend=fake" in caplog.text
    assert "chunk_count=1" in caplog.text
