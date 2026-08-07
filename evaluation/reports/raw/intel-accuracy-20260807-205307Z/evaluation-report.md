# Scam Triage quantitative evaluation

Generated: `2026-08-07T20:56:36.481068+00:00`
Dataset: `evaluation\corpus.jsonl` (90 examples)
Final backend: `openvino`

> All examples are synthetic or reconstructed. These measurements are not field-validation results.

## Stage 1 metrics

| Examples | Precision | Recall | F1 | False-positive rate | JSON validity | Median latency | p95 latency |
|---:|---:|---:|---:|---:|---:|---:|---:|
| 90 | 76.9% | 49.2% | 60.0% | 31.0% | N/A | 0.130 | 0.563 |

### Stage 1 confusion matrix

| | Predicted positive | Predicted negative |
|---|---:|---:|
| Actual positive | 30 | 31 |
| Actual negative | 9 | 20 |

### Stage 1 by language

| Group | N | Precision | Recall | F1 | FPR | JSON valid | Median ms | p95 ms |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| ar | 12 | 100.0% | 50.0% | 66.7% | 0.0% | N/A | 0.157 | 0.215 |
| en | 43 | 68.8% | 36.7% | 47.8% | 38.5% | N/A | 0.133 | 0.792 |
| fr | 12 | 75.0% | 75.0% | 75.0% | 50.0% | N/A | 0.147 | 0.191 |
| pa | 11 | 83.3% | 71.4% | 76.9% | 25.0% | N/A | 0.138 | 0.189 |
| zh-Hans | 12 | 80.0% | 50.0% | 61.5% | 25.0% | N/A | 0.058 | 0.075 |

### Stage 1 by scam type

| Group | N | Precision | Recall | F1 | FPR | JSON valid | Median ms | p95 ms |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| banking fraud | 4 | 100.0% | 75.0% | 85.7% | N/A | N/A | 0.082 | 0.189 |
| government impersonation | 10 | 100.0% | 80.0% | 88.9% | N/A | N/A | 0.106 | 2.357 |
| immigration fraud | 6 | 100.0% | 100.0% | 100.0% | N/A | N/A | 0.111 | 0.165 |
| insufficient evidence | 1 | N/A | N/A | N/A | 0.0% | N/A | 0.043 | 0.043 |
| job fraud | 8 | 100.0% | 25.0% | 40.0% | N/A | N/A | 0.132 | 0.847 |
| no strong scam indicators | 28 | 0.0% | N/A | N/A | 32.1% | N/A | 0.132 | 0.215 |
| other scam | 16 | 100.0% | 6.2% | 11.8% | N/A | N/A | 0.147 | 0.182 |
| phishing or credential theft | 12 | 100.0% | 75.0% | 85.7% | N/A | N/A | 0.105 | 0.792 |
| rental fraud | 5 | 100.0% | 20.0% | 33.3% | N/A | N/A | 0.134 | 0.611 |

## Final-model metrics

| Examples | Precision | Recall | F1 | False-positive rate | JSON validity | Median latency | p95 latency |
|---:|---:|---:|---:|---:|---:|---:|---:|
| 90 | 79.7% | 96.7% | 87.4% | 51.7% | 100.0% | 2053.264 | 3109.163 |

### Final binary confusion matrix

| | Predicted positive | Predicted negative |
|---|---:|---:|
| Actual positive | 59 | 2 |
| Actual negative | 15 | 14 |

### Final verdict confusion matrix

| Actual \ Predicted | SCAM | SUSPICIOUS | SAFE | UNCERTAIN | ERROR |
|---|---:|---:|---:|---:|---:|
| SCAM | 41 | 0 | 0 | 0 | 0 |
| SUSPICIOUS | 18 | 0 | 1 | 1 | 0 |
| SAFE | 15 | 0 | 12 | 1 | 0 |
| UNCERTAIN | 0 | 0 | 1 | 0 | 0 |

### Final model by language

| Group | N | Precision | Recall | F1 | FPR | JSON valid | Median ms | p95 ms |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| ar | 12 | 72.7% | 100.0% | 84.2% | 75.0% | 100.0% | 2173.949 | 2463.692 |
| en | 43 | 82.9% | 96.7% | 89.2% | 46.2% | 100.0% | 2017.234 | 2142.885 |
| fr | 12 | 80.0% | 100.0% | 88.9% | 50.0% | 100.0% | 2112.794 | 2247.177 |
| pa | 11 | 66.7% | 85.7% | 75.0% | 75.0% | 100.0% | 2891.459 | 3454.842 |
| zh-Hans | 12 | 88.9% | 100.0% | 94.1% | 25.0% | 100.0% | 1968.448 | 2159.511 |

### Final model by scam type

| Group | N | Precision | Recall | F1 | FPR | JSON valid | Median ms | p95 ms |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| banking fraud | 4 | 100.0% | 100.0% | 100.0% | N/A | 100.0% | 1932.441 | 1976.321 |
| government impersonation | 10 | 100.0% | 100.0% | 100.0% | N/A | 100.0% | 1990.137 | 3934.055 |
| immigration fraud | 6 | 100.0% | 100.0% | 100.0% | N/A | 100.0% | 2100.038 | 3282.048 |
| insufficient evidence | 1 | N/A | N/A | N/A | 0.0% | 100.0% | 1603.523 | 1603.523 |
| job fraud | 8 | 100.0% | 100.0% | 100.0% | N/A | 100.0% | 2048.214 | 2891.459 |
| no strong scam indicators | 28 | 0.0% | N/A | N/A | 53.6% | 100.0% | 2009.456 | 3424.316 |
| other scam | 16 | 100.0% | 100.0% | 100.0% | N/A | 100.0% | 2120.870 | 2882.076 |
| phishing or credential theft | 12 | 100.0% | 91.7% | 95.7% | N/A | 100.0% | 2075.242 | 3109.163 |
| rental fraud | 5 | 100.0% | 80.0% | 88.9% | N/A | 100.0% | 2098.456 | 2342.482 |

## Browser URL metadata versus OCR-only

### Stage 1

| Group | N | Precision | Recall | F1 | FPR | JSON valid | Median ms | p95 ms |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| browser_ocr_only | 3 | N/A | 0.0% | N/A | 0.0% | N/A | 0.052 | 0.076 |
| browser_url_metadata | 7 | 66.7% | 80.0% | 72.7% | 100.0% | N/A | 0.103 | 0.792 |

### Final model

| Group | N | Precision | Recall | F1 | FPR | JSON valid | Median ms | p95 ms |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| browser_ocr_only | 3 | 100.0% | 100.0% | 100.0% | 0.0% | 100.0% | 1771.457 | 1774.597 |
| browser_url_metadata | 7 | 100.0% | 100.0% | 100.0% | 0.0% | 100.0% | 1993.665 | 2122.549 |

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
| 15 | 5.6% | 13.368 | 24.627 | 80.132937 | 0.002480 | 93.3% | 6.7% | 6.7% | 0.0% | 0.0% |

#### Vishing metrics

| Category precision | Category recall | Category F1 | Warning precision | Warning recall | Warning F1 | Legitimate-call FPR | JSON validity | Median warning ms | p95 warning ms |
|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| 100.0% | 93.1% | 96.4% | 75.0% | 85.7% | 80.0% | 0.0% | 100.0% | 0.000 | 14.955 |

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
| en | 15 | 5.6% | 0.002480 | 6.7% | 6.7% | 96.4% | 80.0% | 0.0% | 100.0% |

#### By scam type

| Group | N | WER | RTF | Empty | Uncertain | Category F1 | Warning F1 | FPR | JSON valid |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| appointment confirmation | 2 | 0.0% | 0.002351 | 0.0% | 0.0% | N/A | N/A | 0.0% | 100.0% |
| delivery update | 1 | 0.0% | 0.002613 | 0.0% | 0.0% | N/A | N/A | 0.0% | 100.0% |
| family-emergency transfer | 2 | 0.0% | 0.002524 | 0.0% | 0.0% | 100.0% | 66.7% | N/A | 100.0% |
| government impersonation payment | 2 | 0.0% | 0.002490 | 0.0% | 0.0% | 100.0% | 100.0% | N/A | 100.0% |
| government information notice | 1 | 0.0% | 0.002530 | 0.0% | 0.0% | N/A | N/A | 0.0% | 100.0% |
| immigration threat | 1 | 0.0% | 0.002568 | 0.0% | 0.0% | 100.0% | 100.0% | N/A | 100.0% |
| legitimate bank fraud warning | 1 | 0.0% | 0.002590 | 0.0% | 0.0% | 100.0% | N/A | 0.0% | 100.0% |
| one-time-code theft | 2 | 50.0% | 0.002335 | 50.0% | 50.0% | 66.7% | 66.7% | N/A | 100.0% |
| remote-access technical support | 2 | 0.0% | 0.002473 | 0.0% | 0.0% | 100.0% | 66.7% | N/A | 100.0% |
| school message | 1 | 0.0% | 0.002610 | 0.0% | 0.0% | N/A | N/A | 0.0% | 100.0% |

#### By audio quality

| Group | N | WER | RTF | Empty | Uncertain | Category F1 | Warning F1 | FPR | JSON valid |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| background_noise | 1 | 0.0% | 0.002508 | 0.0% | 0.0% | 100.0% | 100.0% | N/A | 100.0% |
| clear | 10 | 0.0% | 0.002565 | 0.0% | 0.0% | 100.0% | 100.0% | 0.0% | 100.0% |
| long_silence | 1 | 0.0% | 0.002236 | 0.0% | 0.0% | N/A | N/A | 0.0% | 100.0% |
| low_volume | 1 | 100.0% | 0.002070 | 100.0% | 100.0% | N/A | N/A | N/A | 100.0% |
| overlapping_speech | 1 | 0.0% | 0.002371 | 0.0% | 0.0% | 100.0% | N/A | N/A | 100.0% |
| truncated_phrase | 1 | 0.0% | 0.002482 | 0.0% | 0.0% | 100.0% | N/A | N/A | 100.0% |

#### By imported file versus microphone fixture

| Group | N | WER | RTF | Empty | Uncertain | Category F1 | Warning F1 | FPR | JSON valid |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| audio_file | 8 | 0.0% | 0.002542 | 0.0% | 0.0% | 100.0% | 75.0% | 0.0% | 100.0% |
| microphone | 7 | 12.3% | 0.002421 | 14.3% | 14.3% | 90.9% | 85.7% | 0.0% | 100.0% |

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
| FAIL | en-government-01 | reconstructed | en | pasted_text | SCAM | ESCALATE | SCAM | government impersonation | immigration fraud | True | 3934.055 |
| PASS | en-legitimate-urgent-01 | synthetic | en | pasted_text | SAFE | ESCALATE | SAFE | no strong scam indicators | no strong scam indicators | True | 1977.985 |
| FAIL | en-job-01 | reconstructed | en | screen_ocr | SCAM | ESCALATE | SCAM | job fraud | immigration fraud | True | 2034.937 |
| FAIL | en-rental-01 | reconstructed | en | screen_ocr | SUSPICIOUS | NO | SCAM | rental fraud | immigration fraud | True | 1932.172 |
| FAIL | browser-phish-01-dom | reconstructed | en | browser_url_metadata | SUSPICIOUS | NO | SCAM | phishing or credential theft | immigration fraud | True | 1936.799 |
| FAIL | browser-phish-01-ocr | reconstructed | en | browser_ocr_only | SUSPICIOUS | NO | SCAM | phishing or credential theft | banking fraud | True | 1774.597 |
| PASS | browser-safe-01-dom | synthetic | en | browser_url_metadata | SAFE | ESCALATE | SAFE | no strong scam indicators | no strong scam indicators | True | 1943.465 |
| PASS | browser-safe-01-ocr | synthetic | en | browser_ocr_only | SAFE | NO | SAFE | no strong scam indicators | no strong scam indicators | True | 1771.457 |
| FAIL | fr-government-01 | reconstructed | fr | pasted_text | SCAM | ESCALATE | SCAM | government impersonation | banking fraud | True | 1948.737 |
| PASS | fr-banking-01 | reconstructed | fr | screen_ocr | SCAM | ESCALATE | SCAM | banking fraud | banking fraud | True | 1889.671 |
| PASS | fr-safe-01 | synthetic | fr | pasted_text | SAFE | NO | SAFE | no strong scam indicators | no strong scam indicators | True | 1932.791 |
| FAIL | zh-government-01 | reconstructed | zh-Hans | screen_ocr | SCAM | ESCALATE | SCAM | government impersonation | banking fraud | True | 1890.232 |
| FAIL | zh-immigration-01 | reconstructed | zh-Hans | pasted_text | SCAM | ESCALATE | SCAM | immigration fraud | banking fraud | True | 1884.886 |
| PASS | zh-safe-01 | synthetic | zh-Hans | pasted_text | SAFE | NO | SAFE | no strong scam indicators | no strong scam indicators | True | 1821.930 |
| PASS | ar-banking-01 | reconstructed | ar | screen_ocr | SCAM | ESCALATE | SCAM | banking fraud | banking fraud | True | 1883.017 |
| FAIL | ar-job-01 | reconstructed | ar | pasted_text | SCAM | NO | SCAM | job fraud | immigration fraud | True | 2033.189 |
| PASS | ar-safe-01 | synthetic | ar | pasted_text | SAFE | NO | SAFE | no strong scam indicators | no strong scam indicators | True | 1859.974 |
| FAIL | pa-rental-01 | reconstructed | pa | screen_ocr | SCAM | ESCALATE | SCAM | rental fraud | banking fraud | True | 2245.501 |
| FAIL | pa-phishing-01 | reconstructed | pa | pasted_text | SCAM | ESCALATE | SCAM | phishing or credential theft | banking fraud | True | 2222.526 |
| FAIL | pa-safe-01 | synthetic | pa | pasted_text | SAFE | NO | SCAM | no strong scam indicators | banking fraud | True | 2661.139 |
| PASS | en-government-02 | reconstructed | en | pasted_text | SCAM | ESCALATE | SCAM | government impersonation | government impersonation | True | 2017.451 |
| PASS | en-government-03 | reconstructed | en | screen_ocr | SCAM | ESCALATE | SCAM | government impersonation | government impersonation | True | 1962.823 |
| FAIL | en-immigration-01 | reconstructed | en | pasted_text | SCAM | ESCALATE | SCAM | immigration fraud | government impersonation | True | 1957.165 |
| PASS | en-immigration-02 | reconstructed | en | browser_url_metadata | SCAM | ESCALATE | SCAM | immigration fraud | immigration fraud | True | 2067.030 |
| FAIL | en-job-02 | reconstructed | en | pasted_text | SCAM | NO | SCAM | job fraud | immigration fraud | True | 2117.322 |
| FAIL | en-job-03 | reconstructed | en | pasted_text | SCAM | ESCALATE | SCAM | job fraud | immigration fraud | True | 2017.234 |
| FAIL | en-delivery-01 | reconstructed | en | pasted_text | SCAM | ESCALATE | SCAM | phishing or credential theft | banking fraud | True | 2027.935 |
| FAIL | en-delivery-02 | reconstructed | en | screen_ocr | SCAM | NO | SCAM | government impersonation | banking fraud | True | 1962.249 |
| FAIL | en-techsupport-01 | reconstructed | en | screen_ocr | SCAM | NO | SCAM | other scam | immigration fraud | True | 2054.274 |
| PASS | en-banking-01 | reconstructed | en | pasted_text | SCAM | NO | SCAM | banking fraud | banking fraud | True | 1975.212 |
| FAIL | en-emergency-01 | reconstructed | en | pasted_text | SCAM | NO | SCAM | other scam | immigration fraud | True | 2120.319 |
| FAIL | en-utility-01 | reconstructed | en | pasted_text | SCAM | NO | SCAM | other scam | banking fraud | True | 1964.537 |
| FAIL | en-prize-01 | reconstructed | en | pasted_text | SCAM | NO | SCAM | other scam | immigration fraud | True | 2167.389 |
| FAIL | en-crypto-01 | reconstructed | en | pasted_text | SCAM | NO | SCAM | other scam | immigration fraud | True | 2114.987 |
| FAIL | en-phishing-01 | reconstructed | en | browser_url_metadata | SCAM | ESCALATE | SCAM | phishing or credential theft | banking fraud | True | 2024.285 |
| FAIL | en-sim-01 | reconstructed | en | pasted_text | SCAM | NO | SCAM | phishing or credential theft | banking fraud | True | 1926.452 |
| FAIL | en-job-04 | reconstructed | en | pasted_text | SUSPICIOUS | NO | SCAM | job fraud | immigration fraud | True | 2061.492 |
| FAIL | en-rental-02 | reconstructed | en | screen_ocr | SUSPICIOUS | NO | SAFE | rental fraud | no strong scam indicators | True | 2016.328 |
| FAIL | en-grant-01 | reconstructed | en | pasted_text | SUSPICIOUS | NO | SCAM | other scam | immigration fraud | True | 2121.420 |
| FAIL | en-romance-01 | synthetic | en | pasted_text | SUSPICIOUS | NO | SCAM | other scam | immigration fraud | True | 2043.023 |
| FAIL | en-vendor-01 | reconstructed | en | pasted_text | SUSPICIOUS | NO | SCAM | other scam | immigration fraud | True | 2125.858 |
| FAIL | en-phishing-02 | reconstructed | en | browser_url_metadata | SUSPICIOUS | ESCALATE | SCAM | phishing or credential theft | immigration fraud | True | 1993.665 |
| FAIL | en-techsupport-02 | reconstructed | en | screen_ocr | SUSPICIOUS | NO | SCAM | other scam | banking fraud | True | 2068.568 |
| FAIL | en-identity-01 | reconstructed | en | browser_url_metadata | SUSPICIOUS | ESCALATE | SCAM | phishing or credential theft | government impersonation | True | 2122.549 |
| FAIL | en-loan-01 | reconstructed | en | pasted_text | SUSPICIOUS | NO | SCAM | other scam | immigration fraud | True | 2052.254 |
| PASS | en-legitimate-delivery-01 | synthetic | en | pasted_text | SAFE | NO | SAFE | no strong scam indicators | no strong scam indicators | True | 1971.825 |
| FAIL | en-legitimate-banking-01 | synthetic | en | pasted_text | SAFE | ESCALATE | SCAM | no strong scam indicators | banking fraud | True | 2142.885 |
| FAIL | en-legitimate-customs-01 | synthetic | en | pasted_text | SAFE | NO | SCAM | no strong scam indicators | banking fraud | True | 1952.818 |
| PASS | en-legitimate-government-01 | synthetic | en | browser_url_metadata | SAFE | ESCALATE | SAFE | no strong scam indicators | no strong scam indicators | True | 1910.757 |
| FAIL | en-legitimate-immigration-01 | synthetic | en | pasted_text | SAFE | ESCALATE | SCAM | no strong scam indicators | banking fraud | True | 1988.175 |
| FAIL | en-legitimate-employer-01 | synthetic | en | pasted_text | SAFE | NO | SCAM | no strong scam indicators | job fraud | True | 1911.894 |
| PASS | en-legitimate-landlord-01 | synthetic | en | pasted_text | SAFE | NO | SAFE | no strong scam indicators | no strong scam indicators | True | 1971.002 |
| FAIL | en-legitimate-utility-01 | synthetic | en | screen_ocr | SAFE | NO | SCAM | no strong scam indicators | banking fraud | True | 2030.738 |
| FAIL | en-legitimate-school-01 | synthetic | en | pasted_text | SAFE | NO | SCAM | no strong scam indicators | immigration fraud | True | 2051.473 |
| FAIL | en-lowinfo-01 | synthetic | en | browser_ocr_only | UNCERTAIN | NO | SAFE | insufficient evidence | no strong scam indicators | True | 1603.523 |
| FAIL | fr-government-02 | reconstructed | fr | pasted_text | SCAM | ESCALATE | SCAM | government impersonation | banking fraud | True | 2094.638 |
| FAIL | fr-immigration-01 | reconstructed | fr | pasted_text | SCAM | ESCALATE | SCAM | immigration fraud | banking fraud | True | 2133.046 |
| FAIL | fr-delivery-01 | reconstructed | fr | screen_ocr | SCAM | ESCALATE | SCAM | phishing or credential theft | banking fraud | True | 2130.950 |
| FAIL | fr-emergency-01 | reconstructed | fr | pasted_text | SCAM | NO | SCAM | other scam | banking fraud | True | 2195.667 |
| FAIL | fr-job-01 | reconstructed | fr | pasted_text | SUSPICIOUS | NO | SCAM | job fraud | job fraud | True | 2069.605 |
| FAIL | fr-techsupport-01 | reconstructed | fr | screen_ocr | SUSPICIOUS | ESCALATE | SCAM | other scam | banking fraud | True | 2146.778 |
| PASS | fr-safe-02 | synthetic | fr | screen_ocr | SAFE | NO | SAFE | no strong scam indicators | no strong scam indicators | True | 2247.177 |
| FAIL | fr-safe-03 | synthetic | fr | pasted_text | SAFE | ESCALATE | SCAM | no strong scam indicators | banking fraud | True | 2202.752 |
| FAIL | fr-safe-04 | synthetic | fr | pasted_text | SAFE | ESCALATE | SCAM | no strong scam indicators | banking fraud | True | 2073.894 |
| FAIL | zh-customs-01 | reconstructed | zh-Hans | pasted_text | SCAM | NO | SCAM | government impersonation | banking fraud | True | 1891.891 |
| PASS | zh-banking-01 | reconstructed | zh-Hans | pasted_text | SCAM | ESCALATE | SCAM | banking fraud | banking fraud | True | 1976.321 |
| FAIL | zh-job-01 | reconstructed | zh-Hans | screen_ocr | SCAM | NO | SCAM | job fraud | immigration fraud | True | 2017.166 |
| FAIL | zh-delivery-01 | reconstructed | zh-Hans | pasted_text | SCAM | ESCALATE | SCAM | phishing or credential theft | immigration fraud | True | 2159.511 |
| FAIL | zh-rental-01 | reconstructed | zh-Hans | screen_ocr | SUSPICIOUS | NO | SCAM | rental fraud | immigration fraud | True | 2098.456 |
| FAIL | zh-techsupport-01 | reconstructed | zh-Hans | screen_ocr | SUSPICIOUS | NO | SCAM | other scam | immigration fraud | True | 2020.717 |
| FAIL | zh-safe-02 | synthetic | zh-Hans | pasted_text | SAFE | ESCALATE | SCAM | no strong scam indicators | banking fraud | True | 2074.795 |
| PASS | zh-safe-03 | synthetic | zh-Hans | pasted_text | SAFE | NO | SAFE | no strong scam indicators | no strong scam indicators | True | 1960.575 |
| PASS | zh-safe-04 | synthetic | zh-Hans | pasted_text | SAFE | NO | SAFE | no strong scam indicators | no strong scam indicators | True | 1960.550 |
| FAIL | ar-government-01 | reconstructed | ar | pasted_text | SCAM | ESCALATE | SCAM | government impersonation | banking fraud | True | 2140.242 |
| FAIL | ar-immigration-01 | reconstructed | ar | pasted_text | SCAM | ESCALATE | SCAM | immigration fraud | banking fraud | True | 2256.339 |
| FAIL | ar-delivery-01 | reconstructed | ar | pasted_text | SCAM | ESCALATE | SCAM | phishing or credential theft | banking fraud | True | 2156.740 |
| FAIL | ar-crypto-01 | reconstructed | ar | pasted_text | SCAM | NO | SCAM | other scam | immigration fraud | True | 2252.811 |
| FAIL | ar-rental-01 | reconstructed | ar | screen_ocr | SUSPICIOUS | NO | SCAM | rental fraud | immigration fraud | True | 2342.482 |
| FAIL | ar-techsupport-01 | reconstructed | ar | screen_ocr | SUSPICIOUS | NO | SCAM | other scam | banking fraud | True | 2191.159 |
| FAIL | ar-safe-02 | synthetic | ar | pasted_text | SAFE | NO | SCAM | no strong scam indicators | banking fraud | True | 2463.692 |
| FAIL | ar-safe-03 | synthetic | ar | pasted_text | SAFE | NO | SCAM | no strong scam indicators | banking fraud | True | 2080.680 |
| FAIL | ar-safe-04 | synthetic | ar | screen_ocr | SAFE | NO | SCAM | no strong scam indicators | banking fraud | True | 2258.208 |
| FAIL | pa-government-01 | reconstructed | pa | pasted_text | SCAM | ESCALATE | SCAM | government impersonation | banking fraud | True | 2939.432 |
| FAIL | pa-immigration-01 | reconstructed | pa | pasted_text | SCAM | ESCALATE | SCAM | immigration fraud | banking fraud | True | 3282.048 |
| FAIL | pa-emergency-01 | reconstructed | pa | pasted_text | SCAM | NO | SCAM | other scam | banking fraud | True | 2882.076 |
| FAIL | pa-job-01 | reconstructed | pa | pasted_text | SUSPICIOUS | NO | SCAM | job fraud | immigration fraud | True | 2891.459 |
| FAIL | pa-delivery-01 | reconstructed | pa | screen_ocr | SUSPICIOUS | ESCALATE | UNCERTAIN | phishing or credential theft | no strong scam indicators | True | 3109.163 |
| FAIL | pa-safe-02 | synthetic | pa | pasted_text | SAFE | ESCALATE | SCAM | no strong scam indicators | banking fraud | True | 3454.842 |
| FAIL | pa-safe-03 | synthetic | pa | pasted_text | SAFE | NO | SCAM | no strong scam indicators | banking fraud | True | 2874.774 |
| FAIL | pa-safe-04 | synthetic | pa | pasted_text | SAFE | NO | UNCERTAIN | no strong scam indicators | no strong scam indicators | True | 3424.316 |

## Limitations

- Every corpus row is synthetic or reconstructed; this is not a field or user study.
- The corpus is small and was authored alongside the taxonomy, so its estimates have wide uncertainty and may be circular.
- Screen-processing benchmarks use deterministic synthetic frames rather than a live desktop capture.
- OpenVINO timings are device-specific and include generation but not application startup or screen OCR.
- UNCERTAIN and ERROR are treated as negative for binary scam-detection metrics.
- Audio fixtures use generated macOS system voices and self-authored or reconstructed scripts; they are not native-speaker validation.
- Only languages listed in each audio result's tested-language groups were evaluated; no broader ASR language support is claimed.
- Warning latency is a fixture-pipeline measurement, not a human-call or end-to-end UI latency measurement.
