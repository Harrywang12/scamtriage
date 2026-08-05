from __future__ import annotations

import argparse
import logging
import os
import signal
import socket
import stat
import threading
from pathlib import Path

from pydantic import ValidationError

from .backend import FakeModelBackend, ModelBackend, OpenVINOModelBackend
from .configuration import BackendKind, InferenceConfiguration
from .models import InputEvent

MAX_MESSAGE_BYTES = 1_048_576
MAX_SOCKET_PATH_BYTES = 103


def default_socket_path() -> Path:
    return Path.home() / "Library" / "Application Support" / "ScamTriage" / "inference.sock"


def create_backend(configuration: InferenceConfiguration) -> ModelBackend:
    if configuration.backend is BackendKind.FAKE:
        return FakeModelBackend()
    return OpenVINOModelBackend(
        configuration.model_path,
        max_input_tokens=configuration.max_input_tokens,
        max_output_tokens=configuration.max_output_tokens,
    )


class InferenceServer:
    def __init__(self, socket_path: Path, backend: ModelBackend | None = None) -> None:
        self.socket_path = socket_path
        self.backend = backend or FakeModelBackend()
        self._socket: socket.socket | None = None

    def prepare(self) -> None:
        if len(os.fsencode(self.socket_path)) > MAX_SOCKET_PATH_BYTES:
            raise RuntimeError("Unix socket path exceeds the macOS 103-byte limit")

        self.socket_path.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
        os.chmod(self.socket_path.parent, 0o700)

        if self.socket_path.exists() or self.socket_path.is_symlink():
            mode = self.socket_path.lstat().st_mode
            if not stat.S_ISSOCK(mode):
                raise RuntimeError(f"refusing to replace non-socket path: {self.socket_path}")
            if self._socket_is_active():
                raise RuntimeError(f"inference server is already running: {self.socket_path}")
            self.socket_path.unlink()

        server_socket = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        try:
            server_socket.bind(str(self.socket_path))
            os.chmod(self.socket_path, 0o600)
            server_socket.listen()
            server_socket.settimeout(0.2)
        except BaseException:
            server_socket.close()
            raise
        self._socket = server_socket

    def serve_forever(self, stop_event: threading.Event | None = None) -> None:
        if self._socket is None:
            self.prepare()
        assert self._socket is not None

        try:
            while stop_event is None or not stop_event.is_set():
                try:
                    connection, _ = self._socket.accept()
                except TimeoutError:
                    continue
                with connection:
                    connection.settimeout(10)
                    try:
                        self._handle_connection(connection)
                    except TimeoutError:
                        continue
        finally:
            self.close()

    def _handle_connection(self, connection: socket.socket) -> None:
        stream = connection.makefile("rwb")
        with stream:
            while line := stream.readline(MAX_MESSAGE_BYTES + 1):
                if len(line) > MAX_MESSAGE_BYTES or not line.endswith(b"\n"):
                    return
                try:
                    event = InputEvent.model_validate_json(line)
                except ValidationError:
                    return
                result = self.backend.analyze(event)
                stream.write(result.model_dump_json().encode("utf-8") + b"\n")
                stream.flush()

    def close(self) -> None:
        if self._socket is not None:
            self._socket.close()
            self._socket = None
        if self.socket_path.exists() and stat.S_ISSOCK(self.socket_path.lstat().st_mode):
            self.socket_path.unlink()

    def _socket_is_active(self) -> bool:
        probe = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        probe.settimeout(0.2)
        try:
            probe.connect(str(self.socket_path))
        except OSError:
            return False
        else:
            return True
        finally:
            probe.close()


def main() -> None:
    environment = InferenceConfiguration.from_environment()
    parser = argparse.ArgumentParser(description="Run the offline Scam Triage inference sidecar")
    parser.add_argument("--socket", type=Path, default=default_socket_path())
    parser.add_argument(
        "--backend",
        type=BackendKind,
        choices=list(BackendKind),
        default=environment.backend,
    )
    parser.add_argument("--model-path", type=Path, default=environment.model_path)
    parser.add_argument(
        "--max-input-tokens", type=int, default=environment.max_input_tokens
    )
    parser.add_argument(
        "--max-output-tokens", type=int, default=environment.max_output_tokens
    )
    args = parser.parse_args()

    logging.basicConfig(level=logging.INFO, format="%(levelname)s %(message)s")
    configuration = InferenceConfiguration(
        backend=args.backend,
        model_path=args.model_path,
        max_input_tokens=args.max_input_tokens,
        max_output_tokens=args.max_output_tokens,
    )

    stop_event = threading.Event()

    def request_stop(_signum: int, _frame: object) -> None:
        stop_event.set()

    signal.signal(signal.SIGINT, request_stop)
    signal.signal(signal.SIGTERM, request_stop)

    if configuration.backend is BackendKind.OPENVINO:
        print("Scam Triage is loading the local OpenVINO model", flush=True)
    backend = create_backend(configuration)
    server = InferenceServer(args.socket, backend=backend)
    server.prepare()
    print(f"Scam Triage inference ready at {args.socket}", flush=True)
    server.serve_forever(stop_event)


if __name__ == "__main__":
    main()
