# MoonBit Optics (`3azy666-ship-it/optics`)

**Pure MoonBit sequential 3D optical ray-tracing, Seidel aberration, Noll Zernike wavefront, 2D FFT diffraction MTF, Abeles multilayer coating, Gaussian laser beam, Damped Least Squares lens optimization, and manufacturing tolerance engine with independent physical conservation certificates.**

- **Toolchain**: **`moonc >= 1.0.0-rc3`** (enforced by [`tools/check-moonc-version.py`](tools/check-moonc-version.py); verified locally & in GitHub Actions CI on **`moonc v1.0.0-rc3+59b6157b9 (2026-12-22)`** / `moon 0.1.20261218`)
- **Distribution**: Published live on [mooncakes.io (`3azy666-ship-it/optics@0.3.3`)](https://mooncakes.io/docs/3azy666-ship-it/optics) · Install: `moon add 3azy666-ship-it/optics@0.3.3`
- **Backends**: JavaScript (`js`), WebAssembly GC (`wasm-gc`), and Native (`native`) — zero C FFI, zero third-party runtime dependencies (`moonbitlang/core` only), verified in both **debug** and **`--release`** modes
- **Validation & Proof**: Full accuracy, multi-unit, performance, and package audit tables in [`VALIDATION.md`](VALIDATION.md); executable doc-tests in [`README.mbt.md`](README.mbt.md)
- **License**: Verbatim OSI Apache-2.0 ([`LICENSE`](LICENSE)) · Provenance & clean-room attributions in [`NOTICE`](NOTICE) and [`SOURCES.md`](SOURCES.md)

---

## Feature Matrix

| Subsystem | Key Public API / CLI | Verified Accuracy / Status |
| :--- | :--- | :--- |
| **Zemax `.zmx` I/O & Validation** | `LensSystem::from_zmx`, `from_zmx_bytes` (UTF-8 / UTF-16 LE & BE BOM), `to_zmx`, `validate` | `UNIT MM/CM/IN/METER` parity `0.000e+00 mm`; fail-closed diagnostics |
| **25-Material Sellmeier Catalog** | `catalog_glasses`, `lookup_glass`, MIL 6-digit codes, UV/VIS/MWIR/LWIR | 16 SCHOTT + 9 UV/IR/polymer/water materials with `dn/dλ`, `Vd`, `Pg,F` |
| **Paraxial ABCD & Gaussian Beam** | `paraxial_analysis`, `solve_paraxial_focus`, `propagate_gaussian_beam` | ABCD oracle err `3.411e-13 mm`; Gaussian `q` oracle err `7.706e-14 mm` |
| **Seidel & 3D Skew Ray Tracing** | `compute_seidel`, `trace_ray`, `TraceContext` (conic + even asphere `A4..A10`, decenter/tilt) | Seidel oracle err `6.245e-17 mm`; 3D ray oracle err `1.137e-13 mm` |
| **Wavefront, 2D FFT MTF & Coatings** | `compute_wavefront`, `compute_mtf`, `compute_polychromatic_mtf`, `compute_encircled_energy`, `CoatingModel::broadband_ar_3layer` | 2D FFT MTF oracle err `3.583e-06`; Abeles BBAR err `6.661e-16` |
| **DLS Optimization & Tolerancing** | `optimize_dls` (`Curvature`/`Thickness`/`Conic`/`A4..A10`), `run_tolerance_analysis`, `run_monte_carlo_tolerance` | Doublet `112.0x` RMS drop; f/2 singlet → Strehl `0.99998`; deterministic SplitMix64 |
| **Conservation Audit & Reports** | `audit_system` (6 laws), `compare_snapshots`, 5 SVG renderers, HTML dashboard, ASCII `.rpt`, 21-subcommand `tools/optics.cjs` | 3-backend drift `2.220e-16`; 111×3 debug + `--release` tests; 10-mutant package gate |

---

## Core Capabilities

1. **Real-World Zemax `.zmx` Prescription I/O & Physical Validation** (`zmx_parser.mbt`, `zmx_writer.mbt`, `validate.mbt`):
   - Parses real OpticStudio sequential prescriptions across **`UNIT MM | CM | IN | METER`** with exact order-independent dimensional scaling of curvatures (`1/s`), thicknesses/apertures/decenters/heights (`*s`), and even-asphere `A4..A10` (`scale^-(3,5,7,9)`) into canonical millimeters.
   - Supports `ENPD`, `FNUM`/`WFNO`, `FLOA` (Float-by-Stop-Size), `OBNA`, `APTP 0..3`, zero-weight `WAVM` slot filtering + `FTYP` counts, `FTYP 0|1|2`, `DIAM 0` auto-aperture, order-independent `CLAP`/`FLAP` precedence, quoted `GLAS`, 6-digit MIL-G-174 glass codes (`517642`, `620364`), model glass & Ohara/Hoya `nd/vd` fallback, Fortran `D`-exponents, multi-line `NOTE`, commercial OpticStudio boilerplate (`GCRS`, `NSCD`, `COFN`, `MEMA`, `CHZN`, `SLAB`, etc.), and native UTF-8 / UTF-16 LE & BE BOM decoding both in pure MoonBit (`LensSystem::from_zmx_bytes`) and in the Node CLI.
   - Explicitly rejects unsupported `UNIT`, `MODE NSC`, `AFOC 1`, `TELE 1`, `MNUM > 1`, `FTYP >= 3`, non-uniform `APOD`, annular/decentered `CLAP`/`FLAP`, `OBSC`, `SQAP`/`ELAP`/`SPID`, `APDX`/`APDY`, `GRIN`/`STAR`/`DIFF`/`HOLO`, unsupported `TYPE` (`COORDBRK`, etc.), interior `DISZ INFINITY`, out-of-range `PWAV`, negative solid-glass thickness, and opaque wavelengths outside catalog transmission bands with 1-based line/keyword diagnostics; lossless `to_zmx()` round-trip serialization.
2. **25-Material Published Sellmeier Catalog (UV / Visible / IR)** (`glass.mbt`): Schott optical glasses (`N-BK7`, `N-K5`, `N-SK2`, `N-SK16`, `N-LAK9`, `N-LAF2`, `N-BAF10`, `N-BAK4`, `N-FK51A`, `N-F2`, `N-SF2`, `N-SF5`, `N-SF6`, `N-SF11`, `N-SF57`, `N-LASF9`) and UV/IR materials (`FUSED-SILICA`, `CAF2`, `SAPPHIRE`, `MGF2`, `ZNSE`, `GERMANIUM`, `SILICON`, `PMMA`, `WATER`), plus aliases, analytical `dn/dlambda`, group index, Abbe `Vd`, and partial dispersion `Pg,F`.
3. **Paraxial ABCD, Seidel Aberrations, Gaussian Laser Beams & 3D Skew Ray Tracing** (`paraxial.mbt`, `gaussian.mbt`, `raytrace.mbt`):
   - Unimodular reduced-coordinate ABCD (`det = 1`) across refractive and mirror trains, exact ENP/EXP imaging, finite/infinite conjugates, Lagrange invariant tracking, and analytical focus solvers (`solve_paraxial_focus`, `solve_best_focus`).
   - Paraxial Gaussian laser beam ABCD complex `q`-parameter propagation (`propagate_gaussian_beam`) with per-surface beam radius, wavefront curvature, Gouy phase, aperture clipping ratios, `M^2` scaling, and symplectic Beam Parameter Product conservation check.
   - Singularity-free Welford 3rd-order Seidel sums (`S1..S5`, `CL`, `CT`) including conic `k` and even-asphere `A4` contributions across visible, deep-UV, and MWIR/LWIR bands.
   - Precomputed `TraceContext` batch engine with allocation-free 2D Newton physical-stop ray aiming, cancellation-free Citardauq conic intersection with vertex-branch discrimination `1 - (1 + k) c z >= 0`, safeguarded Newton even-asphere intersection (`< 1e-14 mm`), 3D vector Snell/TIR/reflection, and surface decenter/tilt transforms.
4. **Image Quality, Wavefront, Polychromatic MTF & Multilayer Fresnel Coatings** (`analysis.mbt`, `advanced_analysis.mbt`):
   - Multi-field polychromatic hexapolar spot diagrams with Airy disk check and analytical best-focus shift; tangential/sagittal ray fans; LSA; finite-ray T/S astigmatic field curvature and distortion curves.
   - Exact s/p Fresnel reflectance, single-layer quarter-wave `MgF2`, and Abeles 2×2 lossless dielectric multilayer transfer-matrix stacks (`CoatingModel::MultiLayer`, analytical 2-layer zero-reflectance `v_coat_2layer`, 3-layer Q-H-Q `broadband_ar_3layer` with automatic glass-to-air layer reversal), plus full-field Relative Illumination (`cos^4` + vignetting + Fresnel loss).
   - Rationalized exit-pupil reference-sphere OPD, 15-term orthonormal Noll Zernike fitting via Householder QR, 2× zero-padded pure MoonBit 2D Radix-2 FFT PSF/MTF, **Polychromatic Diffraction MTF** (`compute_polychromatic_mtf` with exact lateral-color linear phase factors), Encircled Energy (`EE50`/`EE80`/`EE90`), and single-trace analytical Through-Focus MTF Depth of Focus (DOF).
5. **DLS Optimizer, Manufacturing Tolerancing & Conservation Audit** (`optimizer.mbt`, `tolerance.mbt`, `audit.mbt`):
   - Column-equilibrated Levenberg-Marquardt DLS optimizer (backed by PA=LU iterative residual refinement) over `Curvature`, `Thickness`, `Conic`, and `AsphereA4/A6/A8/A10` with target EFL and positive-thickness guards.
   - Commercial/precision OAT sensitivity ranking + RSS/worst-case budgets + deterministic SplitMix64 Box-Muller Monte Carlo yield simulation.
   - Independent 6-law `OpticsAuditCertificate` (prescription validity, 3D Snell residual, Helmholtz time-reversal reciprocity, Lagrange invariant drift, small-aperture finite-vs-paraxial EFL convergence, 2D FFT Parseval energy conservation, plus all-field ray-trace coverage) and `compare_snapshots()` CI regression diff.
6. **Zero-Dependency SVG, Offline HTML & Plain-Text `.rpt` Engineering Reports** (`svg.mbt`, `report_html.mbt`, `report_text.mbt`): True-scale 2D optical cross-section SVG, multi-field Spot Diagram SVG, Diffraction MTF SVG, dual-panel LSA + Field Curvature SVG, Tangential/Sagittal Ray Fan SVG, standalone single-file HTML engineering reports, and Zemax/CODE V-style ASCII `.rpt` reports.

---

## Installation & Quick Start

```bash
moon add 3azy666-ship-it/optics@0.3.3
```

Build and run all local verification gates from source (`moonc >= 1.0.0-rc3`):

```bash
python3 tools/check-moonc-version.py
moon fmt --check
moon info --target wasm-gc
moon check --target all --deny-warn
moon test --target js --deny-warn
moon test --target wasm-gc --deny-warn
moon test --target native --deny-warn
moon test --target js --release --deny-warn
moon test --target wasm-gc --release --deny-warn
moon test --target native --release --deny-warn
```

### Runnable MoonBit Examples (`cmd/*`)

```bash
# Run all 7 optical benchmarks with full 6-law physical conservation certificates
moon run cmd/main --target wasm-gc

# Run Levenberg-Marquardt DLS automatic optimization demo (>110x RMS spot reduction)
moon run cmd/optimize_demo --target js

# Export Cooke Triplet 2D optical layout SVG and full offline HTML report
moon run cmd/render_layout --target wasm-gc > cooke_layout.svg
moon run cmd/render_report --target wasm-gc > cooke_report.html
```

### Hardened Node.js CLI (`tools/optics.cjs`)

```bash
moon build --target js --release --deny-warn

node tools/optics.cjs --help
node tools/optics.cjs validate examples/fraunhofer_doublet.zmx
node tools/optics.cjs analyze examples/cooke_triplet.zmx
node tools/optics.cjs analyze --stdin - < examples/finite_relay.zmx
node tools/optics.cjs analyze --out analysis.json --exclusive examples/cooke_triplet.zmx
node tools/optics.cjs lsa examples/fraunhofer_doublet.zmx
node tools/optics.cjs field-curves examples/cooke_triplet.zmx
node tools/optics.cjs ray-fan examples/cooke_triplet.zmx 0
node tools/optics.cjs encircled-energy examples/aspheric_singlet.zmx 0
node tools/optics.cjs poly-mtf examples/cooke_triplet.zmx 0
node tools/optics.cjs gaussian examples/fraunhofer_doublet.zmx 2.0 0.0 1.0
node tools/optics.cjs transmission examples/cooke_triplet.zmx --bbar
node tools/optics.cjs through-focus examples/aspheric_singlet.zmx 50 0.04
node tools/optics.cjs tolerance examples/fraunhofer_doublet.zmx --precision
node tools/optics.cjs mc-tolerance examples/fraunhofer_doublet.zmx --precision 40 42 0.05
node tools/optics.cjs optimize examples/aberrated_doublet.zmx 100.0
node tools/optics.cjs optimize --asphere examples/aspheric_singlet.zmx
node tools/optics.cjs diff examples/fraunhofer_doublet.zmx examples/aberrated_doublet.zmx 0.5 0.005 0.05
node tools/optics.cjs layout --exclusive examples/cooke_triplet.zmx cooke_layout.svg
node tools/optics.cjs spot --exclusive examples/fraunhofer_doublet.zmx doublet_spot.svg
node tools/optics.cjs mtf-svg --exclusive examples/ritchey_chretien.zmx 0 rc_mtf.svg
node tools/optics.cjs aberration-svg --exclusive examples/cooke_triplet.zmx cooke_aber.svg
node tools/optics.cjs ray-fan-svg --exclusive examples/cooke_triplet.zmx 0 cooke_fan.svg
node tools/optics.cjs report --exclusive examples/ritchey_chretien.zmx rc_report.html
node tools/optics.cjs rpt --exclusive examples/ritchey_chretien.zmx rc_report.rpt
```

CLI contract: JSON outputs carry `"schema": "moonbit.optics.v1"`. Inputs are decoded strictly as UTF-8 (optional UTF-8 BOM) or native OpticStudio UTF-16 LE/BE with BOM; empty stdin or malformed bytes exit `2`. `--exclusive` publishes files atomically via sibling temp file + `fsync` + hard link (refusing overwrite without clobbering). Exit codes: `0` = certified / passed, `2` = usage / I/O / encoding / collision / parse / validation error, `3` = failed conservation audit or CI regression diff.

### Library API Snippet (Verified by `README.mbt.md`)

```moonbit
let sys = @optics.load_benchmark("finite_relay").unwrap()
let snap = sys.analyze().unwrap()
assert_true(snap.audit.certified)
let rpt = @optics.format_prescription_report_text(sys, snap)
let mc = sys.run_monte_carlo_tolerance(@optics.ToleranceSpec::precision(), trials=40, seed=42UL).unwrap()
```

---

## Independent Verification, Performance & Production Gates

Run the complete local release verification pipeline (identical to [`.github/workflows/ci.yml`](.github/workflows/ci.yml)):

```bash
moon build --target js --release --deny-warn
moon build --target wasm-gc --release --deny-warn
moon build --target native --release --deny-warn
python3 tools/ci-package.py           # Real Mooncakes ZIP + 10 adversarial mutant rejections (incl. offline verification/ exclusion)
python3 tools/ci-consumers.py         # 14 CLI contract check groups (BOM/UTF-16/UNIT CM/--exclusive/CJK/CWD)
python3 tools/ci-public-consumer.py   # Standalone external package consumer across JS, Wasm-GC & Native
python3 tools/bench_perf.py           # 3-backend end-to-end release median timings
python3 verification/verify_oracle.py # Independent Python+NumPy oracle & 3-backend numerical parity
```

Summary of verified results (full tables in [`VALIDATION.md`](VALIDATION.md)):

- **Test Suite**: **111/111** tests passed across JS, Wasm-GC, and Native (`--deny-warn`), including 16 white-box invariants, 29 real-world/adversarial boundary tests (commercial-header OpticStudio ZMX, pure MoonBit `from_zmx_bytes` UTF-16 LE/BE, MIL 6-digit glass codes, LWIR Germanium + IR tolerancing, MWIR Silicon, DUV CaF2, Newtonian, opaque/negative-glass rejections), and 4 executable `README.mbt.md` doc-tests.
- **3-Backend Cross-Parity (`js` vs `wasm-gc` vs `native`)**: max absolute difference `2.220e-16` (1 ULP).
- **Independent Python + NumPy Oracle**: paraxial max err `3.411e-13 mm`, Seidel max err `6.245e-17 mm`, 3D ray max err `1.137e-13 mm`, complex ABCD Gaussian beam max err `7.706e-14 mm`, Abeles 2×2 BBAR max err `6.661e-16`, 2D FFT Diffraction MTF max err `3.583e-06`, `UNIT CM/IN/METER` + UTF-16LE/BE CLI EFL diff `0.000e+00 mm`.
- **3-Backend Release Latency**: single-lens full analysis + 64×64 FFT MTF + 6-law audit in `15.9–74.3 ms` (Native), `45.0–58.8 ms` (Wasm-GC), `83.0–108.7 ms` (JS); all 7 benchmarks combined in `89.89 ms` (Wasm-GC).

---

## Project Structure

| Path | Responsibility |
| :--- | :--- |
| `types.mbt` / `linear.mbt` | Core optical AST, PA=LU with iterative residual refinement, Householder QR, 1D/2D Radix-2 FFT |
| `glass.mbt` | 25-material Sellmeier dispersion catalog (UV/VIS/IR), aliases, `dn/dlambda`, group index, `Vd`, `Pg,F` |
| `zmx_parser.mbt` / `zmx_writer.mbt` / `validate.mbt` | Multi-unit OpticStudio `.zmx` parser, lossless round-trip writer, physical & transmission-band validator |
| `paraxial.mbt` / `gaussian.mbt` / `raytrace.mbt` | Unimodular ABCD, Welford Seidel, Gaussian `q`-parameter propagation, `TraceContext` & 3D skew ray tracer |
| `analysis.mbt` / `advanced_analysis.mbt` | Spot, ray fan, OPD/Zernike, mono & poly 2D FFT MTF, LSA, field curves, Abeles multilayer Fresnel, EE, through-focus MTF |
| `optimizer.mbt` / `tolerance.mbt` / `audit.mbt` | Column-equilibrated DLS optimizer (`A4..A10`), OAT RSS + SplitMix64 Monte Carlo tolerancing, 6-law audit & diff |
| `svg.mbt` / `report_html.mbt` / `report_text.mbt` | Zero-dependency SVG charts, offline HTML dashboard, and Zemax/CODE V-style ASCII `.rpt` engineering report |
| `benchmarks.mbt` / `examples/*.zmx` | 7 built-in public-domain optical prescriptions + standalone `examples/public_consumer/` external package |
| `cmd/*` | 5 runnable MoonBit executables (`main`, `optimize_demo`, `render_layout`, `render_report`, `audit_suite`) |
| `js/` / `tools/*` | CommonJS exports, 21-subcommand hardened Node CLI (`optics.cjs`), `check-moonc-version.py`, `verify-package.py`, `ci-package.py`, `ci-consumers.py`, `ci-public-consumer.py`, `bench_perf.py` |
| `*_test.mbt` / `invariants_wbtest.mbt` / `README.mbt.md` / `verification/verify_oracle.py` | 111 multi-backend tests (incl. executable doc-tests) and independent Python+NumPy oracle |

## Explicit Boundaries

Not supported in this release: non-sequential stray-light / scattering (`MODE NSC`), absorbing/metallic complex-index thin-film stacks or full Jones/Mueller polarization tracing, physical-optics beam propagation (POP), gradient-index (GRIN) media, diffractive optical elements (DOE), freeform XY-polynomial / coordinate-break surfaces, multi-configuration zoom systems (`MNUM > 1`), annular/non-circular obscurations, or thermal `dn/dT` athermalization.
