#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
HOST_NAME="com.scamtriage.nativehost"
HOST_BINARY="$ROOT/.build/release/scam-triage-chrome-host"
SOURCE_MANIFEST="$ROOT/chrome-host/manifests/com.scamtriage.nativehost.dev.json"

swift build --package-path "$ROOT" --configuration release --product scam-triage-chrome-host

for browser_root in \
    "$HOME/Library/Application Support/Google/Chrome" \
    "$HOME/Library/Application Support/Chromium"
do
    destination_directory="$browser_root/NativeMessagingHosts"
    destination_manifest="$destination_directory/$HOST_NAME.json"
    /bin/mkdir -p "$destination_directory"
    /bin/chmod 700 "$destination_directory"
    /bin/cp "$SOURCE_MANIFEST" "$destination_manifest"
    /usr/bin/plutil -replace path -string "$HOST_BINARY" "$destination_manifest"
    /bin/chmod 600 "$destination_manifest"
done

/bin/chmod 755 "$HOST_BINARY"
echo "Installed $HOST_NAME for Google Chrome and Chromium."
echo "Allowed extension: chrome-extension://odjlembgkkdahelpkifjkjejpnioicna/"
