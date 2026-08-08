#!/usr/bin/env python3
"""Analyze one message through the shipped pipeline and print it for a camera.

``scripts/benchmark_model.py`` drives a hardcoded fixture (``benchmark_model.py:23-26``)
with no Stage 1 routing and no knowledge pack, so it demonstrates the runtime rather than
the product. This runs the path the sidecar runs, on one message, and prints it to film.

Production-faithful means three things, each taken from shipped code, not reimplemented:

* Stage 1 is ``stage1_gate``, the committed port of ``HeuristicGate.swift``, and
  escalation is the Swift rule ``fired.count >= 2`` (``HeuristicGate.swift:171``).
  Stage 2 runs only on escalation, as ``InputBroker.swift:176`` requires.
* Stage 2 is built by ``server.create_backend`` itself (``server.py:63-73``), so the
  knowledge pack attaches as the sidecar attaches it, not as
  ``evaluation/run_evaluation.py:55`` omits it.
* The ``InputEvent`` is built by ``evaluation._input_event``, so this and the evaluation
  harness feed the model an identical event.

Two details are load-bearing rather than stylistic:

1. **A warm-up generation runs first and is not measured.** The first generation after a
   load costs roughly 3x the steady state (6735.7 ms against 2206.1 ms, measured), paying
   for a cold pipeline rather than for the message. The sidecar is long-running, so steady
   state is what a user experiences and reporting the cold figure would overstate the cost
   of an analysis threefold. The output names the warm-up as it happens, because the
   backend logs a latency line per generation and an unannounced warm-up puts a number on
   screen that reads as the result. ``--warmups 0`` reports the cold figure instead.
2. **Nothing here opens a socket.** Only ``create_backend`` is imported from ``server``;
   ``InferenceServer`` is never constructed. Zero egress is the product's strongest
   provable claim and this does not weaken it.

Windows-only in practice: the sidecar's own socket needs ``AF_UNIX``, which CPython does
not expose on Windows. Nothing on macOS reads this file.
"""

from __future__ import annotations

import argparse
import json
import logging
import sys
import textwrap
import time
from pathlib import Path
from typing import Any

REPO_ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(REPO_ROOT / "inference" / "src"))

from scam_triage_inference.backend import OpenVINOModelBackend  # noqa: E402
from scam_triage_inference.configuration import BackendKind, InferenceConfiguration  # noqa: E402
from scam_triage_inference.evaluation import (  # noqa: E402
    EvaluationExample,
    ExampleProvenance,
    SourceType,
    Stage1Prediction,
    _input_event,
)
from scam_triage_inference.models import Verdict  # noqa: E402
from scam_triage_inference.server import create_backend  # noqa: E402
from scam_triage_inference.stage1_gate import DeterministicHeuristicGate  # noqa: E402

CORPUS_PATH = REPO_ROOT / "evaluation" / "corpus.jsonl"
RULE = "=" * 78
WIDTH = 74


def parse_args() -> argparse.Namespace:
    environment = InferenceConfiguration.from_environment()
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    source = parser.add_mutually_exclusive_group(required=True)
    source.add_argument("--row", help="an id from evaluation/corpus.jsonl")
    source.add_argument("--text-file", type=Path, help="a UTF-8 file holding one message")
    parser.add_argument("--language", default="auto", help="language tag for --text-file")
    parser.add_argument("--model-path", type=Path, default=environment.model_path)
    parser.add_argument("--device", default=environment.device)
    parser.add_argument("--cache-dir", type=Path, default=environment.cache_dir)
    parser.add_argument(
        "--warmups",
        type=int,
        default=1,
        help="unmeasured generations before the measured one (0 reports a cold generation)",
    )
    args = parser.parse_args()
    if args.warmups < 0:
        parser.error("--warmups must not be negative")
    return args


def load_corpus_row(row_id: str) -> EvaluationExample:
    """Return the corpus row with this id, or exit naming the file that lacks it."""
    with CORPUS_PATH.open(encoding="utf-8") as handle:
        for line in handle:
            if line.strip() and json.loads(line).get("id") == row_id:
                return EvaluationExample.model_validate_json(line)
    raise SystemExit(f"no row with id {row_id!r} in {CORPUS_PATH}")


def load_text_file(path: Path, language: str) -> EvaluationExample:
    """Wrap a plain text file as an example so both inputs share one code path.

    ``_input_event`` reads only ``text``, ``language`` and ``source_type``. The
    remaining fields are required by the evaluation schema and are inert carriers
    here; nothing downstream reads them and this script never prints them. The
    schema is strict (``EvaluationExample.model_config``), so the enum fields need
    real members rather than their string values.
    """
    text = path.read_text(encoding="utf-8").strip()
    if not text:
        raise SystemExit(f"{path} is empty")
    return EvaluationExample(
        id="demo-input",
        text=text,
        language=language,
        expected_verdict=Verdict.UNCERTAIN,
        expected_scam_type="not scored",
        source_type=SourceType.PASTED_TEXT,
        synthetic_or_reconstructed=ExampleProvenance.SYNTHETIC,
        notes="Supplied on the command line; this run scores nothing.",
    )


def run_gate(example: EvaluationExample) -> tuple[Stage1Prediction, float]:
    """Run Stage 1 and shape it the way the evaluation runner shapes it."""
    started = time.perf_counter()
    result = DeterministicHeuristicGate().evaluate(example.text)
    latency_ms = (time.perf_counter() - started) * 1_000
    payload = result.to_json()
    prediction = Stage1Prediction.model_validate(
        {
            "id": example.id,
            "escalated": payload["escalated"],
            "fired_categories": payload["fired_categories"],
            "category_evidence": {
                category: [item["quote"] for item in evidence]
                for category, evidence in payload["category_evidence"].items()
            },
            "latency_ms": latency_ms,
        }
    )
    return prediction, latency_ms


def print_message(example: EvaluationExample, origin: str) -> None:
    print(RULE)
    print(f"MESSAGE   {origin}   language={example.language}")
    print(RULE)
    for line in textwrap.wrap(example.text, width=WIDTH):
        print(f"  {line}")


def print_stage1(prediction: Stage1Prediction, latency_ms: float) -> None:
    fired = len(prediction.fired_categories)
    routed = "escalates to Stage 2" if prediction.escalated else "stops here, no model runs"
    print()
    print(f"STAGE 1   deterministic gate, no model, {latency_ms:.1f} ms")
    print(f"  {fired} of 5 categories fired, threshold is 2, so it {routed}.")
    for category in prediction.fired_categories:
        for quote in prediction.category_evidence.get(category, []):
            print(f'    {category:<11} "{quote}"')


def print_result(
    backend: OpenVINOModelBackend,
    analysis: Any,
    load_seconds: float,
    knowledge: list[dict[str, object]],
    warmups: int,
) -> None:
    attached = ", ".join(str(entry.get("id", "?")) for entry in knowledge) or "none matched"
    measurement = (
        f"steady state, after {warmups} unmeasured warm-up generation"
        f"{'' if warmups == 1 else 's'}"
        if warmups
        else "a cold first generation, which runs about 3x the steady state"
    )
    print()
    print("RESULT")
    print(f"  model load  {load_seconds:.1f} s, paid once because the sidecar stays running")
    print(f"  knowledge   {len(knowledge)} offline entries attached: {attached}")
    print(f"  verdict     {analysis.verdict.value}")
    print(f"  scam type   {analysis.scam_type}")
    print(f"  confidence  {analysis.confidence}")
    print(f"  next step   {analysis.next_step_id}")
    print(f"  latency     {backend.last_latency_ms:.1f} ms ({measurement})")
    print(
        f"  decoding    attempt {backend.last_generation_attempts}, "
        f"schema valid={backend.last_generation_valid}"
    )
    print()
    print("RED FLAGS the app card shows, quoted by the gate, never written by the model")
    for index, flag in enumerate(analysis.red_flags, start=1):
        print(f'  {index}. "{flag.quote}"')
        print(f"     {flag.reason}")
    print(RULE)


def main() -> None:
    args = parse_args()
    # The backend logs the device it loaded and whether decoding was valid. Without a
    # handler those lines are dropped, which is the unfalsifiable-artifact problem this
    # lane exists to avoid. Same call as server.py:433 and benchmark_model.py:66.
    logging.basicConfig(level=logging.INFO, format="%(levelname)s %(message)s")

    if args.row:
        example = load_corpus_row(args.row)
        origin = f"corpus row {example.id}"
    else:
        example = load_text_file(args.text_file, args.language)
        origin = str(args.text_file)

    print_message(example, origin)
    prediction, gate_ms = run_gate(example)
    print_stage1(prediction, gate_ms)
    if not prediction.escalated:
        print()
        print("  Stage 2 did not run. The message stays on this device and no model saw it.")
        print(RULE)
        return

    configuration = InferenceConfiguration(
        backend=BackendKind.OPENVINO,
        model_path=args.model_path,
        device=args.device,
        cache_dir=args.cache_dir,
    )
    print()
    print(f"STAGE 2   local model on {args.device}, loading now")
    load_started = time.perf_counter()
    backend = create_backend(configuration)
    load_seconds = time.perf_counter() - load_started

    event = _input_event(example, prediction)
    knowledge = backend.knowledge_pack.context_for(event) if backend.knowledge_pack else []
    if args.warmups:
        # Say this before the warm-up runs, not after. The backend logs a latency line
        # per generation, so an unannounced warm-up puts a number on screen that a
        # viewer would read as the result.
        plural = "" if args.warmups == 1 else "s"
        print(f"  discarding {args.warmups} warm-up generation{plural}, measuring the next one")
        for _ in range(args.warmups):
            backend.analyze(event)
    analysis = backend.analyze(event)
    print_result(backend, analysis, load_seconds, knowledge, args.warmups)


if __name__ == "__main__":
    main()
