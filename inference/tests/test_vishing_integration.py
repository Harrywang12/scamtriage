from __future__ import annotations

import base64
import json
import struct
import time
from pathlib import Path
from uuid import uuid4

from scam_triage_inference.asr import FakeASRBackend
from scam_triage_inference.backend import FakeModelBackend
from scam_triage_inference.models import TranscriptionResult, VishingAnalysisResponse
from scam_triage_inference.server import InferenceServer


def test_imported_audio_fake_pipeline_produces_valid_timestamped_result(
    tmp_path: Path,
) -> None:
    transcript = "This is CRA. Pay $500 immediately or you will be arrested."
    server = InferenceServer(
        tmp_path / "integration.sock",
        backend=FakeModelBackend(),
        asr_backend=FakeASRBackend(text=transcript, detected_language="en"),
    )
    request_id = uuid4()
    session_id = uuid4()
    owner_id = uuid4()
    samples = [0.2] * 1_600
    payload = base64.b64encode(struct.pack("<1600f", *samples)).decode("ascii")

    start = server._dispatch(
        _line(
            {
                "schema_version": 1,
                "type": "audio_session_start",
                "request_id": str(request_id),
                "session_id": str(session_id),
                "issued_at_unix_ms": int(time.time() * 1_000),
                "sample_rate": 16_000,
                "channel_count": 1,
                "sample_format": "float32_le",
                "total_samples": len(samples),
                "duration_seconds": 0.1,
            }
        ),
        owner_id,
    )
    assert start is not None
    chunk = server._dispatch(
        _line(
            {
                "schema_version": 1,
                "type": "audio_chunk",
                "request_id": str(request_id),
                "session_id": str(session_id),
                "session_token": str(start.session_token),
                "issued_at_unix_ms": int(time.time() * 1_000),
                "chunk_index": 0,
                "sample_rate": 16_000,
                "channel_count": 1,
                "sample_format": "float32_le",
                "decoded_byte_count": len(samples) * 4,
                "final_chunk": True,
                "payload": payload,
            }
        ),
        owner_id,
    )
    assert chunk is not None
    transcription = server._dispatch(
        _line(
            {
                "schema_version": 1,
                "type": "audio_session_finish",
                "request_id": str(request_id),
                "session_id": str(session_id),
                "session_token": str(start.session_token),
                "issued_at_unix_ms": int(time.time() * 1_000),
            }
        ),
        owner_id,
    )
    assert isinstance(transcription, TranscriptionResult)

    response = server._dispatch(
        _line(
            {
                "schema_version": 1,
                "type": "vishing_analyze",
                "request_id": str(request_id),
                "session_id": str(session_id),
                "session_token": str(transcription.session_token),
                "issued_at_unix_ms": int(time.time() * 1_000),
                "segments": [
                    segment.model_dump(mode="json") for segment in transcription.segments
                ],
                "language": "en",
                "timestamp_availability": transcription.timestamp_availability,
                "transcript_complete": not transcription.uncertain,
                "transcript_quality": 1.0,
            }
        ),
        uuid4(),
    )

    assert isinstance(response, VishingAnalysisResponse)
    assert response.gate_result.escalated is True
    assert response.analysis_result is not None
    assert response.analysis_result.source.value == "audio_transcript_reserved_for_future_use"
    assert response.analysis_result.red_flags
    assert all(flag.quote in transcript for flag in response.analysis_result.red_flags)
    assert all(flag.start_seconds == 0 for flag in response.analysis_result.red_flags)
    assert all(flag.end_seconds == 0.1 for flag in response.analysis_result.red_flags)
    assert VishingAnalysisResponse.model_validate_json(response.model_dump_json()) == response


def _line(value: dict[str, object]) -> bytes:
    return json.dumps(value).encode("utf-8") + b"\n"
