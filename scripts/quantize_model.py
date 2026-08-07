#!/usr/bin/env python3
"""Compress the local OpenVINO text model to INT4 weights, entirely offline.

Stage 2 runs a 1.5B model on CPU. At fp16 the weights are ~3 GB, and decode is
memory-bandwidth bound, so weight compression is the single largest latency win
available without changing the model. Nothing is downloaded: this reads the
already-converted IR in place and writes a sibling directory.

    scripts/quantize_model.py                     # fp16 dir -> int4 dir
    scripts/quantize_model.py --mode int8_asym
"""

from __future__ import annotations

import argparse
import shutil
import time
from pathlib import Path

REPOSITORY_ROOT = Path(__file__).resolve().parents[1]
DEFAULT_SOURCE = REPOSITORY_ROOT / "models" / "Qwen2.5-1.5B-Instruct-fp16-ov"
DEFAULT_TARGET = REPOSITORY_ROOT / "models" / "Qwen2.5-1.5B-Instruct-int4-ov"

# Everything the OpenVINO GenAI pipeline needs beside the recompressed weights.
SUPPORTING_FILES = (
    "openvino_tokenizer.xml",
    "openvino_tokenizer.bin",
    "openvino_detokenizer.xml",
    "openvino_detokenizer.bin",
    "config.json",
    "generation_config.json",
    "tokenizer_config.json",
    "tokenizer.json",
    "special_tokens_map.json",
    "added_tokens.json",
    "vocab.json",
    "merges.txt",
)


def parse_arguments() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source", type=Path, default=DEFAULT_SOURCE)
    parser.add_argument("--target", type=Path, default=DEFAULT_TARGET)
    parser.add_argument(
        "--mode",
        choices=("int4_sym", "int4_asym", "int8_sym", "int8_asym"),
        default="int4_sym",
    )
    parser.add_argument("--group-size", type=int, default=128)
    parser.add_argument(
        "--ratio",
        type=float,
        default=1.0,
        help="Share of layers compressed to the target precision; the rest stay int8.",
    )
    return parser.parse_args()


def main() -> None:
    arguments = parse_arguments()
    import nncf
    import openvino as ov

    source_model = arguments.source / "openvino_model.xml"
    if not source_model.is_file():
        raise SystemExit(f"no OpenVINO model at {source_model}")

    arguments.target.mkdir(parents=True, exist_ok=True)

    print(f"reading {source_model}", flush=True)
    core = ov.Core()
    model = core.read_model(source_model)

    started = time.perf_counter()
    compressed = nncf.compress_weights(
        model,
        mode=nncf.CompressWeightsMode(arguments.mode),
        group_size=arguments.group_size,
        ratio=arguments.ratio,
    )
    print(f"compressed in {time.perf_counter() - started:.1f}s", flush=True)

    ov.save_model(compressed, arguments.target / "openvino_model.xml")

    for name in SUPPORTING_FILES:
        candidate = arguments.source / name
        if candidate.is_file():
            shutil.copy2(candidate, arguments.target / name)

    before = (arguments.source / "openvino_model.bin").stat().st_size
    after = (arguments.target / "openvino_model.bin").stat().st_size
    print(
        f"weights {before / 1e9:.2f} GB -> {after / 1e9:.2f} GB "
        f"({before / after:.1f}x smaller) at {arguments.target}",
        flush=True,
    )


if __name__ == "__main__":
    main()
