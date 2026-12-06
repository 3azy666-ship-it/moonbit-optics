# MoonBit Optics (`3azy666-ship-it/optics`)

**Pure MoonBit sequential 3D optical ray-tracing, Seidel aberration, Noll Zernike wavefront, 2D FFT diffraction MTF, Fresnel transmission, Damped Least Squares lens optimization, and manufacturing tolerance engine with independent physical conservation certificates.**

- **Toolchain**: `moonc >= 1.0.0-rc1` (verified on `moonc v1.0.0-rc1+3c0520448`, `moon 0.1.20261126`)
- **Backends**: JavaScript (`js`), WebAssembly GC (`wasm-gc`), and Native (`native`) — zero C FFI, zero third-party runtime dependencies (`moonbitlang/core` only)
- **License**: Apache-2.0 ([LICENSE](LICENSE)) · Clean-room attributions in [SOURCES.md](SOURCES.md)

---

## Core Capabilities

1. **Zemax `.zmx` Prescription I/O & Validation** (`zmx_parser.mbt`, `zmx_writer.mbt`, `validate.mbt`): Parses standard OpticStudio sequential prescriptions (`UNIT MM|CM|IN|METER` with full dimensional scaling of curvatures, thicknesses, apertures, decenters, object/image heights, and even-asphere `A4..A10` as `scale^-(3,5,7,9)` to canonical mm; `ENPD`, `FNUM`/`WFNO`, `FLOA` float-by-stop-size, `OBNA`, `APTP`; `WAVM` with zero-weight slot filtering, `PWAV`; `FTYP 0|1|2`, `XFLN`/`YFLN`; `SURF`, `TYPE STANDARD|EVENASPH`, `CURV`, `RADI`, `DISZ`, `GLAS` including catalog/model/`___BLANK`/`nd,vd` fallback, `DIAM`/`SDIA`/`CLAP` including auto `DIAM 0`, `CONI`, `PARM 2..5`, `STOP`, `DECE`, `TILT`, plus UTF-8 BOM and native OpticStudio UTF-16 LE/BE BOM in CLI). Explicitly rejects unsupported `UNIT`, `MODE NSC`, `AFOC 1`, `TELE 1`, `MNUM > 1`, `FTYP >= 3`, annular/non-circular obscurations, and non-zero unsupported `PARM` terms with 1-based line/keyword diagnostics; lossless `to_zmx()` round-trip serialization.
2. **25-Material Published Sellmeier Catalog** (`glass.mbt`): Schott optical glasses (`N-BK7`, `N-K5`, `N-SK2`, `N-SK16`, `N-LAK9`, `N-LAF2`, `N-BAF10`, `N-BAK4`, `N-FK51A`, `N-F2`, `N-SF2`, `N-SF5`, `N-SF6`, `N-SF11`, `N-SF57`, `N-LASF9`) and UV/VIS/IR materials (`FUSED-SILICA`, `CAF2`, `SAPPHIRE`, `MGF2`, `ZNSE`, `GERMANIUM`, `SILICON`, `PMMA`, `WATER`), plus analytical `dn/dlambda`, group index, Abbe number `Vd`, and partial dispersion `Pg,F`.
3. **Paraxial ABCD, Seidel Aberrations, Gaussian Laser Beams & 3D Skew Ray Tracing** (`paraxial.mbt`, `gaussian.mbt`, `raytrace.mbt`):
   - Unimodular reduced-coordinate ABCD (`det = 1`) across refractive and mirror trains, exact ENP/EXP imaging, finite/infinite conjugates, Lagrange invariant tracking, and analytical paraxial/best-focus solvers (`solve_paraxial_focus`, `solve_best_focus`).
   - Paraxial Gaussian laser beam ABCD complex `q`-parameter propagation (`propagate_gaussian_beam`) with surface beam radii, wavefront curvature, cumulative Gouy phase, clear-aperture clipping ratios, `M^2` scaling, and symplectic Beam Parameter Product conservation check.
   - Singularity-free Welford 3rd-order Seidel sums (`S1..S5`, `CL`, `CT`) including conic `k` and even-asphere `A4` contributions.
   - Precomputed `TraceContext` batch engine with allocation-free 2D Newton physical-stop ray aiming, cancellation-free Citardauq conic intersection with vertex-branch discrimination `1 - (1 + k) c z >= 0`, safeguarded Newton even-asphere intersection (`< 1e-14 mm`), 3D vector Snell/TIR/reflection, and surface decenter/tilt transforms.
4. **Image Quality, Wavefront, Polychromatic MTF & Multilayer Fresnel Coatings** (`analysis.mbt`, `advanced_analysis.mbt`):
   - Multi-field polychromatic hexapolar spot diagrams with Airy disk comparison and analytical best-focus shift; tangential/sagittal transverse ray fans.
   - Longitudinal Spherical & Chromatic Aberration (LSA), finite-ray Tangential/Sagittal astigmatic field curvature and distortion curves.
   - Exact s/p Fresnel reflectance, single-layer quarter-wave `MgF2`, and Abeles 2x2 lossless dielectric multilayer transfer-matrix stacks (`CoatingModel::MultiLayer`, analytical 2-layer zero-reflectance `v_coat_2layer`, 3-layer Q-H-Q `broadband_ar_3layer` with automatic glass-to-air layer reversal), plus full-field Relative Illumination (`cos^4` + vignetting + Fresnel loss).
   - Rationalized exit-pupil reference-sphere OPD, 15-term orthonormal Noll Zernike fitting via Householder QR, 2x zero-padded pure MoonBit 2D Radix-2 FFT PSF/MTF, **Polychromatic Diffraction MTF** (`compute_polychromatic_mtf` with exact lateral-color linear phase factors), Encircled Energy (`EE50`/`EE80`/`EE90`), and single-trace analytical Through-Focus MTF Depth of Focus (DOF).
5. **DLS Optimizer, Manufacturing Tolerancing & Conservation Audit** (`optimizer.mbt`, `tolerance.mbt`, `audit.mbt`):
   - Column-equilibrated Levenberg-Marquardt DLS optimizer (backed by PA=LU iterative residual refinement) over `Curvature`, `Thickness`, `Conic`, and `AsphereA4/A6/A8/A10` with target EFL and positive-thickness guards.
   - Commercial/precision OAT sensitivity ranking + RSS/worst-case budgets + deterministic SplitMix64 Box-Muller Monte Carlo as-built yield simulation.
   - Independent 6-law `OpticsAuditCertificate` (prescription validity, 3D Snell residual, Helmholtz time-reversal reciprocity, Lagrange invariant drift, small-aperture finite-vs-paraxial EFL convergence, 2D FFT Parseval energy conservation) and `compare_snapshots()` CI regression diff.
6. **Zero-Dependency SVG & Offline HTML Engineering Reports** (`svg.mbt`, `report_html.mbt`): True-scale 2D optical cross-section SVG, multi-field Spot Diagram SVG, Diffraction MTF SVG, dual-panel LSA + Field Curvature SVG, Tangential/Sagittal Ray Fan SVG (`render_ray_fan_svg`), and standalone single-file HTML engineering reports.

---

## Installation & Quick Start

```bash
moon add 3azy666-ship-it/optics
```

Or build and verify locally from source:

```bash
moon fmt --check
moon info --target wasm-gc
moon check --target all --deny-warn
moon test --target js --deny-warn
moon test --target wasm-gc --deny-warn
moon test --target native --deny-warn
```

### Runnable MoonBit Examples (`cmd/*`)

```bash
# Run all 7 optical benchmarks with full 6-law physical conservation certificates
moon run cmd/main --target wasm-gc

# Run Levenberg-Marquardt DLS automatic optimization demo (>100x RMS spot reduction)
moon run cmd/optimize_demo --target js

# Export Cooke Triplet 2D optical layout SVG and full offline HTML report
moon run cmd/render_layout --target wasm-gc > cooke_layout.svg
moon run cmd/render_report --target wasm-gc > cooke_report.html
```

### Node.js CLI (`tools/optics.cjs`)

```bash
moon build --target js --release --deny-warn

node tools/optics.cjs --help
node tools/optics.cjs analyze examples/cooke_triplet.zmx
node tools/optics.cjs analyze --stdin - < examples/finite_relay.zmx
node tools/optics.cjs lsa examples/fraunhofer_doublet.zmx
node tools/optics.cjs field-curves examples/cooke_triplet.zmx
node tools/optics.cjs encircled-energy examples/aspheric_singlet.zmx 0
node tools/optics.cjs poly-mtf examples/cooke_triplet.zmx 0
node tools/optics.cjs gaussian examples/fraunhofer_doublet.zmx 2.0 0.0 1.0
node tools/optics.cjs transmission examples/cooke_triplet.zmx --bbar
node tools/optics.cjs through-focus examples/aspheric_singlet.zmx 50 0.04
node tools/optics.cjs tolerance examples/fraunhofer_doublet.zmx --precision
node tools/optics.cjs mc-tolerance examples/fraunhofer_doublet.zmx --precision 40
node tools/optics.cjs optimize examples/aberrated_doublet.zmx 100.0
node tools/optics.cjs diff examples/fraunhofer_doublet.zmx examples/aberrated_doublet.zmx
node tools/optics.cjs layout examples/cooke_triplet.zmx cooke_layout.svg
node tools/optics.cjs spot examples/fraunhofer_doublet.zmx doublet_spot.svg
node tools/optics.cjs report examples/ritchey_chretien.zmx rc_report.html
```

CLI contract: JSON outputs carry `"schema": "moonbit.optics.v1"`. Inputs are decoded as strict UTF-8 (optional UTF-8 BOM) or native OpticStudio UTF-16 LE/BE with BOM; malformed bytes exit `2`. Exit codes: `0` = certified / passed, `2` = usage / I/O / UTF-8 / parse / validation error, `3` = failed conservation audit or CI regression diff.

### Library API Snippet

```moonbit
let sys = @optics.load_benchmark("finite_relay").unwrap()
let snap = sys.analyze().unwrap()
assert_true(snap.audit.certified)
let ee = sys.compute_encircled_energy(0).unwrap()
let mc = sys.run_monte_carlo_tolerance(@optics.ToleranceSpec::precision(), trials=40, seed=42UL).unwrap()
```

---

## Independent Verification & Benchmark Results

Verified offline by [verification/verify_oracle.py](verification/verify_oracle.py) (independent clean-room Python + NumPy Sellmeier, ABCD, Seidel, 3D conic/asphere ray-tracing, and complex ABCD Gaussian beam oracle + 3-backend parity + 15-subcommand Node CLI tests) and [tools/ci_package_check.py](tools/ci_package_check.py) (Mooncakes archive audit):

```bash
moon build --target js --release --deny-warn
moon build --target wasm-gc --release --deny-warn
moon build --target native --release --deny-warn
python3 tools/ci_package_check.py
python3 verification/verify_oracle.py
```

Measured results on `moonc v1.0.0-rc1+3c0520448`:

| Benchmark (`examples/*.zmx`) | Type / Conjugate | EFL (mm) | F/# | Mean RMS Spot | On-Axis Strehl | Certified |
| :--- | :--- | ---: | ---: | ---: | ---: | :---: |
| `fraunhofer_doublet` | 100mm achromat (`N-BK7`+`N-F2`, inf) | 100.000 | f/5.00 | 24.30 um | 0.2148 | Yes |
| `cooke_triplet` | 3-element anastigmat (20 deg HFOV, inf) | 50.023 | f/4.00 | 27.74 um | 0.3878 | Yes |
| `double_gauss` | 6-element f/2 objective (14 deg HFOV, inf) | 50.172 | f/2.01 | 24.90 um | 0.1038 | Yes |
| `ritchey_chretien` | 2-mirror hyperbolic aplanat (`S1=S2=0`, inf) | 1000.000 | f/8.00 | 7.85 um | 1.0000 | Yes |
| `aspheric_singlet` | Even-asphere `A4/A6/A8` HeNe collimator | 25.000 | f/2.00 | 1.89 um | 0.9992 | Yes |
| `aberrated_doublet` | Starting doublet for DLS optimization demo | 121.512 | f/4.86 | 1885.49 um | 0.0797 | Yes |
| `finite_relay` | 1:1 symmetric relay (`m=-1.0`, `S2=S5=CT=0`) | 54.274 | f/6.78 | 15.36 um | 0.8294 | Yes |

- **3-Backend Cross-Parity (JS vs Wasm-GC vs Native)**: max absolute difference `2.22e-16` (1 ULP)
- **Independent Python + NumPy Oracle (all 7 benchmarks)**: max paraxial error `3.41e-13`, max Seidel error `6.25e-17`, max 3D ray-trace error `1.14e-13`, max complex ABCD Gaussian beam error `7.71e-14`, `UNIT CM` + UTF-16 LE OpticStudio CLI EFL diff `0.000e+00 mm`
- **Unit & Domain Test Suite**: **62/62** passed across JS, Wasm-GC, and Native (`--deny-warn`)

---

## Project Structure

| Path | Responsibility |
| :--- | :--- |
| `types.mbt` | Core optical AST, surface/glass/coating models, analysis/Gaussian/optimization/tolerance/audit types |
| `linear.mbt` | PA=LU scaled partial-pivoting solver with iterative residual refinement, Householder QR, 1D/2D Radix-2 FFT |
| `glass.mbt` | 25-material Sellmeier dispersion catalog, aliases, `dn/dlambda`, group index, Abbe `Vd`, `Pg,F` |
| `zmx_parser.mbt` / `zmx_writer.mbt` / `validate.mbt` | Zemax `.zmx` parser, lossless round-trip writer, and physical validator |
| `paraxial.mbt` / `gaussian.mbt` / `raytrace.mbt` | Unimodular ABCD, Welford Seidel, Gaussian `q`-parameter propagation, `TraceContext` & 3D skew ray tracer |
| `analysis.mbt` / `advanced_analysis.mbt` | Spot, ray fan, OPD/Zernike, mono & poly 2D FFT MTF, LSA, field curves, Abeles multilayer Fresnel, EE, through-focus MTF |
| `optimizer.mbt` / `tolerance.mbt` / `audit.mbt` | Column-equilibrated DLS optimizer (`A4..A10`), OAT RSS + seeded Monte Carlo tolerancing, 6-law audit & diff |
| `benchmarks.mbt` / `examples/*.zmx` | 7 built-in public-domain optical prescriptions |
| `svg.mbt` / `report_html.mbt` | Zero-dependency layout/spot/MTF/aberration/ray-fan SVG charts and offline HTML engineering report |
| `cmd/*` | 5 runnable MoonBit executables (`main`, `optimize_demo`, `render_layout`, `render_report`, `audit_suite`) |
| `js/` / `tools/optics.cjs` / `tools/ci_package_check.py` | CommonJS exports, 15-subcommand Node CLI (`--bbar`, `--stdin`, UTF-8/BOM), archive hygiene checker |
| `*_test.mbt` / `verification/verify_oracle.py` | 62 multi-backend tests (incl. `UNIT CM/IN/METER` & OpticStudio compat) and Python+NumPy oracle |

## Explicit Boundaries

Not supported in this release: non-sequential stray-light / scattering, absorbing/metallic complex-index thin-film stacks or full Jones/Mueller polarization tracing, physical-optics beam propagation (POP), gradient-index (GRIN) media, diffractive optical elements (DOE), freeform XY-polynomial surfaces, or thermal `dn/dT` athermalization.
