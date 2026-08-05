"""Offline inference sidecar for Scam Triage."""

from .backend import FakeModelBackend, OpenVINOModelBackend
from .models import InputEvent, ScamAnalysisResult

__all__ = [
    "FakeModelBackend",
    "InputEvent",
    "OpenVINOModelBackend",
    "ScamAnalysisResult",
]
