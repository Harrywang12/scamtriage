# Local macOS packaging

Phase 13 produces a Finder-launchable, fully local application at
`.build/phase13/ScamTriage.app` by default.

## Required local inputs

- Python 3.11 environment at `inference/.venv`, installed with
  `pip install -e '.[dev,openvino,packaging]'`
- Text model directory at `models/Qwen2.5-1.5B-Instruct-fp16-ov`
- Speech model directory at `models/whisper-base-fp16-ov`
- Versioned knowledge pack at `inference/src/scam_triage/knowledge`, or selected with
  `SCAM_TRIAGE_KNOWLEDGE_PATH`. The build validates its schema, official-source domains,
  review metadata, supported-language safe actions, and bundled copy.

No build step downloads a model. Missing or incomplete local resources fail validation.

## Bundle layout

```text
ScamTriage.app/Contents/
  MacOS/ScamTriage
  Helpers/scam-triage-chrome-host
  PlugIns/ScamTriageSafari.appex
  Resources/
    Assets.car
    *.lproj/
    ScamTriage/
      Inference/scam-triage-inference/
        scam-triage-inference
        _internal/
      Models/Qwen2.5-1.5B-Instruct-fp16-ov/
      Models/whisper-base-fp16-ov/
      Knowledge/
```

The PyInstaller `onedir` sidecar includes Python, Pydantic, OpenVINO, and OpenVINO GenAI. Swift
launches its executable directly with `Process`. A separate Python installation is not required on
the destination Mac.

Production model paths resolve from `Bundle.main.resourceURL`. Development can still override them
with `SCAM_TRIAGE_MODEL_PATH` and `SCAM_TRIAGE_ASR_MODEL_PATH`; backend overrides remain available
through `SCAM_TRIAGE_MODEL_BACKEND` and `SCAM_TRIAGE_ASR_BACKEND`.

## Build

```bash
scripts/build_macos.sh
```

The script runs all tests by default, builds browser resources and the Chrome host, creates the
standalone inference sidecar, builds the Release app/Safari extension, copies local data, signs the
local package, validates every required bundle resource, and reports allocated application size.

`--skip-tests` is for a repeated local packaging iteration after the same revision has already passed
the full suite. It must not be used for the final Phase 13 build.

## Signing, sandbox, and distribution

The app, Safari extension, nested Python/OpenVINO binaries, and Chrome host are ad-hoc signed by
default for local acceptance. To use configured development or release credentials, set
`SCAM_TRIAGE_ADHOC_ONLY=0` and set `SCAM_TRIAGE_CODE_SIGN_IDENTITY` to the matching identity.
Developer ID signing, hardened release validation, notarization, stapling, and App
Store submission are separate release steps and require valid release credentials.

The containing app is not placed in App Sandbox solely for packaging. OpenVINO CPU inference uses
runtime JIT compilation that is incompatible with the current sandbox profile. The Safari extension
remains sandboxed. The microphone sandbox entitlement is included only if the containing app is
later sandboxed; the current unsandboxed app relies on `NSMicrophoneUsageDescription` and the normal
macOS privacy prompt.
