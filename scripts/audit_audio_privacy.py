#!/usr/bin/env python3
"""Reject production logging or benchmark output that can expose audio content."""

from __future__ import annotations

import ast
import sys
from pathlib import Path

REPOSITORY_ROOT = Path(__file__).resolve().parent.parent
PYTHON_PATHS = [
    REPOSITORY_ROOT / "inference" / "src",
    REPOSITORY_ROOT / "scripts",
    REPOSITORY_ROOT / "evaluation",
]
SWIFT_PATH = REPOSITORY_ROOT / "macos" / "ScamTriage" / "ScamTriage"
SENSITIVE_EXPRESSIONS = {
    "audio_data",
    "buffer",
    "decoded",
    "payload",
    "pcm",
    "prompt",
    "raw_audio",
    "sample",
    "segment.text",
    "transcript",
}
SAFE_DIAGNOSTIC_TERMS = {
    "audio_duration",
    "source_audio_seconds",
    "transcription_seconds",
}


def audit() -> list[str]:
    violations: list[str] = []
    for root in PYTHON_PATHS:
        for path in root.rglob("*.py"):
            if path == Path(__file__):
                continue
            tree = ast.parse(path.read_text(encoding="utf-8"), filename=str(path))
            for node in ast.walk(tree):
                if not isinstance(node, ast.Call):
                    continue
                name = _call_name(node.func)
                if name not in {
                    "print",
                    "LOGGER.debug",
                    "LOGGER.info",
                    "LOGGER.warning",
                    "LOGGER.error",
                    "LOGGER.exception",
                    "logging.debug",
                    "logging.info",
                    "logging.warning",
                    "logging.error",
                    "logging.exception",
                }:
                    continue
                rendered = " ".join(ast.unparse(argument).lower() for argument in node.args)
                sanitized = rendered
                for safe_term in SAFE_DIAGNOSTIC_TERMS:
                    sanitized = sanitized.replace(safe_term, "")
                if any(term in sanitized for term in SENSITIVE_EXPRESSIONS):
                    violations.append(f"{path.relative_to(REPOSITORY_ROOT)}:{node.lineno}: {name}")

    for path in SWIFT_PATH.rglob("*.swift"):
        text = path.read_text(encoding="utf-8")
        for line_number, line in enumerate(text.splitlines(), start=1):
            lowered = line.lower()
            if not any(sink in lowered for sink in ("logger.", "os_log(", "nslog(", "print(")):
                continue
            if any(term in lowered for term in SENSITIVE_EXPRESSIONS):
                violations.append(
                    f"{path.relative_to(REPOSITORY_ROOT)}:{line_number}: Swift logging sink"
                )
    return violations


def _call_name(node: ast.expr) -> str:
    if isinstance(node, ast.Name):
        return node.id
    if isinstance(node, ast.Attribute):
        return f"{_call_name(node.value)}.{node.attr}"
    return ""


def main() -> int:
    violations = audit()
    if violations:
        print("Audio privacy logging audit failed:", file=sys.stderr)
        for violation in violations:
            print(f"- {violation}", file=sys.stderr)
        return 1
    print("Audio privacy logging audit passed")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
