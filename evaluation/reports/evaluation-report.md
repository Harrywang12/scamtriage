# Scam Triage quantitative evaluation

Generated: `2026-08-05T19:09:24.161496+00:00`
Dataset: `evaluation/corpus.jsonl` (20 examples)
Final backend: `openvino`

> All examples are synthetic or reconstructed. These measurements are not field-validation results.

## Stage 1 metrics

| Examples | Precision | Recall | F1 | False-positive rate | JSON validity | Median latency | p95 latency |
|---:|---:|---:|---:|---:|---:|---:|---:|
| 20 | 80.0% | 61.5% | 69.6% | 28.6% | N/A | 0.733 | 1.293 |

### Stage 1 confusion matrix

| | Predicted positive | Predicted negative |
|---|---:|---:|
| Actual positive | 8 | 5 |
| Actual negative | 2 | 5 |

### Stage 1 by language

| Group | N | Precision | Recall | F1 | FPR | JSON valid | Median ms | p95 ms |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| ar | 3 | 100.0% | 50.0% | 66.7% | 0.0% | N/A | 0.694 | 0.705 |
| en | 8 | 50.0% | 40.0% | 44.4% | 66.7% | N/A | 0.871 | 3.442 |
| fr | 3 | 100.0% | 50.0% | 66.7% | 0.0% | N/A | 0.739 | 0.867 |
| pa | 3 | 100.0% | 100.0% | 100.0% | 0.0% | N/A | 0.603 | 0.680 |
| zh-Hans | 3 | 100.0% | 100.0% | 100.0% | 0.0% | N/A | 0.665 | 0.676 |

### Stage 1 by scam type

| Group | N | Precision | Recall | F1 | FPR | JSON valid | Median ms | p95 ms |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| banking fraud | 2 | 100.0% | 100.0% | 100.0% | N/A | N/A | 0.722 | 0.739 |
| government impersonation | 3 | 100.0% | 66.7% | 80.0% | N/A | N/A | 0.867 | 3.442 |
| immigration fraud | 1 | 100.0% | 100.0% | 100.0% | N/A | N/A | 0.676 | 0.676 |
| job fraud | 2 | 100.0% | 50.0% | 66.7% | N/A | N/A | 0.877 | 1.071 |
| no strong scam indicators | 7 | 0.0% | N/A | N/A | 28.6% | N/A | 0.727 | 1.293 |
| phishing or credential theft | 3 | 100.0% | 33.3% | 50.0% | N/A | N/A | 0.838 | 0.853 |
| rental fraud | 2 | 100.0% | 50.0% | 66.7% | N/A | N/A | 0.785 | 0.890 |

## Final-model metrics

| Examples | Precision | Recall | F1 | False-positive rate | JSON validity | Median latency | p95 latency |
|---:|---:|---:|---:|---:|---:|---:|---:|
| 20 | 66.7% | 76.9% | 71.4% | 71.4% | 80.0% | 8329.554 | 18784.259 |

### Final binary confusion matrix

| | Predicted positive | Predicted negative |
|---|---:|---:|
| Actual positive | 10 | 3 |
| Actual negative | 5 | 2 |

### Final verdict confusion matrix

| Actual \ Predicted | SCAM | SUSPICIOUS | SAFE | UNCERTAIN | ERROR |
|---|---:|---:|---:|---:|---:|
| SCAM | 7 | 0 | 0 | 3 | 0 |
| SUSPICIOUS | 3 | 0 | 0 | 0 | 0 |
| SAFE | 4 | 1 | 0 | 2 | 0 |
| UNCERTAIN | 0 | 0 | 0 | 0 | 0 |

### Final model by language

| Group | N | Precision | Recall | F1 | FPR | JSON valid | Median ms | p95 ms |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| ar | 3 | 50.0% | 50.0% | 50.0% | 100.0% | 66.7% | 10654.806 | 18784.259 |
| en | 8 | 62.5% | 100.0% | 76.9% | 100.0% | 100.0% | 3884.124 | 12606.058 |
| fr | 3 | 100.0% | 100.0% | 100.0% | 0.0% | 100.0% | 8325.727 | 13365.701 |
| pa | 3 | N/A | 0.0% | N/A | 0.0% | 0.0% | 12858.544 | 23466.476 |
| zh-Hans | 3 | 66.7% | 100.0% | 80.0% | 100.0% | 100.0% | 3992.711 | 12372.091 |

### Final model by scam type

| Group | N | Precision | Recall | F1 | FPR | JSON valid | Median ms | p95 ms |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| banking fraud | 2 | 100.0% | 100.0% | 100.0% | N/A | 100.0% | 8161.453 | 8333.382 |
| government impersonation | 3 | 100.0% | 100.0% | 100.0% | N/A | 100.0% | 12372.091 | 12606.058 |
| immigration fraud | 1 | 100.0% | 100.0% | 100.0% | N/A | 100.0% | 3992.711 | 3992.711 |
| job fraud | 2 | 100.0% | 50.0% | 66.7% | N/A | 50.0% | 11121.988 | 18784.259 |
| no strong scam indicators | 7 | 0.0% | N/A | N/A | 71.4% | 85.7% | 8642.677 | 23466.476 |
| phishing or credential theft | 3 | 100.0% | 66.7% | 80.0% | N/A | 66.7% | 3950.154 | 11762.012 |
| rental fraud | 2 | 100.0% | 50.0% | 66.7% | N/A | 50.0% | 8145.645 | 12858.544 |

## Browser URL metadata versus OCR-only

### Stage 1

| Group | N | Precision | Recall | F1 | FPR | JSON valid | Median ms | p95 ms |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| browser_ocr_only | 2 | N/A | 0.0% | N/A | 0.0% | N/A | 0.823 | 0.838 |
| browser_url_metadata | 2 | 0.0% | 0.0% | N/A | 100.0% | N/A | 0.832 | 0.853 |

### Final model

| Group | N | Precision | Recall | F1 | FPR | JSON valid | Median ms | p95 ms |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| browser_ocr_only | 2 | 50.0% | 100.0% | 66.7% | 100.0% | 100.0% | 3663.525 | 3820.926 |
| browser_url_metadata | 2 | 50.0% | 100.0% | 66.7% | 100.0% | 100.0% | 3948.738 | 3950.154 |

## Screen-processing benchmarks

| Metric | Value |
|---|---:|
| duplicate inputs suppressed | 19 |
| duplicate suppression rate | 100.0% |
| idle frame rejection rate | 100.0% |
| idle frames evaluated | 120 |
| idle frames rejected | 120 |
| ocr calls | 0 |
| ocr calls per minute | 0 |
| repeated inputs | 20 |
| simulated minutes | 1 |
| workload | synthetic_idle_frames_at_2_fps_and_repeated_ocr_text |

## All examples (including failures)

| Status | ID | Provenance | Language | Source | Expected | Stage 1 | Final | Expected type | Predicted type | JSON valid | Latency ms |
|---|---|---|---|---|---|---|---|---|---|---:|---:|
| FAIL | en-government-01 | reconstructed | en | pasted_text | SCAM | ESCALATE | SCAM | government impersonation | immigration fraud | True | 12606.058 |
| FAIL | en-legitimate-urgent-01 | synthetic | en | pasted_text | SAFE | ESCALATE | SCAM | no strong scam indicators | government impersonation | True | 8642.677 |
| FAIL | en-job-01 | reconstructed | en | screen_ocr | SCAM | ESCALATE | SCAM | job fraud | immigration fraud | True | 3459.718 |
| FAIL | en-rental-01 | reconstructed | en | screen_ocr | SUSPICIOUS | NO | SCAM | rental fraud | immigration fraud | True | 3432.746 |
| FAIL | browser-phish-01-dom | reconstructed | en | browser_url_metadata | SUSPICIOUS | NO | SCAM | phishing or credential theft | banking fraud | True | 3950.154 |
| FAIL | browser-phish-01-ocr | reconstructed | en | browser_ocr_only | SUSPICIOUS | NO | SCAM | phishing or credential theft | banking fraud | True | 3820.926 |
| FAIL | browser-safe-01-dom | synthetic | en | browser_url_metadata | SAFE | ESCALATE | SCAM | no strong scam indicators | government impersonation | True | 3947.323 |
| FAIL | browser-safe-01-ocr | synthetic | en | browser_ocr_only | SAFE | NO | SCAM | no strong scam indicators | government impersonation | True | 3506.123 |
| FAIL | fr-government-01 | reconstructed | fr | pasted_text | SCAM | NO | SCAM | government impersonation | banking fraud | True | 8325.727 |
| PASS | fr-banking-01 | reconstructed | fr | screen_ocr | SCAM | ESCALATE | SCAM | banking fraud | banking fraud | True | 7989.524 |
| FAIL | fr-safe-01 | synthetic | fr | pasted_text | SAFE | NO | UNCERTAIN | no strong scam indicators | other scam | True | 13365.701 |
| FAIL | zh-government-01 | reconstructed | zh-Hans | screen_ocr | SCAM | ESCALATE | SCAM | government impersonation | immigration fraud | True | 12372.091 |
| FAIL | zh-immigration-01 | reconstructed | zh-Hans | pasted_text | SCAM | ESCALATE | SCAM | immigration fraud | government impersonation | True | 3992.711 |
| FAIL | zh-safe-01 | synthetic | zh-Hans | pasted_text | SAFE | NO | SCAM | no strong scam indicators | immigration fraud | True | 3473.633 |
| PASS | ar-banking-01 | reconstructed | ar | screen_ocr | SCAM | ESCALATE | SCAM | banking fraud | banking fraud | True | 8333.382 |
| FAIL | ar-job-01 | reconstructed | ar | pasted_text | SCAM | NO | UNCERTAIN | job fraud | insufficient evidence | False | 18784.259 |
| FAIL | ar-safe-01 | synthetic | ar | pasted_text | SAFE | NO | SUSPICIOUS | no strong scam indicators | government impersonation | True | 10654.806 |
| FAIL | pa-rental-01 | reconstructed | pa | screen_ocr | SCAM | ESCALATE | UNCERTAIN | rental fraud | insufficient evidence | False | 12858.544 |
| FAIL | pa-phishing-01 | reconstructed | pa | pasted_text | SCAM | ESCALATE | UNCERTAIN | phishing or credential theft | insufficient evidence | False | 11762.012 |
| FAIL | pa-safe-01 | synthetic | pa | pasted_text | SAFE | NO | UNCERTAIN | no strong scam indicators | insufficient evidence | False | 23466.476 |

## Limitations

- Every corpus row is synthetic or reconstructed; this is not a field or user study.
- The corpus is small and was authored alongside the taxonomy, so its estimates have wide uncertainty and may be circular.
- Screen-processing benchmarks use deterministic synthetic frames rather than a live desktop capture.
- OpenVINO timings are device-specific and include generation but not application startup or screen OCR.
- UNCERTAIN and ERROR are treated as negative for binary scam-detection metrics.
