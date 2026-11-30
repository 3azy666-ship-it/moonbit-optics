#!/usr/bin/env python3
"""Verify Mooncakes package archive hygiene (`moon package` + zip member audit)."""

from __future__ import annotations

import os
import shutil
import subprocess
import sys
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent

REQUIRED_ENTRIES = {
    "LICENSE",
    "README.md",
    "SOURCES.md",
    "moon.mod",
    "moon.pkg",
    "pkg.generated.mbti",
    "types.mbt",
    "glass.mbt",
    "paraxial.mbt",
    "raytrace.mbt",
    "analysis.mbt",
    "advanced_analysis.mbt",
    "optimizer.mbt",
    "tolerance.mbt",
    "audit.mbt",
    "svg.mbt",
    "report_html.mbt",
    "tools/optics.cjs",
    "examples/cooke_triplet.zmx",
    "examples/finite_relay.zmx",
}

FORBIDDEN_SUBSTRINGS = (
    "_build/",
    ".mooncakes/",
    "credentials.json",
    ".git/",
    "__pycache__/",
    "..",
)


def find_moon() -> str:
    found = shutil.which("moon")
    if found:
        return found
    sdk = ROOT.parent / ".moonbit-sdk-latest" / "bin" / ("moon.exe" if os.name == "nt" else "moon")
    if sdk.exists():
        return str(sdk)
    raise RuntimeError("moon not found")


def main() -> int:
    env = os.environ.copy()
    sdk_root = ROOT.parent / ".moonbit-sdk-latest"
    if sdk_root.exists() and "MOON_HOME" not in env:
        env["MOON_HOME"] = str(sdk_root)
        env["PATH"] = str(sdk_root / "bin") + os.pathsep + env.get("PATH", "")

    proc = subprocess.run(
        [find_moon(), "package", "--list"],
        cwd=str(ROOT),
        env=env,
        capture_output=True,
        text=True,
        encoding="utf-8",
        check=True,
    )
    pub_dir = ROOT / "_build" / "publish"
    zips = sorted(pub_dir.glob("*.zip"))
    if not zips:
        raise AssertionError(f"No .zip archive produced under {pub_dir}\nstdout={proc.stdout}\nstderr={proc.stderr}")

    archive = zips[-1]
    entries = set()
    with zipfile.ZipFile(archive, "r") as zf:
        for name in zf.namelist():
            norm = name.replace("\\", "/").lstrip("./")
            for bad in FORBIDDEN_SUBSTRINGS:
                if bad in norm:
                    raise AssertionError(f"Forbidden path leaked into Mooncakes archive: {norm}")
            if norm.startswith("/"):
                raise AssertionError(f"Absolute path in Mooncakes archive: {norm}")
            entries.add(norm)

    missing = sorted(REQUIRED_ENTRIES - entries)
    if missing:
        raise AssertionError(f"Missing required files in {archive.name}: {missing}")

    print(f"[PASS] Mooncakes archive {archive.name} verified ({len(entries)} files, all required artifacts present, zero leaks)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
