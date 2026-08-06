#!/usr/bin/env python3
"""Generate the self-authored Phase 12E WAV fixtures with local macOS voices."""

from __future__ import annotations

import json
import random
import subprocess
import tempfile
import wave
from array import array
from pathlib import Path

ROOT = Path(__file__).resolve().parent
CORPUS = ROOT / "audio-corpus.jsonl"
SAMPLE_RATE = 16_000
SECONDARY_OVERLAP_TEXT = (
    "I cannot hear you clearly. Please repeat that information from the beginning."
)


def main() -> None:
    output_directory = ROOT / "audio"
    output_directory.mkdir(parents=True, exist_ok=True)
    rows = [json.loads(line) for line in CORPUS.read_text(encoding="utf-8").splitlines() if line]
    with tempfile.TemporaryDirectory(prefix="ScamTriageAudioFixtures.") as temporary:
        temporary_directory = Path(temporary)
        for index, row in enumerate(rows):
            generated = _render_voice(
                row["reference_transcript"],
                temporary_directory / f"voice-{index}",
                voice="Samantha",
            )
            samples = _read_wave(generated)
            quality = row["audio_quality"]
            if quality == "background_noise":
                samples = _add_noise(samples, seed=12_000 + index)
            elif quality == "low_volume":
                samples = [_clamp(sample * 0.015) for sample in samples]
            elif quality == "truncated_phrase":
                samples = samples[: max(1, int(len(samples) * 0.58))]
            elif quality == "long_silence":
                silence = [0] * (4 * SAMPLE_RATE)
                samples = [*silence, *samples, *silence]
            elif quality == "overlapping_speech":
                secondary = _read_wave(
                    _render_voice(
                        SECONDARY_OVERLAP_TEXT,
                        temporary_directory / f"overlap-{index}",
                        voice="Alex",
                    )
                )
                samples = _mix(samples, secondary, offset_samples=SAMPLE_RATE // 2)
            destination = ROOT / row["audio_fixture"]
            _write_wave(destination, samples)


def _render_voice(text: str, stem: Path, *, voice: str) -> Path:
    aiff_path = stem.with_suffix(".aiff")
    wav_path = stem.with_suffix(".wav")
    subprocess.run(
        ["/usr/bin/say", "-v", voice, "-r", "190", "-o", str(aiff_path), text],
        check=True,
        capture_output=True,
    )
    subprocess.run(
        [
            "/usr/bin/afconvert",
            "-f",
            "WAVE",
            "-d",
            f"LEI16@{SAMPLE_RATE}",
            "-c",
            "1",
            str(aiff_path),
            str(wav_path),
        ],
        check=True,
        capture_output=True,
    )
    return wav_path


def _read_wave(path: Path) -> list[int]:
    with wave.open(str(path), "rb") as source:
        if (
            source.getnchannels() != 1
            or source.getframerate() != SAMPLE_RATE
            or source.getsampwidth() != 2
        ):
            raise ValueError("generated fixture has an unexpected PCM format")
        raw = source.readframes(source.getnframes())
    samples = array("h")
    samples.frombytes(raw)
    return list(samples)


def _write_wave(path: Path, samples: list[int]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    values = array("h", samples)
    with wave.open(str(path), "wb") as destination:
        destination.setnchannels(1)
        destination.setsampwidth(2)
        destination.setframerate(SAMPLE_RATE)
        destination.writeframes(values.tobytes())


def _add_noise(samples: list[int], *, seed: int) -> list[int]:
    generator = random.Random(seed)
    return [
        _clamp(sample + generator.randint(-2_500, 2_500))
        for sample in samples
    ]


def _mix(primary: list[int], secondary: list[int], *, offset_samples: int) -> list[int]:
    length = max(len(primary), offset_samples + len(secondary))
    output = [0] * length
    for index, sample in enumerate(primary):
        output[index] = sample
    for index, sample in enumerate(secondary, start=offset_samples):
        output[index] = _clamp(output[index] * 0.7 + sample * 0.7)
    return output


def _clamp(value: float) -> int:
    return max(-32_768, min(32_767, round(value)))


if __name__ == "__main__":
    main()
