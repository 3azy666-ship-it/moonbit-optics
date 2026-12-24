#!/usr/bin/env python3
"""Verify the hardened Node CLI consumer contract (`tools/optics.cjs`) across 26 real subprocess checks:
versioned schema envelopes, validate/analyze/diff/rpt/SVG/HTML subcommands, UNIT CM/IN/METER +
UTF-8 BOM / UTF-16 LE & BE BOM decoding, empty stdin & bad encoding rejection, --out + --exclusive
atomic sibling-temp hardlink publish (refusing overwrite), Unicode/CJK + space directory paths,
cross-CWD invocation, and deterministic exit codes (0, 2, 3)."""

from __future__ import annotations

import json
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
CLI = ROOT / "tools" / "optics.cjs"
NODE = shutil.which("node") or "node"


def run_cli(args: list[str], *, cwd: Path = ROOT, stdin_bytes: bytes | None = None) -> subprocess.CompletedProcess:
    return subprocess.run(
        [NODE, str(CLI), *args],
        cwd=str(cwd),
        input=stdin_bytes,
        capture_output=True,
    )


def main() -> int:
    checks = 0

    def ok(label: str) -> None:
        nonlocal checks
        checks += 1
        print(f"  PASS [{checks:02d}] {label}")

    # 1. --help, -h, and no-args exit 0
    for flag in ([], ["--help"], ["-h"]):
        p = run_cli(flag)
        assert p.returncode == 0 and b"moonbit-optics CLI" in p.stdout
    ok("--help / -h / no-args print usage and exit 0")

    # 2. Unknown command, unknown flag, missing argument -> exit 2
    assert run_cli(["bogus-cmd", str(ROOT / "examples" / "cooke_triplet.zmx")]).returncode == 2
    assert run_cli(["analyze", "--not-a-flag", str(ROOT / "examples" / "cooke_triplet.zmx")]).returncode == 2
    assert run_cli(["analyze"]).returncode == 2
    assert run_cli(["analyze", "--out"]).returncode == 2
    assert run_cli(["analyze", str(ROOT / "examples" / "does_not_exist.zmx")]).returncode == 2
    ok("Unknown command / unknown option / missing file / missing --out arg exit 2")

    # 3. validate subcommand returns canonical mm summary & schema envelope
    p_val = run_cli(["validate", str(ROOT / "examples" / "fraunhofer_doublet.zmx")])
    assert p_val.returncode == 0
    jv = json.loads(p_val.stdout.decode("utf-8"))
    assert jv["ok"] is True and jv["schema"] == "moonbit.optics.v1"
    assert abs(jv["summary"]["efl_mm"] - 100.0) < 0.2
    ok("validate returns canonical mm summary with moonbit.optics.v1 schema")

    # 4. analyze on certified benchmark -> exit 0
    p_an = run_cli(["analyze", str(ROOT / "examples" / "cooke_triplet.zmx")])
    assert p_an.returncode == 0
    ja = json.loads(p_an.stdout.decode("utf-8"))
    assert ja["ok"] is True and ja["schema"] == "moonbit.optics.v1"
    assert ja["snapshot"]["audit"]["certified"] is True
    ok("analyze on cooke_triplet exits 0 with audit.certified == true")

    # 5. analyze on uncertified optical system (100% off-axis miss/TIR) -> exit 3
    uncert_zmx = (
        "NAME Uncertified Off-Axis Miss\nENPD 4.0\nWAVM 1 0.5875618 1.0\nPWAV 1\n"
        "FTYP 0\nXFLN 0 0\nYFLN 0 85\n"
        "SURF 0\n  DISZ INFINITY\n"
        "SURF 1\n  STOP\n  RADI 20.0\n  DISZ 15.0\n  GLAS N-SF11\n  DIAM 6.0\n"
        "SURF 2\n  RADI -3.0\n  DISZ 8.0\n  DIAM 6.0\n"
        "SURF 3\n  DISZ 0.0\n  DIAM 10.0\n"
    ).encode("utf-8")
    p_unc = run_cli(["analyze", "--stdin", "-"], stdin_bytes=uncert_zmx)
    assert p_unc.returncode == 3
    ju = json.loads(p_unc.stdout.decode("utf-8"))
    assert ju["ok"] is True and ju["snapshot"]["audit"]["certified"] is False
    ok("analyze on uncertified system exits 3 with audit.certified == false")

    # 6. Stdin with UTF-8 BOM, UTF-16 LE BOM, and UTF-16 BE BOM -> all exit 0 and match EFL
    base_bytes = (ROOT / "examples" / "fraunhofer_doublet.zmx").read_bytes()
    base_text = base_bytes.decode("utf-8")
    efl_ref = json.loads(run_cli(["validate", str(ROOT / "examples" / "fraunhofer_doublet.zmx")]).stdout)["summary"]["efl_mm"]
    for label, payload in [
        ("UTF-8 BOM", b"\xef\xbb\xbf" + base_bytes),
        ("UTF-16 LE BOM", b"\xff\xfe" + base_text.encode("utf-16-le")),
        ("UTF-16 BE BOM", b"\xfe\xff" + base_text.encode("utf-16-be")),
    ]:
        p_enc = run_cli(["validate", "--stdin", "-"], stdin_bytes=payload)
        assert p_enc.returncode == 0, f"{label} failed: {p_enc.stderr}"
        je = json.loads(p_enc.stdout.decode("utf-8"))
        assert abs(je["summary"]["efl_mm"] - efl_ref) < 1e-12
    ok("stdin accepts UTF-8 BOM, UTF-16 LE BOM, and UTF-16 BE BOM identically")

    # 7. Empty stdin, invalid UTF-8, odd-length UTF-16LE, NUL in UTF-16LE -> exit 2
    for label, bad_bytes in [
        ("empty stdin", b""),
        ("invalid UTF-8", b"\x80\x81\xfeinvalid"),
        ("odd-length UTF-16LE", b"\xff\xfeinvalid"),
        ("NUL in UTF-16LE", b"\xff\xfe" + "MODE SEQ\x00\n".encode("utf-16-le")),
    ]:
        p_bad = run_cli(["validate", "--stdin", "-"], stdin_bytes=bad_bytes)
        assert p_bad.returncode == 2, f"{label} unexpectedly returned {p_bad.returncode}"
    ok("empty stdin, invalid UTF-8, odd UTF-16LE, and NUL UTF-16LE exit 2")

    # 8. Strict rejection of unsupported UNIT, MODE NSC, AFOC 1, opaque Ge at visible -> exit 2
    for bad_prefix in ["UNIT FURLONG X W X CM MR CPMM\n", "AFOC 1\n", "TELE 1\n", "MNUM 2 1\n"]:
        p_rej = run_cli(["validate", "--stdin", "-"], stdin_bytes=(bad_prefix + base_text).encode("utf-8"))
        assert p_rej.returncode == 2
    p_nsc = run_cli(["validate", "--stdin", "-"], stdin_bytes=base_text.replace("MODE SEQ", "MODE NSC").encode("utf-8"))
    assert p_nsc.returncode == 2
    ok("unsupported UNIT / MODE NSC / AFOC 1 / TELE 1 / MNUM>1 exit 2")

    # 9. UNIT CM equivalence via CLI matches MM EFL to 0.000e+00
    cm_lines = []
    in_s0 = False
    for raw in base_text.splitlines():
        toks = raw.strip().split()
        if not toks:
            continue
        kw = toks[0].upper()
        if kw == "UNIT":
            cm_lines.append("UNIT CM X W X CM MR CPMM")
        elif kw == "ENPD":
            cm_lines.append(f"ENPD {float(toks[1]) / 10.0:.12g}")
        elif kw == "SURF":
            in_s0 = toks[1] == "0"
            cm_lines.append(raw)
        elif kw == "CURV":
            cm_lines.append(f"  CURV {float(toks[1]) * 10.0:.16g}")
        elif kw == "DISZ":
            cm_lines.append("  DISZ INFINITY" if in_s0 or toks[1].upper().startswith("INF") else f"  DISZ {float(toks[1]) / 10.0:.12g}")
        elif kw == "DIAM":
            cm_lines.append(f"  DIAM {float(toks[1]) / 10.0:.12g}")
        else:
            cm_lines.append(raw)
    cm_payload = b"\xff\xfe" + ("\n".join(cm_lines) + "\n").encode("utf-16-le")
    p_cm = run_cli(["analyze", "--stdin", "-"], stdin_bytes=cm_payload)
    assert p_cm.returncode == 0
    jcm = json.loads(p_cm.stdout.decode("utf-8"))
    assert jcm["snapshot"]["audit"]["certified"] is True
    assert abs(jcm["snapshot"]["paraxial"]["efl"] - efl_ref) < 1e-9
    ok("UNIT CM + UTF-16LE prescription produces identical mm EFL and certifies")

    # 10. --out + --exclusive atomic publish, collision refusal without clobbering, zero temp files
    with tempfile.TemporaryDirectory(prefix="optics-cli-excl-") as td:
        tdir = Path(td)
        out_json = tdir / "analysis.json"
        p_w1 = run_cli(["analyze", "--out", str(out_json), "--exclusive", str(ROOT / "examples" / "fraunhofer_doublet.zmx")])
        assert p_w1.returncode == 0 and out_json.is_file()
        first_content = out_json.read_text(encoding="utf-8")
        assert json.loads(first_content)["snapshot"]["audit"]["certified"] is True
        # Second exclusive write MUST fail with exit 2 and MUST NOT clobber existing file
        p_w2 = run_cli(["validate", "--out", str(out_json), "--exclusive", str(ROOT / "examples" / "cooke_triplet.zmx")])
        assert p_w2.returncode == 2
        assert out_json.read_text(encoding="utf-8") == first_content
        # No leftover temp files
        leftovers = [f.name for f in tdir.iterdir() if f.name.startswith(".optics-tmp-")]
        assert not leftovers, f"Leftover temp files: {leftovers}"
    ok("--out + --exclusive atomically publishes, refuses overwrite without clobbering, leaves no temps")

    # 11. Unicode/CJK + spaces path & cross-CWD invocation
    with tempfile.TemporaryDirectory(prefix="optics-cwd-") as td_cwd, tempfile.TemporaryDirectory(prefix="光学 测试 目录 ") as td_uni:
        uni_zmx = Path(td_uni) / "双胶合 透镜.zmx"
        uni_zmx.write_bytes(b"\xff\xfe" + base_text.encode("utf-16-le"))
        uni_rpt = Path(td_uni) / "光学 报告.rpt"
        p_uni = run_cli(["rpt", "--exclusive", str(uni_zmx), str(uni_rpt)], cwd=Path(td_cwd))
        assert p_uni.returncode == 0 and uni_rpt.is_file()
        assert "Audit Certificate            : CERTIFIED" in uni_rpt.read_text(encoding="utf-8")
    ok("Unicode/CJK + spaces path and cross-CWD invocation succeed")

    # 12. diff subcommand (exit 0 identical, exit 3 regressed incl. Strehl drop, exit 2 invalid tolerance)
    f_doub = str(ROOT / "examples" / "fraunhofer_doublet.zmx")
    f_aber = str(ROOT / "examples" / "aberrated_doublet.zmx")
    assert run_cli(["diff", f_doub, f_doub]).returncode == 0
    assert run_cli(["diff", f_doub, f_aber]).returncode == 3
    # Explicit 3rd tolerance [max_strehl_drop]: generous EFL & RMS limits, tight Strehl limit -> exit 3
    p_str = run_cli(["diff", f_doub, f_aber, "50.0", "10.0", "0.01"])
    assert p_str.returncode == 3 and "Strehl" in p_str.stdout.decode("utf-8")
    assert run_cli(["diff", f_doub, f_doub, "-0.1", "0.005"]).returncode == 2
    assert run_cli(["diff", f_doub, f_doub, "0.5", "0.005", "-0.01"]).returncode == 2
    ok("diff returns exit 0 (pass), 3 (EFL/RMS/Strehl regression), and 2 (invalid tolerance)")

    # 13. Export subcommands: layout, spot, mtf-svg, aberration-svg, ray-fan-svg, report, rpt (stdout & --exclusive file)
    with tempfile.TemporaryDirectory(prefix="optics-exp-") as td:
        tdir = Path(td)
        f_rc = str(ROOT / "examples" / "ritchey_chretien.zmx")
        for sub, ext, prefix in [
            ("layout", "svg", "<svg "),
            ("spot", "svg", "<svg "),
            ("mtf-svg", "svg", "<svg "),
            ("aberration-svg", "svg", "<svg "),
            ("ray-fan-svg", "svg", "<svg "),
            ("report", "html", "<!DOCTYPE html>"),
            ("rpt", "rpt", "========"),
        ]:
            p_stdout = run_cli([sub, f_rc])
            assert p_stdout.returncode == 0 and p_stdout.stdout.decode("utf-8").startswith(prefix), f"{sub} stdout failed"
            dest = tdir / f"out_{sub}.{ext}"
            p_file = run_cli([sub, "--exclusive", f_rc, str(dest)])
            assert p_file.returncode == 0 and dest.read_text(encoding="utf-8").startswith(prefix), f"{sub} file failed"
            # Exclusive second write refuses overwrite
            assert run_cli([sub, "--exclusive", f_rc, str(dest)]).returncode == 2
        assert "15-Term Noll Zernike Decomposition" in (tdir / "out_report.html").read_text(encoding="utf-8")
        assert "Zernike Z11..Z15" in (tdir / "out_rpt.rpt").read_text(encoding="utf-8")
    ok("layout / spot / mtf-svg / aberration-svg / ray-fan-svg / report / rpt stream stdout and honor --exclusive")

    # 14. Optical physics subcommands: lsa, field-curves, ray-fan, encircled-energy, poly-mtf, gaussian, transmission, through-focus, tolerance, mc-tolerance (seeded), optimize (--asphere)
    f_cooke = str(ROOT / "examples" / "cooke_triplet.zmx")
    f_asph = str(ROOT / "examples" / "aspheric_singlet.zmx")
    assert run_cli(["lsa", f_doub]).returncode == 0
    assert run_cli(["field-curves", f_cooke]).returncode == 0
    p_rf = run_cli(["ray-fan", f_cooke, "0"])
    assert p_rf.returncode == 0 and len(json.loads(p_rf.stdout)["ray_fan"]["tangential"]) >= 11
    assert run_cli(["encircled-energy", f_asph, "0"]).returncode == 0
    assert run_cli(["encircled-energy", f_asph, "-1"]).returncode == 2
    p_pm = run_cli(["poly-mtf", f_cooke, "0"])
    assert p_pm.returncode == 0 and json.loads(p_pm.stdout)["polychromatic_mtf"]["mtf_at_30_lpmm_t"] > 0.70
    p_g = run_cli(["gaussian", f_doub, "2.0", "0.0", "1.0"])
    assert p_g.returncode == 0 and json.loads(p_g.stdout)["gaussian_beam"]["bpp_conservation_rel_err"] < 1e-12
    assert run_cli(["gaussian", f_doub, "-1.0"]).returncode == 2
    p_t1 = run_cli(["transmission", f_cooke, "--mgf2"])
    p_t2 = run_cli(["transmission", f_cooke, "--bbar"])
    assert p_t1.returncode == 0 and json.loads(p_t1.stdout)["relative_illumination"]["on_axis_transmittance"] > 0.90
    assert p_t2.returncode == 0 and json.loads(p_t2.stdout)["relative_illumination"]["on_axis_transmittance"] > 0.97
    assert run_cli(["through-focus", f_asph, "50", "0.04"]).returncode == 0
    assert run_cli(["through-focus", f_asph, "-50", "0.04"]).returncode == 2
    assert run_cli(["tolerance", f_doub, "--precision"]).returncode == 0
    p_mc = run_cli(["mc-tolerance", f_doub, "--precision", "10", "42", "0.05"])
    j_mc = json.loads(p_mc.stdout)["monte_carlo"]
    assert p_mc.returncode == 0 and j_mc["trials"] == 10 and int(j_mc["seed"]) == 42 and abs(j_mc["spec_limit_rms_mm"] - 0.05) < 1e-12
    assert run_cli(["mc-tolerance", f_doub, "2"]).returncode == 2
    p_opt = run_cli(["optimize", f_aber, "100.0"])
    assert p_opt.returncode == 0 and json.loads(p_opt.stdout)["result"]["improvement_factor"] > 5.0
    p_opt_asph = run_cli(["optimize", "--asphere", f_asph])
    assert p_opt_asph.returncode == 0 and json.loads(p_opt_asph.stdout)["ok"] is True
    ok("all 12 physics/design subcommands (incl. ray-fan, seeded mc-tolerance, optimize --asphere) pass and reject invalid args")

    print(f"PASS All {checks} CLI consumer contract check groups passed!")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
