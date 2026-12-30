# References, Optical Data Sources & Redistribution Provenance (`SOURCES.md`)

All source code, CLI wrappers, renderers, tests, and documentation in `moonbit-optics` (`3azy666-ship-it/optics`) are original, clean-room works licensed under the **Apache-2.0** license (`LICENSE`, verbatim OSI text, 11,358 B LF, SHA-256 `cfc7749b96f63bd31c3c42b5c471bf756814053e847c10f3eb003417bc523d30`) with zero third-party runtime dependencies beyond `moonbitlang/core`. No source code, proprietary `.zmx` sample files, or `.AGF` glass catalog files were copied or linked from Zemax OpticStudio, CODE V, OSLO, RayOptics, Optiland, or any lens vendor.

---

## 1. Per-File Benchmark & Fixture Redistribution Provenance Table

Every prescription file distributed in the repository and `mooncakes.io` archive falls into one of two clean legal provenance tiers (zero copied third-party files):

| File / Asset | Provenance Tier | Legal Redistribution Basis | Authored File License |
| :--- | :--- | :--- | :--- |
| `examples/fraunhofer_doublet.zmx` (mirrored in `benchmarks.mbt`) | **Tier A — Original Analytical Synthetic** | Derived analytically from thick-lens zero-axial-color ($C_L = 0$) and zero-3rd-order-spherical ($S_I = 0$) conditions (`N-BK7` + `N-F2`, 100 mm f/5) | `Apache-2.0` |
| `examples/double_gauss.zmx` (mirrored in `benchmarks.mbt`) | **Tier A — Original Self-Optimized Synthetic** | Original 6-element symmetric Biotar/Mandler-class 50 mm f/2 parameters (`N-LAK9`/`N-F2`/`N-SF5`) synthesized and fine-tuned via our own DLS optimizer | `Apache-2.0` |
| `examples/ritchey_chretien.zmx` (mirrored in `benchmarks.mbt`) | **Tier A — Original Analytical Synthetic** | Derived directly from exact closed-form aplanatic hyperbolic two-mirror equations ($S_I = 0, S_{II} = 0$, 1000 mm f/8; Schroeder 2000) | `Apache-2.0` |
| `examples/aspheric_singlet.zmx` (mirrored in `benchmarks.mbt`) | **Tier A — Original Synthetic** | Original Fused Silica 25 mm f/2 HeNe laser collimator with even-asphere $A_4, A_6, A_8$ coefficients achieving Strehl > 0.999 | `Apache-2.0` |
| `examples/aberrated_doublet.zmx` (mirrored in `benchmarks.mbt`) | **Tier A — Original Synthetic** | Deliberately aberrated 100 mm f/4 starting doublet authored solely as the starting point for our DLS optimization demo (`1885.49 um -> 16.83 um`) | `Apache-2.0` |
| `examples/finite_relay.zmx` (mirrored in `benchmarks.mbt`) | **Tier A — Original Synthetic** | Original symmetrical 1:1 back-to-back Fraunhofer doublet finite-conjugate relay (`m = -1.0`, `S2 = S5 = CT = 0`) | `Apache-2.0` |
| `examples/cooke_triplet.zmx` (mirrored in `benchmarks.mbt`) | **Tier B — Original `.zmx` Encoding of Public Factual Dimensions** | Authored cleanly in ASCII from uncopyrightable factual geometric parameters (radii, thicknesses, `N-SK16`/`N-F2` glass types; 17 U.S.C. § 102(b)) of the widely published 50 mm f/4 Cooke triplet textbook benchmark (expired H. Dennis Taylor 1893 patent architecture). Zero vendor `.zmx` files copied. | `Apache-2.0` |
| `glass.mbt` (25 materials) | **Tier B — Published Physical Constants** | Uncopyrightable empirical physical dispersion constants ($B_1..B_3, C_1..C_3$, transmission bands; 17 U.S.C. § 102(b)) from peer-reviewed literature & public SCHOTT datasheets. Zero `.AGF` catalog files copied. | `Apache-2.0` |
| `*_test.mbt` & `invariants_wbtest.mbt` (incl. commercial-header ZMX, LWIR Ge, MWIR Si, DUV CaF2) | **Tier A — Original Synthetic Test Vectors** | 100% synthetic prescriptions authored specifically to exercise OpticStudio sequential grammar (`GCRS`/`NSCD`/`COFN`, UTF-16 BOM, MIL glass codes, multi-unit scaling, and fail-closed rejections). Zero vendor downloads copied. | `Apache-2.0` |
| `examples/public_consumer/` | **Tier A — Original Consumer Example** | Original standalone external MoonBit package (`license = "Apache-2.0"`) testing public package consumption across `js`, `wasm-gc`, and `native`. | `Apache-2.0` |

---

## 2. Optical Physics & Numerical Algorithms

1. **Paraxial Gaussian Optics & Seidel 3rd-Order Aberrations (Including Conic/Aspheric Terms)**
   - W. T. Welford, *Aberrations of Optical Systems*, Adam Hilger / Taylor & Francis, 1986 (Chapter 8: Seidel sums $S_I \dots S_V$, chromatic sums $C_L, C_T$, and aspheric plate contributions).
   - M. J. Kidger, *Fundamental Optical Design*, SPIE Press, 2001 (Reduced-coordinate paraxial ray tracing, pupil imagery, Lagrange invariant, and damped least-squares optimization).
   - W. J. Smith, *Modern Optical Engineering* (4th ed.), McGraw-Hill, 2008; *Modern Lens Design* (2nd ed.), McGraw-Hill, 2004.
2. **Exact 3D Skew Ray Tracing & Conic/Asphere Intersection**
   - G. H. Spencer and M. V. R. K. Murty, "General Ray-Tracing Procedure," *Journal of the Optical Society of America* 52(6), 672–678 (1962).
   - Numerically stable Citardauq quadratic root formulation augmented with exact vertex-branch discrimination $1 - (1 + k) c z \ge 0$ to avoid phantom second-sheet interception on hyperbolic Cassegrain/Ritchey-Chrétien mirrors and steep spherical surfaces.
3. **Wavefront OPD, Noll Zernike Polynomials & Diffraction MTF**
   - R. J. Noll, "Zernike polynomials and atmospheric turbulence," *Journal of the Optical Society of America* 66(3), 207–211 (1976).
   - J. W. Goodman, *Introduction to Fourier Optics* (3rd ed.), Roberts & Company, 2005 (Coherent pupil function, 2D FFT PSF, autocorrelation OTF/MTF, and circular-aperture analytical diffraction limit).
   - H. H. Hopkins, *Wave Theory of Aberrations*, Oxford University Press, 1950 (Exit-pupil reference sphere optical path difference).
4. **Damped Least Squares (Levenberg-Marquardt) Lens Optimization**
   - C. G. Wynne, "Lens Designing by Electronic Digital Computer: I," *Proceedings of the Physical Society* 73(5), 777–787 (1959).
   - D. W. Marquardt, "An Algorithm for Least-Squares Estimation of Nonlinear Parameters," *SIAM Journal on Applied Mathematics* 11(2), 431–441 (1963), combined with Jacobian column equilibration and PA=LU iterative residual refinement for multi-scale optical parameters ($t$, $c$, $k$, $A_4$, $A_6$, $A_8$, $A_{10}$).
5. **Multilayer Dielectric Thin-Film Coatings & Paraxial Gaussian Beam Propagation**
   - F. Abelès, "Recherches sur la propagation des ondes électromagnétiques sinusoïdales dans les milieux stratifiés," *Annales de Physique* 12(5), 596–640 (1950); H. A. Macleod, *Thin-Film Optical Filters* (4th ed.), CRC Press, 2010 (2×2 characteristic transfer matrix, Schuster 2-layer V-coat, and quarter-half-quarter 3-layer BBAR).
   - H. Kogelnik and T. Li, "Laser Beams and Resonators," *Applied Optics* 5(10), 1550–1567 (1966); S. A. Self, "Focusing of spherical Gaussian beams," *Applied Optics* 22(5), 658–661 (1983) (unimodular ABCD complex $q$-parameter propagation, Gouy phase, and $M^2$ beam parameter product conservation).
6. **Aplanatic Two-Mirror Telescope Equations**
   - D. J. Schroeder, *Astronomical Optics* (2nd ed.), Academic Press, 2000.

---

## 3. Published Optical Material Dispersion Data (All 25 Entries in `glass.mbt`)

Refractive index dispersion formulas use publicly published physical measurement constants ($n^2(\lambda) - 1 = \sum_{k=1}^3 \frac{B_k \lambda^2}{\lambda^2 - C_k}$, $\lambda$ in $\mu\text{m}$); no proprietary `.AGF` or vendor database files are copied or redistributed:

- **16 SCHOTT Optical Glasses** (`N-BK7`, `N-K5`, `N-SK2`, `N-SK16`, `N-LAK9`, `N-LAF2`, `N-BAF10`, `N-BAK4`, `N-FK51A`, `N-F2`, `N-SF2`, `N-SF5`, `N-SF6`, `N-SF11`, `N-SF57`, `N-LASF9`): Publicly published SCHOTT Optical Glass Data Sheets (uncopyrightable physical measurement parameters).
- **Fused Silica ($\text{SiO}_2$)**: I. H. Malitson, "Interspecimen Comparison of the Refractive Index of Fused Silica," *J. Opt. Soc. Am.* 55(10), 1205–1209 (1965).
- **Calcium Fluoride ($\text{CaF}_2$)**: I. H. Malitson, "A Redetermination of Some Optical Properties of Calcium Fluoride," *Applied Optics* 2(11), 1103–1107 (1963).
- **Sapphire ($\text{Al}_2\text{O}_3$, ordinary ray)**: I. H. Malitson, "Refraction and Dispersion of Synthetic Sapphire," *J. Opt. Soc. Am.* 52(12), 1377–1379 (1962).
- **Magnesium Fluoride ($\text{MgF}_2$, ordinary ray)**: M. J. Dodge, "Refractive properties of magnesium fluoride," *Applied Optics* 23(12), 1980–1985 (1984).
- **Germanium ($\text{Ge}$, MWIR/LWIR)**: N. P. Barnes and M. S. Piltch, "Temperature-dependent Sellmeier coefficients and nonlinear optics average power limit for germanium," *J. Opt. Soc. Am.* 69(1), 178–180 (1979).
- **Silicon ($\text{Si}$, NIR/IR)**: C. D. Salzberg and J. J. Villa, "Infrared Refractive Indexes of Silicon Germanium and Modified Selenium Glass," *J. Opt. Soc. Am.* 47(3), 244–246 (1957).
- **Zinc Selenide ($\text{ZnSe}$)**: B. Tatian, "Fitting refractive-index data with the Sellmeier dispersion formula," *Applied Optics* 23(24), 4477–4485 (1984).
- **Water ($\text{H}_2\text{O}$)**: M. Daimon and A. Masumura, "Measurement of the refractive index of distilled water from the near-infrared region to the ultraviolet region," *Applied Optics* 46(18), 3811–3820 (2007).
- **PMMA**: N. Sultanova, S. Kasarova, and I. Nikolov, "Dispersion Properties of Optical Polymers," *Acta Physica Polonica A* 116(4), 585–587 (2009).

---

## 4. Interoperability Format & External Offline Tooling (Not Bundled)

- **Zemax `.zmx` Sequential Grammar**: Public ASCII/UTF-16 sequential lens prescription syntax (`UNIT`, `ENPD`, `FNUM`, `FLOA`, `OBNA`, `WAVM`, `PWAV`, `FTYP`, `XFLN`, `YFLN`, `SURF`, `TYPE`, `CURV`/`RADI`, `DISZ`, `GLAS`, `DIAM`, `CLAP`/`FLAP`, `CONI`, `PARM`, `STOP`, `COMM`, `NOTE`).
- **Node.js CLI Wrapper (`tools/optics.cjs`)**: Uses only Node.js built-in modules (`node:crypto`, `node:fs`, `node:path`, `node:util`); zero npm packages bundled. Node.js is an external runtime (MIT License).
- **Offline Numerical Oracle (`verification/verify_oracle.py`)**: Uses **Python 3** (PSF License) and **NumPy** (`BSD-3-Clause`) strictly as an independent offline cross-verification process; neither is linked or distributed inside the MoonBit library runtime.

---

## 5. Trademark & Non-Affiliation Notice

Zemax® and OpticStudio® are registered trademarks of ANSYS, Inc. CODE V® is a registered trademark of Synopsys, Inc. SCHOTT® is a registered trademark of SCHOTT AG. OHARA® and HOYA® are trademarks of their respective owners. All third-party product, format, and manufacturer names appear solely for nominative format interoperability and identification of published physical material constants; `moonbit-optics` is an independent open-source project with no affiliation, endorsement, or sponsorship from any trademark holder.
