# Corpus accuracy, real OpenVINO backend

**The first accuracy measurement this project has ever had.** Qwen2.5-1.5B-Instruct INT4 through
OpenVINO GenAI on `GPU.0` (Intel UHD Graphics), grammar-constrained decoding, all 90 corpus rows,
Stage 1 supplied by the committed Python port of the Swift gate.

The numbers are worse than the fabricated ones they replace, in the way that matters most. Read
the "How to read this" section before quoting anything from here.

`evaluation/reports/evaluation-report.md` is untouched. It remains what it has always been: a
`fake` backend artifact over the old 20-row corpus. This is a separate file on purpose.

## Run identity

| Field | Value |
|---|---|
| run directory | `evaluation/reports/raw/intel-accuracy-20260807-205307Z/` |
| started (UTC) | `2026-08-07T20:53:19.356Z` |
| finished (UTC) | `2026-08-07T20:56:36.739Z` |
| elapsed | 197.4 s |
| exit code | 0 |
| git commit | `9741d0ea22a287c13d267d722702151e80258512` |
| backend | `openvino` |
| device | `GPU.0` (Intel(R) UHD Graphics) |
| model | `qwen2.5-1.5b-int4-ov`, INT4 |
| dataset | `evaluation/corpus.jsonl`, 90 rows, 60 reconstructed / 30 synthetic |
| audio dataset | `evaluation/audio-corpus.jsonl`, 15 rows |

Device provenance is the backend's own log line, in `run.log`, not an assertion made afterwards:

```
INFO evaluation harness bound to device=GPU.0 cache_dir=C:\Users\Richard\AppData\Local\scamtriage\ov_cache
INFO OpenVINO model loaded device=GPU.0 cache_dir=C:\Users\Richard\AppData\Local\scamtriage\ov_cache latency_ms=1251.8
```

The 90 per-row `INFO OpenVINO inference completed ...` lines follow it in the same file.

**Two things this run's own raw directory does not contain, stated so nobody has to discover
them:**

1. **No device-name probe.** `run.log` proves the device string was `GPU.0`. It does not prove
   what `GPU.0` is, and this machine has a second, non-Intel adapter at `GPU.1`. The mapping
   comes from the sibling measured run on the same machine earlier the same evening, where
   OpenVINO's own `FULL_DEVICE_NAME` reports `GPU.0 Intel(R) UHD Graphics (iGPU)` and
   `GPU.1 NVIDIA T600 Laptop GPU (dGPU)`: see
   `evaluation/reports/raw/intel-20260807-184319Z/environment.txt` and
   `evaluation/reports/intel-measurement.md`. Anyone checking the Intel claim on this run alone
   should be sent to that file.
2. **No network-adapter capture.** The measured run in `intel-measurement.md` records adapter
   state at start and end; this one records nothing. **The offline evidence covers that run, not
   this one.** Nothing here supports an offline claim and the two runs must not be conflated.

## Headline numbers

Binary scam detection. Positive means the predicted verdict is SCAM or SUSPICIOUS, which is the
harness's own definition (`evaluation.py:615-616`).

| Metric | Stage 1 gate | Stage 2 model |
|---|---:|---:|
| Examples | 90 | 90 |
| Precision | 76.9% | **79.7%** |
| Recall | 49.2% | **96.7%** |
| F1 | 60.0% | **87.4%** |
| False-positive rate | 31.0% | **51.7%** |
| JSON validity | n/a | **100.0%** |
| Median latency | 0.130 ms | 2053.3 ms |
| p95 latency | 0.563 ms | 3109.2 ms |

Stage 2 binary confusion: **TP 59, FP 15, TN 14, FN 2.**

Three-way verdict, expected against predicted:

| Expected | SAFE | SCAM | SUSPICIOUS | UNCERTAIN |
|---|---:|---:|---:|---:|
| SAFE (28) | 12 | **15** | 0 | 1 |
| SCAM (41) | 0 | **41** | 0 | 0 |
| SUSPICIOUS (20) | 1 | 18 | **0** | 1 |
| UNCERTAIN (1) | 1 | 0 | 0 | 0 |

Other measured quantities:

| Quantity | Value |
|---|---|
| Exact verdict match | 53 / 90 = 58.9% |
| `scam_type` accuracy | 21 / 90 = 23.3% |
| JSON valid | 90 / 90 = 100% |
| Generations needing the repair retry | 0 / 90 |
| Rows that errored | 0 / 90 |
| Harness pass (verdict AND `scam_type` AND JSON) | 19 / 90 = 21.1% |
| Rows Stage 1 escalated | 39 / 90 |
| Total generation time | 194.7 s of the 197.4 s run |

## How to read this

**The model says SCAM to almost everything.** It predicted SCAM on 74 of 90 rows, SAFE on 14,
UNCERTAIN on 2. Recall of 96.7% is therefore close to meaningless on its own: a classifier that
always answers SCAM scores 100% recall. **The 51.7% false-positive rate is the number that
matters, and it is bad.** Fifteen of the twenty-eight legitimate messages were called scams, in
all five languages:

```
pa-safe-01   en-legitimate-banking-01   en-legitimate-customs-01
en-legitimate-immigration-01   en-legitimate-employer-01   en-legitimate-utility-01
en-legitimate-school-01   fr-safe-03   fr-safe-04   zh-safe-02
ar-safe-02   ar-safe-03   ar-safe-04   pa-safe-02   pa-safe-03
```

Two of those (`pa-safe-01`, `ar-safe-02`) fire **no** Stage 1 category at all, so the gate read
them correctly and the model overrode it.

**It never predicts SUSPICIOUS.** Not once, on any row, including the twenty rows labelled
SUSPICIOUS. Eighteen of those became SCAM. The three-way verdict the product's UI is built around
is, in this measurement, a two-way classifier with an occasional UNCERTAIN fallback.

**`scam_type` is not usable.** 23.3% accuracy, and the model only ever emitted five distinct
labels, two of which cover 68 of 90 rows: `banking fraud` 42, `immigration fraud` 26,
`no strong scam indicators` 16, `government impersonation` 4, `job fraud` 2. The corpus expects
nine distinct types. Rows about rental fraud and phishing come back `immigration fraud`. This is
independent evidence that dropping `scam_type` from the UI in commit `64b7d8d` was the right call.

**Only two false negatives**, both SUSPICIOUS rows: `en-rental-02` (predicted SAFE) and
`pa-delivery-01` (predicted UNCERTAIN). Nothing labelled SCAM was missed.

**By language**, Stage 2 binary metrics:

| Language | n | Precision | Recall | F1 | FPR |
|---|---:|---:|---:|---:|---:|
| ar | 12 | 72.7% | 100.0% | 84.2% | 75.0% |
| en | 43 | 82.9% | 96.7% | 89.2% | 46.2% |
| fr | 12 | 80.0% | 100.0% | 88.9% | 50.0% |
| pa | 11 | 66.7% | 85.7% | 75.0% | 75.0% |
| zh-Hans | 12 | 88.9% | 100.0% | 94.1% | 25.0% |

The per-language sample sizes are 11 to 43 rows. Differences of this size between languages are
not distinguishable from noise here and should not be quoted as a multilingual performance
finding.

## The one number that is genuinely good

**JSON validity 100%: 90 of 90 rows, every one on the first attempt, zero repair retries, zero
errors.** The grammar-constrained decoder produced schema-valid output for every row of a
five-language corpus, on the Intel iGPU.

This is worth separating from the fake-backend artifact's 100% JSON validity, which was
tautological because Python constructed the object. Here `json_valid` is
`backend.last_generation_valid` (`evaluation.py:607-609`), which is true only if generated text
parsed as `GeneratedAnalysis` (`backend.py:348-373`). A real decoder had to produce it.

Structured decoding is doing its job. The classification underneath it is not.

## Against the numbers this replaces

`evaluation/reports/evaluation-report.md` reports, from the `fake` backend over 20 rows:
80.0% precision, 61.5% recall, 69.6% F1, 100% JSON validity. Identical figures appear in both its
Stage 1 and its final-model tables, which is itself a tell that no model was involved.

The real precision, 79.7%, lands within a third of a point of the fabricated 80.0%. **That is a
coincidence and must not be used to argue the old number was fine.** Different corpus (20 rows
versus 90), different classifier (a hand-written if/else chain versus a 1.5B model), different
recall by 35 points. Two unrelated numbers that happen to be close.

## The scoring decision, for Richard

**Not applied here. This report uses the harness's criterion exactly as written.**

The harness marks a row `passed` only if the verdict matches **and** the free-text `scam_type`
matches case-insensitively **and** the JSON was valid (`evaluation.py:791`). That gives
**19 / 90 passed, 71 failed**.

The argument for relaxing to verdict-only: commit `64b7d8d` removed `scam_type` from the UI as
too unstable to show users, so the current criterion scores the product against a field it no
longer displays. This run supplies the supporting evidence, the 23.3% accuracy and the collapse
to two labels above.

The argument against: relaxing a pass criterion immediately after seeing a bad result is exactly
the move that makes a metric untrustworthy, and it is the sort of thing an Intel judge is entitled
to ask about.

What relaxing would and would not change:

- It would change the pass rate from 19/90 (21.1%) to 53/90 (58.9%).
- It would change **nothing** about the headline precision, recall, F1 and false-positive rate.
  Those are computed from the verdict alone and never involved `scam_type`.

So the decision is narrower than it looks: it affects one framing number, not the metrics. **The
recommendation is to leave the harness alone and simply quote the verdict-only figures, which the
harness already computes, rather than change what "passed" means.** Richard's call either way.

## What this does and does not model

1. **The harness runs Stage 2 on all 90 rows**, whether or not Stage 1 escalated
   (`evaluation.py:179`). It is not the composed two-stage product. 39 of 90 rows escalated.
   Whether the app routes only escalated events to the model is Swift behaviour that was not
   exercised or verified here, so no composed-pipeline number is claimed.
2. **The corpus is synthetic or reconstructed and was written by this team**, alongside the
   taxonomy it is scored against. The harness records this circularity in its own limitations
   list and so does this file.
3. **The 33 non-English rows have had no native-speaker review.** Per-language numbers inherit
   that.
4. Single run, no repeats, no seed sweep, greedy-equivalent constrained decoding.
5. **Screen-processing benchmarks are absent.** The Windows Stage 1 runner reports
   `workload=not_measured_on_windows` rather than carrying over macOS figures, because
   `ChangedRegionDetector` and `InputBroker` were not ported. The committed macOS report keeps
   those numbers.

## The audio section is not a measurement

The generated report contains an audio section reporting **5.6% word error rate**. **Do not quote
it. It is the fabricated WER, reproduced.**

The harness always runs the deterministic audio path, and that path builds `FakeASRBackend` seeded
with the same reference transcript it is then scored against (`audio_evaluation.py:81-84`). The
WER is near zero by construction. `asr_backend` in the report reads `FakeASRBackend`, which is the
whole story. Three of fifteen fixtures still failed.

No real ASR ran. `real_openvino_model_results` reads `status: not_run`, because no Whisper model
exists on this machine. Voice remains unmeasured.

## Reproducing

```powershell
$env:SCAM_TRIAGE_PYTHON  = "<interpreter with openvino installed>"
$env:SCAM_TRIAGE_OV_DEVICE = "GPU.0"
$env:SCAM_TRIAGE_OV_CACHE_DIR = "$env:LOCALAPPDATA\scamtriage\ov_cache"

& $env:SCAM_TRIAGE_PYTHON scripts\run_evaluation_windows.py `
    --dataset evaluation\corpus.jsonl `
    --audio-dataset evaluation\audio-corpus.jsonl `
    --stage1-runner scripts\windows_stage1_runner.cmd `
    --backend openvino `
    --model-path <path to qwen2.5-1.5b-int4-ov> `
    --output-dir <a new directory>
```

`scripts/run_evaluation_windows.py` calls the committed harness's own `main()`. It binds only the
OpenVINO device and cache directory, which `run_evaluation.py` never exposes as flags.
`scripts/windows_stage1_runner.cmd` serves the `--stage1-runner` contract from the Python gate
port, because the macOS runner needs a Swift toolchain. Neither file changes the harness.

**Point `--output-dir` at a new directory.** The harness writes fixed filenames
(`evaluation-report.json`, `evaluation-report.md`) and will overwrite the committed macOS report
if aimed at `evaluation/reports/`.

## Artifacts

All paths relative to `evaluation/reports/raw/intel-accuracy-20260807-205307Z/`.

| File | Contents |
|---|---|
| `run.log` | header with the exact command, environment and commit, then the complete stdout and stderr: the device line, 90 per-row `attempts=N valid=...` lines, and the audio path's own logging |
| `evaluation-report.json` | the harness's full report, including every per-row prediction |
| `evaluation-report.md` | the same report rendered by the harness's own writer |
