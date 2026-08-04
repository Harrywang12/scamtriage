# Scam Triage

Scam Triage is a privacy-first macOS application for reviewing suspicious text locally.

## Phase 1

The current implementation provides the native SwiftUI window and menu-bar interface,
Screen Recording permission flow, pasted-text analysis, and a deterministic Python fake
inference process. Swift and Python communicate with newline-delimited JSON over a Unix-domain
socket. Screen capture, OCR, browser extensions, and real model inference are intentionally not
part of this phase.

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

```bash
scripts/run_dev.sh
```

The script starts the local inference process, builds the app, launches it, and stops the sidecar
when the app exits.

## Test

```bash
scripts/test_all.sh
```
