#!/usr/bin/env python3
"""Run one fully local OpenVINO Whisper smoke transcription of a PCM WAV file."""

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

    samples, _ = read_wav_mono_16khz(args.audio)
    backend = OpenVINOWhisperBackend(args.model)
    load_started = time.perf_counter()
    backend.load()
    load_seconds = time.perf_counter() - load_started
    transcription_started = time.perf_counter()
    result = backend.transcribe(
        samples,
        sample_rate=16_000,
        cancellation_event=threading.Event(),
    )
    transcription_seconds = time.perf_counter() - transcription_started
    preview = " ".join(segment.text for segment in result.segments)[:120]
    escaped_preview = preview.encode("unicode_escape").decode("ascii")

    print(f"model_path={args.model.resolve()}")
    print(f"model_load_seconds={load_seconds:.3f}")
    print(f"transcription_seconds={transcription_seconds:.3f}")
    print(f"detected_language={result.detected_language or 'unavailable'}")
    print(f"timestamp_availability={str(result.timestamp_availability).lower()}")
    print(f"transcript_preview={escaped_preview}")


if __name__ == "__main__":
    main()
