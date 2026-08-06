"""Offline inference sidecar for Scam Triage."""

from .backend import FakeModelBackend, OpenVINOModelBackend
from .models import InputEvent, ScamAnalysisResult
from .runtime_privacy import enforce_local_only_runtime

enforce_local_only_runtime()

__all__ = [
    "FakeModelBackend",
    "InputEvent",
    "OpenVINOModelBackend",
    "ScamAnalysisResult",
]
