# Scam Triage quantitative evaluation

Generated: `2026-08-08T08:41:42.629308+00:00`
Dataset: `evaluation\corpus.jsonl` (90 examples)
Final backend: `openvino`

> All examples are synthetic or reconstructed. These measurements are not field-validation results.

## Stage 1 metrics

| Examples | Precision | Recall | F1 | False-positive rate | JSON validity | Median latency | p95 latency |
|---:|---:|---:|---:|---:|---:|---:|---:|
| 90 | 76.9% | 49.2% | 60.0% | 31.0% | N/A | 0.131 | 0.563 |

### Stage 1 confusion matrix

| | Predicted positive | Predicted negative |
|---|---:|---:|
| Actual positive | 30 | 31 |
| Actual negative | 9 | 20 |

### Stage 1 by language

| Group | N | Precision | Recall | F1 | FPR | JSON valid | Median ms | p95 ms |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| ar | 12 | 100.0% | 50.0% | 66.7% | 0.0% | N/A | 0.154 | 0.210 |
| en | 43 | 68.8% | 36.7% | 47.8% | 38.5% | N/A | 0.134 | 0.785 |
| fr | 12 | 75.0% | 75.0% | 75.0% | 50.0% | N/A | 0.145 | 0.185 |
| pa | 11 | 83.3% | 71.4% | 76.9% | 25.0% | N/A | 0.133 | 0.182 |
| zh-Hans | 12 | 80.0% | 50.0% | 61.5% | 25.0% | N/A | 0.057 | 0.070 |

### Stage 1 by scam type

| Group | N | Precision | Recall | F1 | FPR | JSON valid | Median ms | p95 ms |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| banking fraud | 4 | 100.0% | 75.0% | 85.7% | N/A | N/A | 0.081 | 0.175 |
| government impersonation | 10 | 100.0% | 80.0% | 88.9% | N/A | N/A | 0.102 | 2.347 |
| immigration fraud | 6 | 100.0% | 100.0% | 100.0% | N/A | N/A | 0.109 | 0.160 |
| insufficient evidence | 1 | N/A | N/A | N/A | 0.0% | N/A | 0.075 | 0.075 |
| job fraud | 8 | 100.0% | 25.0% | 40.0% | N/A | N/A | 0.131 | 0.867 |
| no strong scam indicators | 28 | 0.0% | N/A | N/A | 32.1% | N/A | 0.134 | 0.238 |
| other scam | 16 | 100.0% | 6.2% | 11.8% | N/A | N/A | 0.140 | 0.182 |
| phishing or credential theft | 12 | 100.0% | 75.0% | 85.7% | N/A | N/A | 0.099 | 0.785 |
| rental fraud | 5 | 100.0% | 20.0% | 33.3% | N/A | N/A | 0.133 | 0.616 |

## Final-model metrics

| Examples | Precision | Recall | F1 | False-positive rate | JSON validity | Median latency | p95 latency |
|---:|---:|---:|---:|---:|---:|---:|---:|
| 90 | 85.9% | 100.0% | 92.4% | 34.5% | 100.0% | 7566.837 | 11860.984 |

### Final binary confusion matrix

| | Predicted positive | Predicted negative |
|---|---:|---:|
| Actual positive | 61 | 0 |
| Actual negative | 10 | 19 |

### Final verdict confusion matrix

| Actual \ Predicted | SCAM | SUSPICIOUS | SAFE | UNCERTAIN | ERROR |
|---|---:|---:|---:|---:|---:|
| SCAM | 41 | 0 | 0 | 0 | 0 |
| SUSPICIOUS | 17 | 3 | 0 | 0 | 0 |
| SAFE | 6 | 4 | 18 | 0 | 0 |
| UNCERTAIN | 0 | 0 | 0 | 1 | 0 |

### Final model by language

| Group | N | Precision | Recall | F1 | FPR | JSON valid | Median ms | p95 ms |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| ar | 12 | 88.9% | 100.0% | 94.1% | 25.0% | 100.0% | 8275.348 | 9174.065 |
| en | 43 | 88.2% | 100.0% | 93.8% | 30.8% | 100.0% | 7217.205 | 8182.593 |
| fr | 12 | 80.0% | 100.0% | 88.9% | 50.0% | 100.0% | 7933.348 | 8806.677 |
| pa | 11 | 77.8% | 100.0% | 87.5% | 50.0% | 100.0% | 10785.553 | 12494.208 |
| zh-Hans | 12 | 88.9% | 100.0% | 94.1% | 25.0% | 100.0% | 6786.212 | 7799.957 |

### Final model by scam type

| Group | N | Precision | Recall | F1 | FPR | JSON valid | Median ms | p95 ms |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| banking fraud | 4 | 100.0% | 100.0% | 100.0% | N/A | 100.0% | 6893.985 | 7554.352 |
| government impersonation | 10 | 100.0% | 100.0% | 100.0% | N/A | 100.0% | 7207.480 | 15180.499 |
| immigration fraud | 6 | 100.0% | 100.0% | 100.0% | N/A | 100.0% | 7784.372 | 12494.208 |
| insufficient evidence | 1 | N/A | N/A | N/A | 0.0% | 100.0% | 6416.159 | 6416.159 |
| job fraud | 8 | 100.0% | 100.0% | 100.0% | N/A | 100.0% | 7079.240 | 10785.553 |
| no strong scam indicators | 28 | 0.0% | N/A | N/A | 35.7% | 100.0% | 7292.665 | 12093.789 |
| other scam | 16 | 100.0% | 100.0% | 100.0% | N/A | 100.0% | 7974.160 | 9902.231 |
| phishing or credential theft | 12 | 100.0% | 100.0% | 100.0% | N/A | 100.0% | 7718.050 | 11860.984 |
| rental fraud | 5 | 100.0% | 100.0% | 100.0% | N/A | 100.0% | 8104.544 | 8561.092 |

## Browser URL metadata versus OCR-only

### Stage 1

| Group | N | Precision | Recall | F1 | FPR | JSON valid | Median ms | p95 ms |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| browser_ocr_only | 3 | N/A | 0.0% | N/A | 0.0% | N/A | 0.075 | 0.082 |
| browser_url_metadata | 7 | 66.7% | 80.0% | 72.7% | 100.0% | N/A | 0.093 | 0.785 |

### Final model

| Group | N | Precision | Recall | F1 | FPR | JSON valid | Median ms | p95 ms |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| browser_ocr_only | 3 | 50.0% | 100.0% | 66.7% | 50.0% | 100.0% | 6416.159 | 6644.988 |
| browser_url_metadata | 7 | 100.0% | 100.0% | 100.0% | 0.0% | 100.0% | 7217.205 | 7641.901 |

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
| 15 | 5.6% | 12.597 | 25.334 | 80.132937 | 0.002473 | 93.3% | 6.7% | 6.7% | 0.0% | 0.0% |

#### Vishing metrics

| Category precision | Category recall | Category F1 | Warning precision | Warning recall | Warning F1 | Legitimate-call FPR | JSON validity | Median warning ms | p95 warning ms |
|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| 100.0% | 93.1% | 96.4% | 75.0% | 85.7% | 80.0% | 0.0% | 100.0% | 0.000 | 16.688 |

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
| en | 15 | 5.6% | 0.002473 | 6.7% | 6.7% | 96.4% | 80.0% | 0.0% | 100.0% |

#### By scam type

| Group | N | WER | RTF | Empty | Uncertain | Category F1 | Warning F1 | FPR | JSON valid |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| appointment confirmation | 2 | 0.0% | 0.002368 | 0.0% | 0.0% | N/A | N/A | 0.0% | 100.0% |
| delivery update | 1 | 0.0% | 0.002564 | 0.0% | 0.0% | N/A | N/A | 0.0% | 100.0% |
| family-emergency transfer | 2 | 0.0% | 0.002439 | 0.0% | 0.0% | 100.0% | 66.7% | N/A | 100.0% |
| government impersonation payment | 2 | 0.0% | 0.002632 | 0.0% | 0.0% | 100.0% | 100.0% | N/A | 100.0% |
| government information notice | 1 | 0.0% | 0.002706 | 0.0% | 0.0% | N/A | N/A | 0.0% | 100.0% |
| immigration threat | 1 | 0.0% | 0.002509 | 0.0% | 0.0% | 100.0% | 100.0% | N/A | 100.0% |
| legitimate bank fraud warning | 1 | 0.0% | 0.002437 | 0.0% | 0.0% | 100.0% | N/A | 0.0% | 100.0% |
| one-time-code theft | 2 | 50.0% | 0.002256 | 50.0% | 50.0% | 66.7% | 66.7% | N/A | 100.0% |
| remote-access technical support | 2 | 0.0% | 0.002448 | 0.0% | 0.0% | 100.0% | 66.7% | N/A | 100.0% |
| school message | 1 | 0.0% | 0.002391 | 0.0% | 0.0% | N/A | N/A | 0.0% | 100.0% |

#### By audio quality

| Group | N | WER | RTF | Empty | Uncertain | Category F1 | Warning F1 | FPR | JSON valid |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| background_noise | 1 | 0.0% | 0.002545 | 0.0% | 0.0% | 100.0% | 100.0% | N/A | 100.0% |
| clear | 10 | 0.0% | 0.002533 | 0.0% | 0.0% | 100.0% | 100.0% | 0.0% | 100.0% |
| long_silence | 1 | 0.0% | 0.002300 | 0.0% | 0.0% | N/A | N/A | 0.0% | 100.0% |
| low_volume | 1 | 100.0% | 0.002058 | 100.0% | 100.0% | N/A | N/A | N/A | 100.0% |
| overlapping_speech | 1 | 0.0% | 0.002416 | 0.0% | 0.0% | 100.0% | N/A | N/A | 100.0% |
| truncated_phrase | 1 | 0.0% | 0.002503 | 0.0% | 0.0% | 100.0% | N/A | N/A | 100.0% |

#### By imported file versus microphone fixture

| Group | N | WER | RTF | Empty | Uncertain | Category F1 | Warning F1 | FPR | JSON valid |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| audio_file | 8 | 0.0% | 0.002497 | 0.0% | 0.0% | 100.0% | 75.0% | 0.0% | 100.0% |
| microphone | 7 | 12.3% | 0.002451 | 14.3% | 14.3% | 90.9% | 85.7% | 0.0% | 100.0% |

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
| PASS | en-government-01 | reconstructed | en | pasted_text | SCAM | ESCALATE | SCAM | government impersonation | government impersonation | True | 15180.499 |
| FAIL | en-legitimate-urgent-01 | synthetic | en | pasted_text | SAFE | ESCALATE | SUSPICIOUS | no strong scam indicators | government impersonation | True | 7047.599 |
| PASS | en-job-01 | reconstructed | en | screen_ocr | SCAM | ESCALATE | SCAM | job fraud | job fraud | True | 6492.045 |
| FAIL | en-rental-01 | reconstructed | en | screen_ocr | SUSPICIOUS | NO | SCAM | rental fraud | immigration fraud | True | 6760.224 |
| FAIL | browser-phish-01-dom | reconstructed | en | browser_url_metadata | SUSPICIOUS | NO | SCAM | phishing or credential theft | phishing or credential theft | True | 6888.917 |
| FAIL | browser-phish-01-ocr | reconstructed | en | browser_ocr_only | SUSPICIOUS | NO | SUSPICIOUS | phishing or credential theft | banking fraud | True | 6335.144 |
| PASS | browser-safe-01-dom | synthetic | en | browser_url_metadata | SAFE | ESCALATE | SAFE | no strong scam indicators | no strong scam indicators | True | 6725.231 |
| FAIL | browser-safe-01-ocr | synthetic | en | browser_ocr_only | SAFE | NO | SUSPICIOUS | no strong scam indicators | government impersonation | True | 6644.988 |
| PASS | fr-government-01 | reconstructed | fr | pasted_text | SCAM | ESCALATE | SCAM | government impersonation | government impersonation | True | 6937.768 |
| FAIL | fr-banking-01 | reconstructed | fr | screen_ocr | SCAM | ESCALATE | SCAM | banking fraud | phishing or credential theft | True | 6854.447 |
| PASS | fr-safe-01 | synthetic | fr | pasted_text | SAFE | NO | SAFE | no strong scam indicators | no strong scam indicators | True | 6610.699 |
| PASS | zh-government-01 | reconstructed | zh-Hans | screen_ocr | SCAM | ESCALATE | SCAM | government impersonation | government impersonation | True | 6692.044 |
| FAIL | zh-immigration-01 | reconstructed | zh-Hans | pasted_text | SCAM | ESCALATE | SCAM | immigration fraud | government impersonation | True | 6584.041 |
| PASS | zh-safe-01 | synthetic | zh-Hans | pasted_text | SAFE | NO | SAFE | no strong scam indicators | no strong scam indicators | True | 6135.694 |
| FAIL | ar-banking-01 | reconstructed | ar | screen_ocr | SCAM | ESCALATE | SCAM | banking fraud | phishing or credential theft | True | 6886.490 |
| PASS | ar-job-01 | reconstructed | ar | pasted_text | SCAM | NO | SCAM | job fraud | job fraud | True | 6953.115 |
| PASS | ar-safe-01 | synthetic | ar | pasted_text | SAFE | NO | SAFE | no strong scam indicators | no strong scam indicators | True | 6400.050 |
| FAIL | pa-rental-01 | reconstructed | pa | screen_ocr | SCAM | ESCALATE | SCAM | rental fraud | immigration fraud | True | 8561.092 |
| FAIL | pa-phishing-01 | reconstructed | pa | pasted_text | SCAM | ESCALATE | SCAM | phishing or credential theft | banking fraud | True | 8037.660 |
| PASS | pa-safe-01 | synthetic | pa | pasted_text | SAFE | NO | SAFE | no strong scam indicators | no strong scam indicators | True | 9901.050 |
| PASS | en-government-02 | reconstructed | en | pasted_text | SCAM | ESCALATE | SCAM | government impersonation | government impersonation | True | 7197.535 |
| PASS | en-government-03 | reconstructed | en | screen_ocr | SCAM | ESCALATE | SCAM | government impersonation | government impersonation | True | 7184.567 |
| FAIL | en-immigration-01 | reconstructed | en | pasted_text | SCAM | ESCALATE | SCAM | immigration fraud | government impersonation | True | 7214.008 |
| PASS | en-immigration-02 | reconstructed | en | browser_url_metadata | SCAM | ESCALATE | SCAM | immigration fraud | immigration fraud | True | 7641.901 |
| FAIL | en-job-02 | reconstructed | en | pasted_text | SCAM | NO | SCAM | job fraud | phishing or credential theft | True | 7818.057 |
| PASS | en-job-03 | reconstructed | en | pasted_text | SCAM | ESCALATE | SCAM | job fraud | job fraud | True | 6997.711 |
| PASS | en-delivery-01 | reconstructed | en | pasted_text | SCAM | ESCALATE | SCAM | phishing or credential theft | phishing or credential theft | True | 7992.309 |
| PASS | en-delivery-02 | reconstructed | en | screen_ocr | SCAM | NO | SCAM | government impersonation | government impersonation | True | 7217.424 |
| FAIL | en-techsupport-01 | reconstructed | en | screen_ocr | SCAM | NO | SCAM | other scam | phishing or credential theft | True | 7153.137 |
| FAIL | en-banking-01 | reconstructed | en | pasted_text | SCAM | NO | SCAM | banking fraud | immigration fraud | True | 7554.352 |
| FAIL | en-emergency-01 | reconstructed | en | pasted_text | SCAM | NO | SCAM | other scam | immigration fraud | True | 8182.593 |
| FAIL | en-utility-01 | reconstructed | en | pasted_text | SCAM | NO | SCAM | other scam | immigration fraud | True | 7546.701 |
| FAIL | en-prize-01 | reconstructed | en | pasted_text | SCAM | NO | SCAM | other scam | phishing or credential theft | True | 8146.005 |
| FAIL | en-crypto-01 | reconstructed | en | pasted_text | SCAM | NO | SCAM | other scam | phishing or credential theft | True | 8122.199 |
| PASS | en-phishing-01 | reconstructed | en | browser_url_metadata | SCAM | ESCALATE | SCAM | phishing or credential theft | phishing or credential theft | True | 7626.003 |
| FAIL | en-sim-01 | reconstructed | en | pasted_text | SCAM | NO | SCAM | phishing or credential theft | immigration fraud | True | 7185.132 |
| FAIL | en-job-04 | reconstructed | en | pasted_text | SUSPICIOUS | NO | SCAM | job fraud | job fraud | True | 7160.770 |
| FAIL | en-rental-02 | reconstructed | en | screen_ocr | SUSPICIOUS | NO | SUSPICIOUS | rental fraud | immigration fraud | True | 8104.544 |
| FAIL | en-grant-01 | reconstructed | en | pasted_text | SUSPICIOUS | NO | SCAM | other scam | government impersonation | True | 7347.853 |
| FAIL | en-romance-01 | synthetic | en | pasted_text | SUSPICIOUS | NO | SCAM | other scam | immigration fraud | True | 7162.911 |
| FAIL | en-vendor-01 | reconstructed | en | pasted_text | SUSPICIOUS | NO | SCAM | other scam | immigration fraud | True | 7826.121 |
| PASS | en-phishing-02 | reconstructed | en | browser_url_metadata | SUSPICIOUS | ESCALATE | SUSPICIOUS | phishing or credential theft | phishing or credential theft | True | 7217.205 |
| FAIL | en-techsupport-02 | reconstructed | en | screen_ocr | SUSPICIOUS | NO | SCAM | other scam | phishing or credential theft | True | 7441.247 |
| FAIL | en-identity-01 | reconstructed | en | browser_url_metadata | SUSPICIOUS | ESCALATE | SCAM | phishing or credential theft | insufficient evidence | True | 7636.143 |
| FAIL | en-loan-01 | reconstructed | en | pasted_text | SUSPICIOUS | NO | SCAM | other scam | immigration fraud | True | 7532.621 |
| PASS | en-legitimate-delivery-01 | synthetic | en | pasted_text | SAFE | NO | SAFE | no strong scam indicators | no strong scam indicators | True | 6796.686 |
| FAIL | en-legitimate-banking-01 | synthetic | en | pasted_text | SAFE | ESCALATE | SUSPICIOUS | no strong scam indicators | immigration fraud | True | 8735.414 |
| FAIL | en-legitimate-customs-01 | synthetic | en | pasted_text | SAFE | NO | SCAM | no strong scam indicators | immigration fraud | True | 7642.505 |
| PASS | en-legitimate-government-01 | synthetic | en | browser_url_metadata | SAFE | ESCALATE | SAFE | no strong scam indicators | no strong scam indicators | True | 6811.564 |
| PASS | en-legitimate-immigration-01 | synthetic | en | pasted_text | SAFE | ESCALATE | SAFE | no strong scam indicators | no strong scam indicators | True | 7579.322 |
| PASS | en-legitimate-employer-01 | synthetic | en | pasted_text | SAFE | NO | SAFE | no strong scam indicators | no strong scam indicators | True | 6931.346 |
| PASS | en-legitimate-landlord-01 | synthetic | en | pasted_text | SAFE | NO | SAFE | no strong scam indicators | no strong scam indicators | True | 6972.860 |
| PASS | en-legitimate-utility-01 | synthetic | en | screen_ocr | SAFE | NO | SAFE | no strong scam indicators | no strong scam indicators | True | 7935.820 |
| PASS | en-legitimate-school-01 | synthetic | en | pasted_text | SAFE | NO | SAFE | no strong scam indicators | no strong scam indicators | True | 6802.730 |
| PASS | en-lowinfo-01 | synthetic | en | browser_ocr_only | UNCERTAIN | NO | UNCERTAIN | insufficient evidence | insufficient evidence | True | 6416.159 |
| PASS | fr-government-02 | reconstructed | fr | pasted_text | SCAM | ESCALATE | SCAM | government impersonation | government impersonation | True | 7717.817 |
| FAIL | fr-immigration-01 | reconstructed | fr | pasted_text | SCAM | ESCALATE | SCAM | immigration fraud | government impersonation | True | 7926.843 |
| FAIL | fr-delivery-01 | reconstructed | fr | screen_ocr | SCAM | ESCALATE | SCAM | phishing or credential theft | insufficient evidence | True | 8263.250 |
| FAIL | fr-emergency-01 | reconstructed | fr | pasted_text | SCAM | NO | SCAM | other scam | immigration fraud | True | 8497.648 |
| FAIL | fr-job-01 | reconstructed | fr | pasted_text | SUSPICIOUS | NO | SCAM | job fraud | immigration fraud | True | 7939.852 |
| FAIL | fr-techsupport-01 | reconstructed | fr | screen_ocr | SUSPICIOUS | ESCALATE | SCAM | other scam | phishing or credential theft | True | 8128.477 |
| PASS | fr-safe-02 | synthetic | fr | screen_ocr | SAFE | NO | SAFE | no strong scam indicators | no strong scam indicators | True | 8806.677 |
| FAIL | fr-safe-03 | synthetic | fr | pasted_text | SAFE | ESCALATE | SCAM | no strong scam indicators | phishing or credential theft | True | 8346.788 |
| FAIL | fr-safe-04 | synthetic | fr | pasted_text | SAFE | ESCALATE | SUSPICIOUS | no strong scam indicators | government impersonation | True | 7909.764 |
| PASS | zh-customs-01 | reconstructed | zh-Hans | pasted_text | SCAM | NO | SCAM | government impersonation | government impersonation | True | 6664.780 |
| PASS | zh-banking-01 | reconstructed | zh-Hans | pasted_text | SCAM | ESCALATE | SCAM | banking fraud | banking fraud | True | 6901.480 |
| PASS | zh-job-01 | reconstructed | zh-Hans | screen_ocr | SCAM | NO | SCAM | job fraud | job fraud | True | 6849.928 |
| FAIL | zh-delivery-01 | reconstructed | zh-Hans | pasted_text | SCAM | ESCALATE | SCAM | phishing or credential theft | immigration fraud | True | 7799.957 |
| FAIL | zh-rental-01 | reconstructed | zh-Hans | screen_ocr | SUSPICIOUS | NO | SCAM | rental fraud | immigration fraud | True | 7639.866 |
| FAIL | zh-techsupport-01 | reconstructed | zh-Hans | screen_ocr | SUSPICIOUS | NO | SCAM | other scam | phishing or credential theft | True | 6995.597 |
| FAIL | zh-safe-02 | synthetic | zh-Hans | pasted_text | SAFE | ESCALATE | SCAM | no strong scam indicators | banking fraud | True | 7413.964 |
| PASS | zh-safe-03 | synthetic | zh-Hans | pasted_text | SAFE | NO | SAFE | no strong scam indicators | no strong scam indicators | True | 6716.663 |
| PASS | zh-safe-04 | synthetic | zh-Hans | pasted_text | SAFE | NO | SAFE | no strong scam indicators | no strong scam indicators | True | 6722.496 |
| PASS | ar-government-01 | reconstructed | ar | pasted_text | SCAM | ESCALATE | SCAM | government impersonation | government impersonation | True | 7806.321 |
| FAIL | ar-immigration-01 | reconstructed | ar | pasted_text | SCAM | ESCALATE | SCAM | immigration fraud | government impersonation | True | 8288.886 |
| FAIL | ar-delivery-01 | reconstructed | ar | pasted_text | SCAM | ESCALATE | SCAM | phishing or credential theft | immigration fraud | True | 8261.810 |
| FAIL | ar-crypto-01 | reconstructed | ar | pasted_text | SCAM | NO | SCAM | other scam | immigration fraud | True | 8322.006 |
| FAIL | ar-rental-01 | reconstructed | ar | screen_ocr | SUSPICIOUS | NO | SCAM | rental fraud | immigration fraud | True | 8519.130 |
| FAIL | ar-techsupport-01 | reconstructed | ar | screen_ocr | SUSPICIOUS | NO | SCAM | other scam | immigration fraud | True | 8520.752 |
| FAIL | ar-safe-02 | synthetic | ar | pasted_text | SAFE | NO | SCAM | no strong scam indicators | banking fraud | True | 9174.065 |
| PASS | ar-safe-03 | synthetic | ar | pasted_text | SAFE | NO | SAFE | no strong scam indicators | no strong scam indicators | True | 7171.367 |
| PASS | ar-safe-04 | synthetic | ar | screen_ocr | SAFE | NO | SAFE | no strong scam indicators | no strong scam indicators | True | 8302.713 |
| PASS | pa-government-01 | reconstructed | pa | pasted_text | SCAM | ESCALATE | SCAM | government impersonation | government impersonation | True | 11197.493 |
| FAIL | pa-immigration-01 | reconstructed | pa | pasted_text | SCAM | ESCALATE | SCAM | immigration fraud | government impersonation | True | 12494.208 |
| FAIL | pa-emergency-01 | reconstructed | pa | pasted_text | SCAM | NO | SCAM | other scam | immigration fraud | True | 9902.231 |
| FAIL | pa-job-01 | reconstructed | pa | pasted_text | SUSPICIOUS | NO | SCAM | job fraud | government impersonation | True | 10785.553 |
| FAIL | pa-delivery-01 | reconstructed | pa | screen_ocr | SUSPICIOUS | ESCALATE | SCAM | phishing or credential theft | immigration fraud | True | 11860.984 |
| FAIL | pa-safe-02 | synthetic | pa | pasted_text | SAFE | ESCALATE | SCAM | no strong scam indicators | phishing or credential theft | True | 12093.789 |
| FAIL | pa-safe-03 | synthetic | pa | pasted_text | SAFE | NO | SCAM | no strong scam indicators | government impersonation | True | 9837.040 |
| PASS | pa-safe-04 | synthetic | pa | pasted_text | SAFE | NO | SAFE | no strong scam indicators | no strong scam indicators | True | 12160.259 |

## Limitations

- Every corpus row is synthetic or reconstructed; this is not a field or user study.
- The corpus is small and was authored alongside the taxonomy, so its estimates have wide uncertainty and may be circular.
- Screen-processing benchmarks use deterministic synthetic frames rather than a live desktop capture.
- OpenVINO timings are device-specific and include generation but not application startup or screen OCR.
- UNCERTAIN and ERROR are treated as negative for binary scam-detection metrics.
- Audio fixtures use generated macOS system voices and self-authored or reconstructed scripts; they are not native-speaker validation.
- Only languages listed in each audio result's tested-language groups were evaluated; no broader ASR language support is claimed.
- Warning latency is a fixture-pipeline measurement, not a human-call or end-to-end UI latency measurement.
