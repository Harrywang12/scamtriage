from __future__ import annotations

import base64
import importlib.util
import json
import logging
import os
import struct
import time
from pathlib import Path
from uuid import UUID, uuid4

import pytest

from scam_triage_inference.asr import ASRSessionError, ASRSessionManager, FakeASRBackend
from scam_triage_inference.backend import FakeModelBackend
from scam_triage_inference.models import AudioSessionStart
from scam_triage_inference.server import InferenceServer


def test_dependency_telemetry_and_runtime_downloads_are_disabled() -> None:
    assert os.environ["CI"] == "true"
    assert os.environ["DISABLE_TELEMETRY"] == "1"
    assert os.environ["DO_NOT_TRACK"] == "1"
    assert os.environ["HF_HUB_DISABLE_TELEMETRY"] == "1"
    assert os.environ["HF_HUB_OFFLINE"] == "1"
    assert os.environ["NNCF_CI"] == "1"
    assert os.environ["TRANSFORMERS_OFFLINE"] == "1"


def test_replayed_chunk_is_rejected() -> None:
    server = InferenceServer(Path("/unused"))
    owner_id = uuid4()
    request_id, session_id = uuid4(), uuid4()
    start = server._dispatch(_start_line(request_id, session_id), owner_id)  # noqa: SLF001
    assert start is not None
    chunk = _chunk_line(request_id, session_id, start.session_token)

    first = server._dispatch(chunk, owner_id)  # noqa: SLF001
    replay = server._dispatch(chunk, owner_id)  # noqa: SLF001

    assert first is not None and first.type == "audio_session_ack"
    assert replay is not None and replay.error_code == "replayed_message"


def test_expired_audio_request_is_rejected() -> None:
    server = InferenceServer(Path("/unused"), audio_protocol_ttl_seconds=1)
    request_id, session_id = uuid4(), uuid4()
    payload = json.loads(_start_line(request_id, session_id))
    payload["issued_at_unix_ms"] = int((time.time() - 5) * 1_000)

    response = server._dispatch(_line(payload), uuid4())  # noqa: SLF001

    assert response is not None
    assert response.error_code == "expired_request"
    assert server.asr_manager.active_session_count == 0


def test_wrong_session_id_cannot_access_or_destroy_active_session() -> None:
    server = InferenceServer(Path("/unused"))
    owner_id = uuid4()
    request_id, session_id = uuid4(), uuid4()
    start = server._dispatch(_start_line(request_id, session_id), owner_id)  # noqa: SLF001
    assert start is not None
    wrong_session = uuid4()

    response = server._dispatch(  # noqa: SLF001
        _chunk_line(request_id, wrong_session, start.session_token),
        owner_id,
    )

    assert response is not None
    assert response.error_code == "unknown_session"
    assert server.asr_manager.active_session_count == 1


def test_wrong_capability_cannot_cancel_another_session() -> None:
    server = InferenceServer(Path("/unused"))
    owner_id = uuid4()
    request_id, session_id = uuid4(), uuid4()
    server._dispatch(_start_line(request_id, session_id), owner_id)  # noqa: SLF001
    cancel = {
        "schema_version": 1,
        "type": "audio_session_cancel",
        "request_id": str(request_id),
        "session_id": str(session_id),
        "session_token": str(uuid4()),
        "issued_at_unix_ms": _now_ms(),
    }

    response = server._dispatch(_line(cancel), uuid4())  # noqa: SLF001

    assert response is not None
    assert response.error_code == "session_mismatch"
    assert server.asr_manager.active_session_count == 1


def test_pending_asr_limit_applies_backpressure() -> None:
    manager = ASRSessionManager(
        FakeASRBackend(),
        max_duration_seconds=10,
        session_timeout_seconds=10,
        transcription_timeout_seconds=10,
        max_pending_requests=1,
    )
    first_request, first_session = uuid4(), uuid4()
    manager.start(_start_model(first_request, first_session), uuid4())

    with pytest.raises(ASRSessionError) as captured:
        manager.start(_start_model(uuid4(), uuid4()), uuid4())

    assert captured.value.code == "queue_backpressure"
    assert manager.active_session_count == 1


def test_vishing_logs_exclude_transcript_and_prompt_content(
    caplog: pytest.LogCaptureFixture,
) -> None:
    transcript = "private transcript sentinel 71f4"
    server = InferenceServer(
        Path("/unused"),
        backend=FakeModelBackend(),
        asr_backend=FakeASRBackend(text=transcript),
    )
    owner_id = uuid4()
    request_id, session_id = uuid4(), uuid4()
    start = server._dispatch(_start_line(request_id, session_id), owner_id)  # noqa: SLF001
    assert start is not None
    server._dispatch(_chunk_line(request_id, session_id, start.session_token), owner_id)  # noqa: SLF001
    finish = {
        "schema_version": 1,
        "type": "audio_session_finish",
        "request_id": str(request_id),
        "session_id": str(session_id),
        "session_token": str(start.session_token),
        "issued_at_unix_ms": _now_ms(),
    }
    with caplog.at_level(logging.INFO):
        result = server._dispatch(_line(finish), owner_id)  # noqa: SLF001
    assert result is not None

    assert transcript not in caplog.text
    assert "private transcript sentinel" not in caplog.text


def test_production_audio_logging_source_audit() -> None:
    script = Path(__file__).resolve().parents[2] / "scripts" / "audit_audio_privacy.py"
    spec = importlib.util.spec_from_file_location("audit_audio_privacy", script)
    assert spec is not None and spec.loader is not None
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)

    assert module.audit() == []


def _start_model(request_id: UUID, session_id: UUID) -> AudioSessionStart:
    return AudioSessionStart(
        type="audio_session_start",
        request_id=request_id,
        session_id=session_id,
        issued_at_unix_ms=_now_ms(),
        sample_rate=16_000,
        channel_count=1,
        sample_format="float32_le",
        total_samples=1_600,
        duration_seconds=0.1,
    )


def _start_line(request_id: UUID, session_id: UUID) -> bytes:
    return _line(_start_model(request_id, session_id).model_dump(mode="json"))


def _chunk_line(request_id: UUID, session_id: UUID, token: UUID) -> bytes:
    samples = struct.pack("<1600f", *([0.2] * 1_600))
    return _line(
        {
            "schema_version": 1,
            "type": "audio_chunk",
            "request_id": str(request_id),
            "session_id": str(session_id),
            "session_token": str(token),
            "issued_at_unix_ms": _now_ms(),
            "chunk_index": 0,
            "sample_rate": 16_000,
            "channel_count": 1,
            "sample_format": "float32_le",
            "decoded_byte_count": len(samples),
            "final_chunk": True,
            "payload": base64.b64encode(samples).decode("ascii"),
        }
    )


def _line(payload: dict[str, object]) -> bytes:
    return json.dumps(payload).encode("utf-8") + b"\n"


def _now_ms() -> int:
    return int(time.time() * 1_000)
