# Scam Triage Development Instructions

## Product

Scam Triage is a privacy-first, fully offline macOS application that helps
newcomers to Canada identify scam messages and webpages.

Read `docs/product-spec.md` before making architectural decisions.

The product specification describes the intended product. It is not evidence
that a feature is already implemented or tested.

## Required features

The completed architecture supports:

1. Multi-display screen scanning.
2. Scanning content across selected applications.
3. Selected-window scanning.
4. Safari Web Extension integration.
5. Chrome and Chromium extension integration.
6. Manual screen-region scanning.
7. Pasted-text analysis.
8. Offline Apple Vision OCR.
9. Offline OpenVINO inference.
10. Multilingual explanations.

Audio and microphone analysis are a later phase. Do not implement audio until
the screen and browser pipelines pass their tests.

## Architecture

Use:

- Swift and SwiftUI for the macOS app.
- ScreenCaptureKit for screen capture.
- Apple Vision for OCR.
- TypeScript Manifest V3 code for browser extensions.
- Python 3.11 for the inference process.
- OpenVINO GenAI for local model inference.
- Newline-delimited JSON over a Unix-domain socket for Swift-to-Python IPC.
- Safari native messaging for Safari integration.
- Chrome native messaging for Chrome integration.

Do not use localhost HTTP, WebSockets, cloud services, external APIs, analytics,
telemetry, or user accounts.

## Privacy requirements

- Monitoring is off by default.
- Monitoring must always have a visible indicator.
- The user must be able to pause and stop monitoring.
- Never write screenshots to disk.
- Never write OCR text to disk.
- Never write model prompts containing user content to logs.
- Never store browser history.
- Never read cookies.
- Never read password values.
- Never read credit-card values.
- Never upload content.
- Clear frame buffers when monitoring stops.
- Pause when the screen is locked.
- Exclude Scam Triage itself.
- Exclude password managers by default.
- Allow application and website exclusions.

## Capture requirements

Support:

- one or more displays
- selected applications
- selected windows
- manual region capture

For multiple displays, use one ScreenCaptureKit stream per selected display.

Do not run OCR on every frame.

Before OCR:

1. Downscale the comparison frame.
2. Divide it into tiles.
3. Compare with the previous frame.
4. Find changed tiles.
5. Ignore tiny cursor and animation changes.
6. Merge adjacent changed tiles.
7. OCR only the changed rectangles.

Start with an analysis rate of no more than two comparison frames per second.

## Input priority

When content is available from multiple sources, use:

1. Browser DOM text and URL metadata.
2. Accessibility text, if implemented.
3. Vision OCR.
4. Manual paste.

Deduplicate normalized text across sources without merging unrelated windows or
applications.

## Browser-extension restrictions

The extension may extract:

- visible text
- page title
- current URL
- visible links and destinations
- form-field types
- submit-button labels

The extension must not extract:

- passwords
- card values
- hidden field values
- uploaded files
- cookies
- browsing history
- full page HTML

Use a debounced MutationObserver. Do not transmit duplicate page states.

## Detection pipeline

Stage 1 is deterministic and auditable.

Categories:

- money
- urgency
- authority
- credential
- link

Two or more categories escalate to Stage 2.

Stage 1 is triage, not the final verdict.

Stage 2 uses a local OpenVINO model and returns validated JSON.

## Result schema

The result must contain:

- verdict: SCAM, SUSPICIOUS, SAFE, or UNCERTAIN
- scam_type
- up to three red flags
- each red flag must quote text actually present in the input
- one concrete safe next step
- output language
- confidence
- input source

SAFE must never be presented as guaranteed safety.

## Development process

Implement one phase at a time.

For each phase:

1. Inspect existing code.
2. Describe the plan.
3. Implement only that phase.
4. Add tests.
5. Run all relevant tests.
6. Report failures honestly.
7. Make one focused Git commit.

Begin with fake deterministic inference. Do not add the real model until screen,
OCR, browser, and IPC paths work with the fake backend.

## Corrected voice phases before packaging

The original implementation sequence omitted numbered voice phases before
Phase 13 packaging.

After Phase 12, development must continue in this order:

- Phase 12A: imported audio and offline OpenVINO speech recognition
- Phase 12B: vishing transcript analysis
- Phase 12C: user-started microphone-assisted call analysis
- Phase 12D: audio privacy and security hardening
- Phase 12E: audio evaluation
- Phase 13: final macOS packaging

Do not start final Phase 13 packaging until Phases 12A through 12E pass their
tests.

Voice requirements:

- All speech recognition and scam analysis must remain offline.
- No runtime model downloads are allowed.
- Imported audio must not be retained by default.
- Microphone capture must be off by default.
- Microphone capture may begin only after deliberate user confirmation.
- A persistent microphone indicator and immediate Stop control are required.
- Raw audio, PCM buffers, and transcripts must not appear in production logs.
- Unsaved audio, transcript, and vishing context must be cleared when a session
  ends.
- Voice analysis must not claim speaker identification, emotion recognition,
  age inference, voice authenticity, or cloned-voice detection.

