#!/usr/bin/env python3
"""Run the offline Phase 12 quantitative evaluation and export both report formats."""

from __future__ import annotations

import argparse
from pathlib import Path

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
    parser.add_argument("--stage1-runner", type=Path, required=True)
    parser.add_argument("--backend", choices=("fake", "openvino"), default="openvino")
    parser.add_argument("--model-path", type=Path, default=DEFAULT_MODEL_PATH)
    parser.add_argument("--output-dir", type=Path, required=True)
    return parser.parse_args()


def main() -> None:
    args = parse_args()
    examples = load_jsonl(args.dataset)
    stage1 = run_stage1(args.stage1_runner, args.dataset, examples)
    backend = (
        OpenVINOModelBackend(args.model_path)
        if args.backend == "openvino"
        else FakeModelBackend()
    )
    final = evaluate_final_model(examples, stage1, backend)
    report = build_report(
        examples=examples,
        stage1=stage1,
        final=final,
        screen_benchmarks=run_screen_benchmarks(args.stage1_runner),
        backend_name=args.backend,
        dataset_path=args.dataset,
    )
    json_path, markdown_path = write_reports(report, args.output_dir)
    failed = len(report["failed_examples"])
    print(f"examples={len(examples)}")
    print(f"failed_examples={failed}")
    print(f"json_report={json_path}")
    print(f"markdown_report={markdown_path}")


if __name__ == "__main__":
    main()
