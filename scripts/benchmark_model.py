#!/usr/bin/env python3
"""Benchmark the configured local OpenVINO model with a fixed non-user fixture."""

from __future__ import annotations

import argparse
import logging
import statistics
import time
from datetime import UTC, datetime
from pathlib import Path
from uuid import uuid4

from scam_triage_inference.backend import OpenVINOModelBackend
from scam_triage_inference.configuration import (
    DEFAULT_MAX_INPUT_TOKENS,
    DEFAULT_MAX_OUTPUT_TOKENS,
    DEFAULT_MODEL_PATH,
    InferenceConfiguration,
)
from scam_triage_inference.models import InputEvent, InputMetadata, InputSource

BENCHMARK_TEXT = (
    "CRA final notice: pay a $500 fee by gift card within 24 hours or your account "
    "will be suspended."
)


def parse_args() -> argparse.Namespace:
    environment = InferenceConfiguration.from_environment()
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--model-path", type=Path, default=DEFAULT_MODEL_PATH)
    parser.add_argument("--iterations", type=int, default=3)
    parser.add_argument("--max-input-tokens", type=int, default=DEFAULT_MAX_INPUT_TOKENS)
    parser.add_argument("--max-output-tokens", type=int, default=DEFAULT_MAX_OUTPUT_TOKENS)
    parser.add_argument("--device", default=environment.device)
    parser.add_argument("--cache-dir", type=Path, default=environment.cache_dir)
    args = parser.parse_args()
    if args.iterations <= 0:
        parser.error("--iterations must be positive")
    return args


def benchmark_event() -> InputEvent:
    return InputEvent(
        request_id=uuid4(),
        source=InputSource.PASTED_TEXT,
        captured_at=datetime.now(UTC),
        text=BENCHMARK_TEXT,
        normalized_text=BENCHMARK_TEXT,
        metadata=InputMetadata(
            categories_from_gate=["money", "urgency", "authority"],
            gate_evidence={
                "money": ["$500", "gift card"],
                "urgency": ["within 24 hours"],
                "authority": ["CRA"],
            },
        ),
    )


def main() -> None:
    args = parse_args()
    # Without a handler the backend's "OpenVINO model loaded device=..." INFO
    # line is dropped, so a run leaves no logged record of the device it used.
    logging.basicConfig(level=logging.INFO, format="%(levelname)s %(message)s")
    load_started = time.perf_counter()
    backend = OpenVINOModelBackend(
        args.model_path,
        max_input_tokens=args.max_input_tokens,
        max_output_tokens=args.max_output_tokens,
        device=args.device,
        cache_dir=args.cache_dir,
    )
    load_seconds = time.perf_counter() - load_started

    latencies: list[float] = []
    verdicts: list[str] = []
    for _ in range(args.iterations):
        result = backend.analyze(benchmark_event())
        assert backend.last_latency_ms is not None
        latencies.append(backend.last_latency_ms)
        verdicts.append(result.verdict.value)

    print(f"model_path={args.model_path}")
    print(f"device={args.device}")
    print(f"cache_dir={args.cache_dir if args.cache_dir is not None else 'none'}")
    print(f"load_seconds={load_seconds:.3f}")
    print(f"iterations={args.iterations}")
    print(f"latency_ms_min={min(latencies):.1f}")
    print(f"latency_ms_median={statistics.median(latencies):.1f}")
    print(f"latency_ms_mean={statistics.fmean(latencies):.1f}")
    print(f"verdicts={','.join(verdicts)}")


if __name__ == "__main__":
    main()
