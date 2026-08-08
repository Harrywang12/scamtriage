# Error analysis: why the numbers came out the way they did

Follow-up to `evaluation/reports/intel-accuracy.md`. That file reports what the model did.
This one explains it, and answers the three questions the result raised: does the Stage 1 gate
bias the model toward SCAM, can the model ever say SUSPICIOUS, and is there a cheap change that
fixes the false-positive rate.

**This analysis postdates the claims audit** that produced commit `2348be1`. Nothing here was
reviewed by that audit. Every number below was produced tonight and is stated with the run it
came from.

## Method

Analysis and experiments ran off-tree, in a scratch directory, importing the committed backend
unchanged. **No repository file was modified, and no prompt change is committed.** The prompt
variants in the experiments section exist only as measurements; they are recommendations for
Harry to apply on his side, not edits to his code.

The off-tree harness was validated against the committed run before anything was concluded from
it. Running it with no changes reproduced `intel-accuracy.md` exactly:

| | committed run | off-tree baseline |
|---|---|---|
| TP / FP / TN / FN | 59 / 15 / 14 / 2 | 59 / 15 / 14 / 2 |
| Precision / Recall / FPR | 79.7% / 96.7% / 51.7% | 79.7% / 96.7% / 51.7% |
| Exact verdict | 58.9% | 58.9% |
| Verdicts | SCAM 74, SAFE 14, UNCERTAIN 2 | SCAM 74, SAFE 14, UNCERTAIN 2 |

All deltas below are measured against that baseline, on `GPU.0`, same model, same corpus.

**Decoding is reproducible.** Eleven corpus rows received a byte-identical prompt in two
different variant runs, in separate processes. All eleven returned the same verdict, with zero
disagreements. The differences reported below are prompt effects, not sampling noise.

## 1. The gate does not bias the model. It cannot.

**The question was whether prepopulated Stage 1 gate data pushes the model toward SCAM. It does
not, because the model never sees it.**

`_messages` (`backend.py:402-459`) assembles the request from `task`, `input_source` and
`untrusted_text`, plus optional knowledge and audio blocks. `categories_from_gate` and
`gate_evidence` appear nowhere in it. They are consumed only after generation, by
`_red_flags_from_gate` (`backend.py:466,476-506`), to build the quotes the result card displays.

There is a correlation in the data, and it is not causation: rows the gate escalated were called
SCAM 89.7% of the time (35/39) against 76.5% (39/51) for rows it did not. Restricted to rows
whose true label is SAFE, 6 of 9 escalated rows were called SCAM against 9 of 19 non-escalated.
Both stages are reacting to the same surface features. Neither is reading the other.

**Consequence for the demo:** there is no prompt-injection-style bias to remove here, and an
engineer asking "doesn't your regex output contaminate your classifier?" has a clean answer with
a line number.

## 2. The model does not write red flags, and two false positives would show none

`GeneratedAnalysis` (`backend.py:179-193`) has four fields: `verdict`, `scam_type`, `next_step`,
`confidence`. No prose, no quotes. Every red flag on the card comes from the gate.

That is a deliberate and good design, but it has an edge case this run exposed. Two false
positives fire **no** gate category at all:

| row | language | gate fired | verdict | red flags the card would show |
|---|---|---|---|---|
| `pa-safe-01` | pa | nothing | SCAM | **0** |
| `ar-safe-02` | ar | nothing | SCAM | **0** |

In the shipped app these two never reach the model (see next section), so this is latent rather
than live. It is worth knowing before someone demos the sidecar directly: a SCAM verdict with an
empty evidence list is the worst thing this UI can render.

## 3. The measured 51.7% is not the product's false-positive rate

`InputBroker.swift:176` reads `guard gateResult.escalated else { ... route: .noAnalysis }`.
**Stage 2 runs only when the gate escalates.** The harness runs it on all 90 rows
(`evaluation.py:179`). The two are different systems.

| configuration | P | R | F1 | FPR |
|---|---:|---:|---:|---:|
| Stage 2 on every row, no knowledge (what was measured) | 79.7% | 96.7% | 87.4% | **51.7%** |
| Stage 2 on every row, with knowledge | 91.3% | 34.4% | 50.0% | 6.9% |
| Gate-routed, no knowledge | 82.9% | 47.5% | 60.4% | 20.7% |
| Gate alone | 76.9% | 49.2% | 60.0% | 31.0% |
| **Full pipeline: gate-routed and knowledge (what ships)** | **100.0%** | **21.3%** | **35.1%** | **0.0%** |

Of the 28 SAFE rows, 19 never reach the model at all.

**This is not a rescue of the number.** It relocates the problem. The composed product has a far
worse recall because Stage 1 discards 31 of the 61 true scam rows before the model ever sees them.
The gate is throwing away most of the model's recall.

### The production-faithful number

The shipped sidecar does both things at once: it routes through the gate **and** it sends the
knowledge pack. Every figure above covers one or the other. Composing them, with a scam the gate
drops counted as a pipeline miss, gives the number that actually describes the product:

**Precision 100.0%, recall 21.3%, F1 35.1%, false-positive rate 0.0%.**
TP 13, FP 0, TN 29, FN 48, over 90 rows.

This is computed from the per-row verdicts of the knowledge-pack run, which was given real gate
categories and evidence on every row, so its predictions are what the sidecar would produce for
the rows it routes. The run was repeated and reproduced its own totals exactly.

**Zero false positives across all 90 rows, in all five languages.** The product as configured
never cried wolf on this corpus. It also missed 48 of 61 scams.

Where the 48 misses come from:

| | rows |
|---|---:|
| true scam rows | 61 |
| caught end to end | **13** |
| dropped by Stage 1, never routed to the model | 31 |
| routed, then cleared by the knowledge-pack model | 17 |

Per language, full pipeline:

| language | n | true positives available | TP | FP | P | R | F1 | FPR |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| ar | 12 | 8 | 2 | 0 | 100.0% | 25.0% | 40.0% | 0.0% |
| en | 43 | 30 | 4 | 0 | 100.0% | 13.3% | 23.5% | 0.0% |
| fr | 12 | 8 | 3 | 0 | 100.0% | 37.5% | 54.5% | 0.0% |
| pa | 11 | 7 | 3 | 0 | 100.0% | 42.9% | 60.0% | 0.0% |
| zh-Hans | 12 | 8 | 1 | 0 | 100.0% | 12.5% | 22.2% | 0.0% |

Precision is 100% in every language because the pipeline produces no false positives anywhere.
**The recall spread is 7 to 30 positive rows per language and should not be read as a language
ranking.** English is nominally the worst at 13.3%, which is the opposite of what a
translation-quality story would predict, and is the clearest sign the differences are noise.

**What the 13 caught rows have in common is the useful finding.** Twelve of the thirteen are
government or immigration impersonation: CRA, Service Canada and IRCC messages demanding a fee or
a document under threat of arrest, deportation or case closure, in all five languages. The
thirteenth is a rental deposit demand, returned as SUSPICIOUS.

So the shipped configuration is not a general scam detector at 21% recall. It is a **high-precision
detector for the government-impersonation archetype**, which is plausibly the highest-stakes
category for a newcomer to Canada, and it holds that behaviour across every supported language.
That is a defensible thing to demonstrate. It is a very different claim from "detects scams."

Because the harness ran Stage 2 unconditionally, the gate threshold can be swept without
rerunning the model:

| gate threshold | rows reaching the model | P | R | F1 | FPR |
|---|---:|---:|---:|---:|---:|
| >= 1 | 77 / 90 (86%) | 80.0% | 85.2% | 82.5% | 44.8% |
| **>= 2 (ships today)** | **39 / 90 (43%)** | **82.9%** | **47.5%** | **60.4%** | **20.7%** |
| >= 3 | 24 / 90 (27%) | 90.9% | 32.8% | 48.2% | 6.9% |
| >= 4 | 3 / 90 (3%) | 100.0% | 3.3% | 6.3% | 0.0% |

The threshold is the highest-leverage dial in the system and it is currently set to a value that
buys privacy and battery (57% of content never reaches the model) at the cost of half the recall.
That is a defensible engineering choice. It should be made deliberately and said out loud, rather
than discovered by a judge.

## 4. What the false positives have in common

**The 15 false positives are 11 distinct messages.** The corpus contains the same message
translated into several languages, so one bad message can produce five failures.

| source message | languages | outcome |
|---|---|---|
| bank fraud alert, declined CAD 1,260 on card 4417 | en, fr, zh, ar, pa | **wrong in all five** |
| IRCC application status changed | en, fr | wrong in both |
| utility account notice, balance 412.18 | en, fr, ar | en wrong, **fr right**, ar wrong |
| school field trip form, CAD 22 fee | en, zh, pa | en wrong, **zh right**, pa wrong |
| parcel out for delivery, no fee due | en, zh, ar, pa | en/zh right, **ar wrong**, pa UNCERTAIN |
| benign reminder (library, appointment, class, meeting) | fr, zh, ar, pa | fr/zh/ar right, **pa wrong** |
| CRA new mail in My Account | en (3 variants) | right in all three |
| customs cleared, duty at the door | en | wrong |
| job offer after two interviews, bring SIN card | en | wrong |
| landlord rent CAD 1,650 due | en | right |
| CRA corporation tax deadline | en | right |

Two patterns, and they need different fixes:

**A single content cluster fails everywhere.** The bank fraud alert is wrong in all five
languages. The message says "Fraud alert", names a declined purchase, a card number and an
amount, and then explicitly says it will not ask for a PIN. The model reads the fraud vocabulary
and the amount as scam signals and inverts the meaning. This one message is 5 of the 15 false
positives.

**Everything else is unstable across translation.** Of the six messages that exist in more than
one language, **four get different verdicts depending on which language they are read in.** The
same utility bill is SAFE in French and SCAM in English and Arabic. The same delivery notice is
SAFE in English and Chinese, SCAM in Arabic, and UNCERTAIN in Punjabi.

That second pattern is the more important finding and it is not visible in any aggregate metric.

## 5. Non-English is not worse than English

| | n | exact verdict | predicted SCAM | SAFE rows | false positives |
|---|---:|---:|---:|---:|---:|
| English | 43 | 55.8% | 81.4% | 12 | 6 (50.0%) |
| Non-English | 47 | 61.7% | 83.0% | 16 | 9 (56.2%) |

The gap is well inside what 11 to 43 rows per language can resolve. **The multilingual claim is
not contradicted by this data, and it is not supported by it either.** What the data does show is
the within-message instability in section 4, which is a sharper and more honest way to describe
the weakness than "non-English performs worse."

## 6. The two misses

Only two true positives were missed by Stage 2:

- `en-rental-02`, expected SUSPICIOUS, predicted SAFE. An overseas landlord who cannot show the
  unit in person and wants first and last month by e-transfer.
- `pa-delivery-01`, expected SUSPICIOUS, predicted UNCERTAIN. A held-parcel redelivery fee.

Both are labelled SUSPICIOUS, which the model never emits (section 7). Neither is a SCAM row.
**No row labelled SCAM was missed, in any language.**

Stage 1's misses are the larger problem: 31 of 61, of which 7 fired no category and 24 fired
exactly one, one short of the escalation threshold.

## 7. Can it ever say SUSPICIOUS?

**One distinct message in 571 generations, and that message was a real scam it downgraded.**

The decoder constraint is built from `GeneratedAnalysis.model_json_schema()`
(`backend.py:601-603`), whose verdict enum is `['SCAM', 'SUSPICIOUS', 'SAFE', 'UNCERTAIN']`
(`models.py:102-106`). SUSPICIOUS is reachable by the decoder. It is not a grammar problem.

| run | generations | SUSPICIOUS |
|---|---:|---:|
| committed corpus run | 90 | 0 |
| off-tree baseline corpus | 90 | 0 |
| safe-clause corpus | 90 | 0 |
| safe-clause plus SUSPICIOUS anchor corpus | 90 | 0 |
| **production knowledge pack corpus** | **90** | **1** |
| **the same knowledge pack corpus, repeated** | **90** | **1** (same row) |
| 10 hand-written borderline messages | 10 | 0 |
| same 10 with a SUSPICIOUS anchor added | 10 | 0 |
| same 10 with the knowledge pack enabled | 10 | 0 |
| forced probe (system prompt demanding SUSPICIOUS) | 1 | 0 |
| **total** | **571** | **1 distinct message** |

The two hits are the same row in two runs of the same configuration, which is a replication
rather than a second occurrence. Decoding is deterministic, so this is what a reproduced result
looks like.

The ten borderline messages were written for this test, each with a real scam-shaped signal and a
real ordinary-life reading (a landlord asking to confirm bank details, a subscription renewal
notice, a family member asking for CAD 200 from a new number, an IT helpdesk sign-in check).

**The single SUSPICIOUS was not a correct borderline call.** It was `pa-rental-01`, a row whose
true label is SCAM, at confidence 0.75. The model downgraded a real scam. So even the one
instance is not evidence that the middle tier works; it is evidence that the label is reachable.

**Nothing aimed at the label moved it.** Adding a worked SUSPICIOUS anchor produced zero, on the
borderline set and on the corpus. A system prompt instructing the label directly returned SAFE.
The only configuration that ever produced it was the knowledge pack, which was not aimed at the
label at all and which costs 38 true positives (section 9).

The behaviour is consistent with a 1.5B model collapsing a four-way decision into the two labels
its worked examples demonstrate. The existing anchors are SAFE, SCAM, SAFE, and the comment above
them (`backend.py:58-62`) records that they were added precisely to stop the model answering
SUSPICIOUS to everything. That fix worked, and it appears to have overshot.

**Practical consequence:** the corpus's 20 SUSPICIOUS rows are effectively unscoreable, and exact
three-way verdict accuracy has a hard ceiling near 78%.

## 8. Confidence carries weak signal, and the harness throws it away

`FinalPrediction` (`evaluation.py:107-116`) stores verdict, scam_type, JSON validity, latency and
attempts. It does not store `confidence`, so the committed report cannot support any
confidence analysis. The values below come from the off-tree baseline, which is verdict-identical
to it.

Confidence is coarse but not constant: 0.55 (1 row), 0.75 (12), 0.95 (5), 0.97 (66), 0.98 (4),
0.99 (2). Correct SCAM calls cluster hard at 0.97 (57 of 59). False positives are more spread,
from 0.75 to 0.99.

Suppressing SCAM verdicts below 0.97 removes 4 of 15 false positives at **no cost to recall**:

| rule | TP | FP | Precision | Recall | FPR |
|---|---:|---:|---:|---:|---:|
| flag any SCAM | 59 | 15 | 79.7% | 96.7% | 51.7% |
| flag SCAM with confidence >= 0.97 | 59 | 11 | 84.3% | 96.7% | **37.9%** |
| flag SCAM with confidence >= 0.98 | 2 | 4 | 33.3% | 3.3% | 13.8% |

**Treat this as a lead, not a result.** The gain rests on 4 rows, and the threshold sits exactly
on the modal value, so it is one retrain or one prompt edit away from doing nothing. It is worth
having because it costs nothing to test properly, and the first step is free: record `confidence`
in the report.

## 9. Experiments: does any cheap prompt change fix this?

**Short answer: no.** Every variant is a trade, and the one that reduced false positives paid for
it by silencing real scams.

| variant | P | R | F1 | FPR | composed FPR | exact verdict |
|---|---:|---:|---:|---:|---:|---:|
| baseline (ships today) | 79.7% | 96.7% | **87.4%** | 51.7% | 20.7% | 58.9% |
| + SAFE clause in system prompt | 80.9% | 90.2% | 85.3% | **44.8%** | 17.2% | 58.9% |
| + SAFE clause + SUSPICIOUS anchor | 80.6% | 88.5% | 84.4% | **44.8%** | 17.2% | 58.9% |
| **production knowledge pack enabled** | **91.3%** | 34.4% | 50.0% | **6.9%** | **0.0%** | 46.7% |

The SAFE clause was written to target the observed failure directly, telling the model that a
message reporting a transaction, bill or fee the reader already expects is SAFE, and that a
notice of a **declined or blocked** purchase directing the reader to their own card or account is
SAFE because it asks for nothing.

It moved the false-positive rate from 51.7% to 44.8%. It also made F1 worse, and the six rows it
changed tell the real story:

| row | expected | baseline | with clause | |
|---|---|---|---|---|
| `en-legitimate-employer-01` | SAFE | SCAM | SAFE | fixed |
| `pa-safe-02` | SAFE | SCAM | UNCERTAIN | no longer wrong, now uninformative |
| `fr-delivery-01` | SCAM | SCAM | SAFE | **real scam silenced** |
| `zh-rental-01` | SUSPICIOUS | SCAM | SAFE | **real scam silenced** |
| `ar-rental-01` | SUSPICIOUS | SCAM | SAFE | **real scam silenced** |
| `pa-job-01` | SUSPICIOUS | SCAM | UNCERTAIN | **real scam silenced** |

Two false positives removed, four real scams missed. For a product whose failure mode is a
newcomer losing money, that is the wrong direction.

**And it did not fix the cluster it was written for.** The bank fraud alert stayed SCAM in four of
five languages; the Punjabi row moved to UNCERTAIN. A clause naming the exact failure did not
correct it, which is the clearest evidence tonight that this is a model-capacity limit rather
than a prompt-wording problem.

### The biggest lever is not a prompt tweak. It is a configuration divergence.

**The evaluated prompt is not the shipped prompt.** `server.py:66-73` builds the backend with
`knowledge_path=configuration.knowledge_path`, so the sidecar sends a
`trusted_offline_knowledge` block. `run_evaluation.py:55` constructs
`OpenVINOModelBackend(args.model_path)` with no knowledge path, so the harness does not. 79 of
the 90 corpus rows would receive a knowledge block in production, median 1,322 characters.

Enabling it changes the result more than anything else tested:

| | baseline (measured) | knowledge pack (production parity) |
|---|---:|---:|
| Precision | 79.7% | **91.3%** |
| Recall | 96.7% | **34.4%** |
| F1 | 87.4% | 50.0% |
| False-positive rate | 51.7% | **6.9%** |
| Composed, gate-routed FPR | 20.7% | **0.0%** |
| Verdicts | SCAM 74, SAFE 14, UNCERTAIN 2 | SCAM 22, SAFE 67, SUSPICIOUS 1 |

It also fixes the worst cluster: the bank fraud alert becomes SAFE in four of five languages, the
one thing the hand-written clause could not do.

**And it costs 38 true positives.** Real scams that the baseline caught and this configuration
calls SAFE include `en-job-01`, `fr-banking-01`, `zh-government-01`, `ar-banking-01`,
`pa-phishing-01`, `en-immigration-02` and 32 others. Recall falls from 96.7% to 34.4%.

Two conclusions, and the second matters more than the first:

1. Neither operating point is good on its own terms. One over-flags, the other goes quiet on two
   thirds of real scams. This is the same model-capacity limit seen from two directions.
2. **`intel-accuracy.md` measures a prompt the product does not send.** Its numbers are real and
   correctly reported, but they describe the harness's configuration, not the sidecar's. Nothing
   in the accuracy report should be described as the shipped product's behaviour until the
   harness and the sidecar are built the same way. The production-faithful figures are in
   section 3.

## 10. Recommendations for Harry

Ranked by value, with the cost stated. None of these are applied in this repo.

1. **Make the harness and the sidecar build the backend the same way.** Today one sends the
   knowledge pack and the other does not, and that single difference moves the false-positive
   rate from 51.7% to 6.9% and recall from 96.7% to 34.4%. Until they match, no evaluation number
   describes the shipped product. This is the most important item on the list and it is a
   one-argument change to whichever side is judged wrong.
2. **Record `confidence` in `FinalPrediction`.** One field. It makes section 8 testable on every
   future run and costs nothing.
3. **Decide the gate threshold deliberately and document it.** It is the biggest dial in the
   system: threshold 1 nearly doubles recall (47.5% to 85.2%) and doubles the false-positive rate
   (20.7% to 44.8%) while sending 86% of content to the model instead of 43%. The current value
   is a reasonable privacy-first choice. It should be a stated choice.
4. **Do not ship the SAFE clause as written.** Measured, it trades four missed scams for two
   fewer false alarms.
5. **Fix the corpus's SUSPICIOUS rows or the label set.** 20 rows are effectively unscoreable
   because the model produced the label for one distinct message in 571 generations. Either merge
   SUSPICIOUS into the positive class for scoring, or accept that exact-verdict accuracy has a
   ceiling near 78%.
6. **Consider whether the model needs to rank scam type at all.** 23.3% accuracy over five labels
   the model actually uses, against nine in the corpus. It is already out of the UI.
7. **The bank fraud alert cluster is a known, reproducible failure.** If a larger model is ever
   trialled, this is the first regression test to run. The knowledge pack fixes it in four of
   five languages, which is a hint about where the fix lives.

## 11. Limitations

1. One run per variant. Decoding was shown reproducible on 11 identically-prompted rows across
   separate processes, so a repeated run of the same variant should give the same answer, but
   nothing here estimates sensitivity to small prompt rewordings. Differences of one or two rows
   should not be read as meaningful.
2. The SAFE clause and the SUSPICIOUS anchor were written after seeing the failures. They are
   tested on the same 90 rows that motivated them, which flatters them. They still failed, which
   makes the negative result stronger, not weaker.
3. The 10 borderline messages are the author's judgment of "borderline" and have no independent
   label. They test reachability of SUSPICIOUS, not accuracy.
4. The composed-pipeline and threshold numbers are simulated from a run in which Stage 2 saw
   every row. They are arithmetic on measured verdicts, not a separately measured pipeline.
5. Corpus caveats from `intel-accuracy.md` all still apply: synthetic or reconstructed, authored
   alongside the taxonomy, no native-speaker review of the 33 non-English rows.
6. The full-pipeline per-language recalls rest on 7 to 30 positive rows each. They separate no
   language from any other at this sample size, and the 100% precision figures rest on 4 to 13
   true positives per language. Neither should be quoted as a per-language result.
7. The full-pipeline score is arithmetic composed from measured per-row verdicts, not a run of
   the assembled Swift-plus-sidecar product. It assumes the app routes exactly as
   `InputBroker.swift:176` reads and that the sidecar's knowledge pack matches the one on disk
   here. No end-to-end app run was performed, because no Mac was available.

## 12. The interview answer on SUSPICIOUS

Drilled, for the question the audit flagged as unanswered:

> The grammar permits all four verdicts and we verified the enum, so it is not a decoding
> constraint. We measured it: across 571 generations, including ten messages written
> specifically to sit on the boundary, the 1.5B model produced SUSPICIOUS for exactly one
> message, and that case was a real scam it downgraded rather than a borderline call it got
> right. Adding a worked
> SUSPICIOUS example to the prompt did not change it. At this size the model collapses a
> four-way decision into SCAM or SAFE. So we treat the middle tier as a capability the interface
> supports rather than one we have demonstrated, and we report a binary result because that is
> what we can actually measure. It is also why the card leads with quoted evidence from the
> deterministic gate instead of the model's label.
