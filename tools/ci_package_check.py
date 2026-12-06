#!/usr/bin/env python3
"""Compatibility entry point delegating to `tools/ci-package.py` (real archive + 9 mutant checks)."""

from __future__ import annotations

import pathlib
import subprocess
import sys

ROOT = pathlib.Path(__file__).resolve().parents[1]


def main() -> int:
    return subprocess.run(
        [sys.executable, str(ROOT / "tools" / "ci-package.py")],
        cwd=str(ROOT),
    ).returncode


if __name__ == "__main__":
    raise SystemExit(main())
