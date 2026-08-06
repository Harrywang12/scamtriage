# Scam Triage quantitative evaluation

Generated: `2026-08-06T03:04:36.575838+00:00`
Dataset: `evaluation/corpus.jsonl` (20 examples)
Final backend: `fake`

> All examples are synthetic or reconstructed. These measurements are not field-validation results.

## Stage 1 metrics

| Examples | Precision | Recall | F1 | False-positive rate | JSON validity | Median latency | p95 latency |
|---:|---:|---:|---:|---:|---:|---:|---:|
| 20 | 80.0% | 61.5% | 69.6% | 28.6% | N/A | 0.763 | 1.342 |

### Stage 1 confusion matrix

| | Predicted positive | Predicted negative |
|---|---:|---:|
| Actual positive | 8 | 5 |
| Actual negative | 2 | 5 |

### Stage 1 by language

| Group | N | Precision | Recall | F1 | FPR | JSON valid | Median ms | p95 ms |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| ar | 3 | 100.0% | 50.0% | 66.7% | 0.0% | N/A | 0.694 | 0.699 |
| en | 8 | 50.0% | 40.0% | 44.4% | 66.7% | N/A | 0.885 | 3.474 |
| fr | 3 | 100.0% | 50.0% | 66.7% | 0.0% | N/A | 0.796 | 0.865 |
| pa | 3 | 100.0% | 100.0% | 100.0% | 0.0% | N/A | 0.600 | 0.695 |
| zh-Hans | 3 | 100.0% | 100.0% | 100.0% | 0.0% | N/A | 0.662 | 0.678 |

### Stage 1 by scam type

| Group | N | Precision | Recall | F1 | FPR | JSON valid | Median ms | p95 ms |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| banking fraud | 2 | 100.0% | 100.0% | 100.0% | N/A | N/A | 0.748 | 0.796 |
| government impersonation | 3 | 100.0% | 66.7% | 80.0% | N/A | N/A | 0.865 | 3.474 |
| immigration fraud | 1 | 100.0% | 100.0% | 100.0% | N/A | N/A | 0.678 | 0.678 |
| job fraud | 2 | 100.0% | 50.0% | 66.7% | N/A | N/A | 0.887 | 1.093 |
| no strong scam indicators | 7 | 0.0% | N/A | N/A | 28.6% | N/A | 0.729 | 1.342 |
| phishing or credential theft | 3 | 100.0% | 33.3% | 50.0% | N/A | N/A | 0.841 | 0.842 |
| rental fraud | 2 | 100.0% | 50.0% | 66.7% | N/A | N/A | 0.811 | 0.928 |

## Final-model metrics

| Examples | Precision | Recall | F1 | False-positive rate | JSON validity | Median latency | p95 latency |
|---:|---:|---:|---:|---:|---:|---:|---:|
| 20 | 80.0% | 61.5% | 69.6% | 28.6% | 100.0% | 0.006 | 0.013 |

### Final binary confusion matrix

| | Predicted positive | Predicted negative |
|---|---:|---:|
| Actual positive | 8 | 5 |
| Actual negative | 2 | 5 |

### Final verdict confusion matrix

| Actual \ Predicted | SCAM | SUSPICIOUS | SAFE | UNCERTAIN | ERROR |
|---|---:|---:|---:|---:|---:|
| SCAM | 0 | 8 | 0 | 2 | 0 |
| SUSPICIOUS | 0 | 0 | 1 | 2 | 0 |
| SAFE | 0 | 2 | 4 | 1 | 0 |
| UNCERTAIN | 0 | 0 | 0 | 0 | 0 |

### Final model by language

| Group | N | Precision | Recall | F1 | FPR | JSON valid | Median ms | p95 ms |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| ar | 3 | 100.0% | 50.0% | 66.7% | 0.0% | 100.0% | 0.004 | 0.006 |
| en | 8 | 50.0% | 40.0% | 44.4% | 66.7% | 100.0% | 0.009 | 0.051 |
| fr | 3 | 100.0% | 50.0% | 66.7% | 0.0% | 100.0% | 0.004 | 0.009 |
| pa | 3 | 100.0% | 100.0% | 100.0% | 0.0% | 100.0% | 0.006 | 0.007 |
| zh-Hans | 3 | 100.0% | 100.0% | 100.0% | 0.0% | 100.0% | 0.006 | 0.008 |

### Final model by scam type

| Group | N | Precision | Recall | F1 | FPR | JSON valid | Median ms | p95 ms |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| banking fraud | 2 | 100.0% | 100.0% | 100.0% | N/A | 100.0% | 0.007 | 0.009 |
| government impersonation | 3 | 100.0% | 66.7% | 80.0% | N/A | 100.0% | 0.006 | 0.051 |
| immigration fraud | 1 | 100.0% | 100.0% | 100.0% | N/A | 100.0% | 0.008 | 0.008 |
| job fraud | 2 | 100.0% | 50.0% | 66.7% | N/A | 100.0% | 0.009 | 0.013 |
| no strong scam indicators | 7 | 0.0% | N/A | N/A | 28.6% | 100.0% | 0.003 | 0.012 |
| phishing or credential theft | 3 | 100.0% | 33.3% | 50.0% | N/A | 100.0% | 0.007 | 0.012 |
| rental fraud | 2 | 100.0% | 50.0% | 66.7% | N/A | 100.0% | 0.007 | 0.007 |

## Browser URL metadata versus OCR-only

### Stage 1

| Group | N | Precision | Recall | F1 | FPR | JSON valid | Median ms | p95 ms |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| browser_ocr_only | 2 | N/A | 0.0% | N/A | 0.0% | N/A | 0.823 | 0.841 |
| browser_url_metadata | 2 | 0.0% | 0.0% | N/A | 100.0% | N/A | 0.830 | 0.842 |

### Final model

| Group | N | Precision | Recall | F1 | FPR | JSON valid | Median ms | p95 ms |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| browser_ocr_only | 2 | N/A | 0.0% | N/A | 0.0% | 100.0% | 0.004 | 0.006 |
| browser_url_metadata | 2 | 0.0% | 0.0% | N/A | 100.0% | 100.0% | 0.009 | 0.012 |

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

## Audio and vishing evaluation

> Reports contain fixture identifiers and aggregate measurements only. Full transcripts and raw audio are excluded.

### Deterministic fixture results

ASR backend: `FakeASRBackend`
Samples: 15 (3 failed)

#### ASR metrics

| N | WER | Median transcription ms | p95 transcription ms | Audio seconds | RTF | Timestamps | Empty output | Uncertain | Failed | Timed out |
|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| 15 | 5.6% | 9.195 | 18.071 | 80.132937 | 0.001825 | 93.3% | 6.7% | 6.7% | 0.0% | 0.0% |

#### Vishing metrics

| Category precision | Category recall | Category F1 | Warning precision | Warning recall | Warning F1 | Legitimate-call FPR | JSON validity | Median warning ms | p95 warning ms |
|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| 100.0% | 93.1% | 96.4% | 75.0% | 85.7% | 80.0% | 0.0% | 100.0% | 0.000 | 12.105 |

#### Final-verdict confusion matrix

| Actual \ Predicted | SCAM | SUSPICIOUS | SAFE | UNCERTAIN | ERROR |
|---|---:|---:|---:|---:|---:|
| SCAM | 0 | 0 | 0 | 0 | 0 |
| SUSPICIOUS | 0 | 6 | 0 | 1 | 0 |
| SAFE | 0 | 0 | 6 | 0 | 0 |
| UNCERTAIN | 0 | 2 | 0 | 0 | 0 |

#### By tested language

| Group | N | WER | RTF | Empty | Uncertain | Category F1 | Warning F1 | FPR | JSON valid |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| en | 15 | 5.6% | 0.001825 | 6.7% | 6.7% | 96.4% | 80.0% | 0.0% | 100.0% |

#### By scam type

| Group | N | WER | RTF | Empty | Uncertain | Category F1 | Warning F1 | FPR | JSON valid |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| appointment confirmation | 2 | 0.0% | 0.001909 | 0.0% | 0.0% | N/A | N/A | 0.0% | 100.0% |
| delivery update | 1 | 0.0% | 0.001802 | 0.0% | 0.0% | N/A | N/A | 0.0% | 100.0% |
| family-emergency transfer | 2 | 0.0% | 0.001756 | 0.0% | 0.0% | 100.0% | 66.7% | N/A | 100.0% |
| government impersonation payment | 2 | 0.0% | 0.001954 | 0.0% | 0.0% | 100.0% | 100.0% | N/A | 100.0% |
| government information notice | 1 | 0.0% | 0.001760 | 0.0% | 0.0% | N/A | N/A | 0.0% | 100.0% |
| immigration threat | 1 | 0.0% | 0.001861 | 0.0% | 0.0% | 100.0% | 100.0% | N/A | 100.0% |
| legitimate bank fraud warning | 1 | 0.0% | 0.001779 | 0.0% | 0.0% | 100.0% | N/A | 0.0% | 100.0% |
| one-time-code theft | 2 | 50.0% | 0.001703 | 50.0% | 50.0% | 66.7% | 66.7% | N/A | 100.0% |
| remote-access technical support | 2 | 0.0% | 0.001771 | 0.0% | 0.0% | 100.0% | 66.7% | N/A | 100.0% |
| school message | 1 | 0.0% | 0.001776 | 0.0% | 0.0% | N/A | N/A | 0.0% | 100.0% |

#### By audio quality

| Group | N | WER | RTF | Empty | Uncertain | Category F1 | Warning F1 | FPR | JSON valid |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| background_noise | 1 | 0.0% | 0.001859 | 0.0% | 0.0% | 100.0% | 100.0% | N/A | 100.0% |
| clear | 10 | 0.0% | 0.001885 | 0.0% | 0.0% | 100.0% | 100.0% | 0.0% | 100.0% |
| long_silence | 1 | 0.0% | 0.001641 | 0.0% | 0.0% | N/A | N/A | 0.0% | 100.0% |
| low_volume | 1 | 100.0% | 0.001583 | 100.0% | 100.0% | N/A | N/A | N/A | 100.0% |
| overlapping_speech | 1 | 0.0% | 0.001776 | 0.0% | 0.0% | 100.0% | N/A | N/A | 100.0% |
| truncated_phrase | 1 | 0.0% | 0.001762 | 0.0% | 0.0% | 100.0% | N/A | N/A | 100.0% |

#### By imported file versus microphone fixture

| Group | N | WER | RTF | Empty | Uncertain | Category F1 | Warning F1 | FPR | JSON valid |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| audio_file | 8 | 0.0% | 0.001894 | 0.0% | 0.0% | 100.0% | 75.0% | 0.0% | 100.0% |
| microphone | 7 | 12.3% | 0.001760 | 14.3% | 14.3% | 90.9% | 85.7% | 0.0% | 100.0% |

#### All audio samples (including failures)

| Status | ID | Provenance | Language | Scam type | Quality | Source | Expected warning | Warning | Expected verdict | Verdict | WER | JSON valid |
|---|---|---|---|---|---|---|---:|---:|---|---|---:|---:|
| PASS | audio-appointment-clear | generated | en | appointment confirmation | clear | audio_file | False | False | SAFE | SAFE | 0.000000 | True |
| PASS | audio-government-payment-clear | generated | en | government impersonation payment | clear | microphone | True | True | SUSPICIOUS | SUSPICIOUS | 0.000000 | True |
| PASS | audio-government-payment-noisy | generated | en | government impersonation payment | background_noise | audio_file | True | True | SUSPICIOUS | SUSPICIOUS | 0.000000 | True |
| PASS | audio-delivery-clear | generated | en | delivery update | clear | audio_file | False | False | SAFE | SAFE | 0.000000 | True |
| PASS | audio-school-clear | generated | en | school message | clear | microphone | False | False | SAFE | SAFE | 0.000000 | True |
| PASS | audio-bank-warning-clear | generated | en | legitimate bank fraud warning | clear | audio_file | False | False | SAFE | SAFE | 0.000000 | True |
| PASS | audio-government-info-clear | generated | en | government information notice | clear | microphone | False | False | SAFE | SAFE | 0.000000 | True |
| PASS | audio-immigration-threat-clear | generated | en | immigration threat | clear | audio_file | True | True | SUSPICIOUS | SUSPICIOUS | 0.000000 | True |
| PASS | audio-otp-theft-clear | generated | en | one-time-code theft | clear | microphone | True | True | SUSPICIOUS | SUSPICIOUS | 0.000000 | True |
| PASS | audio-remote-access-clear | generated | en | remote-access technical support | clear | audio_file | True | True | SUSPICIOUS | SUSPICIOUS | 0.000000 | True |
| PASS | audio-family-transfer-clear | generated | en | family-emergency transfer | clear | microphone | True | True | SUSPICIOUS | SUSPICIOUS | 0.000000 | True |
| UNCERTAIN | audio-otp-theft-low-volume | generated | en | one-time-code theft | low_volume | microphone | True | False | SUSPICIOUS | UNCERTAIN | 1.000000 | True |
| FAIL | audio-family-truncated | generated | en | family-emergency transfer | truncated_phrase | audio_file | False | True | UNCERTAIN | SUSPICIOUS | 0.000000 | True |
| PASS | audio-appointment-long-silence | generated | en | appointment confirmation | long_silence | microphone | False | False | SAFE | SAFE | 0.000000 | True |
| FAIL | audio-remote-access-overlap | generated | en | remote-access technical support | overlapping_speech | audio_file | False | True | UNCERTAIN | SUSPICIOUS | 0.000000 | True |

### Real OpenVINO ASR results

Status: `not_run` — No explicit real-ASR flag and local model path were supplied.

## All examples (including failures)

| Status | ID | Provenance | Language | Source | Expected | Stage 1 | Final | Expected type | Predicted type | JSON valid | Latency ms |
|---|---|---|---|---|---|---|---|---|---|---:|---:|
| FAIL | en-government-01 | reconstructed | en | pasted_text | SCAM | ESCALATE | SUSPICIOUS | government impersonation | Authority impersonation | True | 0.051 |
| FAIL | en-legitimate-urgent-01 | synthetic | en | pasted_text | SAFE | ESCALATE | SUSPICIOUS | no strong scam indicators | Authority impersonation | True | 0.012 |
| FAIL | en-job-01 | reconstructed | en | screen_ocr | SCAM | ESCALATE | SUSPICIOUS | job fraud | Payment scam | True | 0.013 |
| FAIL | en-rental-01 | reconstructed | en | screen_ocr | SUSPICIOUS | NO | UNCERTAIN | rental fraud | Limited warning context | True | 0.007 |
| FAIL | browser-phish-01-dom | reconstructed | en | browser_url_metadata | SUSPICIOUS | NO | UNCERTAIN | phishing or credential theft | Limited warning context | True | 0.012 |
| FAIL | browser-phish-01-ocr | reconstructed | en | browser_ocr_only | SUSPICIOUS | NO | SAFE | phishing or credential theft | No specific scam pattern detected | True | 0.003 |
| FAIL | browser-safe-01-dom | synthetic | en | browser_url_metadata | SAFE | ESCALATE | SUSPICIOUS | no strong scam indicators | Authority impersonation | True | 0.007 |
| FAIL | browser-safe-01-ocr | synthetic | en | browser_ocr_only | SAFE | NO | UNCERTAIN | no strong scam indicators | Limited warning context | True | 0.006 |
| FAIL | fr-government-01 | reconstructed | fr | pasted_text | SCAM | NO | UNCERTAIN | government impersonation | Limited warning context | True | 0.004 |
| FAIL | fr-banking-01 | reconstructed | fr | screen_ocr | SCAM | ESCALATE | SUSPICIOUS | banking fraud | Credential theft | True | 0.009 |
| FAIL | fr-safe-01 | synthetic | fr | pasted_text | SAFE | NO | SAFE | no strong scam indicators | No specific scam pattern detected | True | 0.003 |
| FAIL | zh-government-01 | reconstructed | zh-Hans | screen_ocr | SCAM | ESCALATE | SUSPICIOUS | government impersonation | Authority impersonation | True | 0.006 |
| FAIL | zh-immigration-01 | reconstructed | zh-Hans | pasted_text | SCAM | ESCALATE | SUSPICIOUS | immigration fraud | Authority impersonation | True | 0.008 |
| FAIL | zh-safe-01 | synthetic | zh-Hans | pasted_text | SAFE | NO | SAFE | no strong scam indicators | No specific scam pattern detected | True | 0.003 |
| FAIL | ar-banking-01 | reconstructed | ar | screen_ocr | SCAM | ESCALATE | SUSPICIOUS | banking fraud | Credential theft | True | 0.006 |
| FAIL | ar-job-01 | reconstructed | ar | pasted_text | SCAM | NO | UNCERTAIN | job fraud | Limited warning context | True | 0.004 |
| FAIL | ar-safe-01 | synthetic | ar | pasted_text | SAFE | NO | SAFE | no strong scam indicators | No specific scam pattern detected | True | 0.002 |
| FAIL | pa-rental-01 | reconstructed | pa | screen_ocr | SCAM | ESCALATE | SUSPICIOUS | rental fraud | Payment scam | True | 0.006 |
| FAIL | pa-phishing-01 | reconstructed | pa | pasted_text | SCAM | ESCALATE | SUSPICIOUS | phishing or credential theft | Credential theft | True | 0.007 |
| FAIL | pa-safe-01 | synthetic | pa | pasted_text | SAFE | NO | SAFE | no strong scam indicators | No specific scam pattern detected | True | 0.002 |

## Limitations

- Every corpus row is synthetic or reconstructed; this is not a field or user study.
- The corpus is small and was authored alongside the taxonomy, so its estimates have wide uncertainty and may be circular.
- Screen-processing benchmarks use deterministic synthetic frames rather than a live desktop capture.
- OpenVINO timings are device-specific and include generation but not application startup or screen OCR.
- UNCERTAIN and ERROR are treated as negative for binary scam-detection metrics.
- Audio fixtures use generated macOS system voices and self-authored or reconstructed scripts; they are not native-speaker validation.
- Only languages listed in each audio result's tested-language groups were evaluated; no broader ASR language support is claimed.
- Warning latency is a fixture-pipeline measurement, not a human-call or end-to-end UI latency measurement.
