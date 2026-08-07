#!/bin/bash
set -euo pipefail

EVALUATION_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
EVALUATION_PYTHON="$EVALUATION_ROOT/inference/.venv/bin/python"
EVALUATION_BACKEND="${SCAM_TRIAGE_EVALUATION_BACKEND:-fake}"
EVALUATION_MODEL_PATH="${SCAM_TRIAGE_MODEL_PATH:-$EVALUATION_ROOT/models/Qwen2.5-1.5B-Instruct-int4-ov}"
EVALUATION_OUTPUT="${SCAM_TRIAGE_EVALUATION_OUTPUT_DIR:-$EVALUATION_ROOT/evaluation/reports}"
EVALUATION_BUILD="$(mktemp -d "${TMPDIR:-/private/tmp}/ScamTriageEvaluation.XXXXXX")"
REAL_ASR_ARGUMENTS=()
trap 'rm -rf "$EVALUATION_BUILD"' EXIT

if [[ $# -gt 0 ]]; then
    if [[ "$1" != "--real-asr" || $# -ne 2 ]]; then
        echo "Usage: scripts/run_evaluation.sh [--real-asr /path/to/local/openvino-asr-model]" >&2
        exit 2
    fi
    if [[ ! -d "$2" ]]; then
        echo "Real ASR model path does not exist: $2" >&2
        exit 2
    fi
    REAL_ASR_ARGUMENTS=(--real-asr-model-path "$2" --real-asr-limit 3)
fi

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

EVALUATION_COMMAND=(
    "$EVALUATION_PYTHON"
    "$EVALUATION_ROOT/evaluation/run_evaluation.py"
    --dataset "$EVALUATION_ROOT/evaluation/corpus.jsonl"
    --audio-dataset "$EVALUATION_ROOT/evaluation/audio-corpus.jsonl"
    --stage1-runner "$EVALUATION_BUILD/production-evaluation-runner"
    --backend "$EVALUATION_BACKEND"
    --model-path "$EVALUATION_MODEL_PATH"
    --output-dir "$EVALUATION_OUTPUT"
)
if [[ ${#REAL_ASR_ARGUMENTS[@]} -gt 0 ]]; then
    EVALUATION_COMMAND+=("${REAL_ASR_ARGUMENTS[@]}")
fi
PYTHONPATH="$EVALUATION_ROOT/inference/src" "${EVALUATION_COMMAND[@]}"
