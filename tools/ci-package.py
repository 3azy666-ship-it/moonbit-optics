#!/usr/bin/env python3
"""Build the real Mooncakes archive (`moon package --list`), verify it, and assert 10 adversarial mutant archives are rejected."""

from __future__ import annotations

import os
import pathlib
import re
import shutil
import subprocess
import sys
import tempfile
import zipfile

ROOT = pathlib.Path(__file__).resolve().parents[1]
BUILD = ROOT / "_build"
VERIFY = ROOT / "tools" / "verify-package.py"


def find_moon() -> str:
    found = shutil.which("moon")
    if found:
        return found
    for sdk_name in (".moonbit-sdk-rc3", ".moonbit-sdk-latest"):
        sdk = ROOT.parent / sdk_name / "bin" / ("moon.exe" if os.name == "nt" else "moon")
        if sdk.exists():
            return str(sdk)
    raise RuntimeError("moon not found in PATH, ../.moonbit-sdk-rc3/bin, or ../.moonbit-sdk-latest/bin")


def expected_archive() -> pathlib.Path:
    module = (ROOT / "moon.mod").read_text(encoding="utf-8")
    name = re.search(r'(?m)^name\s*=\s*"([^"]+)"\s*$', module).group(1).replace("/", "-")
    ver = re.search(r'(?m)^version\s*=\s*"([^"]+)"\s*$', module).group(1)
    return BUILD / "publish" / f"{name}-{ver}.zip"


def run_verify(path: pathlib.Path, expected_err: str | None = None) -> None:
    res = subprocess.run(
        [sys.executable, str(VERIFY), str(path)],
        cwd=str(ROOT),
        capture_output=True,
        text=True,
        encoding="utf-8",
        errors="replace",
        timeout=30,
    )
    if expected_err is None:
        assert res.returncode == 0, res.stderr
    else:
        assert res.returncode != 0 and expected_err in res.stderr, (
            path.name,
            res.returncode,
            res.stderr,
        )


def main() -> int:
    env = os.environ.copy()
    for sdk_name in (".moonbit-sdk-rc3", ".moonbit-sdk-latest"):
        sdk_root = ROOT.parent / sdk_name
        if sdk_root.exists() and "MOON_HOME" not in env:
            env["MOON_HOME"] = str(sdk_root)
            env["PATH"] = str(sdk_root / "bin") + os.pathsep + env.get("PATH", "")
            break

    subprocess.run(
        [find_moon(), "package", "--list"],
        cwd=str(ROOT),
        env=env,
        capture_output=True,
        text=True,
        encoding="utf-8",
        check=True,
    )

    archive = expected_archive()
    assert archive.is_file(), f"Expected Mooncakes archive not found: {archive}"
    run_verify(archive)

    with zipfile.ZipFile(archive) as src:
        entries = [(info.filename, src.read(info.filename)) for info in src.infolist()]

    fixtures = {
        "missing-readme": ("missing required file README.md", lambda n, d: None if n == "README.md" else d, None),
        "altered-license": ("stale or altered required file LICENSE", lambda n, d: b"modified license" if n == "LICENSE" else d, None),
        "missing-notice": ("missing required file NOTICE", lambda n, d: None if n == "NOTICE" else d, None),
        "credential": ("credential entry", lambda n, d: d, ("credentials.json", b"secret")),
        "build-artifact": ("build/cache entry", lambda n, d: d, ("_build/output.js", b"dummy")),
        "unsafe-path": ("unsafe entry name", lambda n, d: d, ("../outside", b"dummy")),
        "missing-raytrace": ("missing required file raytrace.mbt", lambda n, d: None if n == "raytrace.mbt" else d, None),
        "stale-parser": ("stale or altered required file zmx_parser.mbt", lambda n, d: b"stale" if n == "zmx_parser.mbt" else d, None),
        "extra-source": ("unexpected MoonBit source legacy.mbt", lambda n, d: d, ("legacy.mbt", b"old")),
        "leaked-verification": ("offline verification entry", lambda n, d: d, ("verification/verify_oracle.py", b"oracle")),
    }

    tmp = pathlib.Path(tempfile.mkdtemp(prefix="package-gate-", dir=BUILD))
    try:
        for fname, (expected_msg, transform, addition) in fixtures.items():
            mutant = tmp / f"{fname}.zip"
            with zipfile.ZipFile(mutant, "w", compression=zipfile.ZIP_DEFLATED) as out:
                for entry, data in entries:
                    changed = transform(entry, data)
                    if changed is not None:
                        out.writestr(entry, changed)
                if addition is not None:
                    out.writestr(*addition)
            run_verify(mutant, expected_msg)
    finally:
        for p in tmp.iterdir():
            p.unlink()
        tmp.rmdir()

    print(f"PASS Package gate verified real archive ({archive.name}) and rejected all {len(fixtures)} mutants")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
