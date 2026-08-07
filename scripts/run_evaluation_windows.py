#!/usr/bin/env python3
"""Run the committed evaluation harness with an OpenVINO device selected.

``evaluation/run_evaluation.py:54-58`` constructs ``OpenVINOModelBackend(model_path)``
and takes the device default, so ``--backend openvino`` always lands on CPU and
there is no flag for the Intel iGPU. That file is Harry's, so rather than add a
flag to it this entry point binds the ``device`` and ``cache_dir`` arguments the
backend already accepts (``backend.py:331-332``, added with the device
configuration commit and pinned by ``inference/tests/test_device_configuration.py``)
and then calls the harness's own ``main()``, unchanged.

Both values come from ``SCAM_TRIAGE_OV_DEVICE`` and ``SCAM_TRIAGE_OV_CACHE_DIR``
through ``InferenceConfiguration.from_environment``, the same variables the
sidecar reads. No new configuration surface is invented here.

Only the name ``run_evaluation.OpenVINOModelBackend`` is rebound, and only inside
that module. ``evaluation.py`` holds its own reference to the real class and uses
it for ``isinstance`` (``evaluation.py:607-612``), which is why the rebinding is
scoped this way instead of being applied to the backend module.

Everything else is the harness: argument parsing, metrics, report writing.
Arguments are forwarded verbatim, so use it exactly like ``run_evaluation.py``.
"""

from __future__ import annotations

import functools
import logging
import sys
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(REPO_ROOT / "inference" / "src"))
sys.path.insert(0, str(REPO_ROOT / "evaluation"))

import run_evaluation  # noqa: E402
from scam_triage_inference.backend import OpenVINOModelBackend  # noqa: E402
from scam_triage_inference.configuration import InferenceConfiguration  # noqa: E402


def main() -> None:
    # run_evaluation.py configures no handler, so the backend's "OpenVINO model
    # loaded device=..." and per-row "attempts=N valid=..." lines are dropped and
    # a run leaves no logged record of which device served it. This is the same
    # basicConfig call server.py:433 and benchmark_model.py:66 make.
    logging.basicConfig(level=logging.INFO, format="%(levelname)s %(message)s")
    configuration = InferenceConfiguration.from_environment()
    logging.getLogger(__name__).info(
        "evaluation harness bound to device=%s cache_dir=%s",
        configuration.device,
        configuration.cache_dir if configuration.cache_dir else "none",
    )
    run_evaluation.OpenVINOModelBackend = functools.partial(
        OpenVINOModelBackend,
        device=configuration.device,
        cache_dir=configuration.cache_dir,
    )
    run_evaluation.main()


if __name__ == "__main__":
    main()
