# Manual Vision OCR testing

These checks exercise the Phase 3 screen-to-OCR-to-fake-inference path. All screen images and
recognized text must remain in memory; do not use real passwords, payment-card values, or other
sensitive content while testing.

## Setup

1. Create the Python 3.11 virtual environment described in `README.md` if it is not already
   available.
2. Run `scripts/run_dev.sh`.
3. Grant Screen Recording permission when macOS asks, then restart the app if required.
4. In Settings, enable **Show changed regions** for the developer overlay.
5. Start watching a single test window. Keep Scam Triage visibly marked as **Watching**.

## Recognition and crop checks

1. Open a plain text document containing:

   ```text
   CRA final notice: pay CA$1,250.00 immediately.
   Visit https://example.ca/a?b=1 or call +1 (416) 555-0123.
   ```

2. Change only the second line. Confirm the overlay covers the changed area rather than the whole
   window and that the fake inference result uses screen content.
3. Confirm the result preserves the URL, currency amount, punctuation, and phone number closely
   enough to compare with the source. Small Vision recognition errors should be recorded.
4. To inspect extraction details without logging user content, set an Xcode breakpoint immediately
   after `ocrService.recognizeText` returns in `AppModel.analyzeOCRFrame`. Confirm the in-memory
   `VisionOCRResult` has normalized full-image line boxes, confidence between 0 and 1, no duplicate
   overlapping lines, and top-to-bottom, left-to-right order. Remove the breakpoint afterward.

## Language fixtures

Repeat the changed-text check with large, high-contrast text for each fixture:

- English: `CRA final notice: Pay $500 immediately.`
- French: `Avis final : payez 500 $ immédiatement.`
- Simplified Chinese: `最终通知：立即支付500元。`

Confirm each script is recognized in the resulting evidence. At the temporary breakpoint described
above, confirm a requested or locally detected language is present when available.

## Confidence and lifecycle checks

1. Reduce the text size, blur it, or lower its contrast until OCR confidence falls below `0.35`.
   Confirm the fake pipeline returns `UNCERTAIN`, even if the fragment contains several scam
   signals.
2. Leave the watched window unchanged for at least one minute. Confirm no repeated inference
   result appears.
3. While text is changing, press **Pause**. Confirm capture and new OCR/inference results stop.
4. Resume, trigger another text change, then press **Stop**. Confirm the monitoring indicator
   clears and no later result from the stopped session appears.

## Privacy check

Before and after the session, inspect the repository, the app container, and
`~/Library/Application Support/ScamTriage`. The only expected persistent runtime artifact is the
private Unix-domain socket while the inference sidecar is running. There must be no screenshot,
OCR-text, prompt, or history files, and console output must not contain the fixture text.
