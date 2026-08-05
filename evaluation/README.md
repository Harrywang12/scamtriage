# Quantitative evaluation

Each non-empty line in `corpus.jsonl` is one strict JSON object validated against
`evaluation-example.schema.json`. The required fields are:

- `id`: stable unique identifier
- `text`: complete in-memory content presented to evaluation
- `language`: requested explanation language code
- `expected_verdict`: `SCAM`, `SUSPICIOUS`, `SAFE`, or `UNCERTAIN`
- `expected_scam_type`: expected result taxonomy value
- `source_type`: `pasted_text`, `screen_ocr`, `browser_url_metadata`, or
  `browser_ocr_only`; Phase 12E may add `audio_file`
- `synthetic_or_reconstructed`: exactly `synthetic` or `reconstructed`
- `notes`: provenance, pairing, and limitation notes

Future `audio_file` rows must also contain an `audio` object with a repository-local
`fixture_path`, an audio-quality bucket, and the expected deterministic vishing categories.
No audio evaluation rows or fixtures are added in Phase 12B.

No field may be omitted and unknown fields are rejected. The checked-in corpus contains no real
user content. Every row explicitly identifies whether it is synthetic or reconstructed.

Run the final FP16 OpenVINO evaluation with:

```bash
scripts/run_evaluation.sh
```

For a fast harness check without loading the model:

```bash
SCAM_TRIAGE_EVALUATION_BACKEND=fake \
SCAM_TRIAGE_EVALUATION_OUTPUT_DIR=/private/tmp/scam-triage-evaluation \
scripts/run_evaluation.sh
```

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
