///|
test "trace_context matches LensSystem::trace_ray and reversibility across all system types" {
  let names = [
    "fraunhofer_doublet", "cooke_triplet", "double_gauss", "ritchey_chretien", "aspheric_singlet",
    "finite_relay",
  ]
  for name in names {
    let sys = match @optics.load_benchmark(name) {
      Ok(s) => s
      Err(_) => fail("failed to load " + name)
    }
    let ctx = match sys.prepare_trace_context() {
      Ok(c) => c
      Err(_) => fail("prepare_trace_context failed on " + name)
    }
    let direct = match sys.trace_ray(0, 0.35, -0.55) {
      Ok(r) => r
      Err(_) => fail("direct trace_ray failed on " + name)
    }
    let cached = match ctx.trace_ray(0, 0.35, -0.55) {
      Ok(r) => r
      Err(_) => fail("cached trace_ray failed on " + name)
    }
    assert_true((direct.image_x - cached.image_x).abs() < 1.0e-14)
    assert_true((direct.image_y - cached.image_y).abs() < 1.0e-14)
    assert_true((direct.total_opl - cached.total_opl).abs() < 1.0e-14)
    let (p1, d1) = match sys.verify_ray_reversibility(direct) {
      Ok(v) => v
      Err(_) => fail("direct reversibility failed")
    }
    let (p2, d2) = match ctx.verify_ray_reversibility(cached) {
      Ok(v) => v
      Err(_) => fail("cached reversibility failed")
    }
    assert_true((p1 - p2).abs() < 1.0e-14)
    assert_true((d1 - d2).abs() < 1.0e-14)
  }
}

///|
test "single-trace analytical through-focus MTF matches explicit surface-shift MTF" {
  let sys = match @optics.load_benchmark("double_gauss") {
    Ok(s) => s
    Err(_) => fail("failed to load double_gauss")
  }
  let tf = match
    sys.compute_through_focus_mtf(0, 30.0, 0.15, steps=5, fft_size=32) {
    Ok(r) => r
    Err(_) => fail("compute_through_focus_mtf failed")
  }
  let last_opt = sys.surfaces.length() - 2
  let base_t = sys.surfaces[last_opt].thickness
  for sample in tf.samples {
    let surfs = sys.surfaces.copy()
    surfs[last_opt] = {
      ..surfs[last_opt],
      thickness: base_t + sample.defocus_mm,
    }
    let shifted : @optics.LensSystem = { ..sys, surfaces: surfs, }
    let m = match shifted.compute_mtf(0, fft_size=32) {
      Ok(v) => v
      Err(_) => fail("explicit shifted compute_mtf failed")
    }
    assert_true((sample.mtf_tangential - m.mtf_at_30_lpmm_t).abs() < 1.0e-11)
    assert_true((sample.mtf_sagittal - m.mtf_at_30_lpmm_s).abs() < 1.0e-11)
    assert_true((sample.strehl_psf - m.strehl_psf).abs() < 1.0e-11)
  }
}

///|
test "solve_linear_system iterative refinement solves ill-conditioned Hilbert 5x5 accurately" {
  let n : Int32 = 5
  let a = Array::make(n * n, 0.0)
  let x_true = [1.0, -2.0, 3.0, -4.0, 5.0]
  let b = Array::make(n, 0.0)
  for i in 0..<n {
    let mut sum = 0.0
    for j in 0..<n {
      let v = 1.0 / (i + j + 1).to_double()
      a[i * n + j] = v
      sum += v * x_true[j]
    }
    b[i] = sum
  }
  let sol = match @optics.solve_linear_system(n, a, b, "hilbert_test") {
    Ok(v) => v
    Err(_) => fail("solve_linear_system failed on Hilbert 5x5")
  }
  for i in 0..<n {
    assert_true((sol[i] - x_true[i]).abs() < 1.0e-10)
  }
}

///|
test "Abeles 2x2 multilayer transfer matrix: 1-layer parity, reciprocity, V-coat zero, and BBAR" {
  let lam = @optics.lambda_d_um
  let n_bk7 = match @optics.refractive_index(@optics.Catalog("N-BK7"), lam) {
    Ok(v) => v
    Err(_) => fail("N-BK7 lookup failed")
  }
  let n_mgf2 = match @optics.refractive_index(@optics.Catalog("MGF2"), lam) {
    Ok(v) => v
    Err(_) => fail("MgF2 lookup failed")
  }
  let d_qw = lam / (4.0 * n_mgf2)
  let ml_single = @optics.MultiLayer([(n_mgf2, d_qw)])
  let airy_single = @optics.SingleLayerMgF2(lam)

  // 1. Exact agreement with Airy formula across incidence angles 0..60 deg
  let angles_deg = [0.0, 15.0, 30.0, 45.0, 60.0]
  let deg2rad = @math.PI / 180.0
  for ang in angles_deg {
    let ci = @math.cos(ang * deg2rad)
    let (rs1, rp1) = @optics.fresnel_interface_reflectance(
      ci, 1.0, n_bk7, airy_single, lam,
    )
    let (rs2, rp2) = @optics.fresnel_interface_reflectance(
      ci, 1.0, n_bk7, ml_single, lam,
    )
    assert_true((rs1 - rs2).abs() < 1.0e-13)
    assert_true((rp1 - rp2).abs() < 1.0e-13)
  }

  // 2. Exact V-coat zero reflectance at design wavelength (normal incidence)
  let vcoat = @optics.CoatingModel::v_coat_2layer(n_bk7, lam)
  let (rs_v, rp_v) = @optics.fresnel_interface_reflectance(
    1.0, 1.0, n_bk7, vcoat, lam,
  )
  assert_true(rs_v < 1.0e-12)
  assert_true(rp_v < 1.0e-12)

  // 3. Helmholtz reciprocity symmetry: air -> glass == glass -> air at Snell conjugate angle
  let bbar = @optics.CoatingModel::broadband_ar_3layer(0.55)
  let theta_air = 35.0 * deg2rad
  let sin_air = @math.sin(theta_air)
  let cos_air = @math.cos(theta_air)
  let cos_glass = (1.0 - sin_air / n_bk7 * (sin_air / n_bk7)).sqrt()
  let (rs_fwd, rp_fwd) = @optics.fresnel_interface_reflectance(
    cos_air, 1.0, n_bk7, bbar, lam,
  )
  let (rs_rev, rp_rev) = @optics.fresnel_interface_reflectance(
    cos_glass, n_bk7, 1.0, bbar, lam,
  )
  assert_true((rs_fwd - rs_rev).abs() < 1.0e-13)
  assert_true((rp_fwd - rp_rev).abs() < 1.0e-13)

  // 4. 3-layer Q-H-Q BBAR delivers < 0.5% reflectance across visible F/d/C wavelengths
  for
    wl in [@optics.lambda_f_um, 0.55, @optics.lambda_d_um, @optics.lambda_c_um] {
    let (rs_b, rp_b) = @optics.fresnel_interface_reflectance(
      1.0, 1.0, n_bk7, bbar, wl,
    )
    assert_true((rs_b - rp_b).abs() < 1.0e-15)
    assert_true(rs_b < 0.005)
  }

  // 5. Crown-glass lens throughput ordering: Uncoated < SingleLayerMgF2 < 3-layer BBAR
  let ct = match @optics.load_benchmark("cooke_triplet") {
    Ok(s) => s
    Err(_) => fail("load cooke_triplet failed")
  }
  let ri_unc = match
    ct.compute_relative_illumination(coating=@optics.Uncoated) {
    Ok(r) => r
    Err(_) => fail("uncoated RI failed")
  }
  let ri_mg = match
    ct.compute_relative_illumination(
      coating=@optics.SingleLayerMgF2(ct.primary_wavelength_um()),
    ) {
    Ok(r) => r
    Err(_) => fail("mgf2 RI failed")
  }
  let ri_bb = match
    ct.compute_relative_illumination(
      coating=@optics.CoatingModel::broadband_ar_3layer(
        ct.primary_wavelength_um(),
      ),
    ) {
    Ok(r) => r
    Err(_) => fail("bbar RI failed")
  }
  assert_true(ri_unc.on_axis_transmittance < ri_mg.on_axis_transmittance)
  assert_true(ri_mg.on_axis_transmittance < ri_bb.on_axis_transmittance)
  assert_true(ri_bb.on_axis_transmittance > 0.97)
}

///|
test "polychromatic diffraction MTF matches monochromatic for 1-wavelength and captures chromatic blur" {
  // 1-wavelength exact parity on aspheric_singlet
  let asph = match @optics.load_benchmark("aspheric_singlet") {
    Ok(s) => s
    Err(_) => fail("load aspheric_singlet failed")
  }
  let m_mono = match asph.compute_mtf(0, fft_size=32) {
    Ok(v) => v
    Err(_) => fail("mono mtf failed")
  }
  let m_poly = match asph.compute_polychromatic_mtf(0, fft_size=32) {
    Ok(v) => v
    Err(_) => fail("poly mtf failed")
  }
  assert_true(
    (m_mono.mtf_at_30_lpmm_t - m_poly.mtf_at_30_lpmm_t).abs() < 1.0e-14,
  )
  assert_true((m_mono.strehl_psf - m_poly.strehl_psf).abs() < 1.0e-14)

  // Multi-wavelength checks: secondary spectrum reduces Fraunhofer doublet poly MTF vs mono
  let doub = match @optics.load_benchmark("fraunhofer_doublet") {
    Ok(s) => s
    Err(_) => fail("load fraunhofer_doublet failed")
  }
  let d_mono = match doub.compute_mtf(0, fft_size=64) {
    Ok(v) => v
    Err(_) => fail("doublet mono mtf failed")
  }
  let d_poly = match doub.compute_polychromatic_mtf(0, fft_size=64) {
    Ok(v) => v
    Err(_) => fail("doublet poly mtf failed")
  }
  assert_true((d_poly.curve[0].mtf_tangential - 1.0).abs() < 1.0e-12)
  assert_true(d_poly.parseval_rel_err < 1.0e-11)
  assert_true(
    d_poly.mtf_at_30_lpmm_t > 0.45 &&
    d_poly.mtf_at_30_lpmm_t < d_mono.mtf_at_30_lpmm_t,
  )

  let cooke = match @optics.load_benchmark("cooke_triplet") {
    Ok(s) => s
    Err(_) => fail("load cooke_triplet failed")
  }
  let c_poly_on = match cooke.compute_polychromatic_mtf(0, fft_size=64) {
    Ok(v) => v
    Err(_) => fail("cooke on-axis poly mtf failed")
  }
  assert_true(c_poly_on.mtf_at_30_lpmm_t > 0.70)
  let c_poly_off = match cooke.compute_polychromatic_mtf(2, fft_size=32) {
    Ok(v) => v
    Err(_) => fail("cooke off-axis poly mtf failed")
  }
  assert_true((c_poly_off.curve[0].mtf_tangential - 1.0).abs() < 1.0e-12)
  assert_true(
    c_poly_off.mtf_at_30_lpmm_t >= 0.0 && c_poly_off.mtf_at_30_lpmm_t <= 1.0,
  )
}

///|
test "Gaussian beam ABCD propagation matches analytical Self equation and conserves BPP" {
  let lam = @optics.lambda_hene_um
  let n_bk7 = match @optics.refractive_index(@optics.Catalog("N-BK7"), lam) {
    Ok(v) => v
    Err(_) => fail("N-BK7 lookup failed")
  }
  let f_mm = 100.0
  let c1 = 1.0 / ((n_bk7 - 1.0) * f_mm)
  let thin_zmx = "NAME Thin Focusing Lens\n" +
    "ENPD 20.0\n" +
    "WAVM 1 0.6328 1.0\n" +
    "PWAV 1\n" +
    "FTYP 0\n" +
    "XFLN 0.0\n" +
    "YFLN 0.0\n" +
    "SURF 0\nDISZ INFINITY\nDIAM 0.0\n" +
    "SURF 1\nSTOP\nCURV " +
    c1.to_string() +
    "\nDISZ 0.0\nGLAS N-BK7\nDIAM 12.0\n" +
    "SURF 2\nCURV 0.0\nDISZ 100.0\nDIAM 12.0\n" +
    "SURF 3\nCURV 0.0\nDISZ 0.0\nDIAM 12.0\n"
  let sys = match @optics.LensSystem::from_zmx(thin_zmx) {
    Ok(s) => s
    Err(_) => fail("thin lens parse failed")
  }
  let w0_in = 1.0
  let inp = @optics.GaussianBeamInput::new(w0_in, lam, waist_z_mm=0.0, m2=1.0)
  let rep = match sys.propagate_gaussian_beam(inp) {
    Ok(r) => r
    Err(_) => fail("propagate_gaussian_beam failed")
  }
  // Self's (1983) exact analytical formulas for input waist at thin lens (s = 0):
  let z_r = @math.PI * w0_in * w0_in / (lam * 1.0e-3)
  let denom = 1.0 + f_mm / z_r * (f_mm / z_r)
  let expected_w0_out = w0_in * (f_mm / z_r) / denom.sqrt()
  let expected_s_prime = f_mm / denom
  let expected_dz_from_img = expected_s_prime - f_mm
  assert_true((rep.output_waist_mm - expected_w0_out).abs() < 1.0e-10)
  assert_true(
    (rep.output_waist_z_from_image_mm - expected_dz_from_img).abs() < 1.0e-9,
  )
  assert_true(rep.bpp_conservation_rel_err < 1.0e-13)

  // M^2 = 2.0 scaling law: halves Rayleigh range and doubles divergence
  let inp_m2 = @optics.GaussianBeamInput::new(
    w0_in,
    lam,
    waist_z_mm=0.0,
    m2=2.0,
  )
  let rep_m2 = match sys.propagate_gaussian_beam(inp_m2) {
    Ok(r) => r
    Err(_) => fail("propagate_gaussian_beam M^2=2 failed")
  }
  assert_true(
    (rep_m2.input_rayleigh_mm - 0.5 * rep.input_rayleigh_mm).abs() < 1.0e-10,
  )
  assert_true(rep_m2.bpp_conservation_rel_err < 1.0e-13)

  // Catadioptric 2-mirror telescope (Ritchey-Chretien) handles negative thicknesses cleanly
  let rc = match @optics.load_benchmark("ritchey_chretien") {
    Ok(s) => s
    Err(_) => fail("load ritchey_chretien failed")
  }
  let rc_beam = match
    rc.propagate_gaussian_beam(
      @optics.GaussianBeamInput::new(20.0, rc.primary_wavelength_um()),
    ) {
    Ok(r) => r
    Err(_) => fail("ritchey_chretien gaussian beam failed")
  }
  assert_true(rc_beam.output_waist_mm > 0.0 && rc_beam.output_waist_mm < 0.05)
  assert_true(rc_beam.bpp_conservation_rel_err < 1.0e-13)

  // Invalid beam input rejected cleanly
  match sys.propagate_gaussian_beam(@optics.GaussianBeamInput::new(-1.0, lam)) {
    Err(@optics.ValidationError(_, _)) => ()
    _ => fail("expected ValidationError for negative waist")
  }
  match
    sys.propagate_gaussian_beam(
      @optics.GaussianBeamInput::new(1.0, lam, m2=0.8),
    ) {
    Err(@optics.ValidationError(_, _)) => ()
    _ => fail("expected ValidationError for M^2 < 1.0")
  }
}

///|
test "solve_paraxial_focus, solve_best_focus, AsphereA10, and render_ray_fan_svg" {
  let doub = match @optics.load_benchmark("fraunhofer_doublet") {
    Ok(s) => s
    Err(_) => fail("load fraunhofer_doublet failed")
  }
  let last_opt = doub.surfaces.length() - 2
  let surfs = doub.surfaces.copy()
  surfs[last_opt] = {
    ..surfs[last_opt],
    thickness: surfs[last_opt].thickness + 2.5,
  }
  let defocused : @optics.LensSystem = { ..doub, surfaces: surfs, }
  let refocused = match defocused.solve_paraxial_focus() {
    Ok(s) => s
    Err(_) => fail("solve_paraxial_focus failed")
  }
  let p_ref = match refocused.paraxial_analysis() {
    Ok(p) => p
    Err(_) => fail("paraxial_analysis failed")
  }
  assert_true(p_ref.paraxial_focus_shift.abs() < 1.0e-12)

  let cooke = match @optics.load_benchmark("cooke_triplet") {
    Ok(s) => s
    Err(_) => fail("load cooke_triplet failed")
  }
  let c_last = cooke.surfaces.length() - 2
  let c_surfs = cooke.surfaces.copy()
  c_surfs[c_last] = {
    ..c_surfs[c_last],
    thickness: c_surfs[c_last].thickness + 1.0,
  }
  let c_defoc : @optics.LensSystem = { ..cooke, surfaces: c_surfs, }
  let s_before = match c_defoc.compute_spot_diagram(rings=4) {
    Ok(r) => r
    Err(_) => fail("spot before failed")
  }
  let c_best = match c_defoc.solve_best_focus(rings=4) {
    Ok(s) => s
    Err(_) => fail("solve_best_focus failed")
  }
  let s_after = match c_best.compute_spot_diagram(rings=4) {
    Ok(r) => r
    Err(_) => fail("spot after failed")
  }
  assert_true(s_after.mean_rms_radius_mm < s_before.mean_rms_radius_mm * 0.5)
  assert_true(s_after.best_focus_shift_mm.abs() < 1.0e-4)

  let updated = @optics.apply_optimization_variables(
    doub,
    [@optics.AsphereA10(1)],
    [1.25e-14],
  )
  match updated.surfaces[1].surface_type {
    @optics.EvenAsphere(_, _, _, a10) =>
      assert_true((a10 - 1.25e-14).abs() < 1.0e-20)
    _ => fail("expected EvenAsphere after applying AsphereA10")
  }

  let fan = match cooke.compute_ray_fan(1) {
    Ok(f) => f
    Err(_) => fail("compute_ray_fan failed")
  }
  let fan_svg = @optics.render_ray_fan_svg(cooke, fan)
  assert_true(fan_svg.has_prefix("<svg "))
  assert_true(fan_svg.contains("Tangential dy(py)"))
  assert_true(fan_svg.contains("Sagittal dx(px)"))

  let html = match @optics.render_report_html(cooke) {
    Ok(h) => h
    Err(_) => fail("render_report_html failed")
  }
  assert_true(html.contains("Transverse Ray Aberration Fan"))
  assert_true(html.contains("3-Layer BBAR"))
  assert_true(html.contains("Polychromatic MTF@30 lp/mm"))
}
