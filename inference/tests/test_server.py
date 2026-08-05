import json
import shutil
import socket
import stat
import tempfile
import threading
from datetime import UTC, datetime
from pathlib import Path
from uuid import uuid4

from scam_triage_inference.server import InferenceServer


def request_payload() -> dict[str, object]:
    return {
        "schema_version": 1,
        "request_id": str(uuid4()),
        "source": "pasted_text",
        "captured_at": datetime.now(UTC).isoformat(),
        "text": "IRCC final notice: pay a fee within 24 hours.",
        "normalized_text": "IRCC final notice: pay a fee within 24 hours.",
        "language": "auto",
        "metadata": {
            "categories_from_gate": ["money", "urgency", "authority"],
            "gate_evidence": {
                "money": ["pay"],
                "urgency": ["final notice"],
                "authority": ["IRCC"],
            },
        },
    }


def test_server_uses_ndjson_and_private_permissions() -> None:
    private_directory = Path(tempfile.mkdtemp(prefix="scam-triage-", dir="/private/tmp"))
    socket_path = private_directory / "inference.sock"
    server = InferenceServer(socket_path)
    server.prepare()
    stop_event = threading.Event()
    thread = threading.Thread(target=server.serve_forever, args=(stop_event,))
    thread.start()

    try:
        with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as client:
            client.connect(str(socket_path))
            stream = client.makefile("rwb")
            with stream:
                stream.write(json.dumps(request_payload()).encode() + b"\n")
                stream.flush()
                response = json.loads(stream.readline())

        assert response["verdict"] == "SUSPICIOUS"
        assert response["source"] == "pasted_text"
        assert stat.S_IMODE(socket_path.parent.stat().st_mode) == 0o700
        assert stat.S_IMODE(socket_path.stat().st_mode) == 0o600
    finally:
        stop_event.set()
        thread.join(timeout=2)

    assert not thread.is_alive()
    assert not socket_path.exists()
    shutil.rmtree(private_directory)


def test_server_refuses_to_replace_regular_file(tmp_path: Path) -> None:
    socket_path = tmp_path / "inference.sock"
    socket_path.write_text("do not delete")

    server = InferenceServer(socket_path)

    try:
        server.prepare()
    except RuntimeError:
        pass
    else:
        raise AssertionError("server replaced a non-socket path")

    assert socket_path.read_text() == "do not delete"


def test_server_refuses_to_replace_active_socket() -> None:
    private_directory = Path(tempfile.mkdtemp(prefix="scam-triage-active-", dir="/private/tmp"))
    socket_path = private_directory / "inference.sock"
    first_server = InferenceServer(socket_path)
    first_server.prepare()

    try:
        second_server = InferenceServer(socket_path)
        try:
            second_server.prepare()
        except RuntimeError:
            pass
        else:
            raise AssertionError("server replaced an active socket")
    finally:
        first_server.close()
        shutil.rmtree(private_directory)
