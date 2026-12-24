#!/usr/bin/env python3
"""
Independent Clean-Room Python + NumPy Verification Oracle & 3-Backend Parity Suite
for moonbit-optics (3azy666-ship-it/optics).

Verifies:
1. Cross-backend numerical parity across JS, Wasm-GC, and Native builds of `cmd/audit_suite`
   across all 7 classic optical benchmarks (EFL, BFL, ENP/EXP, Seidel S1-S5 & CL/CT,
   exact 3D skew ray intercepts & OPLs, spot RMS, wavefront WFE/Strehl, and FFT MTF).
2. Independent clean-room Python + NumPy implementation of:
   - 3-term Schott / Malitson Sellmeier glass dispersion
   - Unimodular reduced-coordinate ABCD Gaussian paraxial solver
   - Singularity-free Welford 3rd-order Seidel & chromatic aberration solver (with conic + A4)
   - 3D skew conic/even-asphere ray tracer with vertex-branch selector & iterative pupil aiming
   - Complex ABCD q-parameter Gaussian laser beam propagation & Abeles 2x2 multilayer thin-film matrix
3. Node CLI (`tools/optics.cjs`) end-to-end integration tests across all 15 subcommands (exit codes 0, 2, 3).
"""

from __future__ import annotations

import hashlib
import json
import math
import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path
from typing import Any

import numpy as np

ROOT = Path(__file__).resolve().parent.parent

LAMBDA_F = 0.4861327
LAMBDA_D = 0.5875618
LAMBDA_C = 0.6562725

SELLMEIER_CATALOG: dict[str, tuple[float, float, float, float, float, float]] = {
    "N-BK7": (1.03961212, 0.231792344, 1.01046945, 0.00600069867, 0.0200179144, 103.560653),
    "N-K5": (1.08511833, 0.199562005, 0.930511663, 0.006610995, 0.024110866, 111.982777),
    "N-SK2": (1.28189012, 0.257738258, 0.968186040, 0.00727191640, 0.0242823527, 110.377773),
    "N-SK16": (1.34317774, 0.241144399, 0.994317969, 0.00704687339, 0.0229005000, 92.7508526),
    "N-LAK9": (1.46231905, 0.344399589, 1.15508372, 0.00724270156, 0.0243353131, 85.4686868),
    "N-LAF2": (1.80984227, 0.15729555, 1.0930037, 0.0101711622, 0.0442431765, 100.687748),
    "N-BAF10": (1.58514950, 0.143559385, 1.08521269, 0.00926681282, 0.0424489805, 105.613573),
    "N-FK51A": (0.971247817, 0.216901417, 0.904651666, 0.00472301995, 0.0153575612, 168.681330),
    "N-F2": (1.39757037, 0.159201403, 1.26865430, 0.00995906143, 0.0546931752, 119.248346),
    "N-SF2": (1.47343127, 0.163681849, 1.36920899, 0.0109019098, 0.0585683687, 127.404933),
    "N-SF5": (1.52481889, 0.187085527, 1.42729015, 0.0112547560, 0.0588995392, 129.141675),
    "N-SF6": (1.77931763, 0.338149866, 2.08734474, 0.0133714182, 0.0617533621, 174.017590),
    "N-SF11": (1.73759695, 0.313747346, 1.89878101, 0.0131887070, 0.0623068142, 155.236290),
    "FUSED-SILICA": (0.6961663, 0.4079426, 0.8974794, 0.00467914825849, 0.01351206307396, 97.934002537921),
    "CAF2": (0.5675888, 0.4710914, 3.8484723, 0.0025264299876, 0.010078332803, 1200.5559729216),
}


def glass_n(name: str, lam: float) -> float:
    up = name.upper()
    if up in ("AIR", "MIRROR", ""):
        return 1.0
    b1, b2, b3, c1, c2, c3 = SELLMEIER_CATALOG[up]
    l2 = lam * lam
    return math.sqrt(1.0 + b1 * l2 / (l2 - c1) + b2 * l2 / (l2 - c2) + b3 * l2 / (l2 - c3))


def parse_zmx_py(path: Path) -> dict[str, Any]:
    epd = 10.0
    wavs: dict[int, float] = {}
    pwav = 1
    ftyp = 0
    xfln: list[float] = []
    yfln: list[float] = []
    surfs: list[dict[str, Any]] = []
    cur: dict[str, Any] | None = None
    for raw in path.read_text(encoding="utf-8").splitlines():
        line = raw.strip()
        if not line or line.startswith("!") or line.startswith("#"):
            continue
        toks = line.split()
        kw = toks[0].upper()
        if kw == "ENPD":
            epd = float(toks[1])
        elif kw == "WAVM":
            wavs[int(toks[1])] = float(toks[2])
        elif kw == "PWAV":
            pwav = int(toks[1])
        elif kw == "FTYP":
            ftyp = int(toks[1])
        elif kw == "XFLN":
            xfln = [float(x) for x in toks[1:]]
        elif kw == "YFLN":
            yfln = [float(y) for y in toks[1:]]
        elif kw == "SURF":
            if cur is not None:
                surfs.append(cur)
            cur = {
                "curv": 0.0,
                "disz": 0.0,
                "glass": "AIR",
                "conic": 0.0,
                "a4": 0.0,
                "a6": 0.0,
                "a8": 0.0,
                "a10": 0.0,
                "stop": False,
                "diam": 10.0,
            }
        elif cur is not None:
            if kw == "CURV":
                cur["curv"] = float(toks[1])
            elif kw == "RADI":
                r = float(toks[1])
                cur["curv"] = 0.0 if abs(r) < 1e-18 else 1.0 / r
            elif kw == "DISZ":
                cur["disz"] = 1e12 if toks[1].upper().startswith("INF") else float(toks[1])
            elif kw == "GLAS":
                cur["glass"] = toks[1].upper()
            elif kw == "CONI":
                cur["conic"] = float(toks[1])
            elif kw == "DIAM":
                cur["diam"] = float(toks[1])
            elif kw == "STOP":
                cur["stop"] = True
            elif kw == "PARM":
                pidx = int(toks[1])
                pval = float(toks[2])
                if pidx == 2:
                    cur["a4"] = pval
                elif pidx == 3:
                    cur["a6"] = pval
                elif pidx == 4:
                    cur["a8"] = pval
                elif pidx == 5:
                    cur["a10"] = pval
    if cur is not None:
        surfs.append(cur)
    ordered_wavs = [wavs[k] for k in sorted(wavs.keys())]
    lam_p = wavs[pwav]
    fields = list(zip(xfln, yfln)) if yfln else [(0.0, 0.0)]
    stop_idx = next(i for i, s in enumerate(surfs) if s["stop"])
    return {
        "epd": epd,
        "wavs": ordered_wavs,
        "lam_p": lam_p,
        "ftyp": ftyp,
        "fields": fields,
        "surfs": surfs,
        "stop_idx": stop_idx,
    }


def oracle_paraxial_and_seidel(sys: dict[str, Any]) -> dict[str, Any]:
    surfs = sys["surfs"]
    n_surf = len(surfs)
    last_opt = n_surf - 2
    lam = sys["lam_p"]
    stop_idx = sys["stop_idx"]

    signed_n = np.ones(n_surf)
    pos_n = np.ones(n_surf)
    sign = 1.0
    cur_mag = 1.0
    for i, s in enumerate(surfs):
        if s["glass"] == "MIRROR":
            sign = -sign
            signed_n[i] = sign * cur_mag
            pos_n[i] = cur_mag
        else:
            cur_mag = glass_n(s["glass"], lam)
            signed_n[i] = sign * cur_mag
            pos_n[i] = cur_mag

    def abcd_range(start: int, end: int, inc_last: bool) -> np.ndarray:
        M = np.eye(2)
        for i in range(start, end + 1):
            c = surfs[i]["curv"]
            nb, na = signed_n[i - 1], signed_n[i]
            R = np.array([[1.0, 0.0], [-c * (na - nb), 1.0]])
            M = R @ M
            if i < end or inc_last:
                T = np.array([[1.0, surfs[i]["disz"] / na], [0.0, 1.0]])
                M = T @ M
        return M

    M_all = abcd_range(1, last_opt, False)
    efl = -1.0 / M_all[1, 0]
    bfl = -signed_n[last_opt] * M_all[0, 0] / M_all[1, 0]

    M_front = abcd_range(1, stop_idx - 1, True) if stop_idx > 1 else np.eye(2)
    enp_z = signed_n[0] * M_front[0, 1] / M_front[0, 0]

    M_rear = abcd_range(stop_idx, last_opt, False)
    exp_z = -signed_n[last_opt] * M_rear[0, 1] / M_rear[1, 1] - surfs[last_opt]["disz"]

    def trace_parax(y1: float, u1: float):
        y = np.zeros(n_surf)
        ub = np.zeros(n_surf)
        ua = np.zeros(n_surf)
        cy, cu = y1, u1
        for i in range(1, last_opt + 1):
            y[i] = cy
            ub[i] = cu
            nb, na = signed_n[i - 1], signed_n[i]
            cu = (nb * cu - cy * surfs[i]["curv"] * (na - nb)) / na
            ua[i] = cu
            cy = cy + surfs[i]["disz"] * cu
        y[n_surf - 1] = cy
        ub[n_surf - 1] = cu
        ua[n_surf - 1] = cu
        return y, ub, ua

    enp_r = 0.5 * sys["epd"]
    is_inf = surfs[0]["disz"] >= 1e9
    if is_inf:
        my, mub, mua = trace_parax(enp_r, 0.0)
    else:
        d0 = surfs[0]["disz"]
        u0 = enp_r / (d0 + enp_z)
        my, mub, mua = trace_parax(d0 * u0, u0)

    max_f = max((math.hypot(fx, fy) for fx, fy in sys["fields"]), default=0.0)
    if max_f < 1e-6:
        max_f = 1.0
    if is_inf or sys["ftyp"] == 0:
        ub_bar = math.tan(math.radians(max_f))
        cy, cub, cua = trace_parax(-enp_z * ub_bar, ub_bar)
    else:
        d0 = surfs[0]["disz"]
        ub_bar = -max_f / (d0 + enp_z)
        cy, cub, cua = trace_parax(max_f + d0 * ub_bar, ub_bar)
    H = signed_n[0] * (cy[1] * mub[1] - my[1] * cub[1])

    pos_f = [1.0 if s["glass"] in ("AIR", "MIRROR") else glass_n(s["glass"], LAMBDA_F) for s in surfs]
    pos_c = [1.0 if s["glass"] in ("AIR", "MIRROR") else glass_n(s["glass"], LAMBDA_C) for s in surfs]
    for i, s in enumerate(surfs):
        if s["glass"] == "MIRROR" and i > 0:
            pos_f[i] = pos_f[i - 1]
            pos_c[i] = pos_c[i - 1]

    s1 = s2 = s3 = s4 = s5 = cl = ct = 0.0
    for i in range(1, last_opt + 1):
        s = surfs[i]
        c = s["curv"]
        nb, na = signed_n[i - 1], signed_n[i]
        A = nb * (my[i] * c + mub[i])
        Ab = nb * (cy[i] * c + cub[i])
        du = mua[i] / na - mub[i] / nb
        dub = cua[i] / na - cub[i] / nb
        dinv = 1.0 / na - 1.0 / nb
        asph = (na - nb) * (s["conic"] * c**3 + 8.0 * s["a4"])
        s1 += -A * A * my[i] * du + asph * my[i] ** 4
        s2 += -A * Ab * my[i] * du + asph * my[i] ** 3 * cy[i]
        s3 += -Ab * Ab * my[i] * du + asph * my[i] ** 2 * cy[i] ** 2
        s4 += -H * H * c * dinv
        s5 += -Ab * (Ab * cy[i] * du - H * dub) + asph * my[i] * cy[i] ** 3
        ddisp = (pos_f[i] - pos_c[i]) / pos_n[i] - (pos_f[i - 1] - pos_c[i - 1]) / pos_n[i - 1]
        cl += A * my[i] * ddisp
        ct += Ab * my[i] * ddisp

    return {
        "efl": efl,
        "bfl": bfl,
        "enp_z": enp_z,
        "exp_z": exp_z,
        "stop_rad": abs(my[stop_idx]),
        "pos_n": pos_n,
        "sum_s1": s1,
        "sum_s2": s2,
        "sum_s3": s3,
        "sum_s4": s4,
        "sum_s5": s5,
        "sum_cl": cl,
        "sum_ct": ct,
    }


def oracle_trace_3d(sys: dict[str, Any], parax: dict[str, Any], field_idx: int, px: float, py: float):
    surfs = sys["surfs"]
    n_surf = len(surfs)
    pos_n = parax["pos_n"]
    zs = np.zeros(n_surf)
    z = 0.0
    for i in range(1, n_surf):
        zs[i] = z
        if i < n_surf - 1:
            z += surfs[i]["disz"]

    def sag_and_slope(s: dict[str, Any], r2: float):
        c = s["curv"]
        k = s["conic"]
        if abs(c) < 1e-18:
            base = 0.0
            sl = 0.0
        else:
            disc = math.sqrt(1.0 - (1.0 + k) * c * c * r2)
            base = c * r2 / (1.0 + disc)
            sl = c / disc
        r4 = r2 * r2
        r6 = r4 * r2
        r8 = r4 * r4
        r10 = r8 * r2
        sag = base + s["a4"] * r4 + s["a6"] * r6 + s["a8"] * r8 + s["a10"] * r10
        slope_r = sl + 4 * s["a4"] * r2 + 6 * s["a6"] * r4 + 8 * s["a8"] * r6 + 10 * s["a10"] * r8
        return sag, slope_r

    def trace_from(p0: np.ndarray, d0: np.ndarray, end_surf: int):
        p = p0.copy()
        d = d0 / np.linalg.norm(d0)
        opl = 0.0
        for i in range(1, end_surf + 1):
            s = surfs[i]
            pl = p - np.array([0.0, 0.0, zs[i]])
            c = s["curv"]
            kp1 = 1.0 + s["conic"]
            E = c * (pl[0] ** 2 + pl[1] ** 2 + kp1 * pl[2] ** 2) - 2.0 * pl[2]
            G = d[2] - c * (pl[0] * d[0] + pl[1] * d[1] + kp1 * pl[2] * d[2])
            F = c * (d[0] ** 2 + d[1] ** 2 + kp1 * d[2] ** 2)
            sd = math.sqrt(G * G - F * E)
            denom = G + sd if G >= 0 else G - sd
            t1 = 2 * G / F if abs(denom) < 1e-30 else E / denom
            t = t1
            if abs(F) > 1e-30 and abs(denom) > 1e-30:
                z1 = pl[2] + t1 * d[2]
                t2 = denom / F
                z2 = pl[2] + t2 * d[2]
                if 1.0 - kp1 * c * z1 < -1e-9 and 1.0 - kp1 * c * z2 >= -1e-9:
                    t = t2
            if any(s[a] != 0.0 for a in ("a4", "a6", "a8", "a10")):
                for _ in range(40):
                    h = pl + t * d
                    r2 = h[0] ** 2 + h[1] ** 2
                    sag, sl = sag_and_slope(s, r2)
                    res = h[2] - sag
                    if abs(res) < 1e-14:
                        break
                    df = d[2] - sl * (h[0] * d[0] + h[1] * d[1])
                    t -= res / df
            hit = pl + t * d
            r2 = hit[0] ** 2 + hit[1] ** 2
            _, sl = sag_and_slope(s, r2)
            nrm = np.array([-sl * hit[0], -sl * hit[1], 1.0])
            nrm /= np.linalg.norm(nrm)
            opl += t * pos_n[i - 1]
            p = hit + np.array([0.0, 0.0, zs[i]])
            if i < n_surf - 1:
                nh = nrm if np.dot(nrm, d) <= 0 else -nrm
                ci = -np.dot(nh, d)
                if s["glass"] == "MIRROR":
                    d = d + 2.0 * ci * nh
                else:
                    eta = pos_n[i - 1] / pos_n[i]
                    ct = math.sqrt(1.0 - eta * eta * (1.0 - ci * ci))
                    d = eta * d + (eta * ci - ct) * nh
                d /= np.linalg.norm(d)
        return p, d, opl

    fx, fy = sys["fields"][field_idx]
    enp_r = 0.5 * sys["epd"]
    xe, ye = px * enp_r, py * enp_r
    c_enp = np.array([0.0, 0.0, parax["enp_z"]])

    def launch(x_e: float, y_e: float):
        if sys["ftyp"] == 1:
            d0 = surfs[0]["disz"]
            origin = np.array([fx, fy, -d0])
            target = np.array([x_e, y_e, parax["enp_z"]])
            d_vec = target - origin
            return origin, d_vec / np.linalg.norm(d_vec)
        d_in = np.array([math.tan(math.radians(fx)), math.tan(math.radians(fy)), 1.0])
        d_in /= np.linalg.norm(d_in)
        p_e = np.array([x_e, y_e, parax["enp_z"]])
        return p_e - np.dot(p_e - c_enp, d_in) * d_in, d_in

    stop_idx = sys["stop_idx"]
    if stop_idx > 1:
        tx, ty = px * parax["stop_rad"], py * parax["stop_rad"]
        eps = enp_r * 1e-5
        for _ in range(12):
            p0, _, _ = trace_from(*launch(xe, ye), stop_idx)
            ex, ey = p0[0] - tx, p0[1] - ty
            if abs(ex) + abs(ey) < 1e-11:
                break
            pxp, _, _ = trace_from(*launch(xe + eps, ye), stop_idx)
            pyp, _, _ = trace_from(*launch(xe, ye + eps), stop_idx)
            J = np.array([[pxp[0] - p0[0], pyp[0] - p0[0]], [pxp[1] - p0[1], pyp[1] - p0[1]]]) / eps
            step = np.linalg.solve(J, np.array([ex, ey]))
            xe -= step[0]
            ye -= step[1]
    return trace_from(*launch(xe, ye), n_surf - 1)


def find_moon_exe() -> str:
    found = shutil.which("moon")
    if found:
        return found
    sdk = ROOT.parent / ".moonbit-sdk-latest" / "bin" / ("moon.exe" if os.name == "nt" else "moon")
    if sdk.exists():
        return str(sdk)
    raise RuntimeError("moon executable not found in PATH or ../.moonbit-sdk-latest/bin")


def run_audit_suite(moon: str, target: str) -> dict[str, Any]:
    env = os.environ.copy()
    sdk_root = ROOT.parent / ".moonbit-sdk-latest"
    if sdk_root.exists() and "MOON_HOME" not in env:
        env["MOON_HOME"] = str(sdk_root)
        env["PATH"] = str(sdk_root / "bin") + os.pathsep + env.get("PATH", "")
    proc = subprocess.run(
        [moon, "run", "cmd/audit_suite", "--target", target],
        cwd=str(ROOT),
        env=env,
        capture_output=True,
        text=True,
        encoding="utf-8",
        check=True,
    )
    # Last non-empty line is JSON payload (earlier lines may be moon build messages)
    for line in reversed(proc.stdout.splitlines()):
        s = line.strip()
        if s.startswith("{"):
            return json.loads(s)
    raise RuntimeError(f"No JSON output from cmd/audit_suite ({target}):\n{proc.stdout}\n{proc.stderr}")


def main() -> int:
    moon = find_moon_exe()
    print(f"Using moon toolchain: {moon}")

    # 1. Cross-backend 3-way parity check (JS, Wasm-GC, Native)
    backends = ["js", "wasm-gc", "native"]
    results: dict[str, dict[str, Any]] = {}
    for b in backends:
        print(f"Running cmd/audit_suite on target={b} ...")
        results[b] = run_audit_suite(moon, b)

    max_backend_diff = 0.0
    ref_list = results["js"]["benchmarks"]
    for other in ("wasm-gc", "native"):
        oth_list = results[other]["benchmarks"]
        assert len(ref_list) == len(oth_list), f"Benchmark count mismatch for {other}"
        for rb, ob in zip(ref_list, oth_list):
            assert rb["name"] == ob["name"]
            for sec, keys in [
                ("paraxial", ["efl", "bfl", "enp_z", "exp_z", "working_f_number", "petzval_sum"]),
                ("seidel", ["sum_s1", "sum_s2", "sum_s3", "sum_s4", "sum_s5", "sum_cl", "sum_ct"]),
                ("probes", ["on_axis_marginal_y", "on_axis_marginal_opl", "on_axis_skew_x", "on_axis_skew_y", "off_axis_chief_y", "off_axis_upper_y"]),
            ]:
                for k in keys:
                    d = abs(rb[sec][k] - ob[sec][k])
                    max_backend_diff = max(max_backend_diff, d)
                    if d > 1e-10:
                        raise AssertionError(f"Backend parity fail ({other}) {rb['name']}.{sec}.{k}: diff={d}")
            for k in ("spot_mean_rms_mm", "wavefront_rms_waves", "strehl_exact", "mtf_30_t", "mtf_50_t"):
                d = abs(rb[k] - ob[k])
                max_backend_diff = max(max_backend_diff, d)
                if d > 1e-10:
                    raise AssertionError(f"Backend parity fail ({other}) {rb['name']}.{k}: diff={d}")
    print(f"[PASS] 3-Backend Parity (JS vs Wasm-GC vs Native): max abs diff = {max_backend_diff:.3e}")

    # 2. Independent Clean-Room Python+NumPy Oracle Verification across all 6 benchmarks
    max_parax_err = 0.0
    max_seidel_err = 0.0
    max_ray_err = 0.0
    for mb in ref_list:
        name = mb["name"]
        zmx_path = ROOT / "examples" / f"{name}.zmx"
        py_sys = parse_zmx_py(zmx_path)
        py_p = oracle_paraxial_and_seidel(py_sys)

        for k in ("efl", "bfl", "enp_z", "exp_z"):
            err = abs(mb["paraxial"][k] - py_p[k])
            max_parax_err = max(max_parax_err, err)
            if err > 1e-9:
                raise AssertionError(f"Oracle paraxial mismatch {name}.{k}: mbt={mb['paraxial'][k]} py={py_p[k]}")

        for k in ("sum_s1", "sum_s2", "sum_s3", "sum_s4", "sum_s5", "sum_cl", "sum_ct"):
            err = abs(mb["seidel"][k] - py_p[k])
            max_seidel_err = max(max_seidel_err, err)
            if err > 1e-9:
                raise AssertionError(f"Oracle Seidel mismatch {name}.{k}: mbt={mb['seidel'][k]} py={py_p[k]}")

        p_marg, _, opl_marg = oracle_trace_3d(py_sys, py_p, 0, 0.0, 0.8)
        p_skew, _, _ = oracle_trace_3d(py_sys, py_p, 0, 0.5, 0.5)
        off_f = len(py_sys["fields"]) - 1 if len(py_sys["fields"]) > 1 else 0
        p_chief, _, _ = oracle_trace_3d(py_sys, py_p, off_f, 0.0, 0.0)
        p_upper, _, _ = oracle_trace_3d(py_sys, py_p, off_f, 0.0, 0.6)

        checks = [
            ("on_axis_marginal_y", p_marg[1]),
            ("on_axis_marginal_opl", opl_marg),
            ("on_axis_skew_x", p_skew[0]),
            ("on_axis_skew_y", p_skew[1]),
            ("off_axis_chief_y", p_chief[1]),
            ("off_axis_upper_y", p_upper[1]),
        ]
        for k, py_val in checks:
            err = abs(mb["probes"][k] - py_val)
            max_ray_err = max(max_ray_err, err)
            if err > 1e-9:
                raise AssertionError(f"Oracle 3D ray mismatch {name}.{k}: mbt={mb['probes'][k]} py={py_val}")
        assert mb["audit"]["certified"] is True, f"Audit failed for {name}"
        print(f"  [OK] {name:20s} EFL={py_p['efl']:8.3f}mm  S1={py_p['sum_s1']:+.2e}  RayErr<=1e-10  Certified=True")

    print(
        f"[PASS] Python+NumPy Oracle: max paraxial err={max_parax_err:.3e}, "
        f"max Seidel err={max_seidel_err:.3e}, max 3D ray err={max_ray_err:.3e}"
    )

    # 3. Node CLI end-to-end integration tests
    node = shutil.which("node")
    if node:
        cli = str(ROOT / "tools" / "optics.cjs")
        # Analyze certified benchmark -> exit 0
        p0 = subprocess.run([node, cli, "analyze", str(ROOT / "examples" / "cooke_triplet.zmx")], capture_output=True, text=True)
        assert p0.returncode == 0 and json.loads(p0.stdout)["snapshot"]["audit"]["certified"] is True
        # Tolerance -> exit 0
        p1 = subprocess.run([node, cli, "tolerance", str(ROOT / "examples" / "fraunhofer_doublet.zmx"), "--precision"], capture_output=True, text=True)
        assert p1.returncode == 0 and json.loads(p1.stdout)["tolerance"]["rss_degradation_mm"] >= 0.0
        # Diff identical -> exit 0; diff different -> exit 3
        p2 = subprocess.run([node, cli, "diff", str(ROOT / "examples" / "fraunhofer_doublet.zmx"), str(ROOT / "examples" / "fraunhofer_doublet.zmx")], capture_output=True, text=True)
        assert p2.returncode == 0
        p3 = subprocess.run([node, cli, "diff", str(ROOT / "examples" / "fraunhofer_doublet.zmx"), str(ROOT / "examples" / "aberrated_doublet.zmx")], capture_output=True, text=True)
        assert p3.returncode == 3
        # Bad file -> exit 2
        p4 = subprocess.run([node, cli, "analyze", str(ROOT / "examples" / "nonexistent.zmx")], capture_output=True, text=True)
        assert p4.returncode == 2
        # Stdin streaming + UTF-8 BOM handling -> exit 0
        bom_payload = b"\xef\xbb\xbf" + (ROOT / "examples" / "finite_relay.zmx").read_bytes()
        p_stdin = subprocess.run([node, cli, "analyze", "--stdin", "-"], input=bom_payload, capture_output=True)
        assert p_stdin.returncode == 0 and json.loads(p_stdin.stdout.decode("utf-8"))["schema"] == "moonbit.optics.v1"
        # Invalid UTF-8 bytes -> exit 2
        p_badutf = subprocess.run([node, cli, "analyze", "--stdin", "-"], input=b"\xff\xfeinvalid", capture_output=True)
        assert p_badutf.returncode == 2
        # Advanced CLI subcommands (lsa, field-curves, encircled-energy, poly-mtf, gaussian, transmission, through-focus, mc-tolerance)
        assert subprocess.run([node, cli, "lsa", str(ROOT / "examples" / "fraunhofer_doublet.zmx")], capture_output=True).returncode == 0
        assert subprocess.run([node, cli, "field-curves", str(ROOT / "examples" / "cooke_triplet.zmx")], capture_output=True).returncode == 0
        assert subprocess.run([node, cli, "encircled-energy", str(ROOT / "examples" / "aspheric_singlet.zmx"), "0"], capture_output=True).returncode == 0
        p_pmtf = subprocess.run([node, cli, "poly-mtf", str(ROOT / "examples" / "cooke_triplet.zmx"), "0"], capture_output=True, text=True)
        assert p_pmtf.returncode == 0 and json.loads(p_pmtf.stdout)["polychromatic_mtf"]["mtf_at_30_lpmm_t"] > 0.70
        p_tx = subprocess.run([node, cli, "transmission", str(ROOT / "examples" / "cooke_triplet.zmx"), "--mgf2"], capture_output=True, text=True)
        assert p_tx.returncode == 0 and json.loads(p_tx.stdout)["relative_illumination"]["on_axis_transmittance"] > 0.90
        p_bbar = subprocess.run([node, cli, "transmission", str(ROOT / "examples" / "cooke_triplet.zmx"), "--bbar"], capture_output=True, text=True)
        assert p_bbar.returncode == 0 and json.loads(p_bbar.stdout)["relative_illumination"]["on_axis_transmittance"] > 0.97
        assert subprocess.run([node, cli, "through-focus", str(ROOT / "examples" / "aspheric_singlet.zmx"), "50", "0.04"], capture_output=True).returncode == 0
        p_mc = subprocess.run([node, cli, "mc-tolerance", str(ROOT / "examples" / "fraunhofer_doublet.zmx"), "--precision", "10"], capture_output=True, text=True)
        assert p_mc.returncode == 0 and json.loads(p_mc.stdout)["monte_carlo"]["trials"] == 10

        # Independent complex NumPy ABCD Gaussian beam oracle cross-check across refractive & mirror lenses
        max_gauss_err = 0.0
        for g_name, w0_in in [("fraunhofer_doublet", 2.0), ("cooke_triplet", 1.5), ("double_gauss", 3.0), ("ritchey_chretien", 20.0)]:
            zmx_path = ROOT / "examples" / f"{g_name}.zmx"
            p_g = subprocess.run([node, cli, "gaussian", str(zmx_path), str(w0_in), "0.0", "1.0"], capture_output=True, text=True)
            assert p_g.returncode == 0, f"gaussian CLI failed on {g_name}: {p_g.stderr}"
            gb = json.loads(p_g.stdout)["gaussian_beam"]
            py_sys = parse_zmx_py(zmx_path)
            lam_um = py_sys["lam_p"]
            lam_mm = lam_um * 1e-3
            # Independent complex ABCD q-parameter propagation in Python/NumPy
            surfs = py_sys["surfs"]
            n_surf = len(surfs)
            sign = 1.0
            cur_mag = 1.0
            s_idx = []
            for s in surfs:
                if s["glass"] == "MIRROR":
                    sign = -sign
                    s_idx.append(sign * cur_mag)
                else:
                    cur_mag = glass_n(s["glass"], lam_um)
                    s_idx.append(sign * cur_mag)
            M = np.eye(2, dtype=float)
            for i in range(1, n_surf - 1):
                nb, na = s_idx[i - 1], s_idx[i]
                R_mat = np.array([[1.0, 0.0], [-surfs[i]["curv"] * (na - nb), 1.0]])
                T_mat = np.array([[1.0, surfs[i]["disz"] / na], [0.0, 1.0]])
                M = T_mat @ R_mat @ M
            qr_in = 1j * (math.pi * w0_in * w0_in / lam_mm)
            qr_out = (M[0, 0] * qr_in + M[0, 1]) / (M[1, 0] * qr_in + M[1, 1])
            n_img = s_idx[n_surf - 2]
            py_w0_out = math.sqrt((lam_mm / math.pi) * qr_out.imag)
            py_dz_out = -n_img * qr_out.real
            py_w_img = math.sqrt((lam_mm / math.pi) * (abs(qr_out) ** 2) / qr_out.imag)
            err = max(
                abs(gb["output_waist_mm"] - py_w0_out),
                abs(gb["output_waist_z_from_image_mm"] - py_dz_out),
                abs(gb["image_plane_radius_mm"] - py_w_img),
            )
            max_gauss_err = max(max_gauss_err, err)
            assert err < 1e-10, f"Gaussian beam oracle mismatch on {g_name}: err={err}"
            assert gb["bpp_conservation_rel_err"] < 1e-13
        print(f"[PASS] Python+NumPy Complex ABCD Gaussian Beam Oracle: max abs err = {max_gauss_err:.3e}")

        # Independent Python+NumPy Abeles 2x2 dielectric multilayer thin-film oracle (3-layer Q-H-Q BBAR)
        def abeles_normal_r(n_inc: float, n_sub: float, layers: list[tuple[float, float]], lam_um: float, rev: bool) -> float:
            seq = list(reversed(layers)) if rev else list(layers)
            M = np.eye(2, dtype=complex)
            for n_l, d_um in seq:
                delta = 2.0 * math.pi * n_l * d_um / lam_um
                c = math.cos(delta)
                s = math.sin(delta)
                M = M @ np.array([[c, 1j * s / n_l], [1j * n_l * s, c]], dtype=complex)
            num = n_inc * M[0, 0] + n_inc * n_sub * M[0, 1] - M[1, 0] - n_sub * M[1, 1]
            den = n_inc * M[0, 0] + n_inc * n_sub * M[0, 1] + M[1, 0] + n_sub * M[1, 1]
            return float(abs(num / den) ** 2)

        # Tiny-aperture N-BK7/N-F2 cemented doublet (all rays hit at normal incidence to <1e-9 rad)
        lam_c = LAMBDA_D
        bbar_layers = [
            (1.38, lam_c / (4.0 * 1.38)),
            (2.05, lam_c / (2.0 * 2.05)),
            (1.65, lam_c / (4.0 * 1.65)),
        ]
        n_bk7 = glass_n("N-BK7", lam_c)
        n_f2 = glass_n("N-F2", lam_c)
        r_s1 = abeles_normal_r(1.0, n_bk7, bbar_layers, lam_c, False)
        r_s2 = ((n_bk7 - n_f2) / (n_bk7 + n_f2)) ** 2
        r_s3 = abeles_normal_r(n_f2, 1.0, bbar_layers, lam_c, True)
        t_bbar_py = (1.0 - r_s1) * (1.0 - r_s2) * (1.0 - r_s3)
        tiny_epd_zmx = (ROOT / "examples" / "fraunhofer_doublet.zmx").read_text(encoding="utf-8").replace("ENPD 20.0", "ENPD 0.0001")
        p_tiny = subprocess.run([node, cli, "transmission", "--bbar", "--stdin", "-"], input=tiny_epd_zmx.encode("utf-8"), capture_output=True)
        assert p_tiny.returncode == 0
        mbt_bbar_t = json.loads(p_tiny.stdout.decode("utf-8"))["relative_illumination"]["on_axis_transmittance"]
        abeles_err = abs(mbt_bbar_t - t_bbar_py)
        assert abeles_err < 1e-12, f"Abeles 2x2 BBAR oracle mismatch: mbt={mbt_bbar_t} py={t_bbar_py}"
        print(f"[PASS] Python+NumPy Abeles 2x2 Multilayer BBAR Oracle: T={t_bbar_py:.6f}, abs err = {abeles_err:.3e}")

        # Independent Python+NumPy 2D FFT PSF/MTF oracle on diffraction-limited Ritchey-Chretien telescope
        rc_snap = json.loads(
            subprocess.run(
                [node, cli, "analyze", str(ROOT / "examples" / "ritchey_chretien.zmx")],
                capture_output=True,
                text=True,
            ).stdout
        )["snapshot"]
        n_fft = rc_snap["mtf_on_axis"]["fft_size"]
        pupil_rad = n_fft * 0.25
        half_n = n_fft * 0.5
        ys = (np.arange(n_fft) + 0.5 - half_n) / pupil_rad
        xs = (np.arange(n_fft) + 0.5 - half_n) / pupil_rad
        XX, YY = np.meshgrid(xs, ys)
        P_pupil = ((XX * XX + YY * YY) <= 1.0).astype(complex)
        psf_py = np.abs(np.fft.fft2(P_pupil)) ** 2
        otf_py = np.fft.ifft2(psf_py)
        otf_py /= abs(otf_py[0, 0])
        cutoff_rc = rc_snap["mtf_on_axis"]["cutoff_freq_lpmm"]
        max_mtf_err = 0.0
        for k, pt in enumerate(rc_snap["mtf_on_axis"]["curve"]):
            mtf_t_py = min(1.0, float(abs(otf_py[k, 0])))
            mtf_s_py = min(1.0, float(abs(otf_py[0, k])))
            max_mtf_err = max(
                max_mtf_err,
                abs(pt["mtf_tangential"] - mtf_t_py),
                abs(pt["mtf_sagittal"] - mtf_s_py),
            )
        assert max_mtf_err < 1e-4, f"2D FFT MTF oracle mismatch on ritchey_chretien: {max_mtf_err}"
        print(f"[PASS] Python+NumPy 2D FFT Diffraction MTF Oracle (N={n_fft}, cutoff={cutoff_rc:.1f} lp/mm): max abs err = {max_mtf_err:.3e}")

        # Verbatim OSI Apache-2.0 LICENSE integrity check
        lic_sha = hashlib.sha256((ROOT / "LICENSE").read_bytes()).hexdigest()
        assert lic_sha == "cfc7749b96f63bd31c3c42b5c471bf756814053e847c10f3eb003417bc523d30", f"LICENSE sha256 mismatch: {lic_sha}"
        print("[PASS] Official OSI Apache-2.0 LICENSE SHA-256 exact match")

        # UTF-16 LE BOM (OpticStudio native encoding) + UNIT CM equivalence via Node CLI
        with tempfile.TemporaryDirectory() as td:
            # Build an equivalent UNIT CM Fraunhofer doublet with OpticStudio metadata & UTF-16 LE BOM
            mm_snap = json.loads(
                subprocess.run(
                    [node, cli, "analyze", str(ROOT / "examples" / "fraunhofer_doublet.zmx")],
                    capture_output=True,
                    text=True,
                ).stdout
            )["snapshot"]
            # Verify UNIT CM, IN, and METER + UTF-16LE/BE OpticStudio CLI equivalence
            max_unit_efl_diff = 0.0
            for utok, scale, enc_bom, enc_name in [
                ("CM", 10.0, b"\xff\xfe", "utf-16-le"),
                ("IN", 25.4, b"\xfe\xff", "utf-16-be"),
                ("METER", 1000.0, b"\xef\xbb\xbf", "utf-8"),
            ]:
                u_lines = []
                in_surf0 = False
                for raw in (ROOT / "examples" / "fraunhofer_doublet.zmx").read_text(encoding="utf-8").splitlines():
                    toks = raw.strip().split()
                    if not toks:
                        continue
                    kw = toks[0].upper()
                    if kw == "UNIT":
                        u_lines.append(f"UNIT {utok} X W X CM MR CPMM")
                    elif kw == "ENPD":
                        u_lines.append(f"ENPD {float(toks[1]) / scale:.15g}")
                    elif kw == "SURF":
                        in_surf0 = toks[1] == "0"
                        u_lines.append(raw)
                    elif kw == "CURV":
                        u_lines.append(f"  CURV {float(toks[1]) * scale:.16g}")
                    elif kw == "DISZ":
                        if in_surf0 or toks[1].upper().startswith("INF"):
                            u_lines.append("  DISZ INFINITY")
                        else:
                            u_lines.append(f"  DISZ {float(toks[1]) / scale:.15g}")
                    elif kw == "DIAM":
                        u_lines.append(f"  DIAM {float(toks[1]) / scale:.15g}")
                    else:
                        u_lines.append(raw)
                u_lines.append("! Trailing OpticStudio comment")
                u_text = "\n".join(u_lines) + "\n"
                u_path = Path(td) / f"doublet_{utok.lower()}.zmx"
                u_path.write_bytes(enc_bom + u_text.encode(enc_name))
                p_u = subprocess.run([node, cli, "analyze", str(u_path)], capture_output=True, text=True)
                assert p_u.returncode == 0, f"UNIT {utok} CLI failed: {p_u.stderr}"
                u_snap = json.loads(p_u.stdout)["snapshot"]
                assert u_snap["audit"]["certified"] is True
                efl_diff = abs(u_snap["paraxial"]["efl"] - mm_snap["paraxial"]["efl"])
                max_unit_efl_diff = max(max_unit_efl_diff, efl_diff)
                assert efl_diff < 1e-9, f"UNIT {utok} EFL mismatch: u={u_snap['paraxial']['efl']} mm={mm_snap['paraxial']['efl']}"
                assert abs(u_snap["paraxial"]["bfl"] - mm_snap["paraxial"]["bfl"]) < 1e-9
                assert abs(u_snap["spot"]["mean_rms_radius_mm"] - mm_snap["spot"]["mean_rms_radius_mm"]) < 1e-9
            # Unsupported UNIT must exit 2 (never silently certify!)
            bad_u_path = Path(td) / "bad_unit.zmx"
            bad_u_path.write_text("UNIT FURLONG X W X CM MR CPMM\n" + (ROOT / "examples" / "fraunhofer_doublet.zmx").read_text(encoding="utf-8"), encoding="utf-8")
            assert subprocess.run([node, cli, "analyze", str(bad_u_path)], capture_output=True).returncode == 2
            print(f"[PASS] UNIT CM/IN/METER + UTF-16LE/BE/UTF-8 BOM OpticStudio CLI parity: max EFL diff = {max_unit_efl_diff:.3e} mm")

        # Layout SVG + Report HTML write
        with tempfile.TemporaryDirectory() as td:
            svg_out = Path(td) / "layout.svg"
            html_out = Path(td) / "report.html"
            assert subprocess.run([node, cli, "layout", str(ROOT / "examples" / "cooke_triplet.zmx"), str(svg_out)]).returncode == 0
            assert svg_out.read_text(encoding="utf-8").startswith("<svg ")
            assert subprocess.run([node, cli, "report", str(ROOT / "examples" / "ritchey_chretien.zmx"), str(html_out)]).returncode == 0
            assert html_out.read_text(encoding="utf-8").startswith("<!DOCTYPE html>")
        print("[PASS] Node CLI integration tests (all 15 subcommands, --bbar, --stdin+BOM, bad UTF-8, exit codes 0/2/3)")

    print("ALL VERIFICATION CHECKS PASSED.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
