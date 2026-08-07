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
indicator. When a screen, accessibility, or browser source produces a scam or suspicious verdict, the
app posts a local system notification so the warning reaches the user while another application is in
front. Alert authorization is requested only after the user has chosen what to watch. The
notification carries the verdict and the matched scam category from the app's own String Catalog and
never captured text, quoted evidence, URLs, or window titles; repeats of the same verdict, category,
source, and application are throttled for two minutes, and stopping clears delivered alerts. Results
the user is already looking at in the app — pasted text, manual scans, and audio sessions — do not
notify. Timed, application, website, and stop controls are available; application allow/deny
policies include mandatory exclusions for Scam Triage, Keychain Access, and common password
managers. Locking the Mac pauses capture, and stopping clears capture frames, OCR work, and broker
hashes. Privacy diagnostics expose capture and retention metadata without displaying captured
content. Analysis history remains off. Phase 12 adds a strict synthetic/reconstructed JSONL corpus,
separate production Stage 1 and final-model metrics, browser URL-metadata versus OCR comparisons,
and synthetic screen-processing benchmarks with Markdown and JSON exports. Phases 12A–12E add
imported-audio and deliberately started microphone workflows, offline OpenVINO Whisper ASR,
vishing transcript analysis, bounded in-memory PCM and transcript retention, immediate stop and
cleanup controls, privacy audits, and audio evaluation. Voice analysis does not claim speaker or
emotion identification, age inference, authenticity, or cloned-voice detection.

The inference socket is created at:

```text
~/Library/Application Support/ScamTriage/inference.sock
```

The directory is restricted to the current user (`0700`) and the socket is `0600`. No HTTP server
or external network service is used.

## Local macOS package

Phase 13 packaging is documented in [`docs/macos-packaging.md`](docs/macos-packaging.md), with the
Finder-launched offline procedure in
[`docs/phase13-acceptance.md`](docs/phase13-acceptance.md). The packaged application contains a
standalone Python/OpenVINO onedir sidecar, both configured OpenVINO model directories, the Safari
extension, compiled localization and audio UI resources, knowledge data, and a Chrome native host.
The containing app remains outside App Sandbox because of the documented OpenVINO CPU-JIT sandbox
limitation; signing, notarization, and App Store submission remain separate release operations.

## Requirements

- macOS with Xcode
- Python 3.11
- The INT4 text model at `models/Qwen2.5-1.5B-Instruct-int4-ov`
- A virtual environment at `inference/.venv` with the project dependencies installed

To create the Python environment:

```bash
cd inference
python3.11 -m venv .venv
.venv/bin/pip install -e '.[dev,openvino,packaging]'
```

Stage 2 runs on the CPU, where decoding is bound by weight bandwidth, so the app loads INT4
weights. To rebuild that directory from scratch, download the preconverted
[`OpenVINO/Qwen2.5-1.5B-Instruct-fp16-ov`](https://huggingface.co/OpenVINO/Qwen2.5-1.5B-Instruct-fp16-ov)
into `models/Qwen2.5-1.5B-Instruct-fp16-ov`, then compress it offline — the compression step
fetches nothing:

```bash
inference/.venv/bin/python scripts/quantize_model.py
```

This rewrites 3.1 GB of fp16 weights as 0.9 GB of INT4 and roughly halves analysis latency. The
fp16 directory is only needed for that step and can be deleted afterwards; the checked-out tree
ships the INT4 directory alone. Set `SCAM_TRIAGE_MODEL_PATH` to point at another model directory.

## Run

Running the `ScamTriage` scheme in Xcode starts the local inference sidecar automatically when the
app first needs Stage 2 analysis. Normal app and `scripts/run_dev.sh` launches use the real local
OpenVINO text and speech models. Tests inject fake backends directly; a developer can request the
deterministic fake text backend explicitly:

```bash
export SCAM_TRIAGE_MODEL_BACKEND=fake
export SCAM_TRIAGE_ASR_BACKEND=fake
scripts/run_dev.sh
```

The model path is configurable so a larger preconverted OpenVINO model can be substituted without
changing the backend interface. The app shows `Loading local model` until the model is ready. Scam
Triage never downloads or converts a model at startup; the configured model directory must already
contain the OpenVINO model and tokenizer artifacts.

The local model is grounded with the versioned offline Canadian scam guidance in
`inference/src/scam_triage/knowledge`. `SCAM_TRIAGE_KNOWLEDGE_PATH` can select another validated
pack for development. The runtime selects at most three relevant records and never updates or
downloads knowledge at runtime.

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
