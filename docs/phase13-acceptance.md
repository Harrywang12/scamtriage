# Phase 13 Finder-launched offline acceptance

Run this checklist against the exact `ScamTriage.app` produced by
`scripts/build_macos.sh`. Automated tests are supporting evidence, but do not
replace the macOS permission, Safari, Chrome, Finder, and microphone checks.

## Test setup

1. Quit development copies of Scam Triage and any repository-launched inference server.
2. Disable Wi-Fi in macOS Control Centre. Do not merely disconnect from the current network.
3. Launch the packaged application by double-clicking it in Finder.
4. Keep Activity Monitor open with `ScamTriage` and `scam-triage-inference` filtered.

## Interactive checks

- Confirm the app opens without Terminal and without a Python installation prompt.
- Paste the synthetic CRA fixture from the evaluation set and confirm a validated local-model result.
- Start selected-application or display monitoring and confirm its persistent indicator.
- Show a synthetic scam fixture and confirm changed-region detection and Vision OCR.
- Pause monitoring and confirm screen capture stops immediately.
- Enable the bundled Safari extension, scan a synthetic offline page, and confirm DOM/URL analysis.
- Disable the Safari extension and confirm OCR remains the fallback.
- Install the packaged Chrome development host with
  `scripts/install_chrome_host_dev.sh --app /path/to/ScamTriage.app`, load
  `extension/dist`, and confirm the same offline page reaches the app.
- Import `evaluation/audio/audio-government-payment-clear.wav`; confirm local OpenVINO ASR,
  timestamped transcript segments, vishing analysis, and a structured result.
- Close the imported-audio session and confirm its transcript disappears immediately.
- Select Analyze a Call, deliberately confirm Start Analysis, and confirm the persistent microphone
  indicator and timer before speaking the synthetic fixture.
- Select Stop and confirm the microphone indicator, PCM counters, transcript, and vishing context
  clear immediately.
- Start monitoring and a microphone session again, then quit the app. Confirm both processes exit,
  screen/microphone privacy indicators disappear, and no socket remains.
- Lock the Mac during a separate monitoring run and confirm screen capture pauses.

## Completion

After the interactive checks pass while Wi-Fi remains disabled, run:

```bash
scripts/run_acceptance_test.sh \
  --offline-confirmed \
  --interactive-checks-confirmed
```

The script validates both bundled model directories, the standalone sidecar, localization and audio
UI resources, Safari extension, Chrome host, signing/entitlement shape, bundled OpenVINO text and
speech inference, vishing, process/socket cleanup, and prohibited retained-file names.

Do not use `--interactive-checks-confirmed` unless every item above was observed on the packaged
application. `--automated-only` is useful during development but is not the final acceptance test.
