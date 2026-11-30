# MoonBit Optics (`lenscraft/optics`)

A clean-room, zero-dependency sequential **3D optical ray-tracing, Seidel aberration, Zernike wavefront, 2D FFT diffraction MTF, Damped Least Squares (Levenberg-Marquardt) lens optimization, and manufacturing tolerance engine** written in pure **MoonBit** (`moonc >= 1.0.0-rc1`).

Compiles identically across **JavaScript**, **Wasm-GC**, and **Native** targets with zero C FFI and zero third-party runtime dependencies (only `moonbitlang/core`).

## Why MoonBit Optics?

Across the 4,130+ packages on `mooncakes.io`, optical physics and lens design remain a complete ecosystem gap. `moonbit-optics` brings industrial optical engineering workflows—parsing real Zemax `.zmx` prescriptions, evaluating Schott/Malitson Sellmeier glass dispersion, tracing exact 3D skew rays through spherical/conic/even-aspheric/reflective trains, decomposing wavefronts into orthonormal Noll Zernike polynomials, computing diffraction MTF via pure MoonBit 2D Radix-2 FFT, optimizing lenses via column-equilibrated Levenberg-Marquardt DLS, running ISO-style RSS tolerance budgets, and rendering zero-dependency SVG/HTML engineering reports—directly to MoonBit, WebAssembly, Node.js, and native binaries.

## Core Capabilities

- **Zemax `.zmx` Prescription I/O & Validation**: Parses standard sequential Zemax keywords (`ENPD`, `FNUM`, `WAVM`, `PWAV`, `FTYP`, `XFLN`, `YFLN`, `SURF`, `TYPE STANDARD|EVENASPH`, `CURV`, `RADI`, `DISZ`, `GLAS`, `DIAM`, `CONI`, `PARM 2..5`, `STOP`, `COMM`, plus `DECE`/`TILT` perturbation directives) with 1-based line-number and keyword diagnostics, strict physical validation, and lossless `LensSystem::to_zmx()` round-trip serialization.
- **18-Glass Published Sellmeier Dispersion Catalog**: Built-in Schott AG, Malitson, and Tatian 3-term Sellmeier coefficients (`N-BK7`, `N-K5`, `N-SK2`, `N-SK16`, `N-LAK9`, `N-LAF2`, `N-BAF10`, `N-FK51A`, `N-F2`, `N-SF2`, `N-SF5`, `N-SF6`, `N-SF11`, `FUSED-SILICA`, `CAF2`, `ZNSE`, `PMMA`, `WATER`), plus custom `Sellmeier(...)` and `ModelGlass(nd, Vd)` media, analytical `dn/dlambda`, group index $n_g$, Abbe number $V_d$, and partial dispersion $P_{g,F}$.
- **Paraxial Gaussian Optics & Exact Seidel 3rd-Order Aberrations**: Unimodular reduced-coordinate ABCD transfer matrices ($\det = 1$ across arbitrary refractive and reflective mirror trains), Entrance/Exit pupil imaging, EFL/BFL/FFL/F/#, Petzval sum, Lagrange invariant conservation, and singularity-free Welford Seidel sums ($S_I \dots S_V$, $C_L$, $C_T$) including conic ($k$) and 4th-order aspheric ($A_4$) surface terms.
- **Exact 3D Skew Ray Tracing & Iterative Pupil Aiming**:
  - Cancellation-free Citardauq conic intersection augmented with exact vertex-branch discrimination $1 - (1 + k) c z \ge 0$ (eliminating phantom second-sheet interception on hyperbolic Cassegrain/Ritchey-Chrétien mirrors and steep spherical caps).
  - Safeguarded Newton-Raphson solver for even polynomial aspheres ($A_4, A_6, A_8, A_{10}$) converging to $|z - \text{sag}(r)| < 10^{-14}\,\text{mm}$.
  - 3D vector Snell refraction with exact Total Internal Reflection (TIR) detection, mirror reflection, surface tilts/decenters, vignetting checks, and 2D Newton iterative pupil ray aiming onto the real physical aperture stop.
- **Spot Diagrams, Ray Fans, Zernike Wavefront & 2D FFT Diffraction MTF**:
  - Multi-field polychromatic hexapolar spot diagrams with Airy disk comparison, distortion %, and closed-form analytical best-focus shift.
  - Tangential and sagittal transverse ray aberration fans.
  - Cancellation-free rationalized exit-pupil reference sphere OPD, 15-term orthonormal Noll Zernike decomposition ($Z_1 \dots Z_{15}$) via Householder QR least squares, Maréchal and exact Strehl ratios.
  - Pure MoonBit 2× zero-padded 2D Radix-2 Cooley-Tukey FFT computing PSF and Tangential/Sagittal MTF against the analytical circular-aperture diffraction limit.
- **Damped Least Squares (Levenberg-Marquardt) Optimizer & Manufacturing Tolerancing**:
  - Multi-variable optimization over `Curvature`, `Thickness`, `Conic`, `AsphereA4`, `AsphereA6`, and `AsphereA8` with **Jacobian column equilibration** (preventing condition-number squaring across variables spanning 10+ orders of magnitude), target EFL constraints, axial color weighting, and positive-thickness guards.
  - Commercial and precision ISO-style tolerance sensitivity analysis ($\Delta R\%$, $\Delta t$, $\Delta n$, decenter, tilt with optional back-focus compensator) producing ranked top-offender budgets, RSS as-built estimates, and worst-case bounds.
- **Independent Physical Conservation Audit Certificate & CI Regression Diff**:
  - Every `LensSystem::audit_system()` verifies 6 physical laws: prescription validity, 3D vector Snell/reflection law residual ($< 10^{-12}$), Helmholtz time-reversal ray reciprocity ($< 10^{-8}\,\text{mm}$), paraxial Lagrange invariant drift ($< 10^{-12}$), small-aperture finite-vs-paraxial EFL convergence ($< 10^{-6}$), and 2D FFT Parseval energy conservation ($< 10^{-11}$).
  - `compare_snapshots()` enables automated optical CI regression gating.
- **Zero-Dependency SVG & Offline HTML Reports**: True-scale 2D optical cross-section SVG (curved lens polygons, mirrors, stop ticks, multi-field ray fans), multi-field Spot Diagram SVG with Airy circles, Diffraction MTF SVG, and complete single-file offline HTML Optical Engineering Reports.

## Built-In Classic Optical Benchmarks

All 6 prescriptions live in `examples/*.zmx` and are embedded via `@optics.load_benchmark(name)`:

| Benchmark | Prescription | EFL (mm) | F/# | Key Verification Property |
| :--- | :--- | ---: | ---: | :--- |
| `fraunhofer_doublet` | 100 mm f/5 `N-BK7` + `N-F2` | 100.000 | f/5.0 | Exact zero axial color ($C_L \approx 0$) & zero $S_I$ |
| `cooke_triplet` | 50 mm f/4 `N-SK16`/`N-F2`/`N-SK16` (20° HFOV) | 50.023 | f/4.0 | Wide-angle internal-stop pupil ray aiming |
| `double_gauss` | 50 mm f/2 6-element Biotar/Mandler (14° HFOV) | 50.172 | f/2.0 | Fast 11-surface multi-field polychromatic lens |
| `ritchey_chretien` | 1000 mm f/8 2-mirror hyperbolic telescope | 1000.000 | f/8.0 | Exact aplanat ($|S_I|, |S_{II}| < 10^{-11}$), Strehl `0.99999` |
| `aspheric_singlet` | 25 mm f/2 `FUSED-SILICA` HeNe collimator | 25.000 | f/2.0 | Even-asphere $A_4/A_6/A_8$, Strehl `0.9992`, MTF@30 `0.952` |
| `aberrated_doublet` | 100 mm f/4 unoptimized starting doublet | 121.512 | f/4.9 | DLS optimizer reduces RMS spot by **>100×** to 100 mm EFL |

## Requirements & Installation

- **MoonBit toolchain**: `moonc >= 1.0.0-rc1` (verified with `moonc v1.0.0-rc1+3c0520448`).
- **Node.js** (optional, for `tools/optics.cjs` CLI & JS backend) and **Python 3 + NumPy** (optional, for offline oracle verification).

To add as a MoonBit dependency (once published to mooncakes.io):

```bash
moon add lenscraft/optics
```

Or clone and build locally:

```bash
moon check --target all --deny-warn
moon test --target js --deny-warn
moon test --target wasm-gc --deny-warn
moon test --target native --deny-warn
```

## Quick Start

### 1. MoonBit Library API

```moonbit
let sys = @optics.load_benchmark("cooke_triplet").unwrap()
let snap = sys.analyze().unwrap()
println("EFL = " + snap.paraxial.efl.to_string() + " mm")
println("Mean RMS spot = " + (snap.spot.mean_rms_radius_mm * 1000.0).to_string() + " um")
println("Certified = " + snap.audit.certified.to_string())

// Export zero-dependency SVG optical cross-section and offline HTML report
let layout_svg = @optics.render_layout_svg(sys)
let report_html = @optics.render_report_html(sys).unwrap()
```

### 2. Built-In Runnable Examples (`cmd/*`)

```bash
# Run all 6 classic benchmarks with full physical conservation audit certificates
moon run cmd/main --target js
moon run cmd/main --target wasm-gc
moon run cmd/main --target native

# Run Levenberg-Marquardt DLS automatic optimization demo (>100x RMS spot reduction)
moon run cmd/optimize_demo --target js

# Export 2D Cooke Triplet optical layout SVG and full offline HTML report
moon run cmd/render_layout --target wasm-gc > cooke_layout.svg
moon run cmd/render_report --target wasm-gc > cooke_report.html
```

### 3. Node.js CLI (`tools/optics.cjs`)

```bash
moon build --target js --release --deny-warn

node tools/optics.cjs analyze examples/cooke_triplet.zmx
node tools/optics.cjs tolerance examples/fraunhofer_doublet.zmx --precision
node tools/optics.cjs optimize examples/aberrated_doublet.zmx 100.0
node tools/optics.cjs diff examples/fraunhofer_doublet.zmx examples/aberrated_doublet.zmx
node tools/optics.cjs layout examples/cooke_triplet.zmx cooke_layout.svg
node tools/optics.cjs spot examples/fraunhofer_doublet.zmx doublet_spot.svg
node tools/optics.cjs report examples/ritchey_chretien.zmx rc_report.html
```

Exit codes: `0` = certified / passed, `2` = CLI usage / I/O / Zemax parse or validation error, `3` = failed physical conservation audit or CI regression diff.

## Verification & Reproducibility

Every commit is verified by `.github/workflows/ci.yml` covering:

```bash
moon fmt --check
moon info --target wasm-gc
moon check --target all --deny-warn
moon test --target js --deny-warn
moon test --target wasm-gc --deny-warn
moon test --target native --deny-warn
moon build --target js --release --deny-warn
moon build --target wasm-gc --release --deny-warn
moon build --target native --release --deny-warn
moon package --list
python3 verification/verify_oracle.py
```

`verification/verify_oracle.py` independently re-implements Sellmeier dispersion, ABCD paraxial optics, Welford Seidel aberrations, and 3D conic/even-asphere ray tracing with pupil aiming in clean-room Python + NumPy, cross-checking all 6 benchmarks against MoonBit's JS, Wasm-GC, and Native backends plus end-to-end Node CLI checks.

## Explicit Scope & Non-Goals

To keep engineering boundaries clear and auditable, `moonbit-optics` focuses on sequential geometric, aberration, and scalar-diffraction imaging optics and intentionally does **not** implement:
- Non-sequential stray-light / Monte Carlo scattering or polarization Jones/Mueller thin-film coating stacks
- Physical-optics beam propagation (Fresnel/angular-spectrum POP through intermediate caustics)
- Gradient-index (GRIN) media, diffractive optical elements (DOE/kinoforms), or freeform XY-polynomial/biconic NURBS surfaces
- Thermal opto-mechanical $dn/dT$ athermalization or full Monte Carlo multi-parameter statistical tolerancing (currently provides deterministic OAT sensitivity + RSS/worst-case budgets)

## License

Licensed under the **Apache-2.0** License. See [LICENSE](LICENSE) and [SOURCES.md](SOURCES.md) for published optical glass references and public-domain benchmark attributions.
