#!/bin/bash
set -euo pipefail

ACCEPTANCE_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP_PATH="${SCAM_TRIAGE_APP_OUTPUT:-$ACCEPTANCE_ROOT/.build/phase13/ScamTriage.app}"
OFFLINE_CONFIRMED=0
INTERACTIVE_CONFIRMED=0
AUTOMATED_ONLY=0

usage() {
    echo "Usage: scripts/run_acceptance_test.sh [--app /path/ScamTriage.app] [--automated-only | --offline-confirmed --interactive-checks-confirmed]" >&2
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --app)
            [[ $# -ge 2 ]] || { usage; exit 2; }
            APP_PATH="$2"
            shift 2
            ;;
        --offline-confirmed)
            OFFLINE_CONFIRMED=1
            shift
            ;;
        --interactive-checks-confirmed)
            INTERACTIVE_CONFIRMED=1
            shift
            ;;
        --automated-only)
            AUTOMATED_ONLY=1
            shift
            ;;
        *)
            usage
            exit 2
            ;;
    esac
done

[[ -d "$APP_PATH" ]] || { echo "Missing packaged app: $APP_PATH" >&2; exit 1; }
"$ACCEPTANCE_ROOT/scripts/validate_macos_bundle.sh" "$APP_PATH"

if [[ $AUTOMATED_ONLY -eq 0 && $OFFLINE_CONFIRMED -ne 1 ]]; then
    echo "Disconnect Wi-Fi, then re-run with --offline-confirmed." >&2
    exit 1
fi

if [[ $OFFLINE_CONFIRMED -eq 1 ]]; then
    WIFI_DEVICE="$(/usr/sbin/networksetup -listallhardwareports 2>/dev/null \
        | /usr/bin/awk '/Hardware Port: Wi-Fi/{getline; sub("Device: ", ""); print; exit}')"
    if [[ -n "$WIFI_DEVICE" ]]; then
        WIFI_STATE="$(/usr/sbin/networksetup -getairportpower "$WIFI_DEVICE" 2>/dev/null || true)"
        [[ "$WIFI_STATE" == *": Off" ]] || {
            echo "Wi-Fi is not disabled: $WIFI_STATE" >&2
            exit 1
        }
    fi
fi

if rg -n -i 'download_model|snapshot_download|from_pretrained\([^)]*(http|repo_id)|requests\.(get|post)|urllib\.request' \
    "$ACCEPTANCE_ROOT/inference/src" "$ACCEPTANCE_ROOT/macos/ScamTriage/ScamTriage"; then
    echo "Potential runtime model download path detected." >&2
    exit 1
fi
echo "runtime_model_download_source_audit=passed"

ACCEPTANCE_DIRECTORY="$(mktemp -d "${TMPDIR:-/private/tmp}/ScamTriageAcceptance.XXXXXX")"
SOCKET_PATH="$ACCEPTANCE_DIRECTORY/inference.sock"
SIDECAR="$APP_PATH/Contents/Resources/ScamTriage/Inference/scam-triage-inference/scam-triage-inference"
TEXT_MODEL="$APP_PATH/Contents/Resources/ScamTriage/Models/Qwen2.5-1.5B-Instruct-int4-ov"
ASR_MODEL="$APP_PATH/Contents/Resources/ScamTriage/Models/whisper-base-fp16-ov"
KNOWLEDGE="$APP_PATH/Contents/Resources/ScamTriage/Knowledge"
SIDECAR_LOG="$ACCEPTANCE_DIRECTORY/sidecar-startup.log"
SIDECAR_PID=""
APP_PID=""

cleanup() {
    if [[ -n "$SIDECAR_PID" ]] && kill -0 "$SIDECAR_PID" 2>/dev/null; then
        kill "$SIDECAR_PID" 2>/dev/null || true
        wait "$SIDECAR_PID" 2>/dev/null || true
    fi
    if [[ -n "$APP_PID" ]] && kill -0 "$APP_PID" 2>/dev/null; then
        kill "$APP_PID" 2>/dev/null || true
    fi
    /bin/rm -rf "$ACCEPTANCE_DIRECTORY"
}
trap cleanup EXIT INT TERM

echo "==> Finder/LaunchServices launch"
/usr/bin/open -n "$APP_PATH"
for _ in {1..100}; do
    APP_PID="$(pgrep -x ScamTriage | /usr/bin/tail -n 1 || true)"
    [[ -n "$APP_PID" ]] && break
    sleep 0.1
done
[[ -n "$APP_PID" ]] || { echo "Finder-launched app did not start" >&2; exit 1; }
echo "finder_launch=passed"
/usr/bin/osascript -e 'tell application id "harrisonwang.ScamTriage" to quit' 2>/dev/null || kill "$APP_PID"
for _ in {1..100}; do
    kill -0 "$APP_PID" 2>/dev/null || break
    sleep 0.1
done
kill -0 "$APP_PID" 2>/dev/null && { echo "App did not exit" >&2; exit 1; }
APP_PID=""

echo "==> Bundled text model, OpenVINO ASR, and vishing"
HF_HUB_OFFLINE=1 TRANSFORMERS_OFFLINE=1 OPENVINO_TELEMETRY_OPT_OUT=1 DO_NOT_TRACK=1 \
    "$SIDECAR" \
    --socket "$SOCKET_PATH" \
    --backend openvino \
    --model-path "$TEXT_MODEL" \
    --knowledge-path "$KNOWLEDGE" \
    --asr-backend openvino \
    --asr-model-path "$ASR_MODEL" \
    >"$SIDECAR_LOG" 2>&1 &
SIDECAR_PID=$!
for _ in {1..3600}; do
    [[ -S "$SOCKET_PATH" ]] && break
    kill -0 "$SIDECAR_PID" 2>/dev/null || {
        if wait "$SIDECAR_PID"; then
            SIDECAR_EXIT=0
        else
            SIDECAR_EXIT=$?
        fi
        echo "Packaged sidecar exited before readiness (status $SIDECAR_EXIT)" >&2
        /usr/bin/tail -n 80 "$SIDECAR_LOG" >&2
        exit 1
    }
    sleep 0.1
done
[[ -S "$SOCKET_PATH" ]] || { echo "Packaged sidecar startup timed out" >&2; exit 1; }
python3 "$ACCEPTANCE_ROOT/scripts/acceptance_client.py" \
    --socket "$SOCKET_PATH" \
    --audio "$ACCEPTANCE_ROOT/evaluation/audio/audio-government-payment-clear.wav"
kill "$SIDECAR_PID"
wait "$SIDECAR_PID"
SIDECAR_PID=""
[[ ! -e "$SOCKET_PATH" ]] || { echo "Inference socket remained after sidecar exit" >&2; exit 1; }
echo "sidecar_exit_cleanup=passed"

for privacy_root in \
    "$HOME/Library/Application Support/ScamTriage" \
    "$HOME/Library/Caches/harrisonwang.ScamTriage" \
    "$HOME/Library/Saved Application State/harrisonwang.ScamTriage.savedState"
do
    [[ -d "$privacy_root" ]] || continue
    if find "$privacy_root" -type f \( \
        -iname '*.png' -o -iname '*.jpg' -o -iname '*.jpeg' -o \
        -iname '*.wav' -o -iname '*.m4a' -o -iname '*.mp3' -o -iname '*.pcm' -o \
        -iname '*screenshot*' -o -iname '*transcript*' -o -iname '*ocr*' \
    \) -print -quit | /usr/bin/grep -q .; then
        echo "Prohibited retained content exists below $privacy_root" >&2
        exit 1
    fi
done
echo "post_exit_artifact_scan=passed"

if [[ $AUTOMATED_ONLY -eq 1 ]]; then
    echo "Automated acceptance checks passed. Interactive screen, Safari, Chrome, import UI, and real microphone checks remain unverified."
    exit 0
fi

if [[ $INTERACTIVE_CONFIRMED -ne 1 ]]; then
    echo "Complete the manual checklist in docs/phase13-acceptance.md, then re-run with --interactive-checks-confirmed." >&2
    exit 1
fi

echo "Phase 13 Finder-launched offline acceptance passed."
