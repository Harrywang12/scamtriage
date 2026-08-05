# Scam Triage

Scam Triage is a privacy-first macOS application for reviewing suspicious text locally.

## Implemented phases

The current implementation provides the native SwiftUI window and menu-bar interface, private
Unix-socket IPC, deterministic fake inference, ScreenCaptureKit monitoring, changed-region
detection, and local Apple Vision OCR. Only changed rectangles are cropped and recognized; OCR
text and images remain in memory and OCR text is passed to the fake inference process as a screen
event. Browser extensions and real model inference are not implemented yet.

The inference socket is created at:

```text
~/Library/Application Support/ScamTriage/inference.sock
```

The directory is restricted to the current user (`0700`) and the socket is `0600`. No HTTP server
or external network service is used.

## Requirements

- macOS with Xcode
- Python 3.11
- A virtual environment at `inference/.venv` with the project development dependencies installed

To create the Python environment:

```bash
cd inference
python3.11 -m venv .venv
.venv/bin/pip install -e '.[dev]'
```

## Run

Running the `ScamTriage` scheme in Xcode starts the local fake-inference sidecar automatically when
the Debug app first needs analysis. It uses the Python environment at `inference/.venv` and stops
the process when the app exits.

Alternatively, run the complete development launcher from a terminal:

```bash
scripts/run_dev.sh
```

The script starts the local inference process before launching the app. The Debug app detects and
reuses that process instead of starting a second one.

## Test

```bash
scripts/test_all.sh
```

Manual OCR checks are documented in [`docs/manual-ocr-testing.md`](docs/manual-ocr-testing.md).
