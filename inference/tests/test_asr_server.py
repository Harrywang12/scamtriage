from __future__ import annotations

import base64
import json
import math
import shutil
import socket
import struct
import tempfile
import threading
import time
from pathlib import Path
from uuid import uuid4

import pytest

from scam_triage_inference.asr import (
    MAX_DECODED_CHUNK_BYTES,
    FakeASRBackend,
    OpenVINOWhisperBackend,
)
from scam_triage_inference.configuration import DEFAULT_ASR_MODEL_PATH
from scam_triage_inference.server import InferenceServer


def send(stream, payload: dict[str, object]) -> dict[str, object]:
    stream.write(json.dumps(payload).encode("utf-8") + b"\n")
    stream.flush()
    return json.loads(stream.readline())


def test_server_transfers_bounded_pcm_and_returns_fake_transcript() -> None:
    directory = Path(tempfile.mkdtemp(prefix="scam-triage-asr-", dir="/private/tmp"))
    socket_path = directory / "inference.sock"
    server = InferenceServer(socket_path, asr_backend=FakeASRBackend(text="Fixture"))
    server.prepare()
    stop_event = threading.Event()
    thread = threading.Thread(target=server.serve_forever, args=(stop_event,))
    thread.start()
    request_id, session_id = str(uuid4()), str(uuid4())
    samples = struct.pack("<1600f", *([0.2] * 1_600))

    try:
        with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as client:
            client.connect(str(socket_path))
            with client.makefile("rwb") as stream:
                start = send(
                    stream,
                    {
                        "schema_version": 1,
                        "type": "audio_session_start",
                        "request_id": request_id,
                        "session_id": session_id,
                        "issued_at_unix_ms": int(time.time() * 1_000),
                        "sample_rate": 16_000,
                        "channel_count": 1,
                        "sample_format": "float32_le",
                        "total_samples": 1_600,
                        "duration_seconds": 0.1,
                    },
                )
                assert start["type"] == "audio_session_ack"
                chunk = send(
                    stream,
                    {
                        "schema_version": 1,
                        "type": "audio_chunk",
                        "request_id": request_id,
                        "session_id": session_id,
                        "session_token": start["session_token"],
                        "issued_at_unix_ms": int(time.time() * 1_000),
                        "chunk_index": 0,
                        "sample_rate": 16_000,
                        "channel_count": 1,
                        "sample_format": "float32_le",
                        "decoded_byte_count": len(samples),
                        "final_chunk": True,
                        "payload": base64.b64encode(samples).decode("ascii"),
                    },
                )
                assert chunk["next_chunk_index"] == 1
                result = send(
                    stream,
                    {
                        "schema_version": 1,
                        "type": "audio_session_finish",
                        "request_id": request_id,
                        "session_id": session_id,
                        "session_token": start["session_token"],
                        "issued_at_unix_ms": int(time.time() * 1_000),
                    },
                )
                assert result["type"] == "transcription_result"
                assert result["segments"][0]["text"] == "Fixture"
                assert result["diagnostics"]["backend"] == "fake"
    finally:
        stop_event.set()
        thread.join(timeout=2)
        server.close()
        shutil.rmtree(directory)

    assert server.asr_manager.active_session_count == 0


def test_server_rejects_malformed_audio_message_without_path_fields(tmp_path: Path) -> None:
    server = InferenceServer(tmp_path / "unused.sock")
    request_id, session_id = str(uuid4()), str(uuid4())
    response = server._dispatch(  # noqa: SLF001 - protocol boundary unit test
        json.dumps(
            {
                "schema_version": 1,
                "type": "audio_session_start",
                "request_id": request_id,
                "session_id": session_id,
                "issued_at_unix_ms": int(time.time() * 1_000),
                "path": "/private/user-recording.wav",
            }
        ).encode()
        + b"\n",
        uuid4(),
    )

    assert response.type == "transcription_error"
    assert response.error_code == "malformed_message"
    assert "/private/user-recording.wav" not in response.model_dump_json()


def test_server_preserves_failure_diagnostics_after_session_cleanup(tmp_path: Path) -> None:
    server = InferenceServer(
        tmp_path / "unused.sock",
        asr_backend=FakeASRBackend(failure=RuntimeError("private runtime detail")),
    )
    request_id, session_id, owner_id = str(uuid4()), str(uuid4()), uuid4()
    raw_samples = struct.pack("<1600f", *([0.2] * 1_600))

    start = server._dispatch(  # noqa: SLF001 - protocol boundary integration test
        _line(
            {
                "schema_version": 1,
                "type": "audio_session_start",
                "request_id": request_id,
                "session_id": session_id,
                "issued_at_unix_ms": int(time.time() * 1_000),
                "sample_rate": 16_000,
                "channel_count": 1,
                "sample_format": "float32_le",
                "total_samples": 1_600,
                "duration_seconds": 0.1,
            }
        ),
        owner_id,
    )
    assert start is not None
    chunk = server._dispatch(  # noqa: SLF001 - protocol boundary integration test
        _line(
            {
                "schema_version": 1,
                "type": "audio_chunk",
                "request_id": request_id,
                "session_id": session_id,
                "session_token": str(start.session_token),
                "issued_at_unix_ms": int(time.time() * 1_000),
                "chunk_index": 0,
                "sample_rate": 16_000,
                "channel_count": 1,
                "sample_format": "float32_le",
                "decoded_byte_count": len(raw_samples),
                "final_chunk": True,
                "payload": base64.b64encode(raw_samples).decode("ascii"),
            }
        ),
        owner_id,
    )
    assert chunk is not None
    failure = server._dispatch(  # noqa: SLF001 - protocol boundary integration test
        _line(
            {
                "schema_version": 1,
                "type": "audio_session_finish",
                "request_id": request_id,
                "session_id": session_id,
                "session_token": str(start.session_token),
                "issued_at_unix_ms": int(time.time() * 1_000),
            }
        ),
        owner_id,
    )

    assert failure is not None
    assert failure.type == "transcription_error"
    assert failure.error_code == "asr_backend_runtime_failure"
    assert failure.message == "offline speech recognition runtime failed"
    assert failure.diagnostics.audio_duration_seconds == 0.1
    assert failure.diagnostics.chunk_count == 1
    assert failure.diagnostics.transcription_seconds is not None
    assert server.asr_manager.active_session_count == 0


def test_real_openvino_asr_over_unix_socket_when_local_model_is_available() -> None:
    pytest.importorskip("openvino_genai")
    if not DEFAULT_ASR_MODEL_PATH.is_dir():
        pytest.skip("local OpenVINO Whisper model is unavailable")

    directory = Path(tempfile.mkdtemp(prefix="scam-triage-openvino-asr-", dir="/private/tmp"))
    socket_path = directory / "inference.sock"
    server = InferenceServer(
        socket_path,
        asr_backend=OpenVINOWhisperBackend(DEFAULT_ASR_MODEL_PATH),
        asr_transcription_timeout_seconds=120,
    )
    server.prepare()
    stop_event = threading.Event()
    thread = threading.Thread(target=server.serve_forever, args=(stop_event,))
    thread.start()
    request_id, session_id = str(uuid4()), str(uuid4())
    sample_count = 32_000
    raw_samples = struct.pack(
        f"<{sample_count}f",
        *(0.2 * math.sin(2 * math.pi * 220 * index / 16_000) for index in range(sample_count)),
    )
    chunks = [
        raw_samples[offset : offset + MAX_DECODED_CHUNK_BYTES]
        for offset in range(0, len(raw_samples), MAX_DECODED_CHUNK_BYTES)
    ]

    try:
        with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as client:
            client.connect(str(socket_path))
            with client.makefile("rwb") as stream:
                start = send(
                    stream,
                    {
                        "schema_version": 1,
                        "type": "audio_session_start",
                        "request_id": request_id,
                        "session_id": session_id,
                        "issued_at_unix_ms": int(time.time() * 1_000),
                        "sample_rate": 16_000,
                        "channel_count": 1,
                        "sample_format": "float32_le",
                        "total_samples": sample_count,
                        "duration_seconds": 2.0,
                    },
                )
                assert start["type"] == "audio_session_ack"
                for index, raw_chunk in enumerate(chunks):
                    ack = send(
                        stream,
                        {
                            "schema_version": 1,
                            "type": "audio_chunk",
                            "request_id": request_id,
                            "session_id": session_id,
                            "session_token": start["session_token"],
                            "issued_at_unix_ms": int(time.time() * 1_000),
                            "chunk_index": index,
                            "sample_rate": 16_000,
                            "channel_count": 1,
                            "sample_format": "float32_le",
                            "decoded_byte_count": len(raw_chunk),
                            "final_chunk": index == len(chunks) - 1,
                            "payload": base64.b64encode(raw_chunk).decode("ascii"),
                        },
                    )
                    assert ack["next_chunk_index"] == index + 1
                result = send(
                    stream,
                    {
                        "schema_version": 1,
                        "type": "audio_session_finish",
                        "request_id": request_id,
                        "session_id": session_id,
                        "session_token": start["session_token"],
                        "issued_at_unix_ms": int(time.time() * 1_000),
                    },
                )

                assert result["type"] == "transcription_result"
                assert result["diagnostics"]["backend"] == "openvino_whisper"
                assert result["diagnostics"]["model_load_seconds"] > 0
                assert result["diagnostics"]["transcription_seconds"] > 0
                assert result["diagnostics"]["audio_duration_seconds"] == 2.0
                assert result["diagnostics"]["chunk_count"] == len(chunks)
    finally:
        stop_event.set()
        thread.join(timeout=2)
        server.close()
        shutil.rmtree(directory)

    assert not thread.is_alive()
    assert server.asr_manager.active_session_count == 0


def _line(payload: dict[str, object]) -> bytes:
    return json.dumps(payload).encode("utf-8") + b"\n"
