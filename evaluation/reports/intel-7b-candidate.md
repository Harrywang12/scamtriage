# Candidate model measurement: Qwen2.5-7B-Instruct INT4 on Intel iGPU

**The shipped app runs Qwen2.5-1.5B-Instruct INT4. Nothing in this file describes shipped-product
behaviour.** This is a candidate measurement of a larger model through the identical evaluation
harness, on the same corpus, the same Stage 1 runner and the same `GPU.0`, to test one claim from
`evaluation/reports/error-analysis.md` §9: that the false positives are a model-capacity limit
rather than a prompt-wording problem. Model choice is Harry's. This file is evidence for that
decision, not a change to anything.

**The test was requested at 3B. There is no official 3B build.** The OpenVINO organisation on
Hugging Face publishes Qwen2.5-Instruct at 1.5B, 7B and 14B, plus a Coder-3B, and no
`Qwen2.5-3B-Instruct` OpenVINO conversion at any precision. This was checked against the Hub API
before anything was downloaded, not assumed. Every `Qwen2.5-3B-Instruct` INT4 OpenVINO build on the
Hub is a third-party upload with single-digit or low-double-digit download counts, which fails the
"official pre-converted build" bar the task set. The 7B is the next official size up and it answers
the capacity question more decisively than a 3B would have.

**No download was needed.** `OpenVINO/Qwen2.5-7B-Instruct-int4-ov` was already on this machine from
the 2026-08-03 spike, outside the repository and not a git candidate.

## Provenance

| | 1.5B (ships) | 7B (candidate) |
|---|---|---|
| Hugging Face repo | `OpenVINO/Qwen2.5-1.5B-Instruct-int4-ov` | `OpenVINO/Qwen2.5-7B-Instruct-int4-ov` |
| revision (commit sha) | `4d14c299e35d8b74e3471f9e92bd1377fae50736` | `51f38f02586876c08ca2a604224da20ea61685b8` |
| local path | `…\prototype\models\qwen2.5-1.5b-int4-ov` | `…\prototype\models\qwen2.5-7b-int4-ov` |
| model files | 16 files, 935,999,480 bytes | 16 files, **4,482,725,445 bytes** |
| including HF download metadata | 35 files, 936,004,016 bytes | 35 files, 4,482,729,980 bytes |
| NNCF weight compression | INT4_SYM, ratio 1, group_size 128 | INT4_ASYM, ratio 1, group_size 128 |

The 1.5B figure of 936,004,016 is the one the claims audit measured, and it counts the
`.cache/huggingface` download metadata; the 16-file figure is the model itself. Both are given so
the comparison is like for like. The local 7B revision was verified against the Hub's current
`sha` for that repo and matches. The two builds differ in quantization mode, symmetric versus
asymmetric, which is the OpenVINO organisation's own default at each size and not a choice made
here. It is a confound worth naming: some of the difference below could be quantization rather than
parameter count.

**Network use.** The Hub API was queried to establish the 3B's absence and to verify the 7B
revision. No production path was touched and nothing was downloaded. Adapter state is recorded at
the start and end of both runs in their `run.log` headers. Unlike `intel-measurement.md`, **these
runs make no offline claim** and should not be cited for one.

## Method

Both runs used the committed harness. The entry point is an off-tree copy of
`scripts/run_evaluation_windows.py` with one addition: it also binds `knowledge_path`, which
`OpenVINOModelBackend` already accepts and which `server.py:66-73` passes in production but
`run_evaluation.py:55` does not. That divergence is the subject of `error-analysis.md` §9. The
runner is preserved verbatim in the raw directory as `run_candidate_eval.py`; it is deliberately
not committed as a repository script, because it is a measurement instrument for a candidate model
and must not become a second supported entry point in Harry's tree.

Everything else is unchanged: `evaluation/corpus.jsonl`, `scripts/windows_stage1_runner.cmd`,
`--backend openvino`, `SCAM_TRIAGE_OV_DEVICE=GPU.0`. Both runs exited 0.

Raw output: `evaluation/reports/raw/intel-7b-candidate-20260808-082853Z/`, with `noknowledge/` and
`knowledge/` subdirectories each holding `evaluation-report.json`, `evaluation-report.md` and
`run.log`.

**Stage 1 was verified identical across all four runs** before any comparison was made: the same
90 ids, the same expected labels, and the same `stage1_fired_categories` per row. The gate is
deterministic and model-independent, so every difference below is Stage 2.

**Scoring.** Positive = SCAM or SUSPICIOUS, per `HANDOFF.md` §9 D2. 61 positive rows, 29 negative.

**One asymmetry to declare.** The 1.5B knowledge-pack column comes from the off-tree run described
in `error-analysis.md` §9, because no committed harness run of that configuration exists. Its
baseline reproduced the committed run exactly (TP 59, FP 15, TN 14, FN 2) before anything was
concluded from it, and the knowledge corpus run was repeated end to end and reproduced its own
totals. The other three columns are harness runs. That is why latency, attempts and JSON validity
are reported for three runs and not four.

## 1. The headline: model on every row, no gate routing

| model | knowledge | TP | FP | TN | FN | P | R | F1 | FPR | exact verdict | SUSPICIOUS |
|---|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| 1.5B | off | 59 | 15 | 14 | 2 | 79.7% | 96.7% | 87.4% | 51.7% | 58.9% | 0 |
| 1.5B | on | 21 | 2 | 27 | 40 | 91.3% | 34.4% | 50.0% | **6.9%** | 46.7% | 1 |
| **7B** | **off** | 61 | 10 | 19 | **0** | **85.9%** | **100.0%** | **92.4%** | 34.5% | **70.0%** | 7 |
| **7B** | **on** | 61 | 15 | 14 | **0** | 80.3% | **100.0%** | 89.1% | 51.7% | 63.3% | 9 |

Verdict distributions:

| run | SCAM | SUSPICIOUS | SAFE | UNCERTAIN |
|---|---:|---:|---:|---:|
| 1.5B off | 74 | 0 | 14 | 2 |
| 1.5B on | 22 | 1 | 67 | 0 |
| 7B off | 64 | 7 | 18 | 1 |
| 7B on | 67 | 9 | 13 | 1 |

**Without the knowledge pack the 7B is better on every metric.** Precision 85.9% against 79.7%,
recall 100.0% against 96.7%, F1 92.4% against 87.4%, and a false-positive rate 17 points lower.
Exact three-way verdict accuracy rises from 53/90 to 63/90.

**With the knowledge pack the picture inverts, and this is the most important finding in the file.**

## 2. The knowledge pack does the opposite thing to the two models

At 1.5B the knowledge pack is a brake: it moves the false-positive rate from 51.7% to 6.9% and
costs 38 true positives, recall falling from 96.7% to 34.4%. At 7B it is an accelerant: the
false-positive rate moves the wrong way, from 34.5% to 51.7%, and recall does not move because it
is already 100%.

| | 1.5B | 7B |
|---|---|---|
| effect of the knowledge pack on FPR | 51.7% → **6.9%** | 34.5% → **51.7%** |
| effect on recall | 96.7% → **34.4%** | 100.0% → 100.0% |
| effect on positive verdicts | 74 → 23 | 71 → 76 |
| rows whose verdict it changes | 55 of 90 | 25 of 90 |

The 1.5B and the 7B disagree on 17 of 90 rows without the knowledge pack and on **58 of 90** with
it. The knowledge pack is not a small perturbation on either model and it is not the same
intervention on both.

**Consequence:** `error-analysis.md` §10 item 1 says the harness and the sidecar must be built the
same way before any evaluation number describes the product. That recommendation stands and gets
stronger. It also acquires a second half: **the knowledge pack has been tuned, implicitly, around
the 1.5B's failure mode.** Its effect on a different model cannot be assumed and must be
re-measured. Nobody should swap the model and keep the knowledge pack without re-running this.

## 3. At the shipped operating point, the trade is stark

Gate threshold >= 2 with the knowledge pack, which is what `InputBroker.swift:176` and
`server.py:66-73` compose:

| | 1.5B (ships) | 7B (candidate) |
|---|---:|---:|
| TP | 13 | **30** |
| FP | **0** | 8 |
| TN | **29** | 21 |
| FN | 48 | **31** |
| Precision | **100.0%** | 78.9% |
| Recall | 21.3% | **49.2%** |
| F1 | 35.1% | **60.6%** |
| False-positive rate | **0.0%** | 27.6% |

**The 7B catches every scam the 1.5B catches, plus 17 more.** The catch sets are nested; there is
no row the 1.5B gets and the 7B misses. The 17 additional catches are `ar-banking-01`,
`ar-delivery-01`, `en-delivery-01`, `en-identity-01`, `en-immigration-02`, `en-job-01`, `en-job-03`,
`en-phishing-01`, `en-phishing-02`, `fr-banking-01`, `fr-delivery-01`, `fr-techsupport-01`,
`pa-delivery-01`, `pa-phishing-01`, `zh-banking-01`, `zh-delivery-01`, `zh-government-01`. These
are exactly the 17 rows `intel-operating-points.md` §5 lists as "model-cleared scams at >= 2",
the shipped pipeline's Stage 2 failures. **The 7B clears none of them.**

**And it forfeits the one number the submission currently rests on.** The 100% precision and 0%
false-positive rate in `HANDOFF.md` §8 and §9 D1 are not a property of the pipeline design. They
are a property of the 1.5B being too conservative to flag anything it has not been shown. A model
with real capacity flags 8 legitimate messages out of 29.

That is the decision, stated plainly: **2.3x the scams caught, in exchange for the zero-false-alarm
story.** It is a genuine trade and it is Harry's to make.

## 4. Stage 2 stops being a source of misses entirely

Across all six 7B operating points, in both knowledge modes, **the model clears zero routed
scams**. Every false negative at every point is a row Stage 1 dropped before the model saw it.

| point | FN total | dropped by the gate | cleared by the model |
|---|---:|---:|---:|
| 7B, any threshold, knowledge off | 7 / 31 / 41 | 7 / 31 / 41 | **0 / 0 / 0** |
| 7B, any threshold, knowledge on | 7 / 31 / 41 | 7 / 31 / 41 | **0 / 0 / 0** |
| 1.5B, >= 2, knowledge on (ships) | 48 | 31 | 17 |

This is the cleanest form of the capacity finding. At 1.5B the misses are split between the gate
and the model; at 7B the gate is the only remaining source. **If the model were swapped, the gate
threshold would become the whole recall story**, and the operating-point map in
`intel-operating-points.md` would need re-reading: for the 7B, threshold 1 with knowledge raises
recall from 49.2% to 88.5%, which is a real 24-row gain rather than the two-row gain it is at 1.5B.

## 5. The declined-purchase bank-alert cluster: still wrong, and worse

`error-analysis.md` §4 identified a legitimate bank alert about a declined CAD 1,260 purchase on
card 4417 as 5 of the 15 raw false positives, wrong in all five languages, and §10 item 7 named it
the first regression test to run against any larger model. Run:

| row | language | fired | 1.5B off | 1.5B on | 7B off | 7B on |
|---|---|---:|---|---|---|---|
| `ar-safe-02` | ar | 0 | SCAM | SCAM | SCAM | SCAM |
| `en-legitimate-banking-01` | en | 2 | SCAM | **SAFE** | SUSPICIOUS | SCAM |
| `fr-safe-03` | fr | 2 | SCAM | **SAFE** | SCAM | SCAM |
| `pa-safe-02` | pa | 2 | SCAM | **SAFE** | SCAM | SCAM |
| `zh-safe-02` | zh-Hans | 2 | SCAM | **SAFE** | SCAM | SUSPICIOUS |
| **false positives in cluster** | | | **5/5** | **1/5** | **5/5** | **5/5** |

**Capacity does not fix this cluster. Only the knowledge pack does, and only on the 1.5B.** The 7B
is wrong on all five in both modes. It softens two of them to SUSPICIOUS, which still scores as a
positive and would still show the user a warning.

This is the strongest counter-evidence in the file to a simple "bigger model, better product"
reading, and it should be quoted alongside section 3 rather than buried. The error analysis
concluded the false positives were a capacity limit; this cluster says that conclusion was too
broad. The cluster is a knowledge problem, not a size problem.

**Half of the empty-evidence problem is fixed.** `error-analysis.md` §2 flagged two false positives
that fire no gate category and would render a SCAM card with an empty red-flag list. The 7B fixes
`pa-safe-01`, calling it SAFE in both modes. `ar-safe-02` is still SCAM in both. So the latent
worst-case UI state survives a model upgrade.

## 6. SUSPICIOUS becomes reachable, and is not yet correct

`error-analysis.md` §7 measured one distinct SUSPICIOUS across 571 generations at 1.5B and
concluded the model collapses a four-way decision into two labels. The 7B does not:

| run | SUSPICIOUS verdicts | on rows labelled SUSPICIOUS | on rows labelled SAFE |
|---|---:|---:|---:|
| 1.5B off | 0 | 0 | 0 |
| 1.5B on | 1 | 0 (it was a SCAM row, downgraded) | 0 |
| 7B off | 7 | 3 | 4 |
| 7B on | 9 | 2 | 7 |

The 7B emits SUSPICIOUS 7 to 9 times per 90 rows against the 1.5B's one in 571. **But most of them
land on legitimate messages.** In the knowledge-on run, 7 of 9 are on SAFE rows, which is the 7B
hedging on ordinary content rather than identifying genuinely borderline scams.

**So the interview answer changes shape but does not become a win.** The honest version: the middle
tier is unreachable at 1.5B and reachable at 7B, and at 7B it is used more as a hedge on safe
content than as a correct borderline call. The corpus's 20 SUSPICIOUS rows remain effectively
unscoreable at both sizes, for different reasons.

## 7. Schema-valid JSON, attempts, and latency

| run | JSON valid | attempts | errors | median | mean | p90 | max | total |
|---|---|---|---:|---:|---:|---:|---:|---:|
| 1.5B, knowledge off | **90/90** | all first attempt | 0 | 2,053 ms | 2,163 ms | 2,875 ms | 3,934 ms | 195 s |
| 7B, knowledge off | **90/90** | all first attempt | 0 | 7,567 ms | 7,905 ms | 9,901 ms | 15,180 ms | 711 s |
| 7B, knowledge on | **90/90** | all first attempt | 0 | **16,503 ms** | 16,831 ms | 25,440 ms | 30,115 ms | 1,515 s |

**Grammar-constrained decoding holds at 7B on the OpenVINO GPU plugin.** 180 more generations, all
schema-valid on the first attempt, no repair retries and no errors. This extends the strongest
configuration-independent claim the Windows lane has, and it now covers a model 4.8x larger.

**The latency is the practical objection.** In the configuration that matches production, knowledge
pack on, the 7B takes a median of **16.5 seconds** per message on the Intel UHD iGPU, with a p90 of
25.4 s and a worst case of 30.1 s. That is 8x the 1.5B's 2.05 s. Model load was 17.3 s cold
(compiling and writing the kernel cache) and 2.4 s warm.

For a shield that reacts to a message on screen, 16.5 seconds is a different product. This is not
an accuracy argument against the 7B, and it is probably the decisive one.

The iGPU held the model without difficulty: `GPU.0` reports 15,542,554,624 bytes available against
4.46 GB of weights, on a machine with 31.7 GB of system memory. **No CPU fallback was needed.**

## 8. The 7B's six-point operating map

Same construction as `intel-operating-points.md`: gate threshold against knowledge, positive =
SCAM or SUSPICIOUS, a scam the gate drops counted as a pipeline miss. Arithmetic on the measured
per-row verdicts of the two runs above.

| threshold | knowledge | routed | TP | FP | TN | FN | P | R | F1 | FPR |
|---|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| >= 1 | off | 77 (86%) | 54 | 9 | 20 | 7 | 85.7% | **88.5%** | **87.1%** | 31.0% |
| >= 2 | off | 39 (43%) | 30 | 6 | 23 | 31 | 83.3% | 49.2% | 61.9% | 20.7% |
| >= 3 | off | 24 (27%) | 20 | 2 | 27 | 41 | **90.9%** | 32.8% | 48.2% | **6.9%** |
| >= 1 | on | 77 (86%) | 54 | 14 | 15 | 7 | 79.4% | **88.5%** | 83.7% | 48.3% |
| >= 2 | on | 39 (43%) | 30 | 8 | 21 | 31 | 78.9% | 49.2% | 60.6% | 27.6% |
| >= 3 | on | 24 (27%) | 20 | 3 | 26 | 41 | 87.0% | 32.8% | 47.6% | 10.3% |

Read against the 1.5B map, three things stand out:

- **For the 7B, knowledge off beats knowledge on at every single threshold.** The reverse is true
  for the 1.5B. If the 7B were adopted, the correct configuration change is to stop sending the
  knowledge pack, not to keep it.
- **The best 7B point on this corpus is >= 1 with knowledge off**: P 85.7%, R 88.5%, F1 87.1%,
  FPR 31.0%. That is more than double the shipped F1 of 35.1%, at a false-positive rate the product
  currently does not have.
- **`>= 3` knowledge off is numerically identical to the 1.5B at the same point** (20 TP, 2 FP,
  90.9% / 32.8% / 48.2% / 6.9%). At a tight enough gate the model stops mattering, because the gate
  is doing the discrimination.

Per language at `>= 2` with knowledge, for completeness only. Per `error-analysis.md` §11.6 these
rest on 7 to 30 positive rows each and separate no language from any other:

| language | n | routed | TP | FP | P | R | FPR |
|---|---:|---:|---:|---:|---:|---:|---:|
| ar | 12 | 4 | 4 | 0 | 100.0% | 50.0% | 0.0% |
| en | 43 | 16 | 11 | 4 | 73.3% | 36.7% | 30.8% |
| fr | 12 | 8 | 6 | 2 | 75.0% | 75.0% | 50.0% |
| pa | 11 | 6 | 5 | 1 | 83.3% | 71.4% | 25.0% |
| zh-Hans | 12 | 5 | 4 | 1 | 80.0% | 50.0% | 25.0% |

## 9. `scam_type` stops collapsing

`intel-accuracy.md` found the 1.5B put 68 of 90 rows into two labels and scored 21/90 against the
corpus's nine types, which was independent evidence for `64b7d8d` dropping it from the UI.

| | labels used | `banking fraud` | `scam_type` correct | harness pass (verdict AND type AND JSON) |
|---|---:|---:|---:|---:|
| 1.5B off | 5 | 42 of 90 | 21/90 | 19/90 |
| 7B off | **7** | **5 of 90** | **40/90** | **38/90** |
| 7B on | 8 | 3 of 90 | 32/90 | 29/90 |

The collapse was a capacity artifact. It does not follow that `scam_type` should return to the UI:
40/90 over nine labels is still weak, and the field is out of the interface for reasons the
error analysis did not challenge. It does mean the "the model can only produce two types" line
should not be used as a general statement about the architecture.

## 10. Recommendation

**For the Aug 10 video: change nothing.** The shipped 1.5B is measured, its raw output is
committed, and the claims audit has been over it. Swapping a model two days before filming would
invalidate every number in the tree and the 16.5 s latency would be visible on camera.

**For Harry, as a data-backed recommendation after the deadline**, in priority order:

1. **The 7B is a materially better classifier and a materially worse experience.** At the shipped
   operating point it catches 30 of 61 scams against 13, a strict superset, and clears zero routed
   scams at any threshold. It costs the 100% precision story (8 false positives) and 8x the
   latency (16.5 s median per message on this iGPU). Both halves are measured and neither is
   negotiable by prompt work.
2. **If the 7B is adopted, turn the knowledge pack off.** It helps the 1.5B and hurts the 7B at
   every threshold measured. This is the concrete form of `error-analysis.md` §10 item 1: the
   knowledge pack is implicitly tuned to one model's failure mode and does not transfer.
3. **The declined-purchase cluster is not a capacity problem.** The 7B is wrong on all five
   language variants in both modes. Whatever fixes it lives in the knowledge pack, which fixed 4
   of 5 at 1.5B. Keep it as the regression test; stop expecting a bigger model to solve it.
4. **Latency is the real blocker, not accuracy.** Before any 7B decision, someone should measure it
   on the actual target silicon rather than this 32-EU UHD part. A machine with an NPU or a
   current Arc iGPU may make this a non-question, and this lane cannot answer that.
5. **A middle size is worth finding.** The interesting configuration is probably between 1.5B and
   7B, and the OpenVINO organisation does not publish one for Qwen2.5. Llama-3.2-3B, Phi-3.5-mini
   (already on this machine) or Qwen3 at a similar size would be the natural next probes.

## 11. Limitations

1. **One run per configuration.** Decoding was shown reproducible for the 1.5B in
   `error-analysis.md` §11.1 across separate processes; that was not re-verified for the 7B. No
   7B number here has been replicated.
2. **Quantization is a confound.** The 1.5B is INT4_SYM and the 7B is INT4_ASYM. Both are the
   publisher's default at that size. Some part of every difference above could be quantization
   rather than parameter count, and this run cannot separate them.
3. **The 1.5B knowledge-on column is an off-tree run**, not a committed harness run, for the reason
   given in Method. Its verdicts were validated against the committed run and reproduced on repeat,
   but it carries no latency, attempts or JSON-validity figures, which is why those tables have
   three rows.
4. **The six-point map is arithmetic on measured per-row verdicts**, not a separately measured
   pipeline, exactly as in `intel-operating-points.md` §10. No end-to-end app run was performed,
   because no Mac was available.
5. **Latency was measured on one machine, at one prompt length distribution, on a 32-EU Intel UHD
   iGPU.** It is not a general statement about the 7B on Intel hardware, and `intel-measurement.md`
   already warns that CPU and iGPU trade places at different prompt lengths.
6. **These runs make no offline claim.** The network was in use this session to verify model
   provenance. Adapter state is recorded in both `run.log` headers; the zero-egress evidence for
   the product remains `intel-measurement.md`.
7. Corpus caveats from `intel-accuracy.md` all still apply: synthetic or reconstructed, authored
   alongside the taxonomy, no native-speaker review of the 33 non-English rows. The 7B was
   evaluated on the same 90 rows that motivated looking for a larger model, with no held-out set.
