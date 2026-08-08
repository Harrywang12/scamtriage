param(
  [Parameter(Mandatory=$true)][ValidateSet('noknowledge','knowledge')][string]$Mode,
  [Parameter(Mandatory=$true)][string]$RunDir,
  [string]$ModelPath = 'C:\Users\Richard\Projects\the intel ai competition\prototype\models\qwen2.5-7b-int4-ov',
  [string]$CacheDir  = 'C:\Users\Richard\AppData\Local\scamtriage\ov_cache_7b'
)
$ErrorActionPreference = 'Stop'
$py   = 'C:\Users\Richard\Projects\the intel ai competition\prototype\.venv\Scripts\python.exe'
$repo = 'C:\Projects\scamtriage'
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$out  = Join-Path $RunDir $Mode
New-Item -ItemType Directory -Force -Path $out | Out-Null
$log  = Join-Path $out 'run.log'

$env:SCAM_TRIAGE_OV_DEVICE    = 'GPU.0'
$env:SCAM_TRIAGE_OV_CACHE_DIR = $CacheDir
# Python is not on PATH on this machine; windows_stage1_runner.cmd:12-13 reads this.
$env:SCAM_TRIAGE_PYTHON       = $py
if ($Mode -eq 'knowledge') { $env:SCAM_TRIAGE_EVAL_KNOWLEDGE = '1' }
else { Remove-Item Env:\SCAM_TRIAGE_EVAL_KNOWLEDGE -ErrorAction SilentlyContinue }

$argv = @(
  (Join-Path $here 'run_candidate_eval.py')
  '--dataset',        (Join-Path $repo 'evaluation\corpus.jsonl')
  '--audio-dataset',  (Join-Path $repo 'evaluation\audio-corpus.jsonl')
  '--stage1-runner',  (Join-Path $repo 'scripts\windows_stage1_runner.cmd')
  '--backend',        'openvino'
  '--model-path',     $ModelPath
  '--output-dir',     $out
)

$started = (Get-Date).ToUniversalTime().ToString('o')
$header = @(
  "# run_id             $(Split-Path -Leaf $RunDir)/$Mode"
  "# mode               $Mode"
  "# started_utc        $started"
  "# git_commit         $(git -C $repo rev-parse HEAD)"
  "# git_branch         $(git -C $repo rev-parse --abbrev-ref HEAD)"
  "# model_path         $ModelPath"
  "# env                SCAM_TRIAGE_OV_DEVICE=GPU.0 SCAM_TRIAGE_OV_CACHE_DIR=$CacheDir SCAM_TRIAGE_EVAL_KNOWLEDGE=$($env:SCAM_TRIAGE_EVAL_KNOWLEDGE)"
  "# command            `"$py`" $($argv -join ' ')"
  "# net_adapters_start $((Get-NetAdapter | ForEach-Object { ""$($_.Name)=$($_.Status)"" }) -join '; ')"
  '# ---- raw stdout and stderr below this line ----'
)
$header | Set-Content -Path $log -Encoding utf8

& $py @argv *>&1 | Tee-Object -Append -FilePath $log
$code = $LASTEXITCODE
$ended = (Get-Date).ToUniversalTime().ToString('o')
@(
  '# ---- end ----'
  "# ended_utc          $ended"
  "# exit_code          $code"
  "# net_adapters_end   $((Get-NetAdapter | ForEach-Object { ""$($_.Name)=$($_.Status)"" }) -join '; ')"
) | Add-Content -Path $log -Encoding utf8
Write-Host "MODE=$Mode EXIT=$code OUT=$out"
exit $code
