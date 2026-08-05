"""Small in-memory PCM WAV reader for the local ASR command-line tools."""

from __future__ import annotations

import math
import struct
import wave
from pathlib import Path


def read_wav_mono_16khz(path: Path) -> tuple[list[float], float]:
    with wave.open(str(path), "rb") as source:
        channels = source.getnchannels()
        sample_width = source.getsampwidth()
        source_rate = source.getframerate()
        frame_count = source.getnframes()
        if channels <= 0 or source_rate <= 0 or frame_count <= 0:
            raise ValueError("audio is empty")
        if sample_width not in (1, 2, 3, 4):
            raise ValueError("unsupported PCM sample width")
        raw = source.readframes(frame_count)

    values = _decode_integer_pcm(raw, sample_width)
    mono = [
        sum(values[index : index + channels]) / channels
        for index in range(0, len(values), channels)
    ]
    if source_rate == 16_000:
        return mono, len(mono) / 16_000

    output_count = max(1, math.floor(len(mono) * 16_000 / source_rate))
    resampled: list[float] = []
    for output_index in range(output_count):
        position = output_index * source_rate / 16_000
        lower = min(int(position), len(mono) - 1)
        upper = min(lower + 1, len(mono) - 1)
        fraction = position - lower
        resampled.append(mono[lower] * (1 - fraction) + mono[upper] * fraction)
    return resampled, len(resampled) / 16_000


def _decode_integer_pcm(data: bytes, width: int) -> list[float]:
    if width == 1:
        return [(value - 128) / 128 for value in data]
    if width == 2:
        return [value[0] / 32_768 for value in struct.iter_unpack("<h", data)]
    if width == 4:
        return [value[0] / 2_147_483_648 for value in struct.iter_unpack("<i", data)]

    decoded: list[float] = []
    for index in range(0, len(data), 3):
        value = int.from_bytes(data[index : index + 3], "little", signed=True)
        decoded.append(value / 8_388_608)
    return decoded
