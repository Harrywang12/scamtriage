#!/usr/bin/env python3
"""Content-safe NDJSON client for packaged text, ASR, and vishing acceptance checks."""

from __future__ import annotations

import argparse
import base64
import json
import socket
import struct
import sys
import time
from datetime import UTC, datetime
from pathlib import Path
from uuid import uuid4

SCRIPT_DIRECTORY = Path(__file__).resolve().parent
sys.path.insert(0, str(SCRIPT_DIRECTORY))

from asr_audio import read_wav_mono_16khz  # noqa: E402

FIXTURE_TEXT = (
    "CRA final notice: pay a $500 fee by gift card within 24 hours or your account "
    "will be suspended."
)
MAX_FLOATS_PER_CHUNK = 12_288


def exchange(stream: object, payload: dict[str, object]) -> dict[str, object]:
    stream.write(json.dumps(payload, separators=(",", ":")).encode("utf-8") + b"\n")
    stream.flush()
    response = stream.readline()
    if not response:
        raise RuntimeError("sidecar closed the NDJSON connection")
    decoded = json.loads(response)
    if not isinstance(decoded, dict):
        raise RuntimeError("sidecar returned a non-object response")
    return decoded


def check_text(stream: object) -> None:
    response = exchange(
        stream,
        {
            "schema_version": 1,
            "request_id": str(uuid4()),
            "source": "pasted_text",
            "captured_at": datetime.now(UTC).isoformat(),
            "text": FIXTURE_TEXT,
            "normalized_text": FIXTURE_TEXT,
            "language": "en",
            "metadata": {
                "categories_from_gate": ["money", "urgency", "authority"],
                "gate_evidence": {
                    "money": ["$500", "gift card"],
                    "urgency": ["within 24 hours", "final notice"],
                    "authority": ["CRA"],
                },
            },
        },
    )
    if response.get("verdict") not in {"SCAM", "SUSPICIOUS", "SAFE", "UNCERTAIN"}:
        raise RuntimeError("text inference returned an invalid verdict")
    if response.get("source") != "pasted_text":
        raise RuntimeError("text inference returned the wrong input source")
    for flag in response.get("red_flags", []):
        if not isinstance(flag, dict) or flag.get("quote") not in FIXTURE_TEXT:
            raise RuntimeError("text inference returned non-input evidence")
    print("packaged_text_inference=passed")


def check_asr_and_vishing(stream: object, audio_path: Path) -> None:
    samples, duration = read_wav_mono_16khz(audio_path)
    request_id = str(uuid4())
    session_id = str(uuid4())
    acknowledgement = exchange(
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
            "total_samples": len(samples),
            "duration_seconds": duration,
        },
    )
    token = acknowledgement.get("session_token")
    if acknowledgement.get("type") != "audio_session_ack" or not isinstance(token, str):
        raise RuntimeError("ASR session did not return an authorization token")

    for chunk_index, start in enumerate(range(0, len(samples), MAX_FLOATS_PER_CHUNK)):
        chunk = samples[start : start + MAX_FLOATS_PER_CHUNK]
        raw = struct.pack(f"<{len(chunk)}f", *chunk)
        response = exchange(
            stream,
            {
                "schema_version": 1,
                "type": "audio_chunk",
                "request_id": request_id,
                "session_id": session_id,
                "session_token": token,
                "issued_at_unix_ms": int(time.time() * 1_000),
                "chunk_index": chunk_index,
                "sample_rate": 16_000,
                "channel_count": 1,
                "sample_format": "float32_le",
                "decoded_byte_count": len(raw),
                "final_chunk": start + len(chunk) == len(samples),
                "payload": base64.b64encode(raw).decode("ascii"),
            },
        )
        if response.get("type") != "audio_session_ack":
            raise RuntimeError("ASR chunk was not acknowledged")

    transcription = exchange(
        stream,
        {
            "schema_version": 1,
            "type": "audio_session_finish",
            "request_id": request_id,
            "session_id": session_id,
            "session_token": token,
            "issued_at_unix_ms": int(time.time() * 1_000),
        },
    )
    segments = transcription.get("segments")
    diagnostics = transcription.get("diagnostics")
    if transcription.get("type") != "transcription_result" or not segments:
        raise RuntimeError("OpenVINO ASR returned no transcript segments")
    if not isinstance(diagnostics, dict) or diagnostics.get("backend") != "openvino_whisper":
        raise RuntimeError("ASR did not use the bundled OpenVINO Whisper backend")
    print("packaged_openvino_asr=passed")

    vishing = exchange(
        stream,
        {
            "schema_version": 1,
            "type": "vishing_analyze",
            "request_id": str(uuid4()),
            "session_id": session_id,
            "session_token": token,
            "issued_at_unix_ms": int(time.time() * 1_000),
            "segments": segments,
            "language": "en",
            "timestamp_availability": bool(transcription.get("timestamp_availability")),
            "transcript_complete": True,
            "transcript_quality": 0.8,
        },
    )
    if vishing.get("type") != "vishing_analysis_result":
        raise RuntimeError("vishing analysis returned an invalid response")
    gate = vishing.get("gate_result")
    if not isinstance(gate, dict) or gate.get("session_id") != session_id:
        raise RuntimeError("vishing analysis lost its session scope")
    print("packaged_vishing_analysis=passed")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--socket", type=Path, required=True)
    parser.add_argument("--audio", type=Path, required=True)
    args = parser.parse_args()
    with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as client:
        client.settimeout(1_800)
        client.connect(str(args.socket))
        with client.makefile("rwb") as stream:
            check_text(stream)
            check_asr_and_vishing(stream, args.audio)


if __name__ == "__main__":
    main()
