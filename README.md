# Scam Triage

Scam Triage is a privacy-first macOS application for reviewing suspicious text locally.

## Implemented phases

The current implementation provides the native SwiftUI window and menu-bar interface, private
Unix-socket IPC, configurable fake or OpenVINO inference, ScreenCaptureKit monitoring, changed-region
detection, local Apple Vision OCR, shared Manifest V3 browser extraction, Safari native messaging,
and Chrome/Chromium native messaging. Only changed rectangles are cropped and recognized; OCR
text and images remain in memory. Browser DOM, accessibility, Vision OCR, manual scan, and paste
representations use one Swift `InputEvent` and a 30-second coordinator that normalizes before
hashing, preserves application/window/tab isolation, merges matching URL metadata, and applies
DOM > accessibility > OCR > paste priority. OCR remains available for browser PDFs, dialogs,
images, restricted pages, and disconnected extensions. The broker then runs the auditable
five-category heuristic gate, applies per-context Stage 2 cooldowns, and routes only escalated,
adequate-confidence content to Stage 2 inference. The real backend loads one local OpenVINO GenAI
`LLMPipeline` on CPU, uses bounded prompts and generation, validates JSON with Pydantic, verifies
quoted evidence, and performs one repair retry before returning `UNCERTAIN`. Developer builds expose
in-memory gate, routing, and localization diagnostics. Native and browser-extension interfaces have
complete String Catalog and `_locales` resources for English, French, Simplified Chinese, Arabic,
and Punjabi. The selected explanation language is stored locally and passed to inference, and Arabic
uses right-to-left layout. These languages remain validation targets rather than claimed support:
native-speaker review is pending, and this macOS Vision runtime does not advertise Punjabi OCR.
Watching remains off until the user starts it and is then identified by a persistent app and menu-bar
indicator. Timed, application, website, and stop controls are available; application allow/deny
policies include mandatory exclusions for Scam Triage, Keychain Access, and common password
managers. Locking the Mac pauses capture, and stopping clears capture frames, OCR work, and broker
hashes. Privacy diagnostics expose capture and retention metadata without displaying captured
content. Analysis history remains off. Phase 12 adds a strict synthetic/reconstructed JSONL corpus,
separate production Stage 1 and final-model metrics, browser URL-metadata versus OCR comparisons,
and synthetic screen-processing benchmarks with Markdown and JSON exports. Audio is not
implemented.

The inference socket is created at:

```text
~/Library/Application Support/ScamTriage/inference.sock
```

The directory is restricted to the current user (`0700`) and the socket is `0600`. No HTTP server
or external network service is used.

## Requirements

- macOS with Xcode
- Python 3.11
- The preconverted [`OpenVINO/Qwen2.5-1.5B-Instruct-fp16-ov`](https://huggingface.co/OpenVINO/Qwen2.5-1.5B-Instruct-fp16-ov)
  model at `models/Qwen2.5-1.5B-Instruct-fp16-ov` for real inference
- A virtual environment at `inference/.venv` with the project dependencies installed

To create the Python environment:

```bash
cd inference
python3.11 -m venv .venv
.venv/bin/pip install -e '.[dev,openvino]'
```

## Run

Running the `ScamTriage` scheme in Xcode starts the local inference sidecar automatically when the
Debug app first needs Stage 2 analysis. Fake inference remains the default for deterministic
development and tests. Select the real backend before launching the app or development script:

```bash
export SCAM_TRIAGE_MODEL_BACKEND=openvino
export SCAM_TRIAGE_MODEL_PATH="$PWD/models/Qwen2.5-1.5B-Instruct-fp16-ov"
scripts/run_dev.sh
```

The model path is configurable so a larger preconverted OpenVINO model can be substituted without
changing the backend interface. The app shows `Loading local model` until the model is ready. Scam
Triage never downloads or converts a model at startup; the configured model directory must already
contain the OpenVINO model and tokenizer artifacts.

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

Benchmark the real backend with a fixed, non-user fixture:

```bash
PYTHONPATH=inference/src inference/.venv/bin/python scripts/benchmark_model.py --iterations 3
```

Run the complete FP16 OpenVINO quantitative evaluation with:

```bash
scripts/run_evaluation.sh
```

Evaluation failures remain in both reports and do not make the harness exit unsuccessfully. Invalid
corpus rows, runner failures, or report-generation failures do fail the command.

Manual OCR checks are documented in [`docs/manual-ocr-testing.md`](docs/manual-ocr-testing.md).
Chrome and Chromium Load Unpacked setup is documented in
[`docs/chrome-development.md`](docs/chrome-development.md).
