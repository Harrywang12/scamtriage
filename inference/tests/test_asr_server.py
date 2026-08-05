from __future__ import annotations

import base64
import json
import shutil
import socket
import struct
import tempfile
import threading
from pathlib import Path
from uuid import uuid4

from scam_triage_inference.asr import FakeASRBackend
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
                "path": "/private/user-recording.wav",
            }
        ).encode()
        + b"\n",
        uuid4(),
    )

    assert response.type == "transcription_error"
    assert response.error_code == "malformed_message"
    assert "/private/user-recording.wav" not in response.model_dump_json()
