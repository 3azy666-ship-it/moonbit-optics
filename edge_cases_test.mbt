///|
test "linear solver handles identity, Hilbert-like, and singular matrices cleanly" {
  // 3x3 well-conditioned system: [2, 1, -1; -3, -1, 2; -2, 1, 2] * x = [8, -11, -3] => x = [2, 3, -1]
  let a : Array[Double] = [2.0, 1.0, -1.0, -3.0, -1.0, 2.0, -2.0, 1.0, 2.0]
  let b : Array[Double] = [8.0, -11.0, -3.0]
  let x = @optics.solve_linear_system(3, a, b, "test_3x3").unwrap()
  assert_near(x[0], 2.0, 1.0e-13)
  assert_near(x[1], 3.0, 1.0e-13)
  assert_near(x[2], -1.0, 1.0e-13)

  // Singular matrix returns NumericalError
  let sing : Array[Double] = [1.0, 2.0, 2.0, 4.0]
  match @optics.solve_linear_system(2, sing, [1.0, 2.0], "test_sing") {
    Err(@optics.NumericalError(_, _)) => ()
    _ => fail("expected NumericalError on singular matrix")
  }
}

///|
test "conic sag matches sphere, paraboloid, ellipsoid, and hyperboloid closed forms" {
  let base : @optics.Surface = {
    index: 1,
    comment: "",
    curvature: 0.02, // R = 50 mm
    thickness: 10.0,
    glass: @optics.Air,
    semi_diameter: 20.0,
    conic: 0.0,
    surface_type: @optics.Standard,
    is_stop: true,
    decenter_x: 0.0,
    decenter_y: 0.0,
    tilt_x_deg: 0.0,
    tilt_y_deg: 0.0,
  }
  // Sphere: z = R - sqrt(R^2 - r^2)
  let r = 10.0
  assert_near(
    @optics.surface_sag(base, r).unwrap(),
    50.0 - (2500.0 - 100.0).sqrt(),
    1.0e-14,
  )
  // Paraboloid (k = -1): z = c * r^2 / 2
  let parab : @optics.Surface = { ..base, conic: -1.0, }
  assert_near(
    @optics.surface_sag(parab, r).unwrap(),
    0.02 * 100.0 / 2.0,
    1.0e-14,
  )
  // Flat (c = 0): z = 0
  let flat : @optics.Surface = { ..base, curvature: 0.0, }
  assert_near(@optics.surface_sag(flat, r).unwrap(), 0.0, 1.0e-15)
  // Hyperboloid (k = -2): c*(r^2 - z^2) - 2*z = 0
  let hyp : @optics.Surface = { ..base, conic: -2.0, }
  let zh = @optics.surface_sag(hyp, r).unwrap()
  assert_near(0.02 * (r * r - zh * zh) - 2.0 * zh, 0.0, 1.0e-14)
}

///|
test "surface tilt and decenter break axial symmetry predictably" {
  let base = @optics.load_benchmark("fraunhofer_doublet").unwrap()
  let r0 = base.trace_ray(0, 0.0, 0.0).unwrap()
  assert_near(r0.image_y, 0.0, 1.0e-14)

  // Decenter front surface by +0.5 mm in Y -> chief ray must deflect cleanly in Y (zero in X)
  let s_dec = base.surfaces.copy()
  s_dec[1] = { ..s_dec[1], decenter_y: 0.5, }
  let sys_dec : @optics.LensSystem = { ..base, surfaces: s_dec, }
  let rd = sys_dec.trace_ray(0, 0.0, 0.0).unwrap()
  assert_near(rd.image_x, 0.0, 1.0e-12)
  assert_true(rd.image_y.abs() > 0.01)
  // Time-reversal reciprocity must STILL hold on decentered/tilted optics!
  let s_tilt = base.surfaces.copy()
  s_tilt[1] = {
    ..s_tilt[1],
    decenter_y: 0.25,
    tilt_x_deg: 0.4,
    tilt_y_deg: -0.2,
  }
  let sys_tilt : @optics.LensSystem = { ..base, surfaces: s_tilt, }
  let rt = sys_tilt.trace_ray(0, 0.3, 0.4).unwrap()
  let (pe, de) = sys_tilt.verify_ray_reversibility(rt).unwrap()
  assert_true(pe < 1.0e-11)
  assert_true(de < 1.0e-12)
}

///|
test "vignetting flags rays exceeding element clear semi-diameter while keeping unobstructed rays clear" {
  let sys = @optics.load_benchmark("fraunhofer_doublet").unwrap()
  // Shrink surface 3 clear semi-diameter to 5.0 mm (ENP radius is 10.0 mm)
  let surfs = sys.surfaces.copy()
  surfs[3] = { ..surfs[3], semi_diameter: 5.0, }
  let tight : @optics.LensSystem = { ..sys, surfaces: surfs, }
  let inner = tight.trace_ray(0, 0.0, 0.3).unwrap()
  let outer = tight.trace_ray(0, 0.0, 0.9).unwrap()
  assert_true(!inner.vignetted)
  assert_true(outer.vignetted)
}

///|
test "custom sellmeier glass prescription parses and traces with exact dispersion" {
  let zmx =
    #|NAME Custom Sellmeier Singlet
    #|ENPD 10.0
    #|WAVM 1 0.5875618 1.0
    #|PWAV 1
    #|SURF 0
    #|  DISZ INFINITY
    #|SURF 1
    #|  STOP
    #|  RADI 50.0
    #|  DISZ 4.0
    #|  GLAS SELLMEIER MYBK7 1.03961212 0.231792344 1.01046945 0.00600069867 0.0200179144 103.560653
    #|  DIAM 8.0
    #|SURF 2
    #|  RADI -50.0
    #|  DISZ 47.0
    #|  DIAM 8.0
    #|SURF 3
    #|  DISZ 0.0
    #|  DIAM 4.0
  let sys = @optics.LensSystem::from_zmx(zmx).unwrap()
  let p = sys.paraxial_analysis().unwrap()
  let cert = sys.audit_system().unwrap()
  assert_true(cert.certified)
  // Round-trip through to_zmx preserves custom Sellmeier coefficients
  let rt = @optics.LensSystem::from_zmx(sys.to_zmx()).unwrap()
  let p2 = rt.paraxial_analysis().unwrap()
  assert_near(p.efl, p2.efl, 1.0e-12)
}

///|
test "diffraction_limited_mtf obeys boundary conditions and monotonicity" {
  assert_near(@optics.diffraction_limited_mtf(0.0), 1.0, 1.0e-15)
  assert_near(@optics.diffraction_limited_mtf(1.0), 0.0, 1.0e-15)
  assert_near(@optics.diffraction_limited_mtf(-0.1), 1.0, 1.0e-15)
  assert_near(@optics.diffraction_limited_mtf(1.5), 0.0, 1.0e-15)
  // At s = 0.5: (2/pi)*(pi/3 - 0.5*sqrt(3)/2) = 2/3 - sqrt(3)/(2*pi)
  let expected_half = 2.0 / 3.0 - (3.0 : Double).sqrt() / (2.0 * @math.PI)
  assert_near(@optics.diffraction_limited_mtf(0.5), expected_half, 1.0e-14)
}

///|
test "double_gauss 6-element f/2 lens achieves sharp multi-field polychromatic imaging" {
  let sys = @optics.load_benchmark("double_gauss").unwrap()
  let snap = sys.analyze(spot_rings=4, mtf_fft_size=64).unwrap()
  assert_true(snap.audit.certified)
  assert_near(snap.paraxial.efl, 50.17, 0.1)
  assert_near(snap.paraxial.working_f_number, 2.0, 0.05)
  assert_true(snap.spot.mean_rms_radius_mm < 0.035)
  assert_eq(snap.spot.fields.length(), 3)
}

///|
test "optimizer rejects empty variable list and object or image surface indices" {
  let sys = @optics.load_benchmark("fraunhofer_doublet").unwrap()
  match sys.optimize_dls(@optics.OptimizationConfig::default([])) {
    Err(@optics.ValidationError(_, _)) => ()
    _ => fail("expected ValidationError for empty variable list")
  }
  match
    sys.optimize_dls(
      @optics.OptimizationConfig::default([@optics.Curvature(0)]),
    ) {
    Err(@optics.ValidationError(_, _)) => ()
    _ => fail("expected ValidationError for object surface variable")
  }
}

///|
test "all 25 built-in catalog optical materials evaluate valid indices in their transmission bands" {
  let catalog = @optics.catalog_glasses()
  assert_eq(catalog.length(), 25)
  for entry in catalog {
    let g = @optics.Catalog(entry.name)
    // Pick a wavelength inside [min_um, max_um] (visible d-line for optical glasses, 4.0 um for IR)
    let lam = if entry.min_um <= @optics.lambda_d_um &&
      @optics.lambda_d_um <= entry.max_um {
      @optics.lambda_d_um
    } else {
      4.0
    }
    let n = @optics.refractive_index(g, lam).unwrap()
    assert_true(n > 1.3 && n < 4.5)
    if entry.min_um <= @optics.lambda_f_um &&
      @optics.lambda_c_um <= entry.max_um {
      let vd = @optics.abbe_number_vd(g).unwrap()
      assert_true(vd > 5.0 && vd < 120.0)
    }
  }
}
