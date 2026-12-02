# References, Optical Data Sources & Clean-Room Attribution

All source code in `moonbit-optics` (`3azy666-ship-it/optics`) is an original, clean-room MoonBit implementation licensed under the **Apache-2.0** license with zero third-party runtime dependencies (only `moonbitlang/core`). No source code was copied or linked from Zemax OpticStudio, CODE V, OSLO, RayOptics, or any other optical design program.

## Optical Physics & Numerical Algorithms

1. **Paraxial Gaussian Optics & Seidel 3rd-Order Aberrations (Including Conic/Aspheric Terms)**
   - W. T. Welford, *Aberrations of Optical Systems*, Adam Hilger / Taylor & Francis, 1986 (Chapter 8: Seidel sums $S_I \dots S_V$, chromatic sums $C_L, C_T$, and aspheric plate contributions).
   - M. J. Kidger, *Fundamental Optical Design*, SPIE Press, 2001 (Reduced-coordinate paraxial ray tracing, pupil imagery, Lagrange invariant, and damped least-squares optimization).
   - W. J. Smith, *Modern Optical Engineering* (4th ed.), McGraw-Hill, 2008.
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

## Published Optical Glass Dispersion Data (Sellmeier Constants)

Refractive index dispersion formulas use standard public physical constants ($n^2(\lambda) - 1 = \sum_{k=1}^3 \frac{B_k \lambda^2}{\lambda^2 - C_k}$, $\lambda$ in $\mu\text{m}$):

- **SCHOTT Optical Glass Data Sheets** (publicly published material parameters for `N-BK7`, `N-K5`, `N-SK2`, `N-SK16`, `N-LAK9`, `N-LAF2`, `N-BAF10`, `N-BAK4`, `N-FK51A`, `N-F2`, `N-SF2`, `N-SF5`, `N-SF6`, `N-SF11`, `N-SF57`, `N-LASF9`).
- **Fused Silica ($\text{SiO}_2$)**: I. H. Malitson, "Interspecimen Comparison of the Refractive Index of Fused Silica," *J. Opt. Soc. Am.* 55(10), 1205–1209 (1965).
- **Calcium Fluoride ($\text{CaF}_2$)**: I. H. Malitson, "A Redetermination of Some Optical Properties of Calcium Fluoride," *Applied Optics* 2(11), 1103–1107 (1963).
- **Sapphire ($\text{Al}_2\text{O}_3$, ordinary ray)**: I. H. Malitson, "Refraction and Dispersion of Synthetic Sapphire," *J. Opt. Soc. Am.* 52(12), 1377–1379 (1962).
- **Magnesium Fluoride ($\text{MgF}_2$, ordinary ray)**: M. J. Dodge, "Refractive properties of magnesium fluoride," *Applied Optics* 23(12), 1980–1985 (1984).
- **Germanium ($\text{Ge}$, MWIR/LWIR)**: N. P. Barnes and M. S. Piltch, "Temperature-dependent Sellmeier coefficients and nonlinear optics average power limit for germanium," *J. Opt. Soc. Am.* 69(1), 178–180 (1979).
- **Silicon ($\text{Si}$, NIR/IR)**: C. D. Salzberg and J. J. Villa, "Infrared Refractive Indexes of Silicon Germanium and Modified Selenium Glass," *J. Opt. Soc. Am.* 47(3), 244–246 (1957).
- **Zinc Selenide ($\text{ZnSe}$)**: B. Tatian, "Fitting refractive-index data with the Sellmeier dispersion formula," *Applied Optics* 23(24), 4477–4485 (1984).
- **Water ($\text{H}_2\text{O}$)**: M. Daimon and A. Masumura, "Measurement of the refractive index of distilled water from the near-infrared region to the ultraviolet region," *Applied Optics* 46(18), 3811–3820 (2007).
- **PMMA**: N. Sultanova, S. Kasarova, and I. Nikolov, *Acta Physica Polonica A* 116(4), 585–587 (2009).

## Public-Domain Optical Benchmarks

- **Fraunhofer Achromatic Doublet (100 mm f/5)**: Derived analytically from thick-lens zero-axial-color ($C_L = 0$) and zero-3rd-order-spherical ($S_I = 0$) conditions using `N-BK7` + `N-F2`.
- **Cooke Triplet (50 mm f/4, 20° half-field)**: Classic public-domain H. Dennis Taylor (1893) anastigmat triplet architecture as documented in W. J. Smith, *Modern Lens Design*.
- **Double Gauss (50 mm f/2, 14° half-field)**: Classic symmetric 6-element Biotar/Mandler photographic objective architecture (`N-LAK9` / `N-F2` / `N-SF5`), fine-tuned with our DLS optimizer.
- **Ritchey-Chrétien Telescope (1000 mm f/8)**: Derived directly from exact closed-form aplanatic hyperbolic mirror equations ($S_I = 0, S_{II} = 0$) in D. J. Schroeder, *Astronomical Optics* (2nd ed.), Academic Press, 2000.
- **Even-Asphere Laser Collimator (25 mm f/2, 632.8 nm)**: Clean-room Fused Silica singlet with $A_4, A_6, A_8$ polynomial coefficients achieving Strehl > 0.999.
- **Zemax `.zmx` File Syntax**: Public ASCII sequential lens prescription keywords (`ENPD`, `FNUM`, `WAVM`, `PWAV`, `FTYP`, `XFLN`, `YFLN`, `SURF`, `TYPE`, `CURV`, `DISZ`, `GLAS`, `DIAM`, `CONI`, `PARM`, `STOP`, `COMM`).

## Offline Verification Tooling (Not Bundled in Package)

- `verification/verify_oracle.py` uses **Python 3** (PSF License) and **NumPy** (`BSD-3-Clause`) purely as an independent offline numerical cross-check; it is neither linked nor distributed inside the MoonBit package runtime.
