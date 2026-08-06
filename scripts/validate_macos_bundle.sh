#!/bin/bash
set -euo pipefail

if [[ $# -ne 1 ]]; then
    echo "Usage: scripts/validate_macos_bundle.sh /path/to/ScamTriage.app" >&2
    exit 2
fi

APP_PATH="$1"
CONTENTS="$APP_PATH/Contents"
RESOURCES="$CONTENTS/Resources"
PACKAGE_RESOURCES="$RESOURCES/ScamTriage"
SIDECAR_DIRECTORY="$PACKAGE_RESOURCES/Inference/scam-triage-inference"
SIDECAR="$SIDECAR_DIRECTORY/scam-triage-inference"
TEXT_MODEL="$PACKAGE_RESOURCES/Models/Qwen2.5-1.5B-Instruct-fp16-ov"
ASR_MODEL="$PACKAGE_RESOURCES/Models/whisper-base-fp16-ov"
KNOWLEDGE="$PACKAGE_RESOURCES/Knowledge"
SAFARI_EXTENSION="$CONTENTS/PlugIns/ScamTriageSafari.appex"
CHROME_HOST="$CONTENTS/Helpers/scam-triage-chrome-host"

fail() {
    echo "Bundle validation failed: $*" >&2
    exit 1
}

require_file() {
    [[ -f "$1" ]] || fail "missing $1"
}

require_executable() {
    [[ -x "$1" ]] || fail "missing executable $1"
}

require_directory() {
    [[ -d "$1" ]] || fail "missing directory $1"
}

require_file "$CONTENTS/Info.plist"
require_executable "$CONTENTS/MacOS/ScamTriage"
require_executable "$SIDECAR"
require_executable "$CHROME_HOST"
require_directory "$SAFARI_EXTENSION"
require_file "$SAFARI_EXTENSION/Contents/Resources/manifest.json"
require_directory "$SAFARI_EXTENSION/Contents/Resources/_locales"
require_file "$RESOURCES/Assets.car"
require_directory "$KNOWLEDGE"
require_file "$KNOWLEDGE/knowledge-pack.json"
require_file "$KNOWLEDGE/README.md"
if ! find "$KNOWLEDGE" -type f -print -quit | /usr/bin/grep -q .; then
    fail "knowledge data directory is empty"
fi

for model_file in \
    "$TEXT_MODEL/openvino_model.xml" \
    "$TEXT_MODEL/openvino_model.bin" \
    "$TEXT_MODEL/openvino_tokenizer.xml" \
    "$TEXT_MODEL/openvino_detokenizer.xml" \
    "$TEXT_MODEL/tokenizer_config.json" \
    "$ASR_MODEL/openvino_encoder_model.xml" \
    "$ASR_MODEL/openvino_encoder_model.bin" \
    "$ASR_MODEL/openvino_decoder_model.xml" \
    "$ASR_MODEL/openvino_decoder_model.bin" \
    "$ASR_MODEL/openvino_tokenizer.xml" \
    "$ASR_MODEL/openvino_detokenizer.xml" \
    "$ASR_MODEL/generation_config.json"
do
    require_file "$model_file"
done

MICROPHONE_USAGE="$(/usr/libexec/PlistBuddy -c 'Print :NSMicrophoneUsageDescription' "$CONTENTS/Info.plist" 2>/dev/null || true)"
[[ -n "$MICROPHONE_USAGE" ]] || fail "NSMicrophoneUsageDescription is absent"

DEVELOPMENT_REGION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleDevelopmentRegion' "$CONTENTS/Info.plist" 2>/dev/null || true)"
[[ "$DEVELOPMENT_REGION" == "en" ]] || fail "English development localization is absent"
for locale in fr zh-Hans ar pa; do
    require_file "$RESOURCES/$locale.lproj/Localizable.strings"
done
for locale in en fr zh_CN ar pa; do
    require_file "$SAFARI_EXTENSION/Contents/Resources/_locales/$locale/messages.json"
done

ENTITLEMENTS_OUTPUT="$(/usr/bin/codesign -d --entitlements - "$APP_PATH" 2>&1)" \
    || fail "unable to inspect app entitlements"
printf '%s\n' "$ENTITLEMENTS_OUTPUT" \
    | /usr/bin/grep -F 'com.apple.security.application-groups' >/dev/null \
    || fail "shared Safari application-group entitlement is absent"

entitlement_is_true() {
    printf '%s\n' "$ENTITLEMENTS_OUTPUT" \
        | /usr/bin/grep -A3 -F "$1" \
        | /usr/bin/grep -E '(\[Bool\] true|<true/>)' >/dev/null
}

if entitlement_is_true 'com.apple.security.app-sandbox'; then
    entitlement_is_true 'com.apple.security.device.audio-input' \
        || fail "sandboxed app is missing microphone entitlement"
elif printf '%s\n' "$ENTITLEMENTS_OUTPUT" \
    | /usr/bin/grep -F 'com.apple.security.device.audio-input' >/dev/null; then
    fail "unsandboxed app must not carry the sandbox microphone entitlement"
fi

while IFS= read -r -d '' candidate; do
    if /usr/bin/file -b "$candidate" | /usr/bin/grep -q 'Mach-O'; then
        if /usr/bin/otool -L "$candidate" \
            | /usr/bin/tail -n +2 \
            | /usr/bin/grep -E '/Users/[^/]+/Developer/scam-triage|/opt/homebrew/(opt|Cellar)/python' >/dev/null; then
            fail "sidecar links to a repository or Homebrew Python runtime: $candidate"
        fi
    fi
done < <(find "$SIDECAR_DIRECTORY" -type f -print0)

/usr/bin/codesign --verify --deep --strict "$APP_PATH" 2>/dev/null \
    || fail "code signature verification failed"

echo "Bundle resources validated:"
echo "  app: $APP_PATH"
echo "  sidecar: $SIDECAR"
echo "  text model: $TEXT_MODEL"
echo "  speech model: $ASR_MODEL"
echo "  knowledge: $KNOWLEDGE"
echo "  Safari extension: $SAFARI_EXTENSION"
echo "  Chrome host: $CHROME_HOST"
