#!/bin/bash
set -euo pipefail

EVALUATION_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
EVALUATION_PYTHON="$EVALUATION_ROOT/inference/.venv/bin/python"
EVALUATION_BACKEND="${SCAM_TRIAGE_EVALUATION_BACKEND:-openvino}"
EVALUATION_MODEL_PATH="${SCAM_TRIAGE_MODEL_PATH:-$EVALUATION_ROOT/models/Qwen2.5-1.5B-Instruct-fp16-ov}"
EVALUATION_OUTPUT="${SCAM_TRIAGE_EVALUATION_OUTPUT_DIR:-$EVALUATION_ROOT/evaluation/reports}"
EVALUATION_BUILD="$(mktemp -d "${TMPDIR:-/private/tmp}/ScamTriageEvaluation.XXXXXX")"
trap 'rm -rf "$EVALUATION_BUILD"' EXIT

if [[ ! -x "$EVALUATION_PYTHON" ]]; then
    echo "Missing inference/.venv. Create a Python 3.11 environment and install -e '.[dev]'." >&2
    exit 1
fi

swiftc -O \
    -module-cache-path "$EVALUATION_BUILD/module-cache" \
    "$EVALUATION_ROOT/macos/ScamTriage/ScamTriage/TextNormalization.swift" \
    "$EVALUATION_ROOT/macos/ScamTriage/ScamTriage/Models.swift" \
    "$EVALUATION_ROOT/macos/ScamTriage/ScamTriage/HeuristicGate.swift" \
    "$EVALUATION_ROOT/macos/ScamTriage/ScamTriage/CaptureModels.swift" \
    "$EVALUATION_ROOT/macos/ScamTriage/ScamTriage/ChangedRegionDetector.swift" \
    "$EVALUATION_ROOT/macos/ScamTriage/ScamTriage/InputBroker.swift" \
    "$EVALUATION_ROOT/evaluation/ProductionEvaluationRunner.swift" \
    -o "$EVALUATION_BUILD/production-evaluation-runner"

PYTHONPATH="$EVALUATION_ROOT/inference/src" \
    "$EVALUATION_PYTHON" "$EVALUATION_ROOT/evaluation/run_evaluation.py" \
    --dataset "$EVALUATION_ROOT/evaluation/corpus.jsonl" \
    --stage1-runner "$EVALUATION_BUILD/production-evaluation-runner" \
    --backend "$EVALUATION_BACKEND" \
    --model-path "$EVALUATION_MODEL_PATH" \
    --output-dir "$EVALUATION_OUTPUT"
