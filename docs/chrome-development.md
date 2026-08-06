# Chrome and Chromium development setup

The development extension has a fixed manifest public key. When loaded from
`extension/dist`, its ID is:

```text
odjlembgkkdahelpkifjkjejpnioicna
```

The native-host manifest permits only that exact extension origin. The development private key
is not stored in this repository and is not needed for Load Unpacked.

## Build and register the host

From the repository root:

```bash
cd extension
npm ci
npm run build
cd ..
scripts/install_chrome_host_dev.sh
```

To test the Chrome host embedded in a Phase 13 package instead of the SwiftPM build product, run:

```bash
scripts/install_chrome_host_dev.sh --app .build/phase13/ScamTriage.app
```

The installer builds the Swift host and installs a user-level native-host manifest for both
Google Chrome and Chromium. It does not request administrator access. Re-run it after moving the
repository because Chrome requires an absolute host path.

## Load the extension

1. Start the Scam Triage macOS application.
2. Open `chrome://extensions` in Google Chrome or Chromium.
3. Enable **Developer mode**.
4. Select **Load unpacked** and choose the repository's `extension/dist` directory.
5. Confirm that the displayed extension ID is `odjlembgkkdahelpkifjkjejpnioicna`.
6. Open the included offline fixture at `extension/tests/fixtures/safari-offline.html`, or another
   page, and select **Scan this page** from the extension popup.

After rebuilding the extension, select **Reload** for Scam Triage on `chrome://extensions`.

The Chrome host uses 4-byte native-endian message lengths and UTF-8 JSON on standard input and
standard output. It forwards only validated page-analysis events to
`~/Library/Application Support/ScamTriage/chrome-app-bridge.sock`. It never opens a TCP port and
returns `app_not_running` when the containing app is unavailable.
