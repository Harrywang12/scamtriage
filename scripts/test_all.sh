#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PYTHON="$ROOT/inference/.venv/bin/python"

if [[ ! -x "$PYTHON" ]]; then
    echo "Missing inference/.venv. Create a Python 3.11 environment and install -e '.[dev]'." >&2
    exit 1
fi

echo "==> Python tests"
(
    cd "$ROOT/inference"
    SCAM_TRIAGE_ASR_BACKEND=fake .venv/bin/pytest -q
    .venv/bin/ruff check src tests sidecar_entry.py \
        ../scripts/asr_audio.py \
        ../scripts/smoke_asr.py \
        ../scripts/benchmark_asr.py \
        ../scripts/audit_audio_privacy.py \
        ../scripts/acceptance_client.py \
        ../scripts/validate_knowledge_pack.py
    .venv/bin/mypy src
    .venv/bin/python ../scripts/audit_audio_privacy.py
)

echo "==> Offline knowledge pack"
PYTHONPATH="$ROOT/inference/src" \
    "$PYTHON" "$ROOT/scripts/validate_knowledge_pack.py" \
    "$ROOT/inference/src/scam_triage/knowledge"

echo "==> Packaging script syntax"
bash -n \
    "$ROOT/scripts/build_macos.sh" \
    "$ROOT/scripts/run_acceptance_test.sh" \
    "$ROOT/scripts/validate_macos_bundle.sh" \
    "$ROOT/scripts/install_chrome_host_dev.sh"

echo "==> Shared browser extension tests"
(
    cd "$ROOT/extension"
    npm test
    npm run typecheck
    npm run build
)

echo "==> Chrome native messaging host tests"
swift test --package-path "$ROOT"

DERIVED_DATA="$(mktemp -d "${TMPDIR:-/private/tmp}/ScamTriageTests.XXXXXX")"
trap 'rm -rf "$DERIVED_DATA"' EXIT

echo "==> Swift and UI tests"
xcodebuild \
    -project "$ROOT/macos/ScamTriage/ScamTriage.xcodeproj" \
    -scheme ScamTriage \
    -configuration Debug \
    -destination 'platform=macOS' \
    -derivedDataPath "$DERIVED_DATA" \
    test
