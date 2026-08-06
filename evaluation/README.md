# Quantitative evaluation

Each non-empty line in `corpus.jsonl` is one strict JSON object validated against
`evaluation-example.schema.json`. The required fields are:

- `id`: stable unique identifier
- `text`: complete in-memory content presented to evaluation
- `language`: requested explanation language code
- `expected_verdict`: `SCAM`, `SUSPICIOUS`, `SAFE`, or `UNCERTAIN`
- `expected_scam_type`: expected result taxonomy value
- `source_type`: `pasted_text`, `screen_ocr`, `browser_url_metadata`,
  `browser_ocr_only`, `audio_file`, or `microphone`
- `synthetic_or_reconstructed`: exactly `synthetic` or `reconstructed`
- `notes`: provenance, pairing, and limitation notes

Phase 12E adds optional top-level audio fields: `audio_fixture`, `reference_transcript`,
`expected_language`, `expected_vishing_categories`, `expected_warning`, `audio_quality`, and
`self_created_or_reconstructed`. `expected_verdict` and `notes` remain shared fields. None of the
audio-specific fields is required for an existing text row. Audio evaluation rows use the fields
needed by the metric and keep fixture paths repository-local.

No field may be omitted and unknown fields are rejected. The checked-in corpus contains no real
user content. Every row explicitly identifies whether it is synthetic or reconstructed.

Run the deterministic text, ASR, and vishing evaluation with:

```bash
scripts/run_evaluation.sh
```

This default uses `FakeModelBackend` and `FakeASRBackend`. A real OpenVINO ASR run is opt-in and
requires an explicit local model path:

```bash
scripts/run_evaluation.sh --real-asr /absolute/path/to/whisper-openvino-model
```

The real-ASR mode evaluates a three-sample subset and reports it separately from deterministic
fixture results. Merely setting an ASR environment variable cannot enable real ASR. The text model
can still be selected independently with `SCAM_TRIAGE_EVALUATION_BACKEND=openvino` and
`SCAM_TRIAGE_MODEL_PATH`.

The script compiles a temporary runner around the production Swift Stage 1 gate, changed-region
detector, and input broker. Python runs the configured final backend and exports
`evaluation-report.json` and `evaluation-report.md`.

Stage 1 and final-model metrics are reported separately. Binary metrics treat `SCAM` and
`SUSPICIOUS` as positive; `SAFE`, `UNCERTAIN`, and execution errors are negative. The final report
also includes the four-verdict confusion matrix, raw-generation JSON validity, latency, language,
scam-type, and source-type breakdowns. Every sample is included in the report, and failures are
also repeated in `failed_examples` for convenient review. A sample passes only when its verdict
and scam type match exactly and its raw model generation is valid JSON.

The browser comparison uses paired `browser_url_metadata` and `browser_ocr_only` rows. Screen
benchmarks are explicitly synthetic: 120 idle comparison frames represent one minute at two frames
per second, and repeated OCR text measures production broker suppression.

## Phase 12E audio corpus and metrics

`audio-corpus.jsonl` contains 15 English fixtures covering the five required legitimate calls, the
five required suspicious scenarios, and all requested degraded-audio buckets. The WAV files are
generated locally from self-authored or reconstructed scripts with macOS system voices. Background
noise, low volume, truncation, long silence, and lawful overlapping generated speech are applied by
`generate_audio_fixtures.py`. These fixtures are generated/reconstructed examples, not native-speaker
validation and not recordings of real calls.

ASR reporting includes aggregate WER only where a reference transcript exists, transcription
latency, fixture duration, real-time factor, timestamp availability, empty-output rate, uncertainty,
failures, and timeouts. Vishing reporting includes micro-averaged category precision/recall/F1,
warning precision/recall/F1, false-positive rate on `SAFE` legitimate calls, the final-verdict
confusion matrix, JSON validity, and warning latency. Both sections are grouped by tested language,
scam type, audio quality, imported versus microphone fixture, and ASR backend.

The exported Markdown and JSON contain no full transcript and no raw audio. Per-sample rows include
only fixture IDs, labels, predictions, status, and numeric measurements. Failed, timed-out,
uncertain, and invalid rows remain in the sample table and failure list.
