#!/usr/bin/env python3
"""Stage 1 runner for ``evaluation/run_evaluation.py --stage1-runner`` on Windows.

The harness shells out to a runner executable twice (``evaluation.py:137-170``):

* ``<runner> stage1 <dataset.jsonl>`` must print one JSON object per dataset row,
  in dataset order, with exactly the keys ``id``, ``escalated``,
  ``fired_categories``, ``category_evidence`` and ``latency_ms``.
* ``<runner> screen`` must print one JSON object.

On macOS that executable is ``evaluation/ProductionEvaluationRunner.swift``
compiled against the app sources. There is no Swift toolchain on Windows, so
this file serves the same contract from ``scam_triage_inference.stage1_gate``,
the committed Python port of ``HeuristicGate.swift``. Nothing in the harness is
modified; it is invoked exactly as written, which is the point.

Two details are load-bearing rather than stylistic:

1. **ASCII-escaped JSON.** ``run_stage1`` captures stdout with ``text=True``,
   which decodes using the process locale encoding (cp1252 on this machine),
   and the corpus quotes carry Arabic, Chinese and Punjabi text. Default
   ``ensure_ascii`` keeps stdout pure ASCII so the decode cannot corrupt a quote.
2. **``screen`` reports that it measured nothing.** Its macOS counterpart drives
   ``ChangedRegionDetector`` and ``InputBroker``, which exist only in Swift and
   were not ported. Carrying numbers over from a previous run would be exactly
   the failure this lane exists to prevent. No key may end in ``_rate``:
   ``render_markdown`` (``evaluation.py:364-366``) sends those through
   ``float()``.
"""

from __future__ import annotations

import json
import sys
import time
from pathlib import Path
from typing import Any

REPO_ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(REPO_ROOT / "inference" / "src"))

from scam_triage_inference.stage1_gate import DeterministicHeuristicGate  # noqa: E402

USAGE = "Usage: windows_stage1_runner.py stage1 <dataset.jsonl> | screen"


def _emit(payload: dict[str, Any]) -> None:
    sys.stdout.write(json.dumps(payload, sort_keys=True) + "\n")


def run_stage1(dataset_path: Path) -> None:
    gate = DeterministicHeuristicGate()
    with dataset_path.open(encoding="utf-8") as handle:
        for line in handle:
            if not line.strip():
                continue
            row = json.loads(line)
            started = time.perf_counter()
            result = gate.evaluate(row["text"])
            latency_ms = (time.perf_counter() - started) * 1_000
            _emit(
                {
                    "id": row["id"],
                    "escalated": result.escalated,
                    "fired_categories": [
                        category.value for category in result.fired_categories
                    ],
                    "category_evidence": {
                        category.value: [item.quote for item in evidence]
                        for category, evidence in result.category_evidence.items()
                    },
                    "latency_ms": latency_ms,
                }
            )


def run_screen() -> None:
    _emit(
        {
            "workload": "not_measured_on_windows",
            "note": (
                "The screen-processing benchmark drives ChangedRegionDetector and "
                "InputBroker, which exist only in Swift and were not ported to "
                "Python. This runner reports no screen numbers rather than "
                "reusing figures from a different run on different hardware."
            ),
        }
    )


def main(argv: list[str]) -> int:
    if len(argv) == 3 and argv[1] == "stage1":
        run_stage1(Path(argv[2]))
        return 0
    if len(argv) == 2 and argv[1] == "screen":
        run_screen()
        return 0
    print(USAGE, file=sys.stderr)
    return 2


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))
