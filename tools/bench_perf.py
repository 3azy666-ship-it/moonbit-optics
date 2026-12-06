#!/usr/bin/env python3
"""Measure release wall-clock performance across JS, Wasm-GC, and Native backends."""

from __future__ import annotations

import os
import shutil
import statistics
import subprocess
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


def find_exe(name: str) -> str:
    found = shutil.which(name)
    if found:
        return found
    sdk = ROOT.parent / ".moonbit-sdk-latest" / "bin" / (f"{name}.exe" if os.name == "nt" else name)
    if sdk.exists():
        return str(sdk)
    raise RuntimeError(f"{name} not found in PATH or ../.moonbit-sdk-latest/bin")


def bench_one(cmd: list[str], bench_name: str, runs: int = 5) -> float:
    env = os.environ.copy()
    env["OPTICS_BENCHMARK"] = bench_name
    sdk_root = ROOT.parent / ".moonbit-sdk-latest"
    if sdk_root.exists() and "MOON_HOME" not in env:
        env["MOON_HOME"] = str(sdk_root)
        env["PATH"] = str(sdk_root / "bin") + os.pathsep + env.get("PATH", "")
    # Warmup
    p0 = subprocess.run(cmd, cwd=str(ROOT), env=env, capture_output=True)
    assert p0.returncode == 0, p0.stderr
    times_ms = []
    for _ in range(runs):
        t0 = time.perf_counter()
        p = subprocess.run(cmd, cwd=str(ROOT), env=env, capture_output=True)
        assert p.returncode == 0, p.stderr
        times_ms.append((time.perf_counter() - t0) * 1000.0)
    return statistics.median(times_ms)


def main() -> int:
    js_bin = ROOT / "_build" / "js" / "release" / "build" / "cmd" / "audit_suite" / "audit_suite.js"
    wasm_bin = ROOT / "_build" / "wasm-gc" / "release" / "build" / "cmd" / "audit_suite" / "audit_suite.wasm"
    nat_exe = ROOT / "_build" / "native" / "release" / "build" / "cmd" / "audit_suite" / "audit_suite.exe"
    nat_bin = nat_exe if nat_exe.exists() else nat_exe.with_suffix("")

    backends = [
        ("js", [find_exe("node"), str(js_bin)]),
        ("wasm-gc", [find_exe("moonrun"), str(wasm_bin)]),
        ("native", [str(nat_bin)]),
    ]
    workloads = [
        ("fraunhofer_doublet", "5 surfs / 3 wavs / 3 fields (achromat)"),
        ("cooke_triplet", "8 surfs / 3 wavs / 4 fields (internal stop)"),
        ("double_gauss", "13 surfs / 3 wavs / 3 fields (f/2 6-elem)"),
        ("ritchey_chretien", "4 surfs / 2 hyperbolic mirrors (f/8)"),
        ("aspheric_singlet", "4 surfs / A4-A8 even asphere (f/2)"),
        ("finite_relay", "9 surfs / 1:1 finite conjugate + stop"),
        ("all", "All 7 benchmarks (full audit + 64x64 FFT MTF)"),
    ]
    print("Release end-to-end process latency (median of 5 runs: parse + paraxial + Seidel + spot + Zernike + 64x64 FFT MTF + 6-law audit + JSON):")
    print(f"{'Workload':20s} | {'Description':46s} | {'JS (ms)':>9s} | {'Wasm-GC':>9s} | {'Native':>9s}")
    print("-" * 105)
    for wname, desc in workloads:
        vals = {b: bench_one(cmd, wname, runs=5) for b, cmd in backends}
        print(f"{wname:20s} | {desc:46s} | {vals['js']:9.2f} | {vals['wasm-gc']:9.2f} | {vals['native']:9.2f}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
