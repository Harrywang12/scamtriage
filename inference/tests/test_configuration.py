from pathlib import Path

import pytest

from scam_triage_inference.asr import FakeASRBackend
from scam_triage_inference.backend import FakeModelBackend
from scam_triage_inference.configuration import (
    DEFAULT_ASR_MODEL_PATH,
    DEFAULT_MODEL_PATH,
    ASRBackendKind,
    BackendKind,
    InferenceConfiguration,
)
from scam_triage_inference.server import create_asr_backend, create_backend


def test_configuration_defaults_to_fake_and_official_preconverted_model(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    for name in (
        "SCAM_TRIAGE_MODEL_BACKEND",
        "SCAM_TRIAGE_MODEL_PATH",
        "SCAM_TRIAGE_MAX_INPUT_TOKENS",
        "SCAM_TRIAGE_MAX_OUTPUT_TOKENS",
        "SCAM_TRIAGE_ASR_BACKEND",
        "SCAM_TRIAGE_ASR_MODEL_PATH",
    ):
        monkeypatch.delenv(name, raising=False)

    configuration = InferenceConfiguration.from_environment()

    assert configuration.backend is BackendKind.FAKE
    assert configuration.model_path == DEFAULT_MODEL_PATH
    assert configuration.model_path.name == "Qwen2.5-1.5B-Instruct-fp16-ov"
    assert isinstance(create_backend(configuration), FakeModelBackend)
    assert configuration.asr_backend is ASRBackendKind.FAKE
    assert configuration.asr_model_path == DEFAULT_ASR_MODEL_PATH
    assert configuration.asr_model_path.name == "whisper-base-fp16-ov"
    assert isinstance(create_asr_backend(configuration), FakeASRBackend)


def test_configuration_reads_real_backend_and_model_path(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    monkeypatch.setenv("SCAM_TRIAGE_MODEL_BACKEND", "openvino")
    monkeypatch.setenv("SCAM_TRIAGE_MODEL_PATH", "/tmp/replacement-openvino-model")
    monkeypatch.setenv("SCAM_TRIAGE_MAX_INPUT_TOKENS", "1024")
    monkeypatch.setenv("SCAM_TRIAGE_MAX_OUTPUT_TOKENS", "256")
    monkeypatch.setenv("SCAM_TRIAGE_ASR_BACKEND", "openvino")
    monkeypatch.setenv("SCAM_TRIAGE_ASR_MODEL_PATH", "/tmp/local-whisper-model")

    configuration = InferenceConfiguration.from_environment()

    assert configuration.backend is BackendKind.OPENVINO
    assert configuration.model_path == Path("/tmp/replacement-openvino-model")
    assert configuration.max_input_tokens == 1024
    assert configuration.max_output_tokens == 256
    assert configuration.asr_backend is ASRBackendKind.OPENVINO
    assert configuration.asr_model_path == Path("/tmp/local-whisper-model")
