#!/usr/bin/env python3
"""Validate a source or bundled Scam Triage knowledge pack."""

from __future__ import annotations

import argparse
import sys
from pathlib import Path

PROJECT_ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(PROJECT_ROOT / "inference" / "src"))

from scam_triage_inference.knowledge import KnowledgePack  # noqa: E402


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("path", type=Path)
    args = parser.parse_args()

    pack = KnowledgePack.load(args.path)
    print(
        f"Knowledge pack validated: version={pack.document.version} "
        f"records={len(pack.document.records)} path={pack.source_path}"
    )


if __name__ == "__main__":
    main()
