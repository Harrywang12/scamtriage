#!/bin/bash
set -euo pipefail

PROJECT_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PYTHON="$PROJECT_ROOT/inference/.venv/bin/python"
BUILD_ROOT="${SCAM_TRIAGE_BUILD_ROOT:-$PROJECT_ROOT/.build/phase13}"
DERIVED_DATA="$BUILD_ROOT/DerivedData"
PYINSTALLER_WORK="$BUILD_ROOT/PyInstaller"
APP_PATH="${SCAM_TRIAGE_APP_OUTPUT:-$BUILD_ROOT/ScamTriage.app}"
KNOWLEDGE_SOURCE="${SCAM_TRIAGE_KNOWLEDGE_PATH:-$PROJECT_ROOT/inference/src/scam_triage/knowledge}"
TEXT_MODEL_SOURCE="${SCAM_TRIAGE_MODEL_PATH:-$PROJECT_ROOT/models/Qwen2.5-1.5B-Instruct-int4-ov}"
ASR_MODEL_SOURCE="${SCAM_TRIAGE_ASR_MODEL_PATH:-$PROJECT_ROOT/models/whisper-base-fp16-ov}"
SIGN_IDENTITY="${SCAM_TRIAGE_CODE_SIGN_IDENTITY:--}"
ADHOC_ONLY="${SCAM_TRIAGE_ADHOC_ONLY:-1}"
RUN_TESTS=1

if [[ -z "$BUILD_ROOT" || "$BUILD_ROOT" == "/" || "$BUILD_ROOT" == "$HOME" || "$BUILD_ROOT" == "$PROJECT_ROOT" ]]; then
    echo "Refusing unsafe build root: $BUILD_ROOT" >&2
    exit 2
fi
if [[ "$APP_PATH" != *.app || "$APP_PATH" == "/" ]]; then
    echo "SCAM_TRIAGE_APP_OUTPUT must name a specific .app bundle: $APP_PATH" >&2
    exit 2
fi

if [[ $# -gt 1 || ( $# -eq 1 && "$1" != "--skip-tests" ) ]]; then
    echo "Usage: scripts/build_macos.sh [--skip-tests]" >&2
    exit 2
fi
if [[ ${1:-} == "--skip-tests" ]]; then
    RUN_TESTS=0
fi

[[ -x "$PYTHON" ]] || {
    echo "Missing inference/.venv Python 3.11 environment." >&2
    exit 1
}
"$PYTHON" -c 'import PyInstaller, openvino, openvino_genai, pydantic' 2>/dev/null || {
    echo "Missing packaging dependencies. Install inference with: pip install -e '.[dev,openvino,packaging]'" >&2
    exit 1
}
[[ -d "$TEXT_MODEL_SOURCE" ]] || { echo "Missing text model: $TEXT_MODEL_SOURCE" >&2; exit 1; }
[[ -d "$ASR_MODEL_SOURCE" ]] || { echo "Missing ASR model: $ASR_MODEL_SOURCE" >&2; exit 1; }
[[ -d "$KNOWLEDGE_SOURCE" ]] || {
    echo "Missing knowledge data: $KNOWLEDGE_SOURCE" >&2
    echo "Set SCAM_TRIAGE_KNOWLEDGE_PATH to the completed Phase 8 knowledge pack." >&2
    exit 1
}
if ! find "$KNOWLEDGE_SOURCE" -type f -print -quit | /usr/bin/grep -q .; then
    echo "Knowledge data directory is empty: $KNOWLEDGE_SOURCE" >&2
    exit 1
fi
PYTHONPATH="$PROJECT_ROOT/inference/src" \
    "$PYTHON" "$PROJECT_ROOT/scripts/validate_knowledge_pack.py" "$KNOWLEDGE_SOURCE"

if [[ $RUN_TESTS -eq 1 ]]; then
    "$PROJECT_ROOT/scripts/test_all.sh"
fi

echo "==> Building browser extension resources"
npm --prefix "$PROJECT_ROOT/extension" run build

echo "==> Building standalone Python/OpenVINO sidecar"
/bin/mkdir -p "$BUILD_ROOT"
/bin/rm -rf "$PYINSTALLER_WORK"
/bin/mkdir -p "$PYINSTALLER_WORK/config" "$PYINSTALLER_WORK/dist" "$PYINSTALLER_WORK/work"
(
    cd "$PROJECT_ROOT/inference"
    PYINSTALLER_CONFIG_DIR="$PYINSTALLER_WORK/config" \
    OPENVINO_TELEMETRY_OPT_OUT=1 \
    DO_NOT_TRACK=1 \
    "$PYTHON" -m PyInstaller \
        --noconfirm \
        --clean \
        --distpath "$PYINSTALLER_WORK/dist" \
        --workpath "$PYINSTALLER_WORK/work" \
        scam-triage-inference.spec
)

echo "==> Building Chrome native messaging host"
swift build \
    --package-path "$PROJECT_ROOT" \
    --configuration release \
    --product scam-triage-chrome-host

SIDECAR_SOURCE="$PYINSTALLER_WORK/dist/scam-triage-inference"
CHROME_HOST_SOURCE="$PROJECT_ROOT/.build/release/scam-triage-chrome-host"
echo "==> Signing nested local executables"
while IFS= read -r -d '' candidate; do
    if /usr/bin/file -b "$candidate" | /usr/bin/grep -q 'Mach-O'; then
        /usr/bin/codesign --force --sign "$SIGN_IDENTITY" --timestamp=none "$candidate"
    fi
done < <(find "$SIDECAR_SOURCE" -type f -print0)
/usr/bin/codesign --force --sign "$SIGN_IDENTITY" --timestamp=none \
    "$SIDECAR_SOURCE/_internal/Python.framework"
/usr/bin/codesign --force --sign "$SIGN_IDENTITY" --timestamp=none "$CHROME_HOST_SOURCE"

echo "==> Building Release macOS app and Safari extension"
/bin/rm -rf "$DERIVED_DATA"
XCODE_BUILD_COMMAND=(
    xcodebuild
    -project "$PROJECT_ROOT/macos/ScamTriage/ScamTriage.xcodeproj"
    -scheme ScamTriage
    -configuration Release
    -destination 'platform=macOS'
    -derivedDataPath "$DERIVED_DATA"
    ENABLE_USER_SCRIPT_SANDBOXING=NO
)
if [[ "$ADHOC_ONLY" == "1" ]]; then
    XCODE_BUILD_COMMAND+=(CODE_SIGNING_ALLOWED=NO)
elif [[ "$SIGN_IDENTITY" != "-" ]]; then
    XCODE_BUILD_COMMAND+=(CODE_SIGN_IDENTITY="$SIGN_IDENTITY")
fi
XCODE_BUILD_COMMAND+=(build)
SCAM_TRIAGE_SIDECAR_SOURCE="$SIDECAR_SOURCE" \
SCAM_TRIAGE_TEXT_MODEL_SOURCE="$TEXT_MODEL_SOURCE" \
SCAM_TRIAGE_ASR_MODEL_SOURCE="$ASR_MODEL_SOURCE" \
SCAM_TRIAGE_KNOWLEDGE_SOURCE="$KNOWLEDGE_SOURCE" \
SCAM_TRIAGE_CHROME_HOST_SOURCE="$CHROME_HOST_SOURCE" \
"${XCODE_BUILD_COMMAND[@]}"

BUILT_APP="$DERIVED_DATA/Build/Products/Release/ScamTriage.app"
[[ -d "$BUILT_APP" ]] || { echo "Xcode did not produce $BUILT_APP" >&2; exit 1; }
/bin/rm -rf "$APP_PATH"
/bin/cp -cR "$BUILT_APP" "$APP_PATH"

if [[ "$ADHOC_ONLY" == "1" ]]; then
    echo "==> Applying ad-hoc package signature"
    /usr/bin/codesign --force --sign - --timestamp=none \
        --entitlements "$PROJECT_ROOT/macos/ScamTriage/ScamTriage.entitlements" \
        "$APP_PATH/Contents/PlugIns/ScamTriageSafari.appex"
    /usr/bin/codesign --force --sign - --timestamp=none \
        --entitlements "$PROJECT_ROOT/macos/ScamTriage/ScamTriageApp.entitlements" \
        "$APP_PATH"
fi

echo "==> Validating final bundle resources"
"$PROJECT_ROOT/scripts/validate_macos_bundle.sh" "$APP_PATH"
PYTHONPATH="$PROJECT_ROOT/inference/src" \
    "$PYTHON" "$PROJECT_ROOT/scripts/validate_knowledge_pack.py" \
    "$APP_PATH/Contents/Resources/ScamTriage/Knowledge"

APP_SIZE_BYTES="$(/usr/bin/du -sk "$APP_PATH" | /usr/bin/awk '{print $1 * 1024}')"
APP_SIZE_HUMAN="$(/usr/bin/du -sh "$APP_PATH" | /usr/bin/awk '{print $1}')"
echo "Packaged application: $APP_PATH"
echo "Packaged application size: $APP_SIZE_HUMAN ($APP_SIZE_BYTES bytes allocated)"
echo "Signing is local only. Developer ID signing, notarization, and App Store submission are separate release steps."
echo "App Sandbox remains disabled because OpenVINO CPU JIT is not supported by the current sandbox profile."
