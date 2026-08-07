"""The OpenVINO device is a configured value, not a literal baked into the code.

These tests exist to make one competition claim falsifiable: the device string
the operator asks for is the device string the pipeline is built with, and it is
"CPU" unless somebody says otherwise.
"""

import sys
import threading
from pathlib import Path
from types import ModuleType
from typing import Any

import pytest

from scam_triage_inference import server
from scam_triage_inference.asr import ASR_SAMPLE_RATE, OpenVINOWhisperBackend
from scam_triage_inference.backend import OpenVINOModelBackend, _OpenVINOEngine
from scam_triage_inference.configuration import InferenceConfiguration

DEVICE_ENVIRONMENT = ("SCAM_TRIAGE_OV_DEVICE", "SCAM_TRIAGE_OV_CACHE_DIR")


def clear_device_environment(monkeypatch: pytest.MonkeyPatch) -> None:
    for name in DEVICE_ENVIRONMENT:
        monkeypatch.delenv(name, raising=False)


def test_device_defaults_to_cpu_with_no_cache_directory(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    clear_device_environment(monkeypatch)

    assert InferenceConfiguration().device == "CPU"
    assert InferenceConfiguration().cache_dir is None

    configuration = InferenceConfiguration.from_environment()

    assert configuration.device == "CPU"
    assert configuration.cache_dir is None


def test_environment_selects_the_intel_igpu_and_a_cache_directory(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    monkeypatch.setenv("SCAM_TRIAGE_OV_DEVICE", "GPU.0")
    monkeypatch.setenv("SCAM_TRIAGE_OV_CACHE_DIR", "~/ov-cache")

    configuration = InferenceConfiguration.from_environment()

    assert configuration.device == "GPU.0"
    assert configuration.cache_dir == Path("~/ov-cache").expanduser()


def test_empty_device_is_rejected() -> None:
    with pytest.raises(ValueError, match="device must not be empty"):
        InferenceConfiguration(device="")


def test_command_line_flags_reach_the_configuration(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    clear_device_environment(monkeypatch)
    captured: list[InferenceConfiguration] = []

    class Stop(Exception):
        pass

    def capture(configuration: InferenceConfiguration) -> Any:
        captured.append(configuration)
        raise Stop

    monkeypatch.setattr(server, "create_backend", capture)
    monkeypatch.setattr(server.signal, "signal", lambda *_args: None)
    monkeypatch.setattr(
        sys,
        "argv",
        [
            "scam-triage-inference",
            "--device",
            "GPU.0",
            "--cache-dir",
            "/tmp/ov-cache",
        ],
    )

    with pytest.raises(Stop):
        server.main()

    assert captured[0].device == "GPU.0"
    assert captured[0].cache_dir == Path("/tmp/ov-cache")


def test_command_line_defaults_stay_on_cpu_without_a_cache_directory(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    clear_device_environment(monkeypatch)
    captured: list[InferenceConfiguration] = []

    class Stop(Exception):
        pass

    def capture(configuration: InferenceConfiguration) -> Any:
        captured.append(configuration)
        raise Stop

    monkeypatch.setattr(server, "create_backend", capture)
    monkeypatch.setattr(server.signal, "signal", lambda *_args: None)
    monkeypatch.setattr(sys, "argv", ["scam-triage-inference"])

    with pytest.raises(Stop):
        server.main()

    assert captured[0].device == "CPU"
    assert captured[0].cache_dir is None


def install_stub_runtime(
    monkeypatch: pytest.MonkeyPatch, created: list[tuple[tuple[Any, ...], dict[str, Any]]]
) -> None:
    """Stand in for openvino_genai so the engine can be built without a model."""

    class StubPipeline:
        def get_tokenizer(self) -> object:
            return object()

    def llm_pipeline(*args: Any, **kwargs: Any) -> StubPipeline:
        created.append((args, kwargs))
        return StubPipeline()

    module = ModuleType("openvino_genai")
    module.LLMPipeline = llm_pipeline  # type: ignore[attr-defined]
    module.StructuredOutputConfig = lambda **_kwargs: object()  # type: ignore[attr-defined]
    monkeypatch.setitem(sys.modules, "openvino_genai", module)


def test_llm_pipeline_is_built_on_cpu_with_no_config_mapping_by_default(
    monkeypatch: pytest.MonkeyPatch, tmp_path: Path
) -> None:
    for name in _OpenVINOEngine.REQUIRED_FILES:
        (tmp_path / name).touch()
    created: list[tuple[tuple[Any, ...], dict[str, Any]]] = []
    install_stub_runtime(monkeypatch, created)

    OpenVINOModelBackend(tmp_path)

    assert created == [((str(tmp_path), "CPU"), {})]


def test_llm_pipeline_receives_the_requested_device_and_cache_dir(
    monkeypatch: pytest.MonkeyPatch, tmp_path: Path
) -> None:
    for name in _OpenVINOEngine.REQUIRED_FILES:
        (tmp_path / name).touch()
    created: list[tuple[tuple[Any, ...], dict[str, Any]]] = []
    install_stub_runtime(monkeypatch, created)

    OpenVINOModelBackend(tmp_path, device="GPU.0", cache_dir=tmp_path / "ov-cache")

    assert created == [
        ((str(tmp_path), "GPU.0"), {"CACHE_DIR": str(tmp_path / "ov-cache")})
    ]


def build_asr_backend(
    tmp_path: Path,
    created: list[tuple[Path, str, dict[str, Any]]],
    **options: Any,
) -> OpenVINOWhisperBackend:
    for name in OpenVINOWhisperBackend.REQUIRED_FILES:
        (tmp_path / name).touch()

    class Config:
        task: str | None = None
        return_timestamps = False
        word_timestamps = True

    class Pipeline:
        def get_generation_config(self) -> Config:
            return Config()

        def generate(self, samples: object, config: Config) -> object:
            return type("Decoded", (), {"language": "en", "chunks": [], "texts": [""]})()

    def factory(path: Path, device: str, **config: Any) -> Pipeline:
        created.append((path, device, config))
        return Pipeline()

    return OpenVINOWhisperBackend(tmp_path, pipeline_factory=factory, **options)


def test_whisper_pipeline_defaults_to_cpu_with_no_config_mapping(tmp_path: Path) -> None:
    created: list[tuple[Path, str, dict[str, Any]]] = []
    backend = build_asr_backend(tmp_path, created)

    backend.transcribe(
        [0.0] * ASR_SAMPLE_RATE,
        sample_rate=ASR_SAMPLE_RATE,
        cancellation_event=threading.Event(),
    )

    assert created == [(tmp_path.resolve(), "CPU", {})]


def test_whisper_pipeline_receives_the_requested_device_and_cache_dir(
    tmp_path: Path,
) -> None:
    created: list[tuple[Path, str, dict[str, Any]]] = []
    backend = build_asr_backend(
        tmp_path, created, device="GPU.0", cache_dir=tmp_path / "ov-cache"
    )

    backend.transcribe(
        [0.0] * ASR_SAMPLE_RATE,
        sample_rate=ASR_SAMPLE_RATE,
        cancellation_event=threading.Event(),
    )

    assert created == [
        (tmp_path.resolve(), "GPU.0", {"CACHE_DIR": str(tmp_path / "ov-cache")})
    ]


def test_create_asr_backend_carries_the_configured_device(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    monkeypatch.setenv("SCAM_TRIAGE_ASR_BACKEND", "openvino")
    monkeypatch.setenv("SCAM_TRIAGE_OV_DEVICE", "GPU.0")
    monkeypatch.setenv("SCAM_TRIAGE_OV_CACHE_DIR", "/tmp/ov-cache")

    asr_backend = server.create_asr_backend(InferenceConfiguration.from_environment())

    assert isinstance(asr_backend, OpenVINOWhisperBackend)
    assert asr_backend.device == "GPU.0"
    assert asr_backend.cache_dir == Path("/tmp/ov-cache")
