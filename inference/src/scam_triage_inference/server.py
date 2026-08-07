from __future__ import annotations

import argparse
import json
import logging
import os
import signal
import socket
import stat
import threading
import time
from pathlib import Path
from uuid import UUID, uuid4

from pydantic import ValidationError

from .asr import (
    MAX_ASR_MESSAGE_BYTES,
    ASRBackend,
    ASRSessionError,
    ASRSessionManager,
    FakeASRBackend,
    OpenVINOWhisperBackend,
)
from .backend import FakeModelBackend, ModelBackend, OpenVINOModelBackend
from .configuration import ASRBackendKind, BackendKind, InferenceConfiguration
from .models import (
    ASRDiagnostics,
    ASRLifecycleState,
    AudioChunk,
    AudioSessionAck,
    AudioSessionCancel,
    AudioSessionFinish,
    AudioSessionStart,
    InputEvent,
    ScamAnalysisResult,
    TranscriptionError,
    TranscriptionResult,
    VishingAnalysisRequest,
    VishingAnalysisResponse,
)
from .vishing import VishingAnalyzer, VishingGate, VishingGateConfiguration

MAX_MESSAGE_BYTES = 1_048_576
MAX_SOCKET_PATH_BYTES = 103
# A connection stays open across local Stage 2 generation, which runs a model on
# CPU. This must stay at or above the client's own socket timeout, or the server
# closes the connection while the caller is still waiting for the result.
CONNECTION_TIMEOUT_SECONDS = 120
IPCResponse = (
    ScamAnalysisResult
    | AudioSessionAck
    | TranscriptionResult
    | TranscriptionError
    | VishingAnalysisResponse
)


def default_socket_path() -> Path:
    return Path.home() / "Library" / "Application Support" / "ScamTriage" / "inference.sock"


def create_backend(configuration: InferenceConfiguration) -> ModelBackend:
    if configuration.backend is BackendKind.FAKE:
        return FakeModelBackend()
    return OpenVINOModelBackend(
        configuration.model_path,
        max_input_tokens=configuration.max_input_tokens,
        max_output_tokens=configuration.max_output_tokens,
        knowledge_path=configuration.knowledge_path,
        device=configuration.device,
        cache_dir=configuration.cache_dir,
    )


def create_asr_backend(configuration: InferenceConfiguration) -> ASRBackend:
    if configuration.asr_backend is ASRBackendKind.FAKE:
        return FakeASRBackend()
    return OpenVINOWhisperBackend(
        configuration.asr_model_path,
        device=configuration.device,
        cache_dir=configuration.cache_dir,
    )


class InferenceServer:
    def __init__(
        self,
        socket_path: Path,
        backend: ModelBackend | None = None,
        *,
        asr_backend: ASRBackend | None = None,
        asr_max_duration_seconds: float = 1_800,
        asr_session_timeout_seconds: float = 120,
        asr_transcription_timeout_seconds: float = 1_800,
        vishing_model_timeout_seconds: float = 120,
        asr_max_pending_requests: int = 2,
        audio_pcm_chunk_bytes: int = 49_152,
        audio_protocol_ttl_seconds: float = 30,
        audio_transcript_window_seconds: float = 45,
    ) -> None:
        self.socket_path = socket_path
        self.backend = backend or FakeModelBackend()
        self.asr_manager = ASRSessionManager(
            asr_backend or FakeASRBackend(),
            max_duration_seconds=asr_max_duration_seconds,
            session_timeout_seconds=asr_session_timeout_seconds,
            transcription_timeout_seconds=asr_transcription_timeout_seconds,
            max_pending_requests=asr_max_pending_requests,
            max_decoded_chunk_bytes=audio_pcm_chunk_bytes,
        )
        self.vishing_analyzer = VishingAnalyzer(
            self.backend,
            gate=VishingGate(
                VishingGateConfiguration(window_seconds=audio_transcript_window_seconds)
            ),
            model_timeout_seconds=vishing_model_timeout_seconds,
        )
        if audio_protocol_ttl_seconds <= 0:
            raise ValueError("audio protocol TTL must be positive")
        self.audio_protocol_ttl_seconds = audio_protocol_ttl_seconds
        self._seen_audio_messages: dict[tuple[object, ...], float] = {}
        self._seen_audio_messages_lock = threading.Lock()
        self._socket: socket.socket | None = None
        self._connection_threads: set[threading.Thread] = set()
        self._connection_threads_lock = threading.Lock()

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
                connection.settimeout(CONNECTION_TIMEOUT_SECONDS)
                thread = threading.Thread(
                    target=self._serve_connection,
                    args=(connection,),
                    name="ScamTriage-IPC",
                    daemon=True,
                )
                with self._connection_threads_lock:
                    self._connection_threads.add(thread)
                thread.start()
        finally:
            self.close()

    def _serve_connection(self, connection: socket.socket) -> None:
        try:
            with connection:
                self._handle_connection(connection)
        except (TimeoutError, ConnectionError, OSError):
            pass
        finally:
            with self._connection_threads_lock:
                self._connection_threads.discard(threading.current_thread())

    def _handle_connection(self, connection: socket.socket) -> None:
        owner_id = uuid4()
        stream = connection.makefile("rwb")
        try:
            with stream:
                while line := stream.readline(MAX_MESSAGE_BYTES + 1):
                    if len(line) > MAX_MESSAGE_BYTES or not line.endswith(b"\n"):
                        return
                    response = self._dispatch(line, owner_id)
                    if response is None:
                        return
                    encoded = response.model_dump_json().encode("utf-8") + b"\n"
                    if len(encoded) > MAX_ASR_MESSAGE_BYTES and isinstance(
                        response,
                        TranscriptionResult,
                    ):
                        encoded = TranscriptionError(
                            request_id=response.request_id,
                            session_id=response.session_id,
                            lifecycle_state=ASRLifecycleState.FAILED,
                            error_code="response_too_large",
                            message="transcription response exceeds the limit",
                            diagnostics=response.diagnostics.model_copy(
                                update={"lifecycle_state": ASRLifecycleState.FAILED}
                            ),
                        ).model_dump_json().encode("utf-8") + b"\n"
                    stream.write(encoded)
                    stream.flush()
        finally:
            self.asr_manager.disconnect(owner_id)

    def _dispatch(self, line: bytes, owner_id: UUID) -> IPCResponse | None:
        try:
            envelope = json.loads(line)
        except (json.JSONDecodeError, UnicodeDecodeError):
            return None
        if not isinstance(envelope, dict):
            return None
        message_type = envelope.get("type")
        if message_type is None:
            try:
                event = InputEvent.model_validate(envelope)
            except ValidationError:
                return None
            return self.backend.analyze(event)
        if len(line) > MAX_ASR_MESSAGE_BYTES:
            return self._asr_error(envelope, "message_too_large", "ASR message exceeds the limit")
        freshness_error = self._audio_freshness_error(envelope)
        if freshness_error is not None:
            return self._asr_error(envelope, freshness_error[0], freshness_error[1])

        message: (
            AudioSessionStart
            | AudioChunk
            | AudioSessionFinish
            | AudioSessionCancel
            | VishingAnalysisRequest
        )
        try:
            if message_type == "audio_session_start":
                message = AudioSessionStart.model_validate(envelope)
            elif message_type == "audio_chunk":
                message = AudioChunk.model_validate(envelope)
            elif message_type == "audio_session_finish":
                message = AudioSessionFinish.model_validate(envelope)
            elif message_type == "audio_session_cancel":
                message = AudioSessionCancel.model_validate(envelope)
            elif message_type == "vishing_analyze":
                message = VishingAnalysisRequest.model_validate(envelope)
            else:
                return self._asr_error(
                    envelope,
                    "unknown_message_type",
                    "unknown ASR message type",
                )
        except ValidationError:
            return self._asr_error(envelope, "malformed_message", "ASR message is invalid")
        if not isinstance(message, AudioSessionStart) and message.session_token.int == 0:
            return self._asr_error(envelope, "malformed_message", "ASR message is invalid")

        try:
            if isinstance(message, VishingAnalysisRequest):
                if not self.asr_manager.authorizes(message.session_id, message.session_token):
                    raise ASRSessionError(
                        "session_mismatch",
                        "audio session context does not match",
                    )
                return self.vishing_analyzer.analyze(message)
            if isinstance(message, AudioSessionStart):
                return self.asr_manager.start(message, owner_id)
            if isinstance(message, AudioChunk):
                return self.asr_manager.add_chunk(message, owner_id)
            if isinstance(message, AudioSessionFinish):
                return self.asr_manager.finish(
                    message.session_id,
                    message.request_id,
                    owner_id,
                    message.session_token,
                )
            diagnostics = self.asr_manager.cancel(
                message.session_id,
                message.request_id,
                message.session_token,
            )
            return TranscriptionError(
                request_id=message.request_id,
                session_id=message.session_id,
                lifecycle_state=ASRLifecycleState.CANCELLED,
                error_code="cancelled",
                message="audio transcription was cancelled",
                diagnostics=diagnostics,
            )
        except ASRSessionError as error:
            diagnostics = error.diagnostics or self.asr_manager.diagnostics_for_error(
                message.session_id,
                lifecycle_state=error.lifecycle_state,
                cancelled=error.lifecycle_state is ASRLifecycleState.CANCELLED,
                timed_out="timeout" in error.code,
            )
            self.asr_manager.fail_and_remove_authorized(
                message.session_id,
                message.request_id,
                getattr(message, "session_token", None),
                owner_id,
            )
            return TranscriptionError(
                request_id=message.request_id,
                session_id=message.session_id,
                lifecycle_state=error.lifecycle_state,
                error_code=error.code,
                message=error.safe_message,
                diagnostics=diagnostics,
            )

    def _audio_freshness_error(
        self,
        envelope: dict[str, object],
    ) -> tuple[str, str] | None:
        issued_at = envelope.get("issued_at_unix_ms")
        if not isinstance(issued_at, int) or isinstance(issued_at, bool):
            return "malformed_message", "ASR message is invalid"
        now_ms = time.time() * 1_000
        ttl_ms = self.audio_protocol_ttl_seconds * 1_000
        if issued_at < now_ms - ttl_ms or issued_at > now_ms + min(ttl_ms, 5_000):
            return "expired_request", "ASR message has expired"
        if envelope.get("type") != "audio_session_start" and "session_token" not in envelope:
            return "malformed_message", "ASR message is invalid"
        key = (
            envelope.get("type"),
            envelope.get("request_id"),
            envelope.get("session_id"),
            envelope.get("chunk_index"),
            envelope.get("session_token"),
        )
        expiry = time.monotonic() + self.audio_protocol_ttl_seconds
        with self._seen_audio_messages_lock:
            now = time.monotonic()
            self._seen_audio_messages = {
                item: deadline
                for item, deadline in self._seen_audio_messages.items()
                if deadline >= now
            }
            if key in self._seen_audio_messages:
                return "replayed_message", "ASR message was already processed"
            if len(self._seen_audio_messages) >= 4_096:
                oldest = min(self._seen_audio_messages, key=self._seen_audio_messages.__getitem__)
                self._seen_audio_messages.pop(oldest, None)
            self._seen_audio_messages[key] = expiry
        return None

    def _asr_error(
        self,
        envelope: dict[str, object],
        code: str,
        message: str,
    ) -> TranscriptionError | None:
        try:
            request_id = UUID(str(envelope.get("request_id")))
            session_id = UUID(str(envelope.get("session_id")))
        except ValueError:
            return None
        return TranscriptionError(
            request_id=request_id,
            session_id=session_id,
            lifecycle_state=ASRLifecycleState.FAILED,
            error_code=code,
            message=message,
            diagnostics=ASRDiagnostics(
                backend=self.asr_manager.backend.name,
                lifecycle_state=ASRLifecycleState.FAILED,
                model_load_seconds=self.asr_manager.backend.model_load_seconds,
                audio_duration_seconds=0,
                chunk_count=0,
            ),
        )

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
    parser.add_argument("--knowledge-path", type=Path, default=environment.knowledge_path)
    parser.add_argument(
        "--max-input-tokens", type=int, default=environment.max_input_tokens
    )
    parser.add_argument(
        "--max-output-tokens", type=int, default=environment.max_output_tokens
    )
    parser.add_argument(
        "--asr-backend",
        type=ASRBackendKind,
        choices=list(ASRBackendKind),
        default=environment.asr_backend,
    )
    parser.add_argument("--asr-model-path", type=Path, default=environment.asr_model_path)
    parser.add_argument("--device", default=environment.device)
    parser.add_argument("--cache-dir", type=Path, default=environment.cache_dir)
    args = parser.parse_args()

    logging.basicConfig(level=logging.INFO, format="%(levelname)s %(message)s")
    configuration = InferenceConfiguration(
        backend=args.backend,
        model_path=args.model_path,
        knowledge_path=args.knowledge_path,
        max_input_tokens=args.max_input_tokens,
        max_output_tokens=args.max_output_tokens,
        asr_backend=args.asr_backend,
        asr_model_path=args.asr_model_path,
        asr_max_duration_seconds=environment.asr_max_duration_seconds,
        asr_session_timeout_seconds=environment.asr_session_timeout_seconds,
        asr_transcription_timeout_seconds=environment.asr_transcription_timeout_seconds,
        device=args.device,
        cache_dir=args.cache_dir,
    )

    stop_event = threading.Event()

    def request_stop(_signum: int, _frame: object) -> None:
        stop_event.set()

    signal.signal(signal.SIGINT, request_stop)
    signal.signal(signal.SIGTERM, request_stop)

    if configuration.backend is BackendKind.OPENVINO:
        print("Scam Triage is loading the local OpenVINO model", flush=True)
    backend = create_backend(configuration)
    asr_backend = create_asr_backend(configuration)
    server = InferenceServer(
        args.socket,
        backend=backend,
        asr_backend=asr_backend,
        asr_max_duration_seconds=configuration.asr_max_duration_seconds,
        asr_session_timeout_seconds=configuration.asr_session_timeout_seconds,
        asr_transcription_timeout_seconds=configuration.asr_transcription_timeout_seconds,
        asr_max_pending_requests=configuration.asr_max_pending_requests,
        audio_pcm_chunk_bytes=configuration.audio_pcm_chunk_bytes,
        audio_protocol_ttl_seconds=configuration.audio_protocol_ttl_seconds,
        audio_transcript_window_seconds=configuration.audio_transcript_window_seconds,
    )
    server.prepare()
    print(f"Scam Triage inference ready at {args.socket}", flush=True)
    server.serve_forever(stop_event)


if __name__ == "__main__":
    main()
