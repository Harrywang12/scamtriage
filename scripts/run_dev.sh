#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PYTHON="$ROOT/inference/.venv/bin/python"
DERIVED_DATA="$ROOT/.build/DerivedData"
SOCKET_PATH="$HOME/Library/Application Support/ScamTriage/inference.sock"

if [[ ! -x "$PYTHON" ]]; then
    echo "Missing inference/.venv. Create a Python 3.11 environment and install -e '.[dev]'." >&2
    exit 1
fi

export PYTHONPATH="$ROOT/inference/src"
"$PYTHON" -m scam_triage_inference.server &
SERVER_PID=$!

cleanup() {
    kill "$SERVER_PID" 2>/dev/null || true
    wait "$SERVER_PID" 2>/dev/null || true
}
trap cleanup EXIT INT TERM

sleep 0.05
for _ in {1..100}; do
    if ! kill -0 "$SERVER_PID" 2>/dev/null; then
        wait "$SERVER_PID"
        exit 1
    fi
    if [[ -S "$SOCKET_PATH" ]]; then
        break
    fi
    sleep 0.05
done

if [[ ! -S "$SOCKET_PATH" ]]; then
    echo "Inference socket was not ready after five seconds." >&2
    exit 1
fi

xcodebuild \
    -project "$ROOT/macos/ScamTriage/ScamTriage.xcodeproj" \
    -scheme ScamTriage \
    -configuration Debug \
    -destination 'platform=macOS' \
    -derivedDataPath "$DERIVED_DATA" \
    build

open -W "$DERIVED_DATA/Build/Products/Debug/ScamTriage.app"
