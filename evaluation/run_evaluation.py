#!/usr/bin/env python3
"""Run the offline Phase 12 quantitative evaluation and export both report formats."""

from __future__ import annotations

import argparse
from pathlib import Path

from scam_triage_inference.asr import OpenVINOWhisperBackend
from scam_triage_inference.audio_evaluation import (
    build_audio_evaluation,
    build_audio_result_section,
    evaluate_audio_examples,
)
from scam_triage_inference.backend import FakeModelBackend, OpenVINOModelBackend
from scam_triage_inference.configuration import DEFAULT_MODEL_PATH
from scam_triage_inference.evaluation import (
    build_report,
    evaluate_final_model,
    load_jsonl,
    run_screen_benchmarks,
    run_stage1,
    write_reports,
)


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--dataset", type=Path, required=True)
    parser.add_argument("--audio-dataset", type=Path, required=True)
    parser.add_argument("--stage1-runner", type=Path, required=True)
    parser.add_argument("--backend", choices=("fake", "openvino"), default="fake")
    parser.add_argument("--model-path", type=Path, default=DEFAULT_MODEL_PATH)
    parser.add_argument("--real-asr-model-path", type=Path)
    parser.add_argument("--real-asr-limit", type=int, default=3)
    parser.add_argument("--output-dir", type=Path, required=True)
    return parser.parse_args()


def main() -> None:
    args = parse_args()
    examples = load_jsonl(args.dataset)
    audio_examples = load_jsonl(args.audio_dataset)
    if any(example.source_type.value in {"audio_file", "microphone"} for example in examples):
        raise ValueError("the Phase 12 text dataset must not contain audio rows")
    if any(
        example.source_type.value not in {"audio_file", "microphone"}
        for example in audio_examples
    ):
        raise ValueError("the Phase 12E audio dataset must contain only audio rows")
    if args.real_asr_limit <= 0:
        raise ValueError("--real-asr-limit must be positive")
    stage1 = run_stage1(args.stage1_runner, args.dataset, examples)
    backend = (
        OpenVINOModelBackend(args.model_path)
        if args.backend == "openvino"
        else FakeModelBackend()
    )
    final = evaluate_final_model(examples, stage1, backend)
    deterministic_audio_predictions = evaluate_audio_examples(
        audio_examples,
        dataset_path=args.audio_dataset,
        asr_backend=None,
    )
    deterministic_audio = build_audio_result_section(
        audio_examples,
        deterministic_audio_predictions,
        result_kind="deterministic_fixture",
    )
    real_audio = None
    if args.real_asr_model_path is not None:
        real_examples = audio_examples[: args.real_asr_limit]
        real_predictions = evaluate_audio_examples(
            real_examples,
            dataset_path=args.audio_dataset,
            asr_backend=OpenVINOWhisperBackend(args.real_asr_model_path),
        )
        real_audio = build_audio_result_section(
            real_examples,
            real_predictions,
            result_kind="real_openvino",
        )
    report = build_report(
        examples=examples,
        stage1=stage1,
        final=final,
        screen_benchmarks=run_screen_benchmarks(args.stage1_runner),
        backend_name=args.backend,
        dataset_path=args.dataset,
        audio_evaluation=build_audio_evaluation(deterministic_audio, real_audio),
    )
    json_path, markdown_path = write_reports(report, args.output_dir)
    failed = len(report["failed_examples"])
    print(f"examples={len(examples)}")
    print(f"failed_examples={failed}")
    print(f"json_report={json_path}")
    print(f"markdown_report={markdown_path}")


if __name__ == "__main__":
    main()
