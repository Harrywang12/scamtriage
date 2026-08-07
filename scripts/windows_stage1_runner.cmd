@echo off
rem Executable wrapper for windows_stage1_runner.py.
rem
rem evaluation.py runs the Stage 1 runner through subprocess with a list argument
rem and no shell, which reaches CreateProcess directly. CreateProcess cannot
rem execute a .py file but does execute .cmd, so this is the file that gets
rem passed to --stage1-runner.
rem
rem Set SCAM_TRIAGE_PYTHON to the interpreter that has openvino installed;
rem without it this falls back to whatever "python" resolves to on PATH.
setlocal
set "RUNNER_PYTHON=%SCAM_TRIAGE_PYTHON%"
if not defined RUNNER_PYTHON set "RUNNER_PYTHON=python"
"%RUNNER_PYTHON%" "%~dp0windows_stage1_runner.py" %*
exit /b %ERRORLEVEL%
