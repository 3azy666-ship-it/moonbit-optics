#!/usr/bin/env python3
"""Build and run the standalone external public-package consumer (`examples/public_consumer`)
inside an isolated `moon work` workspace across JS, Wasm-GC, and Native backends."""

from __future__ import annotations

import json
import os
import shutil
import subprocess
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SKIP = {"_build", ".git", ".mooncakes", "__pycache__", "node_modules"}


def find_moon() -> str:
    found = shutil.which("moon")
    if found:
        return found
    sdk = ROOT.parent / ".moonbit-sdk-latest" / "bin" / ("moon.exe" if os.name == "nt" else "moon")
    if sdk.exists():
        return str(sdk)
    raise RuntimeError("moon not found")


def copy_tree(src: Path, dst: Path) -> None:
    def ignore(directory, names):
        return [n for n in names if n in SKIP]

    shutil.copytree(src, dst, ignore=ignore)


def run_cmd(cmd, cwd: Path, env: dict) -> str:
    proc = subprocess.run(
        cmd,
        cwd=str(cwd),
        env=env,
        capture_output=True,
        text=True,
        encoding="utf-8",
    )
    if proc.returncode != 0:
        raise RuntimeError(
            f"Command {cmd} failed ({proc.returncode}):\nSTDOUT:\n{proc.stdout}\nSTDERR:\n{proc.stderr}"
        )
    return proc.stdout


def main() -> int:
    moon = find_moon()
    env = os.environ.copy()
    sdk_root = ROOT.parent / ".moonbit-sdk-latest"
    if sdk_root.exists() and "MOON_HOME" not in env:
        env["MOON_HOME"] = str(sdk_root)
        env["PATH"] = str(sdk_root / "bin") + os.pathsep + env.get("PATH", "")

    with tempfile.TemporaryDirectory(prefix="optics-pub-consumer-") as td:
        ws = Path(td)
        product = ws / "product"
        receiver = ws / "receiver"
        copy_tree(ROOT, product)
        shutil.copytree(ROOT / "examples" / "public_consumer", receiver)
        nested = product / "examples" / "public_consumer"
        if nested.exists():
            shutil.rmtree(nested)

        run_cmd([moon, "work", "init", "./product", "./receiver"], ws, env)
        env["MOON_WORK"] = str((ws / "moon.work").resolve())

        results = {}
        for target in ("js", "wasm-gc", "native"):
            run_cmd([moon, "-C", str(receiver), "check", "--target", target, "--deny-warn"], ws, env)
            out = run_cmd([moon, "-C", str(receiver), "run", ".", "--target", target], ws, env)
            lines = [ln.strip() for ln in out.splitlines() if ln.strip().startswith("{")]
            assert lines, f"No JSON output from public_consumer on {target}:\n{out}"
            payload = json.loads(lines[-1])
            assert payload["ok"] is True, f"public_consumer ok=False on {target}: {payload}"
            assert payload["round_trip_passed"] is True
            assert payload["rc_certified"] is True
            assert payload["cm_efl_err_mm"] < 1e-9
            assert payload["cooke_poly_mtf30_t"] > 0.70
            assert payload["cooke_bbar_transmittance"] > 0.97
            assert payload["dls_improvement_factor"] > 5.0
            assert payload["svg_bytes"] > 500
            assert payload["html_bytes"] > 2000
            assert payload["rpt_bytes"] > 1000
            results[target] = payload
            print(
                f"  PASS public_consumer [{target:7s}] | EFL={payload['doublet_efl_mm']:.3f}mm | "
                f"cm_err={payload['cm_efl_err_mm']:.2e} | svg={payload['svg_bytes']}B "
                f"html={payload['html_bytes']}B rpt={payload['rpt_bytes']}B"
            )

        base = results["js"]
        for t in ("wasm-gc", "native"):
            cur = results[t]
            for k in ("round_trip_passed", "rc_certified", "svg_bytes", "rpt_bytes"):
                assert cur[k] == base[k], f"Cross-backend mismatch on {k}: js={base[k]} vs {t}={cur[k]}"
            assert abs(cur["html_bytes"] - base["html_bytes"]) <= 16, (
                f"Cross-backend HTML size drift: js={base['html_bytes']} vs {t}={cur['html_bytes']}"
            )
            for k in (
                "doublet_efl_mm",
                "cm_efl_err_mm",
                "cooke_poly_mtf30_t",
                "cooke_bbar_transmittance",
                "gaussian_output_waist_mm",
            ):
                assert abs(cur[k] - base[k]) < 1e-11, (
                    f"Cross-backend drift on {k}: js={base[k]} vs {t}={cur[k]}"
                )
            rel_dls = abs(cur["dls_improvement_factor"] - base["dls_improvement_factor"]) / max(1.0, abs(base["dls_improvement_factor"]))
            assert rel_dls < 1e-10, (
                f"Cross-backend rel drift on dls_improvement_factor: js={base['dls_improvement_factor']} vs {t}={cur['dls_improvement_factor']}"
            )

    print("PASS Standalone public-package consumer verified on JS, Wasm-GC, and Native!")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
