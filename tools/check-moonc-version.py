#!/usr/bin/env python3
"""Verify the active MoonBit compiler meets the repository minimum floor (moonc >= 1.0.0-rc3)."""

from __future__ import annotations

import os
import re
import shutil
import subprocess
import sys
from pathlib import Path

MIN_MAJOR, MIN_MINOR, MIN_PATCH = 1, 0, 0
MIN_PRERELEASE = ("rc", 3)
ROOT = Path(__file__).resolve().parents[1]


def find_moonc() -> str:
    found = shutil.which("moonc")
    if found:
        return found
    for sdk_name in (".moonbit-sdk-rc3", ".moonbit-sdk-latest"):
        sdk = ROOT.parent / sdk_name / "bin" / ("moonc.exe" if os.name == "nt" else "moonc")
        if sdk.exists():
            return str(sdk)
    raise RuntimeError("moonc not found in PATH, ../.moonbit-sdk-rc3/bin, or ../.moonbit-sdk-latest/bin")


def parse_version(raw: str):
    m = re.search(r"v?(\d+)\.(\d+)\.(\d+)(?:-([a-zA-Z]+)(\d*))?", raw)
    if not m:
        raise RuntimeError(f"Unrecognized moonc -v output: {raw!r}")
    major, minor, patch = int(m.group(1)), int(m.group(2)), int(m.group(3))
    pre_tag = m.group(4)
    pre_num = int(m.group(5)) if m.group(5) else 0
    return (major, minor, patch, pre_tag, pre_num)


def version_meets_floor(ver) -> bool:
    major, minor, patch, pre_tag, pre_num = ver
    base = (major, minor, patch)
    floor_base = (MIN_MAJOR, MIN_MINOR, MIN_PATCH)
    if base > floor_base:
        return True
    if base < floor_base:
        return False
    # Exact 1.0.0: stable (pre_tag is None) > rc >= rc3 > alpha/beta
    if pre_tag is None:
        return True
    rank = {"alpha": 1, "beta": 2, "rc": 3}
    return (rank.get(pre_tag.lower(), 0), pre_num) >= (rank[MIN_PRERELEASE[0]], MIN_PRERELEASE[1])


def main() -> int:
    moonc = find_moonc()
    out = subprocess.check_output([moonc, "-v"], text=True, encoding="utf-8").strip()
    ver = parse_version(out)
    if not version_meets_floor(ver):
        sys.stderr.write(f"FAIL moonc version below minimum floor 1.0.0-rc3: {out}\n")
        return 1
    print(f"PASS moonc version satisfies >= 1.0.0-rc3 ({out})")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
