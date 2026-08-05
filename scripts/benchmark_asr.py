#!/usr/bin/env python3
"""Benchmark fully local OpenVINO Whisper without retaining a transcript."""

from __future__ import annotations

import argparse
import sys
import threading
import time
from pathlib import Path

REPOSITORY_ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(REPOSITORY_ROOT / "inference" / "src"))

from asr_audio import read_wav_mono_16khz  # noqa: E402

from scam_triage_inference.asr import OpenVINOWhisperBackend  # noqa: E402
from scam_triage_inference.configuration import DEFAULT_ASR_MODEL_PATH  # noqa: E402


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--model", type=Path, default=DEFAULT_ASR_MODEL_PATH)
    parser.add_argument("--audio", type=Path, required=True)
    args = parser.parse_args()

    samples, audio_seconds = read_wav_mono_16khz(args.audio)
    backend = OpenVINOWhisperBackend(args.model)
    failure_or_uncertainty = "none"
    timestamp_availability = False
    detected_language: str | None = None
    load_started = time.perf_counter()
    try:
        backend.load()
        load_seconds = time.perf_counter() - load_started
        transcription_started = time.perf_counter()
        result = backend.transcribe(
            samples,
            sample_rate=16_000,
            cancellation_event=threading.Event(),
        )
        transcription_seconds = time.perf_counter() - transcription_started
        timestamp_availability = result.timestamp_availability
        detected_language = result.detected_language
        if not result.segments:
            failure_or_uncertainty = "empty_transcription"
        elif not result.timestamp_availability:
            failure_or_uncertainty = "timestamps_unavailable"
    except (ImportError, OSError, RuntimeError, ValueError) as error:
        load_seconds = backend.model_load_seconds or (time.perf_counter() - load_started)
        transcription_seconds = 0.0
        failure_or_uncertainty = f"failure:{type(error).__name__}"

    real_time_factor = transcription_seconds / audio_seconds if audio_seconds else float("inf")
    print(f"model_load_seconds={load_seconds:.3f}")
    print(f"source_audio_seconds={audio_seconds:.3f}")
    print(f"transcription_seconds={transcription_seconds:.3f}")
    print(f"real_time_factor={real_time_factor:.3f}")
    print(f"timestamp_availability={str(timestamp_availability).lower()}")
    print(f"detected_language={detected_language or 'unavailable'}")
    print(f"failure_or_uncertainty={failure_or_uncertainty}")


if __name__ == "__main__":
    main()
