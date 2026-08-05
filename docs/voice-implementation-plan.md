# Voice Implementation Plan

The original numbered build plan omitted voice phases before packaging.

## Sequence

- [x] Phase 12A — Imported audio and offline OpenVINO ASR
- [ ] Phase 12B — Vishing transcript analysis
- [ ] Phase 12C — User-started microphone-assisted call analysis
- [ ] Phase 12D — Audio privacy and security hardening
- [ ] Phase 12E — Audio evaluation
- [ ] Phase 13 — Final macOS packaging

Phase 13 is blocked until Phases 12A through 12E are complete.

## Model paths

Text model path remains configurable through:

`SCAM_TRIAGE_MODEL_PATH`

Default speech model path:

`models/whisper-base-fp16-ov`

## Voice safety rules

- Processing remains local.
- Microphone capture is off by default.
- Imported and microphone audio are not retained by default.
- No raw audio or transcript content may appear in production logs.
- Every session must support cancellation and immediate cleanup.
