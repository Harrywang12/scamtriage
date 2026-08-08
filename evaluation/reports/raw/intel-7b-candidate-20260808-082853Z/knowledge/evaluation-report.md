# Scam Triage quantitative evaluation

Generated: `2026-08-08T09:07:04.693092+00:00`
Dataset: `evaluation\corpus.jsonl` (90 examples)
Final backend: `openvino`

> All examples are synthetic or reconstructed. These measurements are not field-validation results.

## Stage 1 metrics

| Examples | Precision | Recall | F1 | False-positive rate | JSON validity | Median latency | p95 latency |
|---:|---:|---:|---:|---:|---:|---:|---:|
| 90 | 76.9% | 49.2% | 60.0% | 31.0% | N/A | 0.126 | 0.626 |

### Stage 1 confusion matrix

| | Predicted positive | Predicted negative |
|---|---:|---:|
| Actual positive | 30 | 31 |
| Actual negative | 9 | 20 |

### Stage 1 by language

| Group | N | Precision | Recall | F1 | FPR | JSON valid | Median ms | p95 ms |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| ar | 12 | 100.0% | 50.0% | 66.7% | 0.0% | N/A | 0.154 | 0.209 |
| en | 43 | 68.8% | 36.7% | 47.8% | 38.5% | N/A | 0.127 | 0.783 |
| fr | 12 | 75.0% | 75.0% | 75.0% | 50.0% | N/A | 0.140 | 0.188 |
| pa | 11 | 83.3% | 71.4% | 76.9% | 25.0% | N/A | 0.137 | 0.183 |
| zh-Hans | 12 | 80.0% | 50.0% | 61.5% | 25.0% | N/A | 0.058 | 0.074 |

### Stage 1 by scam type

| Group | N | Precision | Recall | F1 | FPR | JSON valid | Median ms | p95 ms |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| banking fraud | 4 | 100.0% | 75.0% | 85.7% | N/A | N/A | 0.082 | 0.183 |
| government impersonation | 10 | 100.0% | 80.0% | 88.9% | N/A | N/A | 0.101 | 2.311 |
| immigration fraud | 6 | 100.0% | 100.0% | 100.0% | N/A | N/A | 0.110 | 0.166 |
| insufficient evidence | 1 | N/A | N/A | N/A | 0.0% | N/A | 0.042 | 0.042 |
| job fraud | 8 | 100.0% | 25.0% | 40.0% | N/A | N/A | 0.131 | 0.850 |
| no strong scam indicators | 28 | 0.0% | N/A | N/A | 32.1% | N/A | 0.126 | 0.209 |
| other scam | 16 | 100.0% | 6.2% | 11.8% | N/A | N/A | 0.141 | 0.178 |
| phishing or credential theft | 12 | 100.0% | 75.0% | 85.7% | N/A | N/A | 0.101 | 0.783 |
| rental fraud | 5 | 100.0% | 20.0% | 33.3% | N/A | N/A | 0.135 | 0.626 |

## Final-model metrics

| Examples | Precision | Recall | F1 | False-positive rate | JSON validity | Median latency | p95 latency |
|---:|---:|---:|---:|---:|---:|---:|---:|
| 90 | 80.3% | 100.0% | 89.1% | 51.7% | 100.0% | 16502.586 | 28258.469 |

### Final binary confusion matrix

| | Predicted positive | Predicted negative |
|---|---:|---:|
| Actual positive | 61 | 0 |
| Actual negative | 15 | 14 |

### Final verdict confusion matrix

| Actual \ Predicted | SCAM | SUSPICIOUS | SAFE | UNCERTAIN | ERROR |
|---|---:|---:|---:|---:|---:|
| SCAM | 41 | 0 | 0 | 0 | 0 |
| SUSPICIOUS | 18 | 2 | 0 | 0 | 0 |
| SAFE | 8 | 7 | 13 | 0 | 0 |
| UNCERTAIN | 0 | 0 | 0 | 1 | 0 |

### Final model by language

| Group | N | Precision | Recall | F1 | FPR | JSON valid | Median ms | p95 ms |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| ar | 12 | 80.0% | 100.0% | 88.9% | 50.0% | 100.0% | 17750.683 | 18658.456 |
| en | 43 | 83.3% | 100.0% | 90.9% | 46.2% | 100.0% | 16323.067 | 17225.156 |
| fr | 12 | 72.7% | 100.0% | 84.2% | 75.0% | 100.0% | 17503.774 | 19453.140 |
| pa | 11 | 70.0% | 100.0% | 82.4% | 75.0% | 100.0% | 28249.813 | 30114.540 |
| zh-Hans | 12 | 88.9% | 100.0% | 94.1% | 25.0% | 100.0% | 16149.856 | 16547.271 |

### Final model by scam type

| Group | N | Precision | Recall | F1 | FPR | JSON valid | Median ms | p95 ms |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| banking fraud | 4 | 100.0% | 100.0% | 100.0% | N/A | 100.0% | 16467.351 | 17369.647 |
| government impersonation | 10 | 100.0% | 100.0% | 100.0% | N/A | 100.0% | 16217.472 | 25781.529 |
| immigration fraud | 6 | 100.0% | 100.0% | 100.0% | N/A | 100.0% | 17069.576 | 26719.987 |
| insufficient evidence | 1 | N/A | N/A | N/A | 0.0% | 100.0% | 6443.825 | 6443.825 |
| job fraud | 8 | 100.0% | 100.0% | 100.0% | N/A | 100.0% | 16358.863 | 28883.505 |
| no strong scam indicators | 28 | 0.0% | N/A | N/A | 53.6% | 100.0% | 16347.641 | 28261.660 |
| other scam | 16 | 100.0% | 100.0% | 100.0% | N/A | 100.0% | 16722.965 | 28258.469 |
| phishing or credential theft | 12 | 100.0% | 100.0% | 100.0% | N/A | 100.0% | 16671.170 | 28309.809 |
| rental fraud | 5 | 100.0% | 100.0% | 100.0% | N/A | 100.0% | 16412.646 | 24162.402 |

## Browser URL metadata versus OCR-only

### Stage 1

| Group | N | Precision | Recall | F1 | FPR | JSON valid | Median ms | p95 ms |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| browser_ocr_only | 3 | N/A | 0.0% | N/A | 0.0% | N/A | 0.052 | 0.076 |
| browser_url_metadata | 7 | 66.7% | 80.0% | 72.7% | 100.0% | N/A | 0.092 | 0.783 |

### Final model

| Group | N | Precision | Recall | F1 | FPR | JSON valid | Median ms | p95 ms |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| browser_ocr_only | 3 | 50.0% | 100.0% | 66.7% | 50.0% | 100.0% | 6443.825 | 15281.517 |
| browser_url_metadata | 7 | 83.3% | 100.0% | 90.9% | 50.0% | 100.0% | 16587.335 | 16721.152 |

## Screen-processing benchmarks

| Metric | Value |
|---|---:|
| note | The screen-processing benchmark drives ChangedRegionDetector and InputBroker, which exist only in Swift and were not ported to Python. This runner reports no screen numbers rather than reusing figures from a different run on different hardware. |
| workload | not_measured_on_windows |

## Audio and vishing evaluation

> Reports contain fixture identifiers and aggregate measurements only. Full transcripts and raw audio are excluded.

### Deterministic fixture results

ASR backend: `FakeASRBackend`
Samples: 15 (3 failed)

#### ASR metrics

| N | WER | Median transcription ms | p95 transcription ms | Audio seconds | RTF | Timestamps | Empty output | Uncertain | Failed | Timed out |
|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| 15 | 5.6% | 13.072 | 25.596 | 80.132937 | 0.002497 | 93.3% | 6.7% | 6.7% | 0.0% | 0.0% |

#### Vishing metrics

| Category precision | Category recall | Category F1 | Warning precision | Warning recall | Warning F1 | Legitimate-call FPR | JSON validity | Median warning ms | p95 warning ms |
|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| 100.0% | 93.1% | 96.4% | 75.0% | 85.7% | 80.0% | 0.0% | 100.0% | 0.000 | 15.900 |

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
| en | 15 | 5.6% | 0.002497 | 6.7% | 6.7% | 96.4% | 80.0% | 0.0% | 100.0% |

#### By scam type

| Group | N | WER | RTF | Empty | Uncertain | Category F1 | Warning F1 | FPR | JSON valid |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| appointment confirmation | 2 | 0.0% | 0.002443 | 0.0% | 0.0% | N/A | N/A | 0.0% | 100.0% |
| delivery update | 1 | 0.0% | 0.002521 | 0.0% | 0.0% | N/A | N/A | 0.0% | 100.0% |
| family-emergency transfer | 2 | 0.0% | 0.002516 | 0.0% | 0.0% | 100.0% | 66.7% | N/A | 100.0% |
| government impersonation payment | 2 | 0.0% | 0.002558 | 0.0% | 0.0% | 100.0% | 100.0% | N/A | 100.0% |
| government information notice | 1 | 0.0% | 0.002453 | 0.0% | 0.0% | N/A | N/A | 0.0% | 100.0% |
| immigration threat | 1 | 0.0% | 0.002487 | 0.0% | 0.0% | 100.0% | 100.0% | N/A | 100.0% |
| legitimate bank fraud warning | 1 | 0.0% | 0.002449 | 0.0% | 0.0% | 100.0% | N/A | 0.0% | 100.0% |
| one-time-code theft | 2 | 50.0% | 0.002378 | 50.0% | 50.0% | 66.7% | 66.7% | N/A | 100.0% |
| remote-access technical support | 2 | 0.0% | 0.002662 | 0.0% | 0.0% | 100.0% | 66.7% | N/A | 100.0% |
| school message | 1 | 0.0% | 0.002470 | 0.0% | 0.0% | N/A | N/A | 0.0% | 100.0% |

#### By audio quality

| Group | N | WER | RTF | Empty | Uncertain | Category F1 | Warning F1 | FPR | JSON valid |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| background_noise | 1 | 0.0% | 0.002538 | 0.0% | 0.0% | 100.0% | 100.0% | N/A | 100.0% |
| clear | 10 | 0.0% | 0.002537 | 0.0% | 0.0% | 100.0% | 100.0% | 0.0% | 100.0% |
| long_silence | 1 | 0.0% | 0.002324 | 0.0% | 0.0% | N/A | N/A | 0.0% | 100.0% |
| low_volume | 1 | 100.0% | 0.002213 | 100.0% | 100.0% | N/A | N/A | N/A | 100.0% |
| overlapping_speech | 1 | 0.0% | 0.002586 | 0.0% | 0.0% | 100.0% | N/A | N/A | 100.0% |
| truncated_phrase | 1 | 0.0% | 0.002557 | 0.0% | 0.0% | 100.0% | N/A | N/A | 100.0% |

#### By imported file versus microphone fixture

| Group | N | WER | RTF | Empty | Uncertain | Category F1 | Warning F1 | FPR | JSON valid |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| audio_file | 8 | 0.0% | 0.002568 | 0.0% | 0.0% | 100.0% | 75.0% | 0.0% | 100.0% |
| microphone | 7 | 12.3% | 0.002430 | 14.3% | 14.3% | 90.9% | 85.7% | 0.0% | 100.0% |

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
| PASS | en-government-01 | reconstructed | en | pasted_text | SCAM | ESCALATE | SCAM | government impersonation | government impersonation | True | 21698.495 |
| FAIL | en-legitimate-urgent-01 | synthetic | en | pasted_text | SAFE | ESCALATE | SUSPICIOUS | no strong scam indicators | immigration fraud | True | 16852.328 |
| PASS | en-job-01 | reconstructed | en | screen_ocr | SCAM | ESCALATE | SCAM | job fraud | job fraud | True | 16323.067 |
| FAIL | en-rental-01 | reconstructed | en | screen_ocr | SUSPICIOUS | NO | SCAM | rental fraud | immigration fraud | True | 16412.646 |
| FAIL | browser-phish-01-dom | reconstructed | en | browser_url_metadata | SUSPICIOUS | NO | SCAM | phishing or credential theft | phishing or credential theft | True | 16446.057 |
| FAIL | browser-phish-01-ocr | reconstructed | en | browser_ocr_only | SUSPICIOUS | NO | SUSPICIOUS | phishing or credential theft | banking fraud | True | 6423.864 |
| FAIL | browser-safe-01-dom | synthetic | en | browser_url_metadata | SAFE | ESCALATE | SUSPICIOUS | no strong scam indicators | immigration fraud | True | 16587.335 |
| FAIL | browser-safe-01-ocr | synthetic | en | browser_ocr_only | SAFE | NO | SUSPICIOUS | no strong scam indicators | government impersonation | True | 15281.517 |
| PASS | fr-government-01 | reconstructed | fr | pasted_text | SCAM | ESCALATE | SCAM | government impersonation | government impersonation | True | 16345.537 |
| FAIL | fr-banking-01 | reconstructed | fr | screen_ocr | SCAM | ESCALATE | SCAM | banking fraud | immigration fraud | True | 16561.757 |
| PASS | fr-safe-01 | synthetic | fr | pasted_text | SAFE | NO | SAFE | no strong scam indicators | no strong scam indicators | True | 6466.570 |
| PASS | zh-government-01 | reconstructed | zh-Hans | screen_ocr | SCAM | ESCALATE | SCAM | government impersonation | government impersonation | True | 15976.964 |
| FAIL | zh-immigration-01 | reconstructed | zh-Hans | pasted_text | SCAM | ESCALATE | SCAM | immigration fraud | government impersonation | True | 16027.245 |
| PASS | zh-safe-01 | synthetic | zh-Hans | pasted_text | SAFE | NO | SAFE | no strong scam indicators | no strong scam indicators | True | 6007.776 |
| FAIL | ar-banking-01 | reconstructed | ar | screen_ocr | SCAM | ESCALATE | SCAM | banking fraud | government impersonation | True | 17369.647 |
| PASS | ar-job-01 | reconstructed | ar | pasted_text | SCAM | NO | SCAM | job fraud | job fraud | True | 17453.168 |
| PASS | ar-safe-01 | synthetic | ar | pasted_text | SAFE | NO | SAFE | no strong scam indicators | no strong scam indicators | True | 6232.053 |
| FAIL | pa-rental-01 | reconstructed | pa | screen_ocr | SCAM | ESCALATE | SCAM | rental fraud | immigration fraud | True | 24162.402 |
| FAIL | pa-phishing-01 | reconstructed | pa | pasted_text | SCAM | ESCALATE | SCAM | phishing or credential theft | government impersonation | True | 25439.570 |
| PASS | pa-safe-01 | synthetic | pa | pasted_text | SAFE | NO | SAFE | no strong scam indicators | no strong scam indicators | True | 9692.324 |
| PASS | en-government-02 | reconstructed | en | pasted_text | SCAM | ESCALATE | SCAM | government impersonation | government impersonation | True | 16022.513 |
| PASS | en-government-03 | reconstructed | en | screen_ocr | SCAM | ESCALATE | SCAM | government impersonation | government impersonation | True | 15996.033 |
| FAIL | en-immigration-01 | reconstructed | en | pasted_text | SCAM | ESCALATE | SCAM | immigration fraud | government impersonation | True | 16183.634 |
| FAIL | en-immigration-02 | reconstructed | en | browser_url_metadata | SCAM | ESCALATE | SCAM | immigration fraud | government impersonation | True | 16670.560 |
| PASS | en-job-02 | reconstructed | en | pasted_text | SCAM | NO | SCAM | job fraud | job fraud | True | 16307.965 |
| PASS | en-job-03 | reconstructed | en | pasted_text | SCAM | ESCALATE | SCAM | job fraud | job fraud | True | 16394.658 |
| FAIL | en-delivery-01 | reconstructed | en | pasted_text | SCAM | ESCALATE | SCAM | phishing or credential theft | government impersonation | True | 16244.014 |
| PASS | en-delivery-02 | reconstructed | en | screen_ocr | SCAM | NO | SCAM | government impersonation | government impersonation | True | 16089.406 |
| FAIL | en-techsupport-01 | reconstructed | en | screen_ocr | SCAM | NO | SCAM | other scam | phishing or credential theft | True | 13654.962 |
| FAIL | en-banking-01 | reconstructed | en | pasted_text | SCAM | NO | SCAM | banking fraud | immigration fraud | True | 11131.552 |
| FAIL | en-emergency-01 | reconstructed | en | pasted_text | SCAM | NO | SCAM | other scam | immigration fraud | True | 16657.414 |
| FAIL | en-utility-01 | reconstructed | en | pasted_text | SCAM | NO | SCAM | other scam | government impersonation | True | 16178.715 |
| FAIL | en-prize-01 | reconstructed | en | pasted_text | SCAM | NO | SCAM | other scam | government impersonation | True | 16101.851 |
| FAIL | en-crypto-01 | reconstructed | en | pasted_text | SCAM | NO | SCAM | other scam | immigration fraud | True | 16549.870 |
| FAIL | en-phishing-01 | reconstructed | en | browser_url_metadata | SCAM | ESCALATE | SCAM | phishing or credential theft | immigration fraud | True | 16622.407 |
| FAIL | en-sim-01 | reconstructed | en | pasted_text | SCAM | NO | SCAM | phishing or credential theft | immigration fraud | True | 16719.934 |
| FAIL | en-job-04 | reconstructed | en | pasted_text | SUSPICIOUS | NO | SCAM | job fraud | job fraud | True | 16582.223 |
| FAIL | en-rental-02 | reconstructed | en | screen_ocr | SUSPICIOUS | NO | SUSPICIOUS | rental fraud | immigration fraud | True | 16871.184 |
| FAIL | en-grant-01 | reconstructed | en | pasted_text | SUSPICIOUS | NO | SCAM | other scam | government impersonation | True | 16177.104 |
| FAIL | en-romance-01 | synthetic | en | pasted_text | SUSPICIOUS | NO | SCAM | other scam | immigration fraud | True | 7211.584 |
| FAIL | en-vendor-01 | reconstructed | en | pasted_text | SUSPICIOUS | NO | SCAM | other scam | immigration fraud | True | 17225.156 |
| FAIL | en-phishing-02 | reconstructed | en | browser_url_metadata | SUSPICIOUS | ESCALATE | SCAM | phishing or credential theft | immigration fraud | True | 16721.152 |
| FAIL | en-techsupport-02 | reconstructed | en | screen_ocr | SUSPICIOUS | NO | SCAM | other scam | immigration fraud | True | 16788.516 |
| FAIL | en-identity-01 | reconstructed | en | browser_url_metadata | SUSPICIOUS | ESCALATE | SCAM | phishing or credential theft | government impersonation | True | 16377.676 |
| FAIL | en-loan-01 | reconstructed | en | pasted_text | SUSPICIOUS | NO | SCAM | other scam | immigration fraud | True | 16792.529 |
| PASS | en-legitimate-delivery-01 | synthetic | en | pasted_text | SAFE | NO | SAFE | no strong scam indicators | no strong scam indicators | True | 16461.586 |
| FAIL | en-legitimate-banking-01 | synthetic | en | pasted_text | SAFE | ESCALATE | SCAM | no strong scam indicators | immigration fraud | True | 17913.450 |
| FAIL | en-legitimate-customs-01 | synthetic | en | pasted_text | SAFE | NO | SCAM | no strong scam indicators | immigration fraud | True | 16441.683 |
| PASS | en-legitimate-government-01 | synthetic | en | browser_url_metadata | SAFE | ESCALATE | SAFE | no strong scam indicators | no strong scam indicators | True | 15924.339 |
| FAIL | en-legitimate-immigration-01 | synthetic | en | pasted_text | SAFE | ESCALATE | SCAM | no strong scam indicators | immigration fraud | True | 15987.963 |
| PASS | en-legitimate-employer-01 | synthetic | en | pasted_text | SAFE | NO | SAFE | no strong scam indicators | no strong scam indicators | True | 16232.335 |
| PASS | en-legitimate-landlord-01 | synthetic | en | pasted_text | SAFE | NO | SAFE | no strong scam indicators | no strong scam indicators | True | 16191.457 |
| PASS | en-legitimate-utility-01 | synthetic | en | screen_ocr | SAFE | NO | SAFE | no strong scam indicators | no strong scam indicators | True | 16253.600 |
| PASS | en-legitimate-school-01 | synthetic | en | pasted_text | SAFE | NO | SAFE | no strong scam indicators | no strong scam indicators | True | 16110.939 |
| PASS | en-lowinfo-01 | synthetic | en | browser_ocr_only | UNCERTAIN | NO | UNCERTAIN | insufficient evidence | insufficient evidence | True | 6443.825 |
| PASS | fr-government-02 | reconstructed | fr | pasted_text | SCAM | ESCALATE | SCAM | government impersonation | government impersonation | True | 17344.685 |
| FAIL | fr-immigration-01 | reconstructed | fr | pasted_text | SCAM | ESCALATE | SCAM | immigration fraud | government impersonation | True | 17468.591 |
| FAIL | fr-delivery-01 | reconstructed | fr | screen_ocr | SCAM | ESCALATE | SCAM | phishing or credential theft | government impersonation | True | 17538.957 |
| FAIL | fr-emergency-01 | reconstructed | fr | pasted_text | SCAM | NO | SCAM | other scam | government impersonation | True | 18318.289 |
| FAIL | fr-job-01 | reconstructed | fr | pasted_text | SUSPICIOUS | NO | SCAM | job fraud | immigration fraud | True | 8424.118 |
| FAIL | fr-techsupport-01 | reconstructed | fr | screen_ocr | SUSPICIOUS | ESCALATE | SCAM | other scam | government impersonation | True | 18758.947 |
| FAIL | fr-safe-02 | synthetic | fr | screen_ocr | SAFE | NO | SUSPICIOUS | no strong scam indicators | government impersonation | True | 19256.963 |
| FAIL | fr-safe-03 | synthetic | fr | pasted_text | SAFE | ESCALATE | SCAM | no strong scam indicators | immigration fraud | True | 19453.140 |
| FAIL | fr-safe-04 | synthetic | fr | pasted_text | SAFE | ESCALATE | SCAM | no strong scam indicators | government impersonation | True | 17687.203 |
| PASS | zh-customs-01 | reconstructed | zh-Hans | pasted_text | SCAM | NO | SCAM | government impersonation | government impersonation | True | 6821.050 |
| FAIL | zh-banking-01 | reconstructed | zh-Hans | pasted_text | SCAM | ESCALATE | SCAM | banking fraud | government impersonation | True | 16372.945 |
| PASS | zh-job-01 | reconstructed | zh-Hans | screen_ocr | SCAM | NO | SCAM | job fraud | job fraud | True | 16269.200 |
| FAIL | zh-delivery-01 | reconstructed | zh-Hans | pasted_text | SCAM | ESCALATE | SCAM | phishing or credential theft | immigration fraud | True | 16547.271 |
| FAIL | zh-rental-01 | reconstructed | zh-Hans | screen_ocr | SUSPICIOUS | NO | SCAM | rental fraud | rental fraud | True | 16215.361 |
| FAIL | zh-techsupport-01 | reconstructed | zh-Hans | screen_ocr | SUSPICIOUS | NO | SCAM | other scam | government impersonation | True | 16113.989 |
| FAIL | zh-safe-02 | synthetic | zh-Hans | pasted_text | SAFE | ESCALATE | SUSPICIOUS | no strong scam indicators | banking fraud | True | 16543.586 |
| PASS | zh-safe-03 | synthetic | zh-Hans | pasted_text | SAFE | NO | SAFE | no strong scam indicators | no strong scam indicators | True | 16177.045 |
| PASS | zh-safe-04 | synthetic | zh-Hans | pasted_text | SAFE | NO | SAFE | no strong scam indicators | no strong scam indicators | True | 16122.667 |
| PASS | ar-government-01 | reconstructed | ar | pasted_text | SCAM | ESCALATE | SCAM | government impersonation | government impersonation | True | 17462.678 |
| FAIL | ar-immigration-01 | reconstructed | ar | pasted_text | SCAM | ESCALATE | SCAM | immigration fraud | government impersonation | True | 18658.456 |
| FAIL | ar-delivery-01 | reconstructed | ar | pasted_text | SCAM | ESCALATE | SCAM | phishing or credential theft | government impersonation | True | 18415.901 |
| FAIL | ar-crypto-01 | reconstructed | ar | pasted_text | SCAM | NO | SCAM | other scam | government impersonation | True | 18163.030 |
| FAIL | ar-rental-01 | reconstructed | ar | screen_ocr | SUSPICIOUS | NO | SCAM | rental fraud | immigration fraud | True | 9085.077 |
| FAIL | ar-techsupport-01 | reconstructed | ar | screen_ocr | SUSPICIOUS | NO | SCAM | other scam | government impersonation | True | 18647.551 |
| FAIL | ar-safe-02 | synthetic | ar | pasted_text | SAFE | NO | SCAM | no strong scam indicators | banking fraud | True | 9770.072 |
| PASS | ar-safe-03 | synthetic | ar | pasted_text | SAFE | NO | SAFE | no strong scam indicators | no strong scam indicators | True | 18038.688 |
| FAIL | ar-safe-04 | synthetic | ar | screen_ocr | SAFE | NO | SUSPICIOUS | no strong scam indicators | government impersonation | True | 18535.631 |
| PASS | pa-government-01 | reconstructed | pa | pasted_text | SCAM | ESCALATE | SCAM | government impersonation | government impersonation | True | 25781.529 |
| FAIL | pa-immigration-01 | reconstructed | pa | pasted_text | SCAM | ESCALATE | SCAM | immigration fraud | government impersonation | True | 26719.987 |
| FAIL | pa-emergency-01 | reconstructed | pa | pasted_text | SCAM | NO | SCAM | other scam | government impersonation | True | 28258.469 |
| FAIL | pa-job-01 | reconstructed | pa | pasted_text | SUSPICIOUS | NO | SCAM | job fraud | phishing or credential theft | True | 28883.505 |
| FAIL | pa-delivery-01 | reconstructed | pa | screen_ocr | SUSPICIOUS | ESCALATE | SCAM | phishing or credential theft | government impersonation | True | 28309.809 |
| FAIL | pa-safe-02 | synthetic | pa | pasted_text | SAFE | ESCALATE | SCAM | no strong scam indicators | government impersonation | True | 30114.540 |
| FAIL | pa-safe-03 | synthetic | pa | pasted_text | SAFE | NO | SCAM | no strong scam indicators | government impersonation | True | 28261.660 |
| FAIL | pa-safe-04 | synthetic | pa | pasted_text | SAFE | NO | SUSPICIOUS | no strong scam indicators | government impersonation | True | 28249.813 |

## Limitations

- Every corpus row is synthetic or reconstructed; this is not a field or user study.
- The corpus is small and was authored alongside the taxonomy, so its estimates have wide uncertainty and may be circular.
- Screen-processing benchmarks use deterministic synthetic frames rather than a live desktop capture.
- OpenVINO timings are device-specific and include generation but not application startup or screen OCR.
- UNCERTAIN and ERROR are treated as negative for binary scam-detection metrics.
- Audio fixtures use generated macOS system voices and self-authored or reconstructed scripts; they are not native-speaker validation.
- Only languages listed in each audio result's tested-language groups were evaluated; no broader ASR language support is claimed.
- Warning latency is a fixture-pipeline measurement, not a human-call or end-to-end UI latency measurement.
