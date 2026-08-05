from __future__ import annotations

import os
from dataclasses import dataclass
from enum import StrEnum
from pathlib import Path

DEFAULT_MAX_INPUT_TOKENS = 2_048
DEFAULT_MAX_OUTPUT_TOKENS = 384
DEFAULT_MODEL_PATH = (
    Path(__file__).resolve().parents[3]
    / "models"
    / "Qwen2.5-1.5B-Instruct-fp16-ov"
)


class BackendKind(StrEnum):
    FAKE = "fake"
    OPENVINO = "openvino"


@dataclass(frozen=True, slots=True)
class InferenceConfiguration:
    backend: BackendKind = BackendKind.FAKE
    model_path: Path = DEFAULT_MODEL_PATH
    max_input_tokens: int = DEFAULT_MAX_INPUT_TOKENS
    max_output_tokens: int = DEFAULT_MAX_OUTPUT_TOKENS

    def __post_init__(self) -> None:
        if self.max_input_tokens <= 0:
            raise ValueError("max_input_tokens must be positive")
        if self.max_output_tokens <= 0:
            raise ValueError("max_output_tokens must be positive")

    @classmethod
    def from_environment(cls) -> InferenceConfiguration:
        return cls(
            backend=BackendKind(os.environ.get("SCAM_TRIAGE_MODEL_BACKEND", "fake")),
            model_path=Path(
                os.environ.get("SCAM_TRIAGE_MODEL_PATH", str(DEFAULT_MODEL_PATH))
            ).expanduser(),
            max_input_tokens=int(
                os.environ.get("SCAM_TRIAGE_MAX_INPUT_TOKENS", DEFAULT_MAX_INPUT_TOKENS)
            ),
            max_output_tokens=int(
                os.environ.get("SCAM_TRIAGE_MAX_OUTPUT_TOKENS", DEFAULT_MAX_OUTPUT_TOKENS)
            ),
        )
