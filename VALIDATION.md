# Validation & Verification Report (`VALIDATION.md`)

This document records the reproducible verification matrix, numerical accuracy evidence, multi-unit Zemax interoperability proof, release performance benchmarks, package integrity gates, and compatibility boundaries for **`3azy666-ship-it/optics` (`moonbit-optics`) `v0.3.3`**.

---

## 1. Verified Toolchain & Environment

- **MoonBit Compiler**: **`moonc >= 1.0.0-rc3`** (enforced by [`tools/check-moonc-version.py`](tools/check-moonc-version.py); verified both locally and in GitHub Actions `ubuntu-24.04` CI on **`moonc v1.0.0-rc3+59b6157b9 (2026-12-22)`** / `moon 0.1.20261218`).
- **Compilation Backends**: JavaScript (`js`), WebAssembly GC (`wasm-gc`), and Native (`native`) — all checked, tested (both debug and `--release`), and built with `--deny-warn` and zero warnings.
- **Independent Offline Verification Oracle (CI & Local Dev Only — Never Linked or Bundled)**:
  - [`verification/verify_oracle.py`](verification/verify_oracle.py) (`Python 3` + `NumPy`, BSD-3-Clause): clean-room independent implementation of 3-term Sellmeier dispersion, unimodular reduced-coordinate ABCD paraxial solver, Welford Seidel + chromatic aberration sums, 3D skew conic/asphere ray tracing with stop aiming, complex ABCD `q`-parameter Gaussian laser beam propagation, and complex 2×2 Abeles multilayer dielectric thin-film transfer matrix.
- **Runtime Dependencies**: Zero third-party dependencies (`moonbitlang/core` only).

---

## 2. Independent Python + NumPy Oracle & 3-Backend Numerical Parity

[`verification/verify_oracle.py`](verification/verify_oracle.py) executes all 7 classic optical benchmarks across `js`, `wasm-gc`, and `native` builds of `cmd/audit_suite`, checks 3-backend drift, and cross-checks every optical subsystem against independent clean-room Python + NumPy solvers:

```bash
python3 verification/verify_oracle.py
```

| Benchmark (`examples/*.zmx`) | Architecture / Conjugate | EFL (mm) | F/# | Seidel `S1` (mm) | Mean RMS Spot | On-Axis Strehl | Certified |
| --- | --- | ---: | ---: | ---: | ---: | ---: | :---: |
| `fraunhofer_doublet` | 5 surfs / `N-BK7`+`N-F2` achromat (inf) | `100.000` | `f/5.00` | `-4.80e-10` | `24.30 um` | `0.2148` | Yes |
| `cooke_triplet` | 8 surfs / 3-elem anastigmat, 20° HFOV (inf) | `50.023` | `f/4.00` | `+1.74e-02` | `27.74 um` | `0.3878` | Yes |
| `double_gauss` | 13 surfs / 6-elem Biotar f/2, 14° HFOV (inf) | `50.172` | `f/2.01` | `+8.05e-02` | `24.90 um` | `0.1038` | Yes |
| `ritchey_chretien` | 4 surfs / 2 hyperbolic mirrors (`S1=S2=0`, inf) | `1000.000` | `f/8.00` | `+5.80e-14` | `7.85 um` | `1.0000` | Yes |
| `aspheric_singlet` | 4 surfs / Fused Silica `A4/A6/A8` HeNe (inf) | `25.000` | `f/2.00` | `-3.06e-03` | `1.89 um` | `0.9992` | Yes |
| `aberrated_doublet` | 5 surfs / unoptimized DLS start doublet (inf) | `121.512` | `f/4.86` | `-2.18e-02` | `1885.49 um` | `0.0797` | Yes |
| `finite_relay` | 9 surfs / 1:1 symmetric relay (`m=-1.0`, `S2=S5=CT=0`) | `54.274` | `f/6.78` | `-2.83e-10` | `15.36 um` | `0.8294` | Yes |

### Oracle Error & Parity Summary

| Verification Dimension | Scope | Measured Max Error | Gate Threshold | Status |
| --- | --- | :---: | :---: | :---: |
| **3-Backend Parity** (`js` vs `wasm-gc` vs `native`) | Paraxial, Seidel, 3D rays, spot, wavefront, Strehl, MTF (all 7 lenses) | `2.220e-16` (1 ULP) | `<= 1.0e-10` | **PASS** |
| **Paraxial ABCD Oracle** (Python + NumPy) | `EFL`, `BFL`, `ENP_z`, `EXP_z` (all 7 lenses) | `3.411e-13 mm` | `<= 1.0e-09` | **PASS** |
| **Welford Seidel Oracle** (Python + NumPy) | `S1`, `S2`, `S3`, `S4`, `S5`, `CL`, `CT` incl. conic + `A4` (all 7 lenses) | `6.245e-17 mm` | `<= 1.0e-09` | **PASS** |
| **3D Skew Ray & OPL Oracle** (Python + NumPy) | Marginal, skew, off-axis chief & upper rays (all 7 lenses) | `1.137e-13 mm` | `<= 1.0e-09` | **PASS** |
| **Gaussian Laser Beam Oracle** (Complex NumPy ABCD) | Output waist, waist shift, image radius across refractive & 2-mirror lenses | `7.706e-14 mm` | `<= 1.0e-10` | **PASS** |
| **Abeles 2×2 Multilayer BBAR Oracle** (Complex NumPy) | 3-layer Q-H-Q `MgF2/ZrO2/Al2O3` stack (`T = 0.994148`, auto-reversed exit) | `6.661e-16` | `<= 1.0e-12` | **PASS** |
| **2D FFT Diffraction MTF Oracle** (`numpy.fft.fft2`) | `N=64` circular-pupil MTF on Ritchey-Chrétien (`cutoff = 212.7 lp/mm`) | `3.583e-06` | `<= 1.0e-04` | **PASS** |
| **Multi-Unit + Encoding CLI Parity** (`UNIT CM/IN/METER`) | UTF-16 LE BOM (`CM`), UTF-16 BE BOM (`IN`), UTF-8 BOM (`METER`) vs `MM` | `0.000e+00 mm` | `<= 1.0e-09` | **PASS** |
| **Verbatim OSI Apache-2.0 `LICENSE`** | SHA-256 byte integrity | `cfc7749b...523d30` | Exact match | **PASS** |

---

## 3. Multi-Unit & Real-World Zemax OpticStudio Interoperability Matrix

All length-bearing Zemax quantities are scaled order-independently into canonical millimeters (`UNIT MM=1`, `CM=10`, `IN=25.4`, `METER=1000`):

- Linear lengths (`ENPD`, `DISZ`, `DIAM`/`SDIA`, `CLAP`/`FLAP`, `DECE`, `FTYP 1` object heights, `FTYP 2` paraxial image heights): `x * scale`
- Curvatures (`CURV`, `1/RADI`): `c / scale`
- Even-asphere polynomial coefficients (`PARM 2..5` for `A4, A6, A8, A10`): `A_{2m} / scale^(2m-1)` (`scale^-3, scale^-5, scale^-7, scale^-9`)
- Real OpticStudio features supported: pure MoonBit byte decoding (`LensSystem::from_zmx_bytes`) & CLI decoding for UTF-8 BOM and UTF-16 LE/BE BOM, zero-weight `WAVM` slots + `FTYP` field/wave counts, `FLOA` (Float-by-Stop-Size), `OBNA` (Object-Space NA), `APTP 0..3`, `FTYP 0/1/2`, `DIAM 0` auto-aperture, `CLAP`/`FLAP` order-independent precedence over `DIAM`, quoted `GLAS`, 6-digit MIL-G-174 glass codes (`517642`, `620364`), `GLAS` status=1 model glass & Ohara/Hoya `nd/vd` fallback, Fortran `D`-exponents / `.5` / `100.`, multi-line `NOTE` round-trip, and commercial OpticStudio boilerplate (`GCRS`, `NSCD`, `COFN`, `MEMA`, `CHZN`, `SLAB`, `HIDE`, `MIRR`, `POPS`, `COAT`, `TCE`, etc.).
- Unsupported features strictly rejected with 1-based `(line, keyword, message)` diagnostics (never silently certified): unknown `UNIT`, `MODE NSC`, `AFOC != 0`, `TELE != 0`, `MNUM > 1`, `FTYP >= 3`, non-uniform `APOD`, annular/decentered `CLAP`/`FLAP`, `OBSC`, `SQAP`/`ELAP`/`SQOB`/`ELOB`/`SPID`/`USAP`, non-zero `APDX`/`APDY`, `GRIN`/`GRAD`/`STAR`/`DIFF`/`HOLO`/`PHAS`, unsupported `TYPE` (`COORDBRK`, `TOROIDAL`, etc.), non-zero unsupported `PARM`, interior `DISZ INFINITY`, out-of-range `PWAV`, negative solid-glass thickness, and opaque wavelengths outside catalog transmission bands.

---

## 4. Test Suite Coverage (111 Tests Across All 3 Backends)

All **111 tests** pass identically on `js`, `wasm-gc`, and `native` under `--deny-warn`:

| Test File | Scope |
| --- | --- |
| `glass_test.mbt` | 25-material Sellmeier catalog, Abbe `Vd`, partial dispersion `Pg,F`, `dn/dlambda`, group index |
| `zmx_parser_test.mbt` & `zmx_compat_test.mbt` | 1-based line diagnostics, `to_zmx()` round-trip, **all-7-benchmark `UNIT CM/IN/METER` invariance**, real OpticStudio BOM/metadata/`FLOA`/`OBNA`/`FTYP 2`/`DIAM 0`/Ohara fallback, strict rejection of unsupported ZMX |
| `paraxial_seidel_test.mbt` & `raytrace_test.mbt` | Reduced ABCD, ENP/EXP, Lagrange conservation, Welford Seidel (incl. conic + `A4`), 3D skew rays, stop aiming, Helmholtz time-reversal reciprocity, mirror/hyperbolic vertex branch |
| `wavefront_mtf_test.mbt` & `advanced_analysis_test.mbt` | Exit-pupil OPD, Noll Zernike `Z1..Z15`, 2D FFT PSF/MTF & Parseval, LSA, T/S field curvature & distortion, Fresnel & MgF2 coatings, Encircled Energy `EE50/80/90`, Through-Focus MTF DOF |
| `v020_features_test.mbt` & `optimizer_tolerance_test.mbt` | Abeles 2×2 `v_coat_2layer` & `broadband_ar_3layer`, polychromatic MTF, Gaussian `q`-parameter laser beam, `solve_paraxial_focus`/`solve_best_focus`, DLS optimization (`A4..A10`), OAT RSS & SplitMix64 Monte Carlo tolerancing |
| `audit_svg_test.mbt` & `edge_cases_test.mbt` | 6-law `OpticsAuditCertificate`, `compare_snapshots`, SVG layout/spot/MTF/aberration/ray-fan & HTML reports, tilt/decenter, vignetting, custom Sellmeier |
| `invariants_wbtest.mbt` | **16 white-box invariants**: ABCD `det = 1`, `abcd_mul` associativity, analytical `dn/dlambda` vs finite difference (all 25 glasses), 3D Snell coplanarity & critical-angle TIR, Brewster angle `Rp = 0` & Abeles Helmholtz reciprocity, proper orthogonal `tilt_matrix`, 2D FFT round-trip & Parseval, Noll Zernike orthonormality, PA=LU on 6×6 Hilbert, SplitMix64 determinism, caller immutability, `TraceContext` exact parity |
| `boundaries_and_diagnostics_test.mbt` | **29 real-world & adversarial boundary tests**: synthetic commercial-header OpticStudio ZMX (incl. `GCRS`/`NSCD`/multi-line `NOTE`), pure MoonBit `from_zmx_bytes` UTF-8/UTF-16 LE & BE BOM decoding, 6-digit MIL glass codes (`517642`/`620364`), **LWIR Germanium (8–12 µm)** (incl. IR index tolerancing), **MWIR Silicon (4 µm)**, **DUV CaF2 (248 nm)**, Newtonian paraboloid, 2D X/Y fields, opaque-glass & negative-glass rejections, NaN/Inf/afocal/pole/`ToleranceSpec`/`OptimizationConfig` guards, 100%-TIR off-axis audit rejection, HTML 15-term Zernike table & `.rpt` full-report checks, tilted sagittal field curvature, XML-escaping |
| `README.mbt.md` | **4 executable `mbt check` doc-tests** verifying public API quick-start examples stay compiled and accurate |

---

## 5. Release Performance Benchmarks

Measured via [`tools/bench_perf.py`](tools/bench_perf.py) (median of 5 end-to-end release process invocations per workload, including `.zmx` parse, paraxial ABCD, Seidel, multi-field polychromatic spot, Noll Zernike wavefront, 64×64 2D FFT MTF, 6-law physical conservation audit, and JSON serialization):

| Workload | Optical System Complexity | JS Release (ms) | Wasm-GC Release (ms) | Native Release (ms) |
| --- | --- | :---: | :---: | :---: |
| `fraunhofer_doublet` | 5 surfs / 3 wavs / 3 fields (achromat) | `86.41` | `47.06` | `19.23` |
| `cooke_triplet` | 8 surfs / 3 wavs / 4 fields (internal stop) | `108.67` | `56.93` | `65.37` |
| `double_gauss` | 13 surfs / 3 wavs / 3 fields (f/2 6-elem) | `107.23` | `58.83` | `74.27` |
| `ritchey_chretien` | 4 surfs / 2 hyperbolic mirrors (f/8) | `82.97` | `44.96` | `15.94` |
| `aspheric_singlet` | 4 surfs / `A4–A8` even asphere (f/2) | `83.21` | `46.46` | `16.45` |
| `finite_relay` | 9 surfs / 1:1 finite conjugate + stop | `99.92` | `52.65` | `42.41` |
| `all` (All 7 benchmarks) | Full 7-lens audit suite + 64×64 FFT MTF | `178.36` | `89.89` | `176.11` |

---

## 6. Consumer, Packaging & License Gates

Every push and pull request enforces four production-readiness gates in [`.github/workflows/ci.yml`](.github/workflows/ci.yml):

1. **Compiler Floor Gate ([`tools/check-moonc-version.py`](tools/check-moonc-version.py))**: Parses `moonc -v` and enforces **`moonc >= 1.0.0-rc3`**.
2. **Mooncakes Package & 10-Mutant Gate ([`tools/verify-package.py`](tools/verify-package.py) + [`tools/ci-package.py`](tools/ci-package.py))**: Builds the publishable `.zip` via `moon package --list` (with `.moonignore` excluding `verification/`, `_build/`, `target/`, `.mooncakes/`), verifies every MoonBit source and required document matches the working tree byte-for-byte, confirms the verbatim official OSI Apache-2.0 `LICENSE` SHA-256 (`cfc7749b96f63bd31c3c42b5c471bf756814053e847c10f3eb003417bc523d30`), confirms zero leakage of offline `verification/` scripts, and asserts **10 adversarial mutated archives** (missing `README.md`, altered `LICENSE`, missing `NOTICE`, `credentials.json` leak, `_build/` leak, `../outside` path traversal, missing `raytrace.mbt`, stale `zmx_parser.mbt`, unexpected `legacy.mbt`, leaked `verification/verify_oracle.py`) are all rejected.
3. **Hardened CLI Consumer Contract ([`tools/ci-consumers.py`](tools/ci-consumers.py))**: 14 real subprocess check groups covering `"schema": "moonbit.optics.v1"` envelopes across all **21 CLI subcommands** (`validate`, `analyze`, `diff` incl. 3-arg `max_strehl_drop`, `ray-fan`, `layout`, `spot`, `mtf-svg`, `aberration-svg`, `ray-fan-svg`, `report`, `rpt`, `lsa`, `field-curves`, `encircled-energy`, `poly-mtf`, `gaussian`, `transmission`, `through-focus`, `tolerance`, seeded `mc-tolerance`, `optimize --asphere`), UTF-8 / UTF-16 LE / UTF-16 BE BOM decoding, empty-stdin & malformed-byte rejection, `UNIT CM` equivalence, `--out` + `--exclusive` atomic sibling-temp hardlink publish (refusing overwrite without clobbering and leaving zero temp files), Unicode/CJK + spaces directory paths, cross-CWD invocation, and deterministic exit codes (`0`/`2`/`3`).
4. **Standalone External Public-Package Consumer ([`examples/public_consumer`](examples/public_consumer) via [`tools/ci-public-consumer.py`](tools/ci-public-consumer.py))**: Compiles and executes an external MoonBit module importing `"3azy666-ship-it/optics@0.3.3"` inside an isolated temporary `moon work` workspace across `js`, `wasm-gc`, and `native`, verifying `cm_err = 0.00e+00 mm`, byte-identical `svg=4382B` & `rpt=4489B` (plus 15-term Zernike HTML `44284B`), and `< 1e-12` relative cross-backend drift even across 112× DLS optimization.

---

## 7. Explicit Compatibility Boundaries

- **In Scope**: Sequential refractive, catadioptric, and reflective optical systems (spherical, conic, even asphere `A4..A10`, decentered/tilted elements); infinite and finite conjugates; `UNIT MM/CM/IN/METER`; UV, visible, SWIR/MWIR/LWIR dispersion (25-material catalog + Sellmeier + Cauchy model glass); paraxial ABCD, Seidel, Gaussian `q`-parameter beams, 3D skew rays, spot/ray-fan/LSA/field curves, Noll Zernike OPD, monochromatic/polychromatic 2D FFT MTF, Encircled Energy, Through-Focus MTF, lossless dielectric multilayer Abeles thin-film coatings, column-equilibrated DLS optimization, OAT RSS + deterministic Monte Carlo tolerancing, 6-law physical audit certificates, and offline SVG/HTML/ASCII `.rpt` reports.
- **Outside Current Scope**: Non-sequential stray-light / scattering (`MODE NSC`), absorbing/metallic complex-index coatings and full Jones/Mueller polarization tracing, Physical Optics Propagation (POP), gradient-index (GRIN) media, diffractive/holographic phase elements (DOE), freeform XY-polynomial / biconic / coordinate-break surfaces, multi-configuration zoom lenses (`MNUM > 1`), annular/non-circular obscurations (`OBSC`, `SQAP`, `ELAP`), and thermal `dn/dT` athermalization. All unsupported `.zmx` directives fail loudly during parsing rather than being silently ignored.
