#Requires -Version 5.1
<#
.SYNOPSIS
    Unattended measured run of the OpenVINO benchmark on Intel CPU and Intel iGPU.

.DESCRIPTION
    Runs scripts/benchmark_model.py ten times on "CPU" and ten times on "GPU.0"
    with a CACHE_DIR, and writes every byte of stdout and stderr, a UTC timestamp
    per iteration, and the OpenVINO FULL_DEVICE_NAME of every visible device into
    evaluation/reports/raw/intel-<timestamp>/.

    Everything it needs is on local disk: the venv, the INT4 model, the OpenVINO
    runtime. It opens no socket and makes no network call, so it runs with every
    network adapter disabled. It records adapter state before and after as part of
    the evidence.

    One process per iteration is deliberate. It costs one model load per iteration
    and buys three things: a failed iteration cannot take the other nine with it,
    every iteration carries its own load_seconds (the evidence that CACHE_DIR does
    real work), and each latency sample is a cold generate rather than one warmed
    by the nine before it.

    Preflight runs first and exits 2 on any problem, so a broken setup fails while
    you are still at the keyboard rather than at 3am.

.EXAMPLE
    pwsh -NoProfile -File scripts/run_intel_measurement.ps1
#>
[CmdletBinding()]
param(
    [int]$Iterations = 10,
    [string]$Python = "C:\Users\Richard\Projects\the intel ai competition\prototype\.venv\Scripts\python.exe",
    [string]$ModelPath = "C:\Users\Richard\Projects\the intel ai competition\prototype\models\qwen2.5-1.5b-int4-ov",
    [string]$CacheDir = (Join-Path $env:LOCALAPPDATA "scamtriage\ov_cache"),
    [string]$OutRoot = ""
)

Set-StrictMode -Version Latest
# A failing iteration must not abort the run; every launch is checked by exit code.
$ErrorActionPreference = "Continue"

$RepoRoot = Split-Path -Parent $PSScriptRoot
$Benchmark = Join-Path $PSScriptRoot "benchmark_model.py"
$SourcePath = Join-Path $RepoRoot "inference\src"
if (-not $OutRoot) { $OutRoot = Join-Path $RepoRoot "evaluation\reports\raw" }

$script:RunLog = ""

function Get-UtcStamp {
    return (Get-Date).ToUniversalTime().ToString("yyyy-MM-ddTHH:mm:ss.fffZ")
}

function Write-Run([string]$Message) {
    $line = "{0}  {1}" -f (Get-UtcStamp), $Message
    Write-Host $line
    if ($script:RunLog) { Add-Content -Path $script:RunLog -Value $line -Encoding UTF8 }
}

function Stop-Preflight([string]$Message) {
    Write-Host ""
    Write-Host "PREFLIGHT FAILED: $Message" -ForegroundColor Red
    Write-Host "Nothing was run. Fix this before starting the measured run." -ForegroundColor Red
    exit 2
}

function Get-Field($Fields, [string]$Name) {
    if ($Fields.ContainsKey($Name)) { return $Fields[$Name] }
    return ""
}

function Get-DirectoryBytes([string]$Path) {
    if (-not (Test-Path -LiteralPath $Path)) { return 0 }
    # Measure-Object returns nothing at all for an empty directory, so the count
    # is checked before the sum is read.
    $files = @(Get-ChildItem -LiteralPath $Path -Recurse -File -ErrorAction SilentlyContinue)
    if ($files.Count -eq 0) { return 0 }
    return [int64](($files | Measure-Object -Property Length -Sum).Sum)
}

function Get-AdapterReport {
    try {
        return (Get-NetAdapter -ErrorAction Stop |
            Sort-Object Name |
            Format-Table -AutoSize Name, Status, LinkSpeed, InterfaceDescription |
            Out-String).TrimEnd()
    } catch {
        return "Get-NetAdapter unavailable: $($_.Exception.Message)"
    }
}

# ---------------------------------------------------------------- preflight ---

Write-Host "Scam Triage - Intel measured run"
Write-Host "Preflight..."

if ($Iterations -le 0) { Stop-Preflight "-Iterations must be positive (got $Iterations)." }
if (-not (Test-Path -LiteralPath $Python -PathType Leaf)) { Stop-Preflight "Python interpreter not found: $Python" }
if (-not (Test-Path -LiteralPath $Benchmark -PathType Leaf)) { Stop-Preflight "Benchmark script not found: $Benchmark" }
if (-not (Test-Path -LiteralPath $SourcePath -PathType Container)) { Stop-Preflight "Package source not found: $SourcePath" }
if (-not (Test-Path -LiteralPath $ModelPath -PathType Container)) { Stop-Preflight "Model directory not found: $ModelPath" }

# The five files _OpenVINOEngine.REQUIRED_FILES demands. Checking them here turns
# an incomplete model into a preflight failure instead of twenty failed launches.
$requiredModelFiles = @(
    "openvino_model.xml",
    "openvino_model.bin",
    "openvino_tokenizer.xml",
    "openvino_detokenizer.xml",
    "tokenizer_config.json"
)
foreach ($name in $requiredModelFiles) {
    if (-not (Test-Path -LiteralPath (Join-Path $ModelPath $name) -PathType Leaf)) {
        Stop-Preflight "Model is incomplete at ${ModelPath}: missing $name"
    }
}

# benchmark_model.py reads the environment before argparse, so a stale or malformed
# SCAM_TRIAGE_* variable would either change a default or kill the launch. Clearing
# them makes the run depend on the flags below and nothing else.
$clearedVariables = @()
foreach ($entry in @(Get-ChildItem Env: | Where-Object { $_.Name -like "SCAM_TRIAGE_*" })) {
    $clearedVariables += $entry.Name
    Remove-Item -LiteralPath ("Env:" + $entry.Name)
}
$env:PYTHONPATH = $SourcePath
$env:PYTHONUNBUFFERED = "1"
$env:PYTHONIOENCODING = "utf-8"

$devices = @("CPU", "GPU.0")

$probeSource = @'
import json
import platform
import sys

import openvino as ov
import openvino_genai

core = ov.Core()
names = {}
for device in core.available_devices:
    try:
        names[device] = str(core.get_property(device, "FULL_DEVICE_NAME"))
    except Exception as exc:  # a device can be listed and still refuse to answer
        names[device] = f"<unavailable: {exc}>"

print(json.dumps({
    "python": sys.version.split()[0],
    "platform": platform.platform(),
    "openvino": ov.__version__,
    "openvino_genai": openvino_genai.__version__,
    "available_devices": core.available_devices,
    "full_device_name": names,
}, indent=2, ensure_ascii=False))
'@

$probeRaw = ($probeSource | & $Python "-" 2>&1 | ForEach-Object { $_.ToString() }) -join "`n"
if ($LASTEXITCODE -ne 0) { Stop-Preflight "OpenVINO probe failed:`n$probeRaw" }
try {
    $probe = $probeRaw | ConvertFrom-Json
} catch {
    Stop-Preflight "OpenVINO probe returned unparsable output:`n$probeRaw"
}
foreach ($device in $devices) {
    if ($probe.available_devices -notcontains $device) {
        Stop-Preflight "Device '$device' is not in available_devices: $($probe.available_devices -join ', ')"
    }
}

Write-Host "Preflight OK."

# ------------------------------------------------------------------- set up ---

$runStamp = (Get-Date).ToUniversalTime().ToString("yyyyMMdd-HHmmssZ")
$runDir = Join-Path $OutRoot ("intel-" + $runStamp)
New-Item -ItemType Directory -Path $runDir -Force | Out-Null
$script:RunLog = Join-Path $runDir "run.log"
$summaryPath = Join-Path $runDir "summary.tsv"
$environmentPath = Join-Path $runDir "environment.txt"

# The cache directory lives outside the repository on purpose: it grows past a
# gigabyte and must never be a candidate for `git add`.
New-Item -ItemType Directory -Path $CacheDir -Force | Out-Null
$cacheBytesBefore = Get-DirectoryBytes $CacheDir

$gitBranch = (& git -C $RepoRoot rev-parse --abbrev-ref HEAD 2>&1 | Out-String).Trim()
$gitCommit = (& git -C $RepoRoot rev-parse HEAD 2>&1 | Out-String).Trim()
$gitDirty = (& git -C $RepoRoot status --porcelain 2>&1 | Out-String).Trim()
if (-not $gitDirty) { $gitDirty = "(clean)" }

$processor = try { (Get-CimInstance Win32_Processor -ErrorAction Stop | Select-Object -First 1).Name } catch { "unavailable" }
$osInfo = try { Get-CimInstance Win32_OperatingSystem -ErrorAction Stop } catch { $null }
$osText = if ($osInfo) { "$($osInfo.Caption) $($osInfo.Version) build $($osInfo.BuildNumber)" } else { "unavailable" }
$videoText = try {
    (Get-CimInstance Win32_VideoController -ErrorAction Stop |
        ForEach-Object { "  $($_.Name) (driver $($_.DriverVersion))" }) -join "`n"
} catch { "  unavailable" }

$modelFiles = @(Get-ChildItem -LiteralPath $ModelPath -File)
$modelBytes = Get-DirectoryBytes $ModelPath

$environmentLines = @(
    "Scam Triage - Intel measured run environment",
    "",
    "run_id                 intel-$runStamp",
    "started_utc            $(Get-UtcStamp)",
    "started_local          $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss zzz')",
    "hostname               $env:COMPUTERNAME",
    "os                     $osText",
    "cpu                    $processor",
    "display_adapters",
    $videoText,
    "",
    "python                 $($probe.python)  ($Python)",
    "openvino               $($probe.openvino)",
    "openvino_genai         $($probe.openvino_genai)",
    "available_devices      $($probe.available_devices -join ', ')"
) + @(
    foreach ($device in $probe.available_devices) {
        "FULL_DEVICE_NAME       {0,-8} {1}" -f $device, $probe.full_device_name.$device
    }
) + @(
    "",
    "devices_measured       $($devices -join ', ')",
    "iterations_per_device  $Iterations",
    "model_path             $ModelPath",
    "model_files            $($modelFiles.Count) files, $modelBytes bytes",
    "cache_dir              $CacheDir",
    "cache_bytes_before     $cacheBytesBefore",
    "benchmark_script       $Benchmark",
    "pythonpath             $SourcePath",
    "cleared_env            $(if ($clearedVariables) { $clearedVariables -join ', ' } else { '(none set)' })",
    "",
    "git_branch             $gitBranch",
    "git_commit             $gitCommit",
    "git_status",
    $gitDirty,
    "",
    "network_adapters_at_start",
    (Get-AdapterReport),
    ""
)
$environmentLines | Set-Content -LiteralPath $environmentPath -Encoding UTF8

"device`titeration`tstarted_utc`twall_seconds`texit_code`tload_seconds`tlatency_ms_mean`tverdicts" |
    Set-Content -LiteralPath $summaryPath -Encoding UTF8

Write-Run "run directory $runDir"
Write-Run "model $ModelPath"
Write-Run "cache_dir $CacheDir ($cacheBytesBefore bytes before)"
Write-Run "$Iterations iterations per device on: $($devices -join ', ')"

# ---------------------------------------------------------------------- run ---

$plan = @(
    [pscustomobject]@{ Device = "CPU";   Slug = "cpu";   Cache = $null },
    [pscustomobject]@{ Device = "GPU.0"; Slug = "gpu0";  Cache = $CacheDir }
)

$failures = 0
$latenciesByDevice = @{}

foreach ($step in $plan) {
    $latenciesByDevice[$step.Device] = @()
    Write-Run "=== device $($step.Device) : $Iterations iterations ==="

    for ($i = 1; $i -le $Iterations; $i++) {
        $logPath = Join-Path $runDir ("{0}-iter-{1:d2}.log" -f $step.Slug, $i)
        $benchArgs = @(
            $Benchmark,
            "--model-path", $ModelPath,
            "--device", $step.Device,
            "--iterations", "1"
        )
        if ($step.Cache) { $benchArgs += @("--cache-dir", $step.Cache) }

        $startedUtc = Get-UtcStamp
        $stopwatch = [System.Diagnostics.Stopwatch]::StartNew()
        $output = & $Python @benchArgs 2>&1 | ForEach-Object { $_.ToString() }
        $exitCode = $LASTEXITCODE
        $stopwatch.Stop()
        $wallSeconds = [math]::Round($stopwatch.Elapsed.TotalSeconds, 3)

        $header = @(
            "# device            $($step.Device)",
            "# iteration         $i of $Iterations",
            "# started_utc       $startedUtc",
            "# finished_utc      $(Get-UtcStamp)",
            "# wall_seconds      $wallSeconds",
            "# exit_code         $exitCode",
            "# command           `"$Python`" $($benchArgs -join ' ')",
            "# ---- raw stdout and stderr below this line ----"
        )
        ($header + $output) | Set-Content -LiteralPath $logPath -Encoding UTF8

        $fields = @{}
        foreach ($line in $output) {
            if ($line -match '^([a-z_]+)=(.*)$') { $fields[$matches[1]] = $matches[2] }
        }
        $loadSeconds = Get-Field $fields "load_seconds"
        $latency = Get-Field $fields "latency_ms_mean"
        $verdicts = Get-Field $fields "verdicts"

        "{0}`t{1}`t{2}`t{3}`t{4}`t{5}`t{6}`t{7}" -f `
            $step.Device, $i, $startedUtc, $wallSeconds, $exitCode, $loadSeconds, $latency, $verdicts |
            Add-Content -LiteralPath $summaryPath -Encoding UTF8

        if ($exitCode -eq 0 -and $latency) {
            $latenciesByDevice[$step.Device] += [double]$latency
            Write-Run ("  iter {0,2}/{1}  ok    load={2}s  latency={3}ms  verdict={4}" -f $i, $Iterations, $loadSeconds, $latency, $verdicts)
        } else {
            $failures++
            Write-Run ("  iter {0,2}/{1}  FAILED exit={2}  see {3}" -f $i, $Iterations, $exitCode, (Split-Path -Leaf $logPath))
        }
    }
}

# ------------------------------------------------------------------ wrap up ---

$cacheBytesAfter = Get-DirectoryBytes $CacheDir
Add-Content -LiteralPath $environmentPath -Encoding UTF8 -Value @(
    "finished_utc           $(Get-UtcStamp)",
    "cache_bytes_after      $cacheBytesAfter",
    "failed_iterations      $failures",
    "",
    "network_adapters_at_end",
    (Get-AdapterReport),
    ""
)

Write-Run "=== summary ==="
foreach ($step in $plan) {
    $samples = @($latenciesByDevice[$step.Device] | Sort-Object)
    if ($samples.Count -eq 0) {
        Write-Run ("{0,-6} no successful iterations" -f $step.Device)
        continue
    }
    $median = if ($samples.Count % 2 -eq 1) {
        $samples[[int](($samples.Count - 1) / 2)]
    } else {
        ($samples[$samples.Count / 2 - 1] + $samples[$samples.Count / 2]) / 2
    }
    Write-Run ("{0,-6} n={1}  min={2:F1}ms  median={3:F1}ms  max={4:F1}ms" -f `
        $step.Device, $samples.Count, $samples[0], $median, $samples[-1])
}
Write-Run "cache_dir grew from $cacheBytesBefore to $cacheBytesAfter bytes"
Write-Run "failed iterations: $failures"
Write-Run "artifacts in $runDir"

if ($failures -gt 0) { exit 1 }
exit 0
