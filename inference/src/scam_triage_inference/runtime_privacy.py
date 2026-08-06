"""Process-wide privacy controls for optional local inference dependencies."""

from __future__ import annotations

import os


def enforce_local_only_runtime() -> None:
    """Disable dependency telemetry and runtime network/model downloads.

    OpenVINO GenAI can import NNCF, whose telemetry dependency treats CI as an
    explicit opt-out. The other variables cover optional Hugging Face and
    Transformers helpers that may be present with the local OpenVINO runtime.
    These settings affect only the inference sidecar process.
    """

    os.environ.update(
        {
            "CI": "true",
            "DISABLE_TELEMETRY": "1",
            "DO_NOT_TRACK": "1",
            "HF_HUB_DISABLE_TELEMETRY": "1",
            "HF_HUB_OFFLINE": "1",
            "NNCF_CI": "1",
            "TRANSFORMERS_OFFLINE": "1",
        }
    )
