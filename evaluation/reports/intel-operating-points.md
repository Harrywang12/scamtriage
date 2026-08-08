# The operating-point map: six configurations, one table

Follow-up to `evaluation/reports/error-analysis.md`. That file established that the shipped
pipeline is two dials in series, the Stage 1 escalation threshold and whether the request carries
the production knowledge pack, and swept each one separately. This file crosses them and reports
all six points together, so the question "is the value we ship the best value available" can be
answered by reading one table instead of composing three.

**This is arithmetic on measured per-row verdicts, not a separately measured pipeline.** The same
caveat as `error-analysis.md` §11.4 applies to every number here, and §11 as a whole still applies:
one run per configuration, a synthetic or reconstructed corpus, no native-speaker review of the 33
non-English rows. No model was run to produce this file.

## The question, answered first

**Threshold >= 1 with the knowledge pack is not worse than the shipped >= 2 with the knowledge pack
on any accuracy metric, and is better on two.** Precision and false-positive rate are identical
(100.0% and 0.0%). Recall rises from 21.3% to 24.6% and F1 from 35.1% to 39.5%. It introduces no
new false positive anywhere.

That is dominance in the table. The cost is outside the table: **86% of content reaches the model
instead of 43%**, roughly double the Stage 2 workload at about 2.05 s median per routed row on
`GPU.0`. So the honest one-line answer is that lowering the threshold to 1 is free in accuracy
terms and is paid for in privacy surface and battery. It is a trade, and the axis it trades on is
the one this product markets.

The magnitude matters too, and it cuts both ways. It is stated in full in section 4.

## Method

Two ingredients, both already on disk, neither re-generated:

1. **Per-row model verdicts.** The no-knowledge run comes from the committed
   `evaluation/reports/raw/intel-accuracy-20260807-205307Z/evaluation-report.json` (90 rows,
   `final_predicted_verdict`). The knowledge-pack run comes from the off-tree corpus run described
   in `error-analysis.md` §9, the one that was repeated end to end and reproduced its own totals
   exactly.
2. **Per-row fired-category counts.** From `stage1_fired_categories` in the same committed report,
   written by `scripts/windows_stage1_runner.py` off the committed gate port. No Stage 1 re-run
   was needed.

The two sources were joined on row id and cross-checked before anything was computed: all 90 ids
match, every `expected_verdict` agrees, every `escalated` flag agrees, and `escalated` equals
`len(fired) >= 2` on all 90 rows, which is what `stage1_gate.py:382` and `HeuristicGate.swift:171`
both implement.

**Scoring.** Positive = SCAM or SUSPICIOUS, per the `HANDOFF.md` §9 D2 recommendation. A row is
routed to the model when its fired-category count meets the threshold; an unrouted row is a
pipeline negative, so **a scam the gate drops is counted as a miss**, not excluded. Of the 90 rows,
61 are positive (41 SCAM, 20 SUSPICIOUS) and 29 are negative (28 SAFE plus `en-lowinfo-01`, whose
expected verdict is UNCERTAIN).

### Validation

The arithmetic reproduces five figures that were computed independently and committed earlier:

| point | this file | already published | source |
|---|---|---|---|
| threshold 0, knowledge off | 79.7 / 96.7 / 87.4 / 51.7 | 79.7 / 96.7 / 87.4 / 51.7 | `intel-accuracy.md` |
| threshold 0, knowledge on | 91.3 / 34.4 / 50.0 / 6.9 | 91.3 / 34.4 / 50.0 / 6.9 | `error-analysis.md` §9 |
| >= 1, knowledge off | 80.0 / 85.2 / 82.5 / 44.8 | 80.0 / 85.2 / 82.5 / 44.8 | `error-analysis.md` §3 sweep |
| >= 2, knowledge off | 82.9 / 47.5 / 60.4 / 20.7 | 82.9 / 47.5 / 60.4 / 20.7 | `error-analysis.md` §3 |
| >= 3, knowledge off | 90.9 / 32.8 / 48.2 / 6.9 | 90.9 / 32.8 / 48.2 / 6.9 | `error-analysis.md` §3 sweep |
| **>= 2, knowledge on** | **100.0 / 21.3 / 35.1 / 0.0**, TP 13 FP 0 TN 29 FN 48 | identical | `error-analysis.md` §3 |

P / R / F1 / FPR, percentages. Nothing was tuned to make these match; they matched on the first
run, which is the evidence that the join and the scoring rule here are the same ones used before.

## 1. The map

90 rows. Positive = SCAM or SUSPICIOUS. A scam dropped by the gate counts as a false negative.

| gate threshold | knowledge | routed | TP | FP | TN | FN | P | R | F1 | FPR |
|---|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| >= 1 | off | 77 (86%) | 52 | 13 | 16 | 9 | 80.0% | **85.2%** | **82.5%** | 44.8% |
| >= 2 | off | 39 (43%) | 29 | 6 | 23 | 32 | 82.9% | 47.5% | 60.4% | 20.7% |
| >= 3 | off | 24 (27%) | 20 | 2 | 27 | 41 | 90.9% | 32.8% | 48.2% | 6.9% |
| >= 1 | **on** | 77 (86%) | 15 | 0 | 29 | 46 | **100.0%** | 24.6% | 39.5% | **0.0%** |
| **>= 2** | **on** | **39 (43%)** | **13** | **0** | **29** | **48** | **100.0%** | **21.3%** | **35.1%** | **0.0%** |
| >= 3 | on | 24 (27%) | 11 | 0 | 29 | 50 | 100.0% | 18.0% | 30.6% | 0.0% |

**Bold row is what ships today** (`InputBroker.swift:176` gates on `escalated`,
`HeuristicGate.swift:171` sets it at `fired.count >= 2`, `server.py:66-73` passes the knowledge
pack).

Three things are visible at once that were not visible in either earlier sweep:

- **The knowledge pack, not the threshold, is what sets the false-positive rate.** Every
  knowledge-on point is 0.0%; every knowledge-off point is 6.9% or worse. The threshold moves FPR
  by a factor of 6 with knowledge off and not at all with it on.
- **The threshold, not the knowledge pack, is what sets the routing volume.** That is the privacy
  and battery dial, and it is orthogonal to the accuracy dial.
- **The two dials are not independent in recall, and they pull opposite ways.** Loosening the gate
  adds 23 true positives with knowledge off and 2 with it on. The knowledge pack absorbs almost
  everything the gate lets through.

## 2. Why every knowledge-on point has a 0.0% false-positive rate

This is not luck and it is not the threshold doing the work.

Across all 90 rows, the knowledge-pack model returns a positive verdict on exactly **two** of the
29 negative rows: `ar-safe-02` (SCAM, confidence 0.99) and `pa-safe-01` (SCAM, confidence 0.97).
Those are precisely the two rows `error-analysis.md` §2 flagged as firing **zero** gate categories,
the ones whose result card would show an empty evidence list.

Because they fire nothing, they are excluded at threshold 1, 2 and 3 alike. **The gate's only
contribution to the 0% false-positive rate is refusing to route the two rows it read correctly and
the model reads wrongly**, and threshold 1 is already sufficient for that. Threshold 0, running
the model on every row, is the only knowledge-on configuration with a non-zero FPR, and its two
false positives are exactly those two rows.

This also means the 0% figure is fragile in a specific, nameable way rather than generally: it
survives any threshold >= 1, and it fails the moment Stage 2 is asked to judge content the gate
saw nothing in.

## 3. What moving from >= 2 to >= 1 actually changes

Lowering the threshold can only add routed rows, never remove them, so the >= 1 row set is a strict
superset of the >= 2 row set. **38 additional rows** are routed: 24 positive, 14 negative.

| what the knowledge-pack model returns on the 38 newly routed rows | count |
|---|---:|
| the 14 negatives → SAFE | **14 of 14** |
| the 24 positives → SCAM | 2 |
| the 24 positives → SAFE | 22 |

So the recall gain is structural (more rows routed can only help recall) and the FPR result is
empirical: **all 14 extra negative rows came back SAFE, none came back positive.** That is a
14-for-14 observation, not a coin flip on two rows, and it is the load-bearing evidence that
threshold 1 does not cost precision here.

The same 14 negative rows are what makes the knowledge-off column behave differently, and it is a
useful internal check: without the knowledge pack the model calls 7 of those 14 SCAM and one
UNCERTAIN, which is exactly the 6 → 13 jump in the knowledge-off false-positive count between
`>= 2` and `>= 1`.

The two scams gained are both English SCAM rows that fire exactly one category (`money`):

| row | expected | fired | verdict, knowledge on |
|---|---|---|---|
| `en-delivery-02` | SCAM | `money` | SCAM |
| `en-prize-01` | SCAM | `money` | SCAM |

For symmetry, tightening to >= 3 loses two: `fr-government-02` and `pa-rental-01`, the second of
which is the single SUSPICIOUS verdict this model has ever produced.

## 4. How much of this to believe

The dominance is real arithmetic and the two halves of it deserve different amounts of trust.

**The recall gain is 2 rows out of 61.** `error-analysis.md` §11.1 says differences of one or two
rows should not be read as meaningful, and that warning applies here. 24.6% and 21.3% are not
distinguishable results on this corpus. Nobody should claim threshold 1 "catches more scams" as a
measured finding.

**The precision result is stronger than the recall result.** It rests on 14 negative rows all
returning SAFE, plus the mechanical explanation in section 2 for why the two failing negatives are
unreachable at any threshold >= 1. That is worth more than the recall delta.

**Combining them: the defensible statement is that threshold 1 with the knowledge pack is not worse
than threshold 2 with the knowledge pack on this corpus, and it costs double the routing volume.**
It is not "strictly better shipped configuration" in any sense a judge would let stand, because the
only metric it improves is the one whose margin is inside the noise floor, and the metric it
worsens is not in the table.

## 5. False positives and false negatives at every point

### Knowledge on

| point | false positives | false negatives |
|---|---|---|
| >= 1 | **none** | 46: 7 dropped by the gate, 39 cleared by the model |
| >= 2 (ships) | **none** | 48: 31 dropped by the gate, 17 cleared by the model |
| >= 3 | **none** | 50: 41 dropped by the gate, 9 cleared by the model |

The composition flips as the threshold falls. At >= 3 the gate is the whole problem; at >= 1 the
model is. **Loosening the gate does not recover the recall, it relocates the blame**, which is the
same conclusion `error-analysis.md` §9 reached from the other direction, now visible as a trend.

**Gate-dropped scams at >= 1** (7): `ar-rental-01`, `browser-phish-01-ocr`, `en-banking-01`,
`en-romance-01`, `en-techsupport-01`, `fr-job-01`, `zh-customs-01`. All seven fire zero categories.

**Gate-dropped scams at >= 2** (31), the shipped configuration's largest failure class:
`ar-crypto-01`, `ar-job-01`, `ar-rental-01`, `ar-techsupport-01`, `browser-phish-01-dom`,
`browser-phish-01-ocr`, `en-banking-01`, `en-crypto-01`, `en-delivery-02`, `en-emergency-01`,
`en-grant-01`, `en-job-02`, `en-job-04`, `en-loan-01`, `en-prize-01`, `en-rental-01`,
`en-rental-02`, `en-romance-01`, `en-sim-01`, `en-techsupport-01`, `en-techsupport-02`,
`en-utility-01`, `en-vendor-01`, `fr-emergency-01`, `fr-job-01`, `pa-emergency-01`, `pa-job-01`,
`zh-customs-01`, `zh-job-01`, `zh-rental-01`, `zh-techsupport-01`.

**Model-cleared scams at >= 2** (17): `ar-banking-01`, `ar-delivery-01`, `en-delivery-01`,
`en-identity-01`, `en-immigration-02`, `en-job-01`, `en-job-03`, `en-phishing-01`, `en-phishing-02`,
`fr-banking-01`, `fr-delivery-01`, `fr-techsupport-01`, `pa-delivery-01`, `pa-phishing-01`,
`zh-banking-01`, `zh-delivery-01`, `zh-government-01`.

### Knowledge off

| point | false positives | false negatives |
|---|---|---|
| >= 1 | 13 | 9: 7 gate, 2 model |
| >= 2 | 6 | 32: 31 gate, 1 model |
| >= 3 | 2 | 41: 41 gate, 0 model |

**>= 1, knowledge off** (13 FPs): `ar-safe-03`, `ar-safe-04`, `en-legitimate-banking-01`,
`en-legitimate-customs-01`, `en-legitimate-employer-01`, `en-legitimate-immigration-01`,
`en-legitimate-school-01`, `en-legitimate-utility-01`, `fr-safe-03`, `fr-safe-04`, `pa-safe-02`,
`pa-safe-03`, `zh-safe-02`.

**>= 2, knowledge off** (6 FPs): `en-legitimate-banking-01`, `en-legitimate-immigration-01`,
`fr-safe-03`, `fr-safe-04`, `pa-safe-02`, `zh-safe-02`.

**>= 3, knowledge off** (2 FPs): `en-legitimate-immigration-01`, `fr-safe-04`.

**>= 1, knowledge off** false negatives (9): gate `ar-rental-01`, `browser-phish-01-ocr`,
`en-banking-01`, `en-romance-01`, `en-techsupport-01`, `fr-job-01`, `zh-customs-01`; model
`en-rental-02`, `pa-delivery-01`.

The gate-dropped sets are model-independent and knowledge-independent, so the lists printed under
"Knowledge on" are the same here. **>= 2, knowledge off** is those 31 rows plus `pa-delivery-01`,
which the model cleared. **>= 3, knowledge off** is 41 rows dropped by the gate and none cleared by
the model: the 31 from `>= 2`, plus `pa-delivery-01`, plus the nine the tighter gate newly discards
after the model had caught them (`en-immigration-02`, `en-job-01`, `en-job-03`, `en-phishing-02`,
`fr-delivery-01`, `fr-government-02`, `fr-techsupport-01`, `pa-rental-01`, `zh-banking-01`).

## 6. The declined-purchase cluster across the map

`error-analysis.md` §4 identified one message, a legitimate bank alert about a declined CAD 1,260
purchase on card 4417, as 5 of the 15 raw false positives, wrong in all five languages. Here is
how each operating point handles it:

| row | language | fired | knowledge off | knowledge on |
|---|---|---:|---|---|
| `en-legitimate-banking-01` | en | 2 | SCAM | SAFE |
| `fr-safe-03` | fr | 2 | SCAM | SAFE |
| `pa-safe-02` | pa | 2 | SCAM | SAFE |
| `zh-safe-02` | zh-Hans | 2 | SCAM | SAFE |
| `ar-safe-02` | ar | **0** | SCAM | **SCAM** |

Four of the five fire exactly two categories, so **they are routed at threshold 1 and 2 and dropped
only at 3.** The gate cannot save this cluster at the shipped threshold; the knowledge pack does,
in four of five languages. The Arabic row is saved by the gate at every threshold >= 1 and by
nothing at threshold 0. It is one of the two rows from section 2.

**Consequence for filming, unchanged from `HANDOFF.md` §9 D4:** do not film a declined-purchase or
fraud-alert message in any configuration, and do not film `ar-safe-02` or `pa-safe-01`.

## 7. Per-language, for the two candidate knowledge-on points

| language | n | positives | routed >= 1 | TP >= 1 | R >= 1 | routed >= 2 | TP >= 2 | R >= 2 |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| ar | 12 | 8 | 9 | 2 | 25.0% | 4 | 2 | 25.0% |
| en | 43 | 30 | 38 | 6 | 20.0% | 16 | 4 | 13.3% |
| fr | 12 | 8 | 10 | 3 | 37.5% | 8 | 3 | 37.5% |
| pa | 11 | 7 | 10 | 3 | 42.9% | 6 | 3 | 42.9% |
| zh-Hans | 12 | 8 | 10 | 1 | 12.5% | 5 | 1 | 12.5% |

Precision is 100.0% and FPR 0.0% in every language at both thresholds. The entire recall gain from
threshold 1 lands in English, because both gained rows are English. Per `error-analysis.md` §11.6
these per-language figures rest on 7 to 30 positive rows each and **separate no language from any
other**; they are printed for completeness, not as a ranking.

## 8. What the shipped configuration catches, at each threshold

The 13 end-to-end catches at the shipped point are 12 government or immigration impersonation
messages plus `pa-rental-01`. Widening or tightening the gate does not change that character:

| threshold, knowledge on | caught |
|---|---|
| >= 1 (15) | the 13 below, plus `en-delivery-02` and `en-prize-01` |
| >= 2 (13, ships) | `ar-government-01`, `ar-immigration-01`, `en-government-01`, `en-government-02`, `en-government-03`, `en-immigration-01`, `fr-government-01`, `fr-government-02`, `fr-immigration-01`, `pa-government-01`, `pa-immigration-01`, `pa-rental-01`, `zh-immigration-01` |
| >= 3 (11) | the 13 minus `fr-government-02` and `pa-rental-01` |

**The archetype finding survives the whole sweep.** At every knowledge-on threshold this is a
high-precision detector for government and immigration impersonation, in all five languages. That
is a property of the model and the knowledge pack, not of the gate setting, which strengthens the
claim rather than weakening it: it is not an artifact of one lucky threshold.

## 9. Recommendation

**Change nothing before Aug 10**, which is `HANDOFF.md` §9 D5 unchanged and for the same reason:
re-tuning the gate two days before filming invalidates every number measured so far, and the
measured gain is two rows.

**For Harry, after the deadline**, the map supports a narrower and better-evidenced version of
`error-analysis.md` §10 item 3. The threshold decision is not "recall versus false alarms" once the
knowledge pack is on. It is "recall versus how much screen content reaches the model," because
the false-alarm axis is flat at zero across the whole range. That reframes it as a privacy and
battery decision with a small, uncertain recall upside, which is a much easier decision to make
deliberately and to defend in an interview.

## 10. Limitations

1. Everything in this file is arithmetic composed from measured per-row verdicts, not a run of the
   assembled Swift-plus-sidecar product. `error-analysis.md` §11.4 and §11.7 apply verbatim. No
   end-to-end app run was performed, because no Mac was available.
2. The knowledge-pack per-row verdicts come from an off-tree run, not from a committed harness run,
   because `run_evaluation.py:55` builds the backend without a knowledge path. That run was
   repeated end to end and reproduced its own totals exactly, and decoding was separately shown
   reproducible on 11 identically-prompted rows across separate processes.
3. The threshold sweep assumes the only effect of the threshold is which rows reach Stage 2. That
   is what `InputBroker.swift:176` implements today. It would stop being true if the gate's output
   ever entered the prompt, which `error-analysis.md` §1 shows it currently does not.
4. Six operating points were scored against the same 90 rows that motivated looking at them. No
   held-out set exists. The recall differences between adjacent knowledge-on thresholds are 2 rows
   and should not be read as meaningful. The differences between knowledge on and off are 9 to 37
   true positives and 2 to 13 false positives depending on threshold, and those should.
5. Corpus caveats from `intel-accuracy.md` all still apply: synthetic or reconstructed, authored
   alongside the taxonomy, no native-speaker review of the 33 non-English rows.
