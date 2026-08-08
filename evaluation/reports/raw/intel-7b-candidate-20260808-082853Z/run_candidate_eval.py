#!/usr/bin/env python3
"""Run the committed evaluation harness against a candidate model, off-tree.

Identical in construction to the committed ``scripts/run_evaluation_windows.py``:
it binds the ``device`` and ``cache_dir`` arguments that ``OpenVINOModelBackend``
already accepts and then calls the harness's own ``main()`` unchanged. The only
addition is ``knowledge_path``, which the same constructor already accepts and
which ``server.py:66-73`` passes in production but ``run_evaluation.py:55`` does
not. That divergence is the subject of ``error-analysis.md`` section 9.

This file lives off-tree deliberately. It is a measurement instrument for a
candidate model, not product code, and it must not become a second supported
entry point in Harry's tree.

Environment:
  SCAM_TRIAGE_OV_DEVICE, SCAM_TRIAGE_OV_CACHE_DIR   as the sidecar reads them
  SCAM_TRIAGE_EVAL_KNOWLEDGE=1                      send the production knowledge pack

Arguments are forwarded verbatim to ``run_evaluation.py``.
"""

from __future__ import annotations

import functools
import logging
import os
import sys
from pathlib import Path

REPO_ROOT = Path(r"C:\Projects\scamtriage")
sys.path.insert(0, str(REPO_ROOT / "inference" / "src"))
sys.path.insert(0, str(REPO_ROOT / "evaluation"))

import run_evaluation  # noqa: E402
from scam_triage_inference.backend import OpenVINOModelBackend  # noqa: E402
from scam_triage_inference.configuration import InferenceConfiguration  # noqa: E402

KNOWLEDGE_PATH = REPO_ROOT / "inference" / "src" / "scam_triage" / "knowledge"


def main() -> None:
    logging.basicConfig(level=logging.INFO, format="%(levelname)s %(message)s")
    configuration = InferenceConfiguration.from_environment()
    use_knowledge = os.environ.get("SCAM_TRIAGE_EVAL_KNOWLEDGE") == "1"
    knowledge_path = KNOWLEDGE_PATH if use_knowledge else None
    if use_knowledge and not KNOWLEDGE_PATH.is_dir():
        raise SystemExit(f"knowledge pack not found at {KNOWLEDGE_PATH}")
    logging.getLogger(__name__).info(
        "evaluation harness bound to device=%s cache_dir=%s knowledge=%s",
        configuration.device,
        configuration.cache_dir if configuration.cache_dir else "none",
        knowledge_path if knowledge_path else "off",
    )
    run_evaluation.OpenVINOModelBackend = functools.partial(
        OpenVINOModelBackend,
        device=configuration.device,
        cache_dir=configuration.cache_dir,
        knowledge_path=knowledge_path,
    )
    run_evaluation.main()


if __name__ == "__main__":
    main()
