# Intel measured run

A record of the OpenVINO inference path executing on Intel silicon: Intel CPU and Intel
integrated GPU, same INT4 weights, same JSON-grammar-constrained decoder, one device string
apart. Every number below is copied from the raw artifacts committed alongside this file at
`evaluation/reports/raw/intel-20260807-184319Z/`. Nothing here is reconstructed from memory.

## What this measures, and what it does not

**It measures** three things, on one fixed prompt:

1. **Latency.** Wall time of one `analyze()` call, including the validate-and-repair loop.
2. **Structured-output validity.** Whether the grammar-constrained decoder returned JSON that
   passes pydantic validation, and on which attempt.
3. **Device provenance.** Which OpenVINO device actually loaded the model, recorded by the
   backend's own logger rather than asserted afterwards.

**It does not measure accuracy.** The benchmark drives a single hard-coded fixture
(`scripts/benchmark_model.py:23-26`), an English CRA gift-card message with Stage 1 gate
evidence prepopulated. It is scored against nothing. `SCAM` appears in all 20 iterations
because the same unambiguous scam message was submitted 20 times. **That is a determinism
observation, not a hit rate, and it must never be quoted as one.** Corpus accuracy is a
separate measurement with its own report.

**It does not support a speed claim.** These are ten samples of one prompt, at one prompt
length, on one machine, with the model already resident in the page cache. Comparing the two
devices from this data alone would be a claim the data cannot carry. The claim this artifact
supports is portability.

## Run identity

| Field | Value |
|---|---|
| run_id | `intel-20260807-184319Z` |
| started (UTC) | `2026-08-07T18:43:21.053Z` |
| finished (UTC) | `2026-08-07T18:45:26.504Z` |
| elapsed | 125.5 s |
| git branch | `windows-intel-lane` |
| git commit | `59cd7e5fdb3b23b825715b613b92460529943d0c` |
| working tree at run time | clean |
| host | `DESKTOP-0HB7IOI` |

Source: `environment.txt`.

## Machine and software

| Field | Value |
|---|---|
| OS | Microsoft Windows 11 Pro 10.0.26200, build 26200 |
| CPU | 11th Gen Intel(R) Core(TM) i7-11850H @ 2.50GHz |
| Display adapters | Intel(R) UHD Graphics (driver 32.0.101.7084), NVIDIA T600 Laptop GPU (driver 32.0.15.9659) |
| Python | 3.12.13 |
| openvino | `2026.2.1-21919-ede283a88e3-releases/2026/2` |
| openvino_genai | `2026.2.1.0-3123-7dea0459b2a` |
| `ov.Core().available_devices` | `CPU, GPU.0, GPU.1` |
| Model | `qwen2.5-1.5b-int4-ov`, 16 files, 936,004,016 bytes |

`FULL_DEVICE_NAME`, as reported by OpenVINO itself:

```
CPU      11th Gen Intel(R) Core(TM) i7-11850H @ 2.50GHz
GPU.0    Intel(R) UHD Graphics (iGPU)
GPU.1    NVIDIA T600 Laptop GPU (dGPU)
```

**`GPU.1` is a discrete NVIDIA adapter present on this machine and deliberately not measured.**
Both measured devices are Intel. This is recorded so the exclusion is visible rather than
implied.

Note for anyone writing submission copy: this iGPU is **Intel UHD Graphics**, not Iris Xe.
The i7-11850H is Tiger Lake-H with a 32-EU UHD part.

## Method

Each iteration is its own process, so no iteration can be warmed by the one before it and each
carries its own load time. The exact command, copied from the header of `gpu0-iter-01.log`:

```
"C:\Users\Richard\Projects\the intel ai competition\prototype\.venv\Scripts\python.exe" C:\Projects\scamtriage\scripts\benchmark_model.py --model-path C:\Users\Richard\Projects\the intel ai competition\prototype\models\qwen2.5-1.5b-int4-ov --device GPU.0 --iterations 1 --cache-dir C:\Users\Richard\AppData\Local\scamtriage\ov_cache
```

The CPU command is identical except `--device CPU` and no `--cache-dir`.

Two timings are recorded per iteration and they are not the same thing:

- **`load_seconds`** is the whole `OpenVINOModelBackend(...)` construction, measured in
  `benchmark_model.py:67-75`.
- **model-load `latency_ms`** on the `OpenVINO model loaded` line is the inner pipeline
  construction only: `LLMPipeline`, tokenizer, and the `StructuredOutputConfig` JSON
  constraint (`backend.py:589-609`).

## Results

10 iterations per device, 20 total. Source: `summary.tsv`, cross-checked against the 20
per-iteration logs.

### Inference latency, ms

| Device | n | min | median | max | mean | stdev |
|---|---:|---:|---:|---:|---:|---:|
| CPU | 10 | 4141.0 | 4903.4 | 5000.1 | 4640.5 | 398.4 |
| GPU.0 | 10 | 3810.1 | 3833.1 | 3847.5 | 3831.3 | 11.1 |

The CPU samples are visibly bimodal: iterations 1 to 4 land between 4141.0 and 4252.2 ms, and
iterations 5 to 10 between 4884.0 and 5000.1 ms, which is where the 398 ms standard deviation
comes from. This run does not establish the cause. Sustained-load clock behaviour on a laptop
part is the obvious candidate and is untested here. It is recorded rather than smoothed away.

### Model load

`load_seconds`, full backend construction:

| Device | n | min | median | max | mean | stdev |
|---|---:|---:|---:|---:|---:|---:|
| CPU | 10 | 1.734 | 1.776 | 1.831 | 1.777 | 0.029 |
| GPU.0 | 10 | 1.358 | 1.379 | 1.438 | 1.389 | 0.026 |

Inner pipeline construction, ms, from the `OpenVINO model loaded` log line:

| Device | n | min | median | max | mean |
|---|---:|---:|---:|---:|---:|
| CPU | 10 | 1562.2 | 1596.5 | 1665.7 | 1602.5 |
| GPU.0 | 10 | 1188.2 | 1208.0 | 1256.4 | 1215.4 |

### Structured-output validity

**20 of 20 iterations produced valid JSON on the first attempt.** Every per-iteration log
carries the backend's own line:

```
INFO OpenVINO inference completed latency_ms=... attempts=1 valid=True
```

`attempts=1` means the validate-and-repair loop in `backend.py:348-373` never needed its second
pass, and `valid=True` means the generated text passed `GeneratedAnalysis` pydantic validation.
No iteration fell through to the UNCERTAIN fallback.

This confirms that **grammar-constrained decoding works on the OpenVINO GPU plugin**, not only
on CPU, at this model and schema. That question has a real answer here rather than a guess.

### Device provenance

Every iteration log records the device from inside the backend, at the moment the pipeline was
constructed. Grepping all 20 logs returns 10 lines reading `device=CPU cache_dir=none` and 10
reading `device=GPU.0 cache_dir=C:\Users\Richard\AppData\Local\scamtriage\ov_cache`, matching the
device column of `summary.tsv` row for row. Example:

```
INFO OpenVINO model loaded device=GPU.0 cache_dir=C:\Users\Richard\AppData\Local\scamtriage\ov_cache latency_ms=1256.4
```

Before this branch the three device log literals were hard-coded to `CPU`, so an artifact could
not have distinguished a real GPU run from a mislabelled one. They now print the configured
device.

## What CACHE_DIR did

| Field | Value |
|---|---:|
| `cache_bytes_before` | 1,159,683,791 |
| `cache_bytes_after` | 1,159,683,791 |

The cache directory was **already populated when this run started and did not grow**. All ten
GPU.0 loads in this run are therefore **warm** loads reusing a previously compiled blob, in the
1.358 to 1.438 s band above.

**This run contains no cold-compile evidence.** A cold GPU.0 compile was observed in an earlier
verification run, but that run's directory was deleted and its numbers are not in this artifact,
so no cold figure is claimed here. To produce committed cold-path evidence, point the runner at
an empty directory:

```powershell
pwsh -NoProfile -File scripts\run_intel_measurement.ps1 -CacheDir <a fresh, empty path>
```

The cache lives outside the repository at `%LOCALAPPDATA%\scamtriage\ov_cache` on purpose. It is
1.16 GB and must never become a candidate for `git add`.

## Offline evidence

Network adapters were captured at the start and again at the end of the run, so the state is
checkable after the fact rather than a recollection of having toggled something. Quoted verbatim
from `environment.txt`; the two blocks are identical.

`network_adapters_at_start`:

```
Name                         Status       LinkSpeed  InterfaceDescription
----                         ------       ---------  --------------------
Bluetooth Network Connection Disconnected 3 Mbps     Bluetooth Device (Pers…
Ethernet                     Disconnected 0 bps      Intel(R) Ethernet Conn…
Wi-Fi                        Disconnected 175.5 Mbps Intel(R) Wi-Fi 6 AX201…
```

`network_adapters_at_end`:

```
Name                         Status       LinkSpeed  InterfaceDescription
----                         ------       ---------  --------------------
Bluetooth Network Connection Disconnected 3 Mbps     Bluetooth Device (Pers…
Ethernet                     Disconnected 0 bps      Intel(R) Ethernet Conn…
Wi-Fi                        Disconnected 175.5 Mbps Intel(R) Wi-Fi 6 AX201…
```

Every adapter was `Disconnected` for the whole run. The model and the tokenizer were loaded from
local disk and 20 inferences completed with no network interface connected. The `LinkSpeed`
column reports the adapter's negotiated capability, not live traffic.

## Failures

**None.** All 20 iterations exited 0. `failed_iterations 0` in `environment.txt`, and the
`exit_code` column of `summary.tsv` is `0` for every row.

## Limitations

1. One prompt. One machine. One session. Ten samples per device.
2. The model was already in the OS page cache; a first-boot load is not measured.
3. The cache was warm, so cold GPU.0 compile time is absent (see above).
4. Latency covers `analyze()` only. It excludes application startup, OCR, IPC, and UI.
5. The CPU bimodality is reported, not explained.
6. No accuracy, precision, recall, or word error rate is measured, implied, or claimable here.

## Reproducing

```powershell
pwsh -NoProfile -File scripts\run_intel_measurement.ps1
```

Defaults reproduce this run: 10 iterations per device across CPU and GPU.0, the INT4 model, and
`%LOCALAPPDATA%\scamtriage\ov_cache`. Preflight fails in about two seconds on a missing
interpreter, an incomplete model, or an absent `GPU.0`. Exit codes: `0` all iterations passed,
`1` at least one failed and the run finished anyway, `2` preflight failed and nothing ran.

## Artifact index

All paths relative to `evaluation/reports/raw/intel-20260807-184319Z/`.

| File | Contents |
|---|---|
| `environment.txt` | OS, CPU, adapters and driver versions, Python, OpenVINO versions, `FULL_DEVICE_NAME` per device, model path and size, cache bytes before and after, git branch/commit/status, network adapters at start and end |
| `run.log` | UTC-timestamped narrative of the run, with the per-device summary |
| `summary.tsv` | one row per iteration: device, iteration, started_utc, wall_seconds, exit_code, load_seconds, latency_ms_mean, verdicts |
| `cpu-iter-01.log` … `cpu-iter-10.log` | full stdout and stderr per CPU iteration, under a header carrying the exact command, both timestamps, and the exit code |
| `gpu0-iter-01.log` … `gpu0-iter-10.log` | the same for GPU.0 |
