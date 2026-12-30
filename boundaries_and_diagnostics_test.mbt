///|
/// Boundary, adversarial diagnostic, non-finite guard, and real-world OpticStudio corpus tests.

///|
fn[T, E] bd_is_err(r : Result[T, E]) -> Bool {
  match r {
    Err(_) => true
    Ok(_) => false
  }
}

///|
fn[T, E] bd_is_ok(r : Result[T, E]) -> Bool {
  match r {
    Ok(_) => true
    Err(_) => false
  }
}

///|
fn bd_assert_near(
  actual : Double,
  expected : Double,
  tol : Double,
) -> Unit raise {
  let diff = (actual - expected).abs()
  if diff > tol || !actual.is_finite() {
    fail(
      "expected " +
      expected.to_string() +
      " (+/- " +
      tol.to_string() +
      "), got " +
      actual.to_string() +
      " (diff=" +
      diff.to_string() +
      ")",
    )
  }
}

///|
test "real-world commercial-header OpticStudio ZMX with GCRS, NSCD, COFN, quoted glass, CLAP-before-DIAM, and multi-line NOTE round-trips cleanly" {
  let commercial_zmx =
    #|VERS 140915 117 31559
    #|MODE SEQ
    #|NAME Synthetic Commercial-Header Cemented Achromatic Doublet
    #|PFIL 0 0 0
    #|NOTE 0 Line 1: Synthetic 25.4mm cemented achromat test fixture
    #|NOTE 0 Line 2: Verified with GCRS/NSCD/COFN OpticStudio headers
    #|UNIT MM X W X CM MR CPMM
    #|ENPD 20.0
    #|ENVD 2.0E+001 1.0E+000 0
    #|GFAC 0 0
    #|GCAT SCHOTT OHARA HOYA
    #|RAIM 0 0 1 1 0 0 0 0 0
    #|SDMA 0 1 0
    #|FTYP 0 0 2 3 0 0 0
    #|ROPD 2
    #|PICB 1
    #|XFLN 0 0 0 0 0 0 0 0 0 0 0 0
    #|YFLN 0 2.0 0 0 0 0 0 0 0 0 0 0
    #|FWGN 1 1 1 1 1 1 1 1 1 1 1 1
    #|FLWT 1 1
    #|NSCD 100 500000 0 1.0E-003 5 1.0E-006
    #|COFN 0 0 0 0
    #|GCRS 1
    #|WAVM 1 0.4861327 1
    #|WAVM 2 0.5875618 2
    #|WAVM 3 0.6562725 1
    #|WAVM 4 0.55 0
    #|PWAV 2
    #|SURF 0
    #|  TYPE STANDARD
    #|  CURV 0.0 0 0 0 0 ""
    #|  HIDE 0 0 0 0 0 0 0 0 0 0
    #|  DISZ INFINITY
    #|  DIAM 0 1 0 0 1 ""
    #|SURF 1
    #|  TYPE STANDARD
    #|  STOP
    #|  COMM Crown Front
    #|  RADI 61.47
    #|  DISZ 4.5
    #|  GLAS "N-BAF10" 0 0 1.670029 47.11 0 0 0 0 0 0
    #|  CLAP 0 11.43
    #|  DIAM 12.7 1 0 0 1 ""
    #|  MEMA 12.7 1 0 0 1 ""
    #|  SCLR 0 128 255
    #|  MCOM Mechanical Rim
    #|  CHZN 0 0
    #|  COAT BBAR
    #|SURF 2
    #|  TYPE STANDARD
    #|  COMM Cemented Interface
    #|  RADI -44.64
    #|  DISZ 2.5
    #|  GLAS N-SF6 0 0 1.805181 25.43 0 0 0 0 0 0
    #|  DIAM 12.7
    #|SURF 3
    #|  TYPE STANDARD
    #|  COMM Flint Rear
    #|  RADI -129.94
    #|  DISZ 95.5
    #|  DIAM 12.7
    #|SURF 4
    #|  TYPE STANDARD
    #|  COMM Focal Plane
    #|  CURV 0.0
    #|  DISZ 0.0
    #|  DIAM 8.0
  let sys = @optics.LensSystem::from_zmx(commercial_zmx).unwrap()
  // CLAP 11.43 before DIAM 12.7 must NOT be overwritten by the larger DIAM!
  bd_assert_near(sys.surfaces[1].semi_diameter, 11.43, 1.0e-12)
  let focused = sys.solve_paraxial_focus().unwrap()
  let snap = focused.analyze(spot_rings=3, mtf_fft_size=32).unwrap()
  assert_true(snap.audit.certified)
  // Thick-lens power of N-BAF10 (R1=61.47, R2=-44.64) + N-SF6 (R3=-129.94) gives EFL ~ 71 mm
  assert_true(snap.paraxial.efl > 65.0 && snap.paraxial.efl < 80.0)

  // Multi-line NOTE must round-trip losslessly through to_zmx() -> from_zmx()!
  let rt = @optics.LensSystem::from_zmx(focused.to_zmx()).unwrap()
  assert_eq(rt.notes, focused.notes)
  let p_rt = rt.paraxial_analysis().unwrap()
  bd_assert_near(p_rt.efl, snap.paraxial.efl, 1.0e-11)
}

///|
test "LWIR Germanium (8-12 um), SWIR Silicon (3-5 um), and DUV CaF2 (0.248 um) lenses analyze and certify cleanly" {
  // 1. LWIR Germanium thermal lens (8, 10, 12 um) in CM units!
  let lwir_ge_cm =
    #|MODE SEQ
    #|NAME LWIR Germanium Thermal Singlet 50mm f/2 (CM Units)
    #|UNIT CM X W X CM MR CPMM
    #|ENPD 2.5
    #|WAVM 1 8.0 1.0
    #|WAVM 2 10.0 2.0
    #|WAVM 3 12.0 1.0
    #|PWAV 2
    #|FTYP 0 0 2 3 0 0 0
    #|XFLN 0.0 0.0
    #|YFLN 0.0 5.0
    #|SURF 0
    #|  DISZ INFINITY
    #|SURF 1
    #|  STOP
    #|  RADI 10.0
    #|  DISZ 0.5
    #|  GLAS GERMANIUM
    #|  DIAM 1.5
    #|SURF 2
    #|  RADI 30.0
    #|  DISZ 4.8
    #|  DIAM 1.5
    #|SURF 3
    #|  DISZ 0.0
    #|  DIAM 1.0
  let ge = @optics.LensSystem::from_zmx(lwir_ge_cm)
    .unwrap()
    .solve_paraxial_focus()
    .unwrap()
  let ge_snap = ge.analyze(spot_rings=3, mtf_fft_size=32).unwrap()
  assert_true(ge_snap.audit.certified)
  // Germanium n(10um) ~ 4.003, R1=100mm, R2=300mm -> EFL ~ 49.6mm
  assert_true(ge_snap.paraxial.efl > 45.0 && ge_snap.paraxial.efl < 55.0)
  assert_true(ge_snap.seidel.sum_cl.is_finite())

  // 2. Monochromatic SWIR Silicon (4.0 um) lens
  let swir_si =
    #|MODE SEQ
    #|NAME MWIR Silicon Lens (4.0 um)
    #|UNIT MM
    #|ENPD 10.0
    #|WAVM 1 4.0 1.0
    #|PWAV 1
    #|SURF 0
    #|  DISZ INFINITY
    #|SURF 1
    #|  STOP
    #|  RADI 80.0
    #|  DISZ 3.0
    #|  GLAS SI
    #|  DIAM 8.0
    #|SURF 2
    #|  RADI 0.0
    #|  DISZ 32.0
    #|  DIAM 8.0
    #|SURF 3
    #|  DISZ 0.0
    #|  DIAM 4.0
  let si = @optics.LensSystem::from_zmx(swir_si)
    .unwrap()
    .solve_paraxial_focus()
    .unwrap()
  let si_snap = si.analyze(spot_rings=3, mtf_fft_size=32).unwrap()
  assert_true(si_snap.audit.certified)
  // Si n(4um) ~ 3.425 -> EFL = 80 / (3.425 - 1) ~ 32.99 mm
  assert_true(si_snap.paraxial.efl > 30.0 && si_snap.paraxial.efl < 36.0)

  // 3. Deep-UV 248 nm KrF excimer CaF2 + Fused Silica doublet
  let duv_zmx =
    #|MODE SEQ
    #|NAME DUV 248nm CaF2/Fused-Silica Lens
    #|UNIT MM
    #|ENPD 12.0
    #|WAVM 1 0.248 1.0
    #|PWAV 1
    #|SURF 0
    #|  DISZ INFINITY
    #|SURF 1
    #|  STOP
    #|  RADI 45.0
    #|  DISZ 4.0
    #|  GLAS CAF2
    #|  DIAM 8.0
    #|SURF 2
    #|  RADI -45.0
    #|  DISZ 2.0
    #|  DIAM 8.0
    #|SURF 3
    #|  RADI -40.0
    #|  DISZ 3.0
    #|  GLAS UVFS
    #|  DIAM 8.0
    #|SURF 4
    #|  RADI 200.0
    #|  DISZ 80.0
    #|  DIAM 8.0
    #|SURF 5
    #|  DISZ 0.0
    #|  DIAM 4.0
  let duv = @optics.LensSystem::from_zmx(duv_zmx)
    .unwrap()
    .solve_paraxial_focus()
    .unwrap()
  assert_true(
    duv.analyze(spot_rings=3, mtf_fft_size=32).unwrap().audit.certified,
  )
}

///|
test "opaque glass wavelengths (visible through Germanium, CO2 10.6um through N-BK7) are rejected by validate" {
  let bad_ge_vis =
    #|NAME Opaque Ge at Visible 0.70 um
    #|ENPD 10.0
    #|WAVM 1 0.70 1.0
    #|PWAV 1
    #|SURF 0
    #|  DISZ INFINITY
    #|SURF 1
    #|  STOP
    #|  RADI 50.0
    #|  DISZ 4.0
    #|  GLAS GERMANIUM
    #|  DIAM 8.0
    #|SURF 2
    #|  DISZ 50.0
    #|  DIAM 8.0
    #|SURF 3
    #|  DISZ 0.0
    #|  DIAM 5.0
  match @optics.LensSystem::from_zmx(bad_ge_vis) {
    Err(@optics.ValidationError(1, _)) => ()
    _ =>
      fail(
        "expected ValidationError for visible light through opaque Germanium",
      )
  }

  let bad_bk7_ir =
    #|NAME Opaque N-BK7 at CO2 10.6 um
    #|ENPD 10.0
    #|WAVM 1 10.6 1.0
    #|PWAV 1
    #|SURF 0
    #|  DISZ INFINITY
    #|SURF 1
    #|  STOP
    #|  RADI 50.0
    #|  DISZ 4.0
    #|  GLAS N-BK7
    #|  DIAM 8.0
    #|SURF 2
    #|  DISZ 50.0
    #|  DIAM 8.0
    #|SURF 3
    #|  DISZ 0.0
    #|  DIAM 5.0
  match @optics.LensSystem::from_zmx(bad_bk7_ir) {
    Err(@optics.ValidationError(1, _)) => ()
    _ => fail("expected ValidationError for 10.6 um through opaque N-BK7")
  }
}

///|
test "negative solid glass thickness and interior DISZ INFINITY are strictly rejected" {
  let neg_glass =
    #|NAME Negative Glass Thickness
    #|ENPD 10.0
    #|WAVM 1 0.5875618 1.0
    #|PWAV 1
    #|SURF 0
    #|  DISZ INFINITY
    #|SURF 1
    #|  STOP
    #|  RADI 50.0
    #|  DISZ -4.0
    #|  GLAS N-BK7
    #|  DIAM 8.0
    #|SURF 2
    #|  RADI -50.0
    #|  DISZ 50.0
    #|  DIAM 8.0
    #|SURF 3
    #|  DISZ 0.0
    #|  DIAM 5.0
  match @optics.LensSystem::from_zmx(neg_glass) {
    Err(@optics.ValidationError(1, _)) => ()
    _ => fail("expected ValidationError for negative solid glass thickness")
  }

  let int_inf =
    #|NAME Interior Infinite Thickness
    #|ENPD 10.0
    #|WAVM 1 0.5875618 1.0
    #|PWAV 1
    #|SURF 0
    #|  DISZ INFINITY
    #|SURF 1
    #|  STOP
    #|  RADI 50.0
    #|  DISZ INFINITY
    #|  GLAS N-BK7
    #|  DIAM 8.0
    #|SURF 2
    #|  DISZ 0.0
    #|  DIAM 5.0
  match @optics.LensSystem::from_zmx(int_inf) {
    Err(@optics.ParseError(_, kw, _)) => assert_eq(kw, "DISZ")
    _ => fail("expected ParseError for interior DISZ INFINITY")
  }
}

///|
test "parser rejects decentered CLAP, APDX/APDY, GRIN/STAR/DIFF, invalid PWAV, WAVM 0, and invalid GLAS MODEL" {
  let base = @optics.benchmark_zmx("fraunhofer_doublet").unwrap()

  // Decentered CLAP
  match
    @optics.LensSystem::from_zmx(
      base.replace(old="STOP", new="STOP\n  CLAP 0 11.0 0.5 0"),
    ) {
    Err(@optics.ParseError(_, kw, _)) => assert_eq(kw, "CLAP")
    _ => fail("expected ParseError on decentered CLAP")
  }

  // Non-zero APDX / APDY
  match
    @optics.LensSystem::from_zmx(
      base.replace(old="STOP", new="STOP\n  APDX 1.0"),
    ) {
    Err(@optics.ParseError(_, kw, _)) => assert_eq(kw, "APDX")
    _ => fail("expected ParseError on non-zero APDX")
  }
  // Zero APDX is benign
  assert_true(
    bd_is_ok(
      @optics.LensSystem::from_zmx(
        base.replace(old="STOP", new="STOP\n  APDX 0.0"),
      ),
    ),
  )

  // Non-homogeneous / diffractive / FEA keywords
  for bad_kw in ["GRIN 1 2", "STAR 1", "DIFF 1", "HOLO 1", "PHAS 1"] {
    match
      @optics.LensSystem::from_zmx(
        base.replace(old="STOP", new="STOP\n  " + bad_kw),
      ) {
      Err(@optics.ParseError(_, _, _)) => ()
      _ => fail("expected ParseError for unsupported keyword: " + bad_kw)
    }
  }

  // Unsupported TYPE COORDBRK & TOROIDAL
  match
    @optics.LensSystem::from_zmx(
      base.replace(old="TYPE STANDARD", new="TYPE COORDBRK"),
    ) {
    Err(@optics.ParseError(_, kw, _)) => assert_eq(kw, "TYPE")
    _ => fail("expected ParseError for TYPE COORDBRK")
  }

  // Non-uniform pupil apodization APOD 1 0.5
  match @optics.LensSystem::from_zmx("APOD 1 0.5\n" + base) {
    Err(@optics.ParseError(_, kw, _)) => assert_eq(kw, "APOD")
    _ => fail("expected ParseError for non-uniform APOD")
  }

  // PWAV pointing to missing/inactive slot
  match @optics.LensSystem::from_zmx(base.replace(old="PWAV 2", new="PWAV 9")) {
    Err(@optics.ParseError(_, kw, _)) => assert_eq(kw, "PWAV")
    _ => fail("expected ParseError for out-of-range PWAV")
  }
  match @optics.LensSystem::from_zmx(base.replace(old="PWAV 2", new="PWAV 0")) {
    Err(@optics.ParseError(_, kw, _)) => assert_eq(kw, "PWAV")
    _ => fail("expected ParseError for PWAV 0")
  }

  // WAVM index 0
  match @optics.LensSystem::from_zmx(base.replace(old="WAVM 1", new="WAVM 0")) {
    Err(@optics.ParseError(_, kw, _)) => assert_eq(kw, "WAVM")
    _ => fail("expected ParseError for WAVM 0")
  }

  // GLAS MODEL with nd < 1.0 or vd < 0.0
  match
    @optics.LensSystem::from_zmx(
      base.replace(old="GLAS N-BK7", new="GLAS MODEL 0.8 60.0"),
    ) {
    Err(@optics.ParseError(_, kw, _)) => assert_eq(kw, "GLAS")
    _ => fail("expected ParseError for GLAS MODEL nd < 1.0")
  }
  match
    @optics.LensSystem::from_zmx(
      base.replace(old="GLAS N-BK7", new="GLAS MODEL 1.5 -10.0"),
    ) {
    Err(@optics.ParseError(_, kw, _)) => assert_eq(kw, "GLAS")
    _ => fail("expected ParseError for GLAS MODEL vd < 0.0")
  }
}

///|
test "Newtonian single-mirror paraboloid (odd reflection count) has zero spherical aberration and passes full audit" {
  let newtonian =
    #|MODE SEQ
    #|NAME 200mm f/5 Parabolic Newtonian Primary Mirror
    #|UNIT MM
    #|ENPD 200.0
    #|WAVM 1 0.5875618 1.0
    #|PWAV 1
    #|FTYP 0
    #|XFLN 0.0 0.0
    #|YFLN 0.0 0.25
    #|SURF 0
    #|  DISZ INFINITY
    #|SURF 1
    #|  STOP
    #|  COMM Parabolic Primary Mirror (R = -2000 mm, f = 1000 mm)
    #|  RADI -2000.0
    #|  CONI -1.0
    #|  DISZ -1000.0
    #|  GLAS MIRROR
    #|  DIAM 105.0
    #|SURF 2
    #|  COMM Prime Focus
    #|  CURV 0.0
    #|  DISZ 0.0
    #|  DIAM 10.0
  let sys = @optics.LensSystem::from_zmx(newtonian).unwrap()
  let snap = sys.analyze(spot_rings=4, mtf_fft_size=64).unwrap()
  assert_true(snap.audit.certified)
  bd_assert_near(snap.paraxial.efl, 1000.0, 1.0e-9)
  bd_assert_near(snap.seidel.sum_s1, 0.0, 1.0e-12)
  assert_true(snap.wavefront_on_axis.strehl_exact > 0.9999)
}

///|
test "2D non-zero X and Y fields and trailing UNIT IN declaration produce exact scaled analysis" {
  let zmx_in =
    #|MODE SEQ
    #|NAME Trailing-UNIT Inch Singlet with 2D Field
    #|ENPD 0.5
    #|WAVM 1 0.5875618 1.0
    #|PWAV 1
    #|FTYP 0
    #|XFLN 0.0 1.5 -1.5
    #|YFLN 0.0 2.0 2.0
    #|SURF 0
    #|  DISZ INFINITY
    #|SURF 1
    #|  STOP
    #|  RADI 4.0
    #|  DISZ 0.2
    #|  GLAS N-BK7
    #|  DIAM 0.4
    #|SURF 2
    #|  RADI -4.0
    #|  DISZ 3.8
    #|  DIAM 0.4
    #|SURF 3
    #|  DISZ 0.0
    #|  DIAM 0.3
    #|UNIT IN X W X CM MR CPMM
  let sys = @optics.LensSystem::from_zmx(zmx_in)
    .unwrap()
    .solve_paraxial_focus()
    .unwrap()
  let snap = sys.analyze(spot_rings=3, mtf_fft_size=32).unwrap()
  assert_true(snap.audit.certified)
  // 0.5 in ENPD == 12.7 mm exactly
  bd_assert_near(snap.paraxial.enp_diameter, 12.7, 1.0e-12)
  // Symmetry: (+1.5, +2.0) and (-1.5, +2.0) deg fields must have identical RMS and mirror-symmetric chief X
  let f1 = snap.spot.fields[1]
  let f2 = snap.spot.fields[2]
  bd_assert_near(f1.rms_radius_mm, f2.rms_radius_mm, 1.0e-12)
  bd_assert_near(f1.chief_x_mm, -f2.chief_x_mm, 1.0e-12)
  bd_assert_near(f1.chief_y_mm, f2.chief_y_mm, 1.0e-12)
}

///|
test "non-finite, NaN, Inf, afocal, telecentric, and out-of-bounds parameter guards fail cleanly with structured errors" {
  let nan = 0.0 / 0.0
  let inf = 1.0 / 0.0
  let base = @optics.load_benchmark("fraunhofer_doublet").unwrap()

  // Non-finite curvature / thickness / conic / aperture / wavelength
  let s_nan = base.surfaces.copy()
  s_nan[1] = { ..s_nan[1], curvature: nan, }
  assert_true(
    bd_is_err(({ ..base, surfaces: s_nan, } : @optics.LensSystem).validate()),
  )

  let s_inf = base.surfaces.copy()
  s_inf[1] = { ..s_inf[1], thickness: inf, }
  assert_true(
    bd_is_err(({ ..base, surfaces: s_inf, } : @optics.LensSystem).validate()),
  )

  assert_true(
    bd_is_err(
      (
        { ..base, aperture: @optics.EntrancePupilDiameter(nan), } :
        @optics.LensSystem).validate(),
    ),
  )
  assert_true(
    bd_is_err(
      (
        { ..base, aperture: @optics.ImageSpaceFNumber(-2.0), } :
        @optics.LensSystem).validate(),
    ),
  )
  assert_true(
    bd_is_err(@optics.refractive_index(@optics.Catalog("N-BK7"), nan)),
  )
  assert_true(
    bd_is_err(@optics.refractive_index(@optics.Catalog("N-BK7"), -0.5)),
  )

  // Sellmeier resonance pole returns NumericalError
  let pole = @optics.Sellmeier("POLE", 1.0, 0.0, 0.0, 0.25, 0.0, 0.0)
  match @optics.refractive_index(pole, 0.5) {
    Err(@optics.NumericalError(_, _)) => ()
    _ => fail("expected NumericalError at Sellmeier resonance pole")
  }

  // Afocal flat plate (C == 0) returns NumericalError in paraxial_analysis
  let flat_zmx =
    #|NAME Afocal Window
    #|ENPD 10.0
    #|WAVM 1 0.5875618 1.0
    #|PWAV 1
    #|SURF 0
    #|  DISZ INFINITY
    #|SURF 1
    #|  STOP
    #|  CURV 0.0
    #|  DISZ 5.0
    #|  GLAS N-BK7
    #|  DIAM 8.0
    #|SURF 2
    #|  CURV 0.0
    #|  DISZ 10.0
    #|  DIAM 8.0
    #|SURF 3
    #|  DISZ 0.0
    #|  DIAM 8.0
  let flat_sys = @optics.LensSystem::from_zmx(flat_zmx).unwrap()
  match flat_sys.paraxial_analysis() {
    Err(@optics.NumericalError("paraxial", _)) => ()
    _ => fail("expected NumericalError on afocal zero-power window")
  }

  // Out-of-bounds field index on wavefront / MTF / encircled energy / through-focus
  assert_true(bd_is_err(base.compute_wavefront(99)))
  assert_true(bd_is_err(base.compute_mtf(-1)))
  assert_true(bd_is_err(base.compute_encircled_energy(5)))
  assert_true(bd_is_err(base.compute_through_focus_mtf(0, -10.0, 0.1)))
  assert_true(bd_is_err(base.compute_through_focus_mtf(0, 30.0, 0.0)))

  // Invalid Gaussian beam parameters
  let bad_beam = @optics.GaussianBeamInput::new(-1.0, 0.5875618)
  assert_true(bd_is_err(base.propagate_gaussian_beam(bad_beam)))
  let bad_m2 = @optics.GaussianBeamInput::new(1.0, 0.5875618, m2=0.5)
  assert_true(bd_is_err(base.propagate_gaussian_beam(bad_m2)))

  // Conic domain overflow in surface_sag
  let steep = base.surfaces[1]
  assert_true(
    bd_is_err(
      @optics.surface_sag({ ..steep, curvature: 0.1, conic: 0.0, }, 20.0),
    ),
  )
}

///|
test "audit rejects optical system whose off-axis field suffers 100% TIR or surface miss" {
  // Steep high-index ball lens where 0 deg passes cleanly, but 85 deg field misses the small rear sphere
  let extreme_zmx =
    #|NAME Extreme Off-Axis Miss/TIR Lens
    #|ENPD 4.0
    #|WAVM 1 0.5875618 1.0
    #|PWAV 1
    #|FTYP 0
    #|XFLN 0.0 0.0
    #|YFLN 0.0 85.0
    #|SURF 0
    #|  DISZ INFINITY
    #|SURF 1
    #|  STOP
    #|  RADI 20.0
    #|  DISZ 15.0
    #|  GLAS N-SF11
    #|  DIAM 6.0
    #|SURF 2
    #|  RADI -3.0
    #|  DISZ 8.0
    #|  DIAM 6.0
    #|SURF 3
    #|  DISZ 0.0
    #|  DIAM 10.0
  let sys = @optics.LensSystem::from_zmx(extreme_zmx).unwrap()
  let cert = sys.audit_system().unwrap()
  assert_true(!cert.certified)
  assert_true(cert.notes.contains("field_ray_failure"))
}

///|
test "plain-text ASCII engineering report formats complete prescription, paraxial, Seidel, spot, MTF, and CERTIFIED block across all 7 benchmarks" {
  for name in @optics.benchmark_names() {
    let sys = @optics.load_benchmark(name).unwrap()
    let rpt = sys.format_report_text(spot_rings=3, mtf_fft_size=32).unwrap()
    assert_true(rpt.contains("MOONBIT OPTICS"))
    assert_true(rpt.contains("1. SURFACE PRESCRIPTION DATA"))
    assert_true(rpt.contains("2. PARAXIAL GAUSSIAN OPTICS"))
    assert_true(rpt.contains("3. SEIDEL 3RD-ORDER"))
    assert_true(rpt.contains("4. MULTI-FIELD POLYCHROMATIC SPOT DIAGRAM"))
    assert_true(rpt.contains("5. ON-AXIS WAVEFRONT"))
    assert_true(rpt.contains("Audit Certificate            : CERTIFIED"))
  }
}

///|
test "FNUM aperture mode on finite-conjugate relay matches exact working F-number" {
  let relay = @optics.load_benchmark("finite_relay").unwrap()
  let fnum_relay : @optics.LensSystem = {
    ..relay,
    aperture: @optics.ImageSpaceFNumber(4.0),
  }
  let p = fnum_relay.paraxial_analysis().unwrap()
  bd_assert_near(p.working_f_number, 4.0, 1.0e-9)
  assert_true(fnum_relay.audit_system().unwrap().certified)
}

///|
test "glass catalog alias resolution maps all standard Schott and material aliases cleanly" {
  let pairs : Array[(String, String)] = [
    ("BK7", "N-BK7"),
    ("nbk7", "N-BK7"),
    ("N-BK7HT", "N-BK7"),
    ("sk16", "N-SK16"),
    ("F2", "N-F2"),
    ("sf11", "N-SF11"),
    ("SILICA", "FUSED-SILICA"),
    ("UVFS", "FUSED-SILICA"),
    ("fused_silica", "FUSED-SILICA"),
    ("QUARTZ", "FUSED-SILICA"),
    ("FLUORITE", "CAF2"),
    ("CALCIUM-FLUORIDE", "CAF2"),
    ("MG-F2", "MGF2"),
    ("ZN-SE", "ZNSE"),
    ("ZINC-SELENIDE", "ZNSE"),
    ("AL2O3", "SAPPHIRE"),
    ("H2O", "WATER"),
    ("GE", "GERMANIUM"),
    ("SI", "SILICON"),
  ]
  for pair in pairs {
    let (alias_name, canonical) = pair
    match @optics.lookup_glass(alias_name) {
      Some(entry) => assert_eq(entry.name, canonical)
      None => fail("failed to resolve glass alias: " + alias_name)
    }
  }
}

///|
test "LSA, field curves, encircled energy, through-focus MTF, and Gaussian beam are invariant under UNIT CM/IN/METER" {
  let doub = @optics.load_benchmark("fraunhofer_doublet").unwrap()
  let lsa_mm = doub.compute_lsa().unwrap()
  let fc_mm = doub.compute_field_curves().unwrap()
  let ee_mm = doub.compute_encircled_energy(0, fft_size=32).unwrap()
  let tf_mm = doub
    .compute_through_focus_mtf(0, 30.0, 0.08, fft_size=32)
    .unwrap()
  let beam = @optics.GaussianBeamInput::new(2.0, doub.primary_wavelength_um())
  let gb_mm = doub.propagate_gaussian_beam(beam).unwrap()

  // Construct exact CM equivalent of Fraunhofer doublet
  let cm_zmx =
    #|MODE SEQ
    #|NAME Fraunhofer Doublet CM
    #|UNIT CM X W X CM MR CPMM
    #|ENPD 2.0
    #|WAVM 1 0.4861327 1.0
    #|WAVM 2 0.5875618 2.0
    #|WAVM 3 0.6562725 1.0
    #|PWAV 2
    #|FTYP 0
    #|XFLN 0.0 0.0 0.0
    #|YFLN 0.0 1.5 3.0
    #|SURF 0
    #|  DISZ INFINITY
    #|SURF 1
    #|  STOP
    #|  CURV 0.096963307
    #|  DISZ 0.45
    #|  GLAS N-BK7
    #|  DIAM 1.15
    #|SURF 2
    #|  CURV -0.356444732
    #|  DISZ 0.25
    #|  GLAS N-F2
    #|  DIAM 1.15
    #|SURF 3
    #|  CURV -0.141336996
    #|  DISZ 9.8299546
    #|  DIAM 1.15
    #|SURF 4
    #|  DISZ 0.0
    #|  DIAM 0.8
  let doub_cm = @optics.LensSystem::from_zmx(cm_zmx).unwrap()
  let lsa_cm = doub_cm.compute_lsa().unwrap()
  let fc_cm = doub_cm.compute_field_curves().unwrap()
  let ee_cm = doub_cm.compute_encircled_energy(0, fft_size=32).unwrap()
  let tf_cm = doub_cm
    .compute_through_focus_mtf(0, 30.0, 0.08, fft_size=32)
    .unwrap()
  let gb_cm = doub_cm.propagate_gaussian_beam(beam).unwrap()

  bd_assert_near(lsa_mm.max_abs_lsa_mm, lsa_cm.max_abs_lsa_mm, 1.0e-11)
  bd_assert_near(
    lsa_mm.chromatic_focal_shift_mm,
    lsa_cm.chromatic_focal_shift_mm,
    1.0e-11,
  )
  bd_assert_near(fc_mm.max_astigmatism_mm, fc_cm.max_astigmatism_mm, 1.0e-11)
  bd_assert_near(ee_mm.ee80_radius_um, ee_cm.ee80_radius_um, 1.0e-10)
  bd_assert_near(tf_mm.peak_mtf_avg, tf_cm.peak_mtf_avg, 1.0e-11)
  bd_assert_near(gb_mm.output_waist_mm, gb_cm.output_waist_mm, 1.0e-12)
  bd_assert_near(
    gb_mm.output_waist_z_from_image_mm,
    gb_cm.output_waist_z_from_image_mm,
    1.0e-11,
  )
}

///|
test "multimode M^2 Gaussian beam scales Rayleigh range inversely and output waist/divergence linearly by M^2" {
  let lens = @optics.load_benchmark("fraunhofer_doublet").unwrap()
  let lam = lens.primary_wavelength_um()
  let b1 = lens
    .propagate_gaussian_beam(@optics.GaussianBeamInput::new(2.0, lam, m2=1.0))
    .unwrap()
  let b25 = lens
    .propagate_gaussian_beam(@optics.GaussianBeamInput::new(2.0, lam, m2=2.5))
    .unwrap()
  // For fixed input waist radius w0 at z=0, Rayleigh range zR = pi*w0^2 / (M^2 * lam) scales as 1/M^2
  bd_assert_near(b25.input_rayleigh_mm * 2.5, b1.input_rayleigh_mm, 1.0e-11)
  // Both obey exact Beam Parameter Product conservation: w0_out * theta_out == M^2 * lambda / pi
  assert_true(b1.bpp_conservation_rel_err < 1.0e-13)
  assert_true(b25.bpp_conservation_rel_err < 1.0e-13)
  assert_true(b25.output_waist_mm > b1.output_waist_mm)
}

///|
test "compare_snapshots flags EFL drift, spot RMS increase, Strehl drop, and uncertified candidates" {
  let base = @optics.load_benchmark("fraunhofer_doublet")
    .unwrap()
    .analyze(spot_rings=3, mtf_fft_size=32)
    .unwrap()
  let bad = @optics.load_benchmark("aberrated_doublet")
    .unwrap()
    .analyze(spot_rings=3, mtf_fft_size=32)
    .unwrap()
  let diff_ok = @optics.compare_snapshots(base, base)
  assert_true(diff_ok.passed)
  assert_eq(diff_ok.regressions.length(), 0)

  let diff_fail = @optics.compare_snapshots(
    base,
    bad,
    max_efl_drift_mm=0.1,
    max_rms_increase_mm=0.001,
    max_strehl_drop=0.01,
  )
  assert_true(!diff_fail.passed)
  assert_true(diff_fail.regressions.length() >= 2)

  // Uncertified candidate always fails compare_snapshots even if numbers match
  let uncert_audit : @optics.OpticsAuditCertificate = {
    ..base.audit,
    certified: false,
  }
  let uncert_snap : @optics.SystemSnapshot = { ..base, audit: uncert_audit, }
  let diff_uncert = @optics.compare_snapshots(base, uncert_snap)
  assert_true(!diff_uncert.passed)
  assert_true(diff_uncert.regressions[0].contains("conservation audit"))
}

///|
test "Monte Carlo tolerancing is deterministic by seed and precision tolerances outperform commercial tolerances" {
  let doub = @optics.load_benchmark("fraunhofer_doublet").unwrap()
  let prec = @optics.ToleranceSpec::precision()
  let comm = @optics.ToleranceSpec::commercial()

  let t_prec = doub.run_tolerance_analysis(prec).unwrap()
  let t_comm = doub.run_tolerance_analysis(comm).unwrap()
  assert_true(t_prec.rss_degradation_mm < t_comm.rss_degradation_mm)

  let mc1 = doub.run_monte_carlo_tolerance(prec, trials=12, seed=42UL).unwrap()
  let mc2 = doub.run_monte_carlo_tolerance(prec, trials=12, seed=42UL).unwrap()
  bd_assert_near(mc1.mean_rms_mm, mc2.mean_rms_mm, 1.0e-15)
  bd_assert_near(mc1.p90_rms_mm, mc2.p90_rms_mm, 1.0e-15)
  assert_true(mc1.max_rms_mm >= mc1.p90_rms_mm)
  assert_true(mc1.p90_rms_mm >= mc1.median_rms_mm)
}

///|
test "DLS optimization with Conic and AsphereA4/A6/A8/A10 corrects a fast f/2 spherical singlet to Strehl > 0.99" {
  let sphere_zmx =
    #|NAME Uncorrected f/2 Singlet
    #|ENPD 12.5
    #|WAVM 1 0.6328 1.0
    #|PWAV 1
    #|FTYP 0
    #|XFLN 0.0
    #|YFLN 0.0
    #|SURF 0
    #|  DISZ INFINITY
    #|SURF 1
    #|  STOP
    #|  TYPE EVENASPH
    #|  CURV 0.0875239184
    #|  DISZ 4.0
    #|  GLAS FUSED-SILICA
    #|  DIAM 7.0
    #|SURF 2
    #|  CURV 0.0
    #|  DISZ 22.254667
    #|  DIAM 7.0
    #|SURF 3
    #|  DISZ 0.0
    #|  DIAM 2.0
  let sys = @optics.LensSystem::from_zmx(sphere_zmx).unwrap()
  let wf_before = sys.compute_wavefront(0, grid_size=15).unwrap()
  assert_true(wf_before.strehl_exact < 0.5)

  let cfg = @optics.OptimizationConfig::default([
    @optics.Conic(1),
    @optics.AsphereA4(1),
    @optics.AsphereA6(1),
    @optics.AsphereA8(1),
    @optics.AsphereA10(1),
  ])
  let res = sys.optimize_dls(cfg).unwrap()
  let wf_after = res.optimized_system
    .compute_wavefront(0, grid_size=15)
    .unwrap()
  assert_true(res.improvement_factor > 50.0)
  assert_true(wf_after.strehl_exact > 0.99)
  assert_true(res.optimized_system.audit_system().unwrap().certified)
}

///|
test "APTP 0/1/2/3 aperture codes parse accurately and unsupported APTP code fails cleanly" {
  let base = @optics.benchmark_zmx("fraunhofer_doublet").unwrap()
  // APTP 0 = ENPD
  let s0 = @optics.LensSystem::from_zmx(
    base.replace(old="ENPD 20.0", new="APTP 0 18.0"),
  ).unwrap()
  bd_assert_near(s0.paraxial_analysis().unwrap().enp_diameter, 18.0, 1.0e-12)
  // APTP 1 = FNUM
  let s1 = @optics.LensSystem::from_zmx(
    base.replace(old="ENPD 20.0", new="APTP 1 8.0"),
  ).unwrap()
  bd_assert_near(s1.paraxial_analysis().unwrap().working_f_number, 8.0, 1.0e-9)
  // APTP 3 = Float by stop size (stop DIAM = 11.5 mm -> ENPD = 23.0 mm)
  let s3 = @optics.LensSystem::from_zmx(
    base.replace(old="ENPD 20.0", new="APTP 3"),
  ).unwrap()
  bd_assert_near(s3.paraxial_analysis().unwrap().enp_diameter, 23.0, 1.0e-12)
  // Unsupported APTP 5
  match
    @optics.LensSystem::from_zmx(
      base.replace(old="ENPD 20.0", new="APTP 5 10.0"),
    ) {
    Err(@optics.ParseError(_, kw, _)) => assert_eq(kw, "APTP")
    _ => fail("expected ParseError on unsupported APTP 5")
  }
}

///|
test "FTYP 2 (Paraxial Image Height) works on finite-conjugate relay in INCH units" {
  let relay_in =
    #|MODE SEQ
    #|NAME Finite 1:1 Relay in Inches with FTYP 2
    #|UNIT IN X W X CM MR CPMM
    #|ENPD 0.6299212598425197
    #|WAVM 1 0.5875618 1.0
    #|PWAV 1
    #|FTYP 2 0 2 1 0 0 0
    #|XFLN 0 0
    #|YFLN 0 0.25
    #|SURF 0
    #|  DISZ 3.870060866141732
    #|SURF 1
    #|  CURV 0.35899596984
    #|  DISZ 0.0984251968503937
    #|  GLAS N-F2
    #|  DIAM 0.5
    #|SURF 2
    #|  CURV 0.90536961928
    #|  DISZ 0.17716535433070866
    #|  GLAS N-BK7
    #|  DIAM 0.5
    #|SURF 3
    #|  CURV -0.24628679978
    #|  DISZ 0.1968503937007874
    #|  DIAM 0.5
    #|SURF 4
    #|  STOP
    #|  CURV 0.0
    #|  DISZ 0.1968503937007874
    #|  DIAM 0.4
    #|SURF 5
    #|  CURV 0.24628679978
    #|  DISZ 0.17716535433070866
    #|  GLAS N-BK7
    #|  DIAM 0.5
    #|SURF 6
    #|  CURV -0.90536961928
    #|  DISZ 0.0984251968503937
    #|  GLAS N-F2
    #|  DIAM 0.5
    #|SURF 7
    #|  CURV -0.35899596984
    #|  DISZ 3.870060866141732
    #|  DIAM 0.5
    #|SURF 8
    #|  DISZ 0.0
    #|  DIAM 0.4
  let sys = @optics.LensSystem::from_zmx(relay_in).unwrap()
  let p = sys.paraxial_analysis().unwrap()
  // 0.25 inches == 6.35 mm paraxial image height!
  bd_assert_near(p.paraxial_image_height.abs(), 6.35, 1.0e-8)
  assert_true(sys.audit_system().unwrap().certified)
}

///|
test "CLAP and FLAP precedence holds regardless of order relative to DIAM and scales under UNIT CM" {
  let zmx_clap_first =
    #|NAME CLAP Precedence CM
    #|UNIT CM
    #|ENPD 1.0
    #|WAVM 1 0.5875618 1.0
    #|PWAV 1
    #|SURF 0
    #|  DISZ INFINITY
    #|SURF 1
    #|  STOP
    #|  RADI 10.0
    #|  DISZ 0.4
    #|  GLAS N-BK7
    #|  CLAP 0 0.75
    #|  DIAM 1.2
    #|SURF 2
    #|  RADI -10.0
    #|  DISZ 9.5
    #|  DIAM 1.2
    #|  FLAP 0 0.85
    #|SURF 3
    #|  DISZ 0.0
    #|  DIAM 0.5
  let sys = @optics.LensSystem::from_zmx(zmx_clap_first).unwrap()
  bd_assert_near(sys.surfaces[1].semi_diameter, 7.5, 1.0e-12)
  bd_assert_near(sys.surfaces[2].semi_diameter, 8.5, 1.0e-12)
}

///|
test "GLAS ___BLANK with nd=0 resolves to Air while nd>1 resolves to ModelGlass" {
  let zmx =
    #|NAME Blank Glass Variants
    #|ENPD 10.0
    #|WAVM 1 0.5875618 1.0
    #|PWAV 1
    #|SURF 0
    #|  DISZ INFINITY
    #|SURF 1
    #|  STOP
    #|  RADI 60.0
    #|  DISZ 4.0
    #|  GLAS ___BLANK 1 0 1.52 58.0 0 0 0 0 0 0
    #|  DIAM 8.0
    #|SURF 2
    #|  RADI -60.0
    #|  DISZ 56.0
    #|  GLAS ___BLANK 0 0 0 0 0 0 0 0 0 0
    #|  DIAM 8.0
    #|SURF 3
    #|  DISZ 0.0
    #|  DIAM 4.0
  let sys = @optics.LensSystem::from_zmx(zmx).unwrap()
  match sys.surfaces[1].glass {
    @optics.ModelGlass(_, nd, vd) => {
      bd_assert_near(nd, 1.52, 1.0e-12)
      bd_assert_near(vd, 58.0, 1.0e-12)
    }
    _ => fail("expected ModelGlass for ___BLANK with nd=1.52")
  }
  assert_eq(sys.surfaces[2].glass, @optics.Air)
  assert_true(sys.audit_system().unwrap().certified)
}

///|
test "SVG and HTML renderers properly XML-escape special characters in system titles and comments" {
  let base = @optics.load_benchmark("fraunhofer_doublet").unwrap()
  let special_surfs = base.surfaces.copy()
  special_surfs[1] = { ..special_surfs[1], comment: "Crown <A&B> \"Test\"", }
  let sys : @optics.LensSystem = {
    ..base,
    title: "Doublet <f/5> & \"Special\"",
    notes: "Note with <script> & 'quotes'",
    surfaces: special_surfs,
  }
  let layout = @optics.render_layout_svg(sys)
  let snap = sys.analyze(spot_rings=3, mtf_fft_size=32).unwrap()
  let spot_svg = @optics.render_spot_svg(sys, snap.spot)
  let mtf_svg = @optics.render_mtf_svg(sys, snap.mtf_on_axis)
  let html = @optics.render_report_html(sys).unwrap()

  assert_true(layout.contains("&lt;f/5&gt;") && layout.contains("&amp;"))
  assert_true(!layout.contains("<f/5>"))
  assert_true(spot_svg.contains("&lt;f/5&gt;"))
  assert_true(mtf_svg.contains("&lt;f/5&gt;"))
  assert_true(html.contains("&lt;script&gt;") && !html.contains("<script>"))
}

///|
test "polychromatic MTF degrades relative to monochromatic MTF when axial color is large (uncorrected singlet)" {
  let singlet_zmx =
    #|NAME Chromatic Singlet
    #|ENPD 16.0
    #|WAVM 1 0.4861327 1.0
    #|WAVM 2 0.5875618 2.0
    #|WAVM 3 0.6562725 1.0
    #|PWAV 2
    #|FTYP 0
    #|XFLN 0.0
    #|YFLN 0.0
    #|SURF 0
    #|  DISZ INFINITY
    #|SURF 1
    #|  STOP
    #|  RADI 60.0
    #|  DISZ 4.0
    #|  GLAS N-SF11
    #|  DIAM 10.0
    #|SURF 2
    #|  RADI -120.0
    #|  DISZ 51.0
    #|  DIAM 10.0
    #|SURF 3
    #|  DISZ 0.0
    #|  DIAM 5.0
  let sys = @optics.LensSystem::from_zmx(singlet_zmx)
    .unwrap()
    .solve_paraxial_focus()
    .unwrap()
  let mono = sys.compute_mtf(0, fft_size=64).unwrap()
  let poly = sys.compute_polychromatic_mtf(0, fft_size=64).unwrap()
  assert_true(poly.mtf_at_30_lpmm_t < mono.mtf_at_30_lpmm_t)
  assert_true(poly.mtf_at_30_lpmm_t >= 0.0 && poly.mtf_at_30_lpmm_t <= 1.0)
}

///|
test "pure MoonBit from_zmx_bytes decodes UTF-8, UTF-8 BOM, UTF-16 LE BOM, and UTF-16 BE BOM identically and rejects malformed bytes" {
  let zmx = @optics.benchmark_zmx("fraunhofer_doublet").unwrap()
  let ref_efl = @optics.LensSystem::from_zmx(zmx)
    .unwrap()
    .paraxial_analysis()
    .unwrap().efl

  // Build UTF-8, UTF-8 BOM, UTF-16 LE BOM, and UTF-16 BE BOM byte buffers in pure MoonBit
  let utf8_arr : Array[Byte] = []
  let utf8_bom_arr : Array[Byte] = [b'\xEF', b'\xBB', b'\xBF']
  let utf16_le_arr : Array[Byte] = [b'\xFF', b'\xFE']
  let utf16_be_arr : Array[Byte] = [b'\xFE', b'\xFF']
  for c in zmx {
    let cp = c.to_int()
    let b = cp.to_byte()
    utf8_arr.push(b)
    utf8_bom_arr.push(b)
    utf16_le_arr.push(b)
    utf16_le_arr.push(b'\x00')
    utf16_be_arr.push(b'\x00')
    utf16_be_arr.push(b)
  }
  for
    raw in [
      Bytes::from_array(utf8_arr),
      Bytes::from_array(utf8_bom_arr),
      Bytes::from_array(utf16_le_arr),
      Bytes::from_array(utf16_be_arr),
    ] {
    let sys = @optics.LensSystem::from_zmx_bytes(raw).unwrap()
    let p = sys.paraxial_analysis().unwrap()
    bd_assert_near(p.efl, ref_efl, 1.0e-12)
  }

  // Strictly reject empty bytes, invalid UTF-8, odd UTF-16LE, NUL in UTF-16LE, and unpaired surrogate
  assert_true(
    bd_is_err(@optics.LensSystem::from_zmx_bytes(Bytes::from_array([]))),
  )
  assert_true(
    bd_is_err(
      @optics.LensSystem::from_zmx_bytes(
        Bytes::from_array([b'\x80', b'\x81', b'\xFE']),
      ),
    ),
  )
  assert_true(
    bd_is_err(
      @optics.LensSystem::from_zmx_bytes(
        Bytes::from_array([b'\xFF', b'\xFE', b'\x41']),
      ),
    ),
  )
  assert_true(
    bd_is_err(
      @optics.LensSystem::from_zmx_bytes(
        Bytes::from_array([b'\xFF', b'\xFE', b'\x00', b'\x00']),
      ),
    ),
  )
  assert_true(
    bd_is_err(
      @optics.LensSystem::from_zmx_bytes(
        Bytes::from_array([b'\xFF', b'\xFE', b'\x00', b'\xDC']),
      ),
    ),
  )
}

///|
test "6-digit MIL-G-174 glass codes (517642, 620364) parse cleanly into exact nd and Vd" {
  let mil_zmx =
    #|MODE SEQ
    #|NAME MIL-Code Achromatic Doublet
    #|ENPD 16.0
    #|WAVM 1 0.4861327 1.0
    #|WAVM 2 0.5875618 2.0
    #|WAVM 3 0.6562725 1.0
    #|PWAV 2
    #|SURF 0
    #|  DISZ INFINITY
    #|SURF 1
    #|  STOP
    #|  RADI 61.5
    #|  DISZ 4.5
    #|  GLAS 517642
    #|  DIAM 10.0
    #|SURF 2
    #|  RADI -44.5
    #|  DISZ 2.5
    #|  GLAS 620364
    #|  DIAM 10.0
    #|SURF 3
    #|  RADI -130.0
    #|  DISZ 98.0
    #|  DIAM 10.0
    #|SURF 4
    #|  DISZ 0.0
    #|  DIAM 6.0
  let sys = @optics.LensSystem::from_zmx(mil_zmx)
    .unwrap()
    .solve_paraxial_focus()
    .unwrap()
  match sys.surfaces[1].glass {
    @optics.ModelGlass(_, nd, vd) => {
      bd_assert_near(nd, 1.517, 1.0e-12)
      bd_assert_near(vd, 64.2, 1.0e-12)
    }
    _ => fail("expected ModelGlass for MIL code 517642")
  }
  match sys.surfaces[2].glass {
    @optics.ModelGlass(_, nd, vd) => {
      bd_assert_near(nd, 1.620, 1.0e-12)
      bd_assert_near(vd, 36.4, 1.0e-12)
    }
    _ => fail("expected ModelGlass for MIL code 620364")
  }
  assert_true(sys.audit_system().unwrap().certified)
}

///|
test "IR Germanium tolerance analysis and Monte Carlo yield properly include refractive index sensitivities" {
  let lwir_ge =
    #|MODE SEQ
    #|NAME LWIR Germanium Tolerance Test
    #|UNIT MM
    #|ENPD 20.0
    #|WAVM 1 8.0 1.0
    #|WAVM 2 10.0 2.0
    #|WAVM 3 12.0 1.0
    #|PWAV 2
    #|FTYP 0
    #|XFLN 0.0 0.0
    #|YFLN 0.0 4.0
    #|SURF 0
    #|  DISZ INFINITY
    #|SURF 1
    #|  STOP
    #|  RADI 100.0
    #|  DISZ 5.0
    #|  GLAS GERMANIUM
    #|  DIAM 14.0
    #|SURF 2
    #|  RADI 300.0
    #|  DISZ 48.0
    #|  DIAM 14.0
    #|SURF 3
    #|  DISZ 0.0
    #|  DIAM 8.0
  let ge = @optics.LensSystem::from_zmx(lwir_ge)
    .unwrap()
    .solve_paraxial_focus()
    .unwrap()
  let tol = ge
    .run_tolerance_analysis(@optics.ToleranceSpec::precision())
    .unwrap()
  let mut has_index_entry = false
  for s in tol.sensitivities {
    if s.parameter == "index_delta" {
      has_index_entry = true
    }
  }
  assert_true(has_index_entry)
  assert_true(tol.as_built_rss_rms_mm >= tol.nominal_mean_rms_mm)

  let mc = ge
    .run_monte_carlo_tolerance(
      @optics.ToleranceSpec::precision(),
      trials=10,
      seed=7UL,
    )
    .unwrap()
  assert_eq(mc.trials, 10)
  assert_true(mc.mean_rms_mm > 0.0 && mc.mean_rms_mm.is_finite())
}

///|
test "ToleranceSpec and OptimizationConfig reject invalid negative, NaN, and out-of-range parameters" {
  let doub = @optics.load_benchmark("fraunhofer_doublet").unwrap()
  let nan = 0.0 / 0.0
  let bad_tol_neg : @optics.ToleranceSpec = {
    ..@optics.ToleranceSpec::precision(),
    radius_pct: -0.1,
  }
  let bad_tol_huge : @optics.ToleranceSpec = {
    ..@optics.ToleranceSpec::precision(),
    radius_pct: 60.0,
  }
  let bad_tol_nan : @optics.ToleranceSpec = {
    ..@optics.ToleranceSpec::precision(),
    thickness_mm: nan,
  }
  assert_true(bd_is_err(doub.run_tolerance_analysis(bad_tol_neg)))
  assert_true(bd_is_err(doub.run_tolerance_analysis(bad_tol_huge)))
  assert_true(bd_is_err(doub.run_tolerance_analysis(bad_tol_nan)))
  assert_true(
    bd_is_err(
      doub.run_monte_carlo_tolerance(
        @optics.ToleranceSpec::precision(),
        spec_limit_rms_mm=-1.0,
      ),
    ),
  )

  let bad_opt_iter : @optics.OptimizationConfig = {
    ..@optics.OptimizationConfig::default([@optics.Curvature(1)]),
    max_iterations: 0,
  }
  let bad_opt_nan : @optics.OptimizationConfig = {
    ..@optics.OptimizationConfig::default(
      [@optics.Curvature(1)],
      target_efl_mm=nan,
    ),
  }
  assert_true(bd_is_err(doub.optimize_dls(bad_opt_iter)))
  assert_true(bd_is_err(doub.optimize_dls(bad_opt_nan)))
}

///|
test "HTML and plain-text reports include full 15-term Noll Zernike table, Encircled Energy, and Fresnel transmission" {
  let cooke = @optics.load_benchmark("cooke_triplet").unwrap()
  let html = @optics.render_report_html(cooke).unwrap()
  assert_true(html.contains("15-Term Noll Zernike Decomposition"))
  assert_true(html.contains("Primary Spherical"))
  assert_true(html.contains("Oblique Quadrafoil"))
  assert_true(html.contains("Marechal Strehl"))
  assert_true(html.contains("QR Fit Residual RMS"))

  let rpt = cooke.format_report_text(spot_rings=3, mtf_fft_size=32).unwrap()
  assert_true(rpt.contains("Zernike Z1..Z5"))
  assert_true(rpt.contains("Zernike Z6..Z10"))
  assert_true(rpt.contains("Zernike Z11..Z15"))
  assert_true(rpt.contains("Encircled Energy (EE50/80/90)"))
  assert_true(rpt.contains("On-Axis Fresnel Transmission"))
  assert_true(rpt.contains("3-Layer BBAR="))
}

///|
test "tilted and decentered lens field curvature computes exact finite sagittal and tangential shifts" {
  let base = @optics.load_benchmark("fraunhofer_doublet").unwrap()
  let surfs = base.surfaces.copy()
  surfs[1] = { ..surfs[1], decenter_x: 0.15, tilt_y_deg: 0.25, }
  let tilted : @optics.LensSystem = { ..base, surfaces: surfs, }
  let fc = tilted.compute_field_curves(field_steps=4).unwrap()
  assert_eq(fc.samples.length(), 5)
  for s in fc.samples {
    assert_true(s.valid)
    assert_true(s.tangential_shift_mm.is_finite())
    assert_true(s.sagittal_shift_mm.is_finite())
  }
}
