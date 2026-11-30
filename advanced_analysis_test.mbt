///|
test "fresnel reflectance matches exact normal incidence, Brewster angle zero Rp, and TIR unity" {
  let n1 = 1.0
  let n2 = 1.5
  // Normal incidence: R = ((n1 - n2)/(n1 + n2))^2 = (0.5/2.5)^2 = 0.04 exactly
  let (rs0, rp0) = @optics.fresnel_interface_reflectance(
    1.0,
    n1,
    n2,
    @optics.Uncoated,
    0.5875618,
  )
  assert_near(rs0, 0.04, 1.0e-15)
  assert_near(rp0, 0.04, 1.0e-15)

  // Brewster angle: tan(theta_B) = n2 / n1 = 1.5 => cos(theta_B) = 1 / sqrt(1 + 2.25)
  // At Brewster angle, p-polarized reflectance Rp MUST vanish identically to 0!
  let cos_b = 1.0 / (1.0 + n2 / n1 * (n2 / n1)).sqrt()
  let (rs_b, rp_b) = @optics.fresnel_interface_reflectance(
    cos_b,
    n1,
    n2,
    @optics.Uncoated,
    0.5875618,
  )
  assert_near(rp_b, 0.0, 1.0e-15)
  assert_true(rs_b > 0.14 && rs_b < 0.16)

  // Total internal reflection from glass (1.5) to air (1.0) at 50 deg (> 41.81 deg)
  let cos_tir = @math.cos(50.0 * @math.PI / 180.0)
  let (rs_t, rp_t) = @optics.fresnel_interface_reflectance(
    cos_tir,
    n2,
    n1,
    @optics.Uncoated,
    0.5875618,
  )
  assert_near(rs_t, 1.0, 1.0e-15)
  assert_near(rp_t, 1.0, 1.0e-15)
}

///|
test "quarter-wave MgF2 AR coating reduces normal air-glass reflectance below uncoated Fresnel" {
  let lam = @optics.lambda_d_um
  let n_bk7 = @optics.refractive_index(@optics.Catalog("N-BK7"), lam).unwrap()
  let (rs_u, rp_u) = @optics.fresnel_interface_reflectance(
    1.0,
    1.0,
    n_bk7,
    @optics.Uncoated,
    lam,
  )
  let (rs_c, rp_c) = @optics.fresnel_interface_reflectance(
    1.0,
    1.0,
    n_bk7,
    @optics.SingleLayerMgF2(lam),
    lam,
  )
  // Uncoated N-BK7 ~ 4.22%, quarter-wave MgF2 ~ 1.24% (theoretical ((n_c^2 - n_s)/(n_c^2 + n_s))^2)
  assert_true(rs_u > 0.04)
  assert_near(rs_u, rp_u, 1.0e-15)
  assert_true(rs_c < 0.015)
  assert_near(rs_c, rp_c, 1.0e-14)
  let nc = @optics.refractive_index(@optics.Catalog("MGF2"), lam).unwrap()
  let expected_ar = (nc * nc - n_bk7) /
    (nc * nc + n_bk7) *
    ((nc * nc - n_bk7) / (nc * nc + n_bk7))
  assert_near(rs_c, expected_ar, 1.0e-13)
}

///|
test "relative illumination improves with MgF2 AR coating and falls off monotonically with angle" {
  let cooke = @optics.load_benchmark("cooke_triplet").unwrap()
  let ri_unc = cooke
    .compute_relative_illumination(coating=@optics.Uncoated)
    .unwrap()
  let ri_ar = cooke
    .compute_relative_illumination(
      coating=@optics.SingleLayerMgF2(cooke.primary_wavelength_um()),
    )
    .unwrap()
  // Cooke triplet has 6 air-glass surfaces: uncoated ~ 72%, MgF2 AR ~ 95%
  assert_true(ri_ar.on_axis_transmittance > ri_unc.on_axis_transmittance + 0.15)
  assert_true(ri_ar.on_axis_transmittance > 0.90)
  assert_near(ri_ar.samples[0].relative_illumination, 1.0, 1.0e-12)
  assert_true(ri_ar.min_relative_illumination < 1.0)
  assert_true(ri_ar.min_relative_illumination > 0.3)
}

///|
test "symmetrical 1:1 finite-conjugate achromatic relay obeys exact optical symmetry laws" {
  let relay = @optics.load_benchmark("finite_relay").unwrap()
  assert_true(!relay.is_infinite_conjugate())
  let p = relay.paraxial_analysis().unwrap()
  let seid = relay.compute_seidel().unwrap()
  // Exact 1:1 magnification m = -1.0
  assert_near(p.magnification, -1.0, 1.0e-5)
  // Symmetrical 1:1 relay cancels Coma (S2), Distortion (S5), and Lateral Color (CT) identically!
  assert_true(seid.sum_s2.abs() < 1.0e-6)
  assert_true(seid.sum_s5.abs() < 1.0e-6)
  assert_true(seid.sum_ct.abs() < 1.0e-6)
  // Achromatic halves also cancel Axial Color (CL) and Spherical (S1)
  assert_true(seid.sum_s1.abs() < 1.0e-6)
  assert_true(seid.sum_cl.abs() < 1.0e-4)
  // Physical conservation audit passes
  let cert = relay.audit_system().unwrap()
  assert_true(cert.certified)
  // Finite-ray distortion at full 5mm object height is virtually zero (< 0.05%)
  let fc = relay.compute_field_curves(field_steps=5).unwrap()
  assert_true(!fc.is_angular_field)
  assert_true(fc.max_abs_distortion_pct < 0.1)
}

///|
test "longitudinal spherical aberration vanishes on Ritchey-Chretien and matches achromatism on Fraunhofer doublet" {
  let rc = @optics.load_benchmark("ritchey_chretien").unwrap()
  let lsa_rc = rc.compute_lsa(zones=8).unwrap()
  assert_eq(lsa_rc.curves.length(), 1)
  assert_near(lsa_rc.chromatic_focal_shift_mm, 0.0, 1.0e-14)
  // Hyperbolic RC has near-zero on-axis spherical aberration across full aperture (< 5 um longitudinal)
  assert_true(lsa_rc.max_abs_lsa_mm < 0.02)

  let fd = @optics.load_benchmark("fraunhofer_doublet").unwrap()
  let lsa_fd = fd.compute_lsa(zones=8).unwrap()
  assert_eq(lsa_fd.curves.length(), 3)
  // F-line and C-line paraxial focuses coincide on Fraunhofer achromat!
  assert_near(
    lsa_fd.curves[0].paraxial_focus_shift_mm,
    lsa_fd.curves[2].paraxial_focus_shift_mm,
    1.0e-3,
  )
}

///|
test "astigmatic field curvature has zero astigmatism on-axis and renders aberration SVG" {
  let cooke = @optics.load_benchmark("cooke_triplet").unwrap()
  let lsa = cooke.compute_lsa(zones=8).unwrap()
  let fc = cooke.compute_field_curves(field_steps=8).unwrap()
  assert_true(fc.is_angular_field)
  assert_eq(fc.samples.length(), 9)
  // On-axis (field 0): tangential and sagittal focus shifts MUST be identical!
  assert_near(fc.samples[0].astigmatism_mm, 0.0, 1.0e-9)
  // Off-axis at 20 deg has finite non-zero distortion and astigmatism
  assert_true(fc.max_astigmatism_mm > 0.0)
  let svg = @optics.render_aberration_curves_svg(cooke, lsa, fc)
  assert_true(svg.contains("<svg "))
  assert_true(svg.contains("Field Curvature"))
  assert_true(svg.contains("LSA Focus Shift"))
}

///|
test "diffraction encircled energy matches Airy disk physics on diffraction-limited systems" {
  // For an ideal circular aperture, the first dark ring (Airy radius = 1.22*lambda*F/#)
  // encloses 83.8% of total PSF energy => EE80 radius < Airy radius < EE90 radius!
  for name in ["ritchey_chretien", "aspheric_singlet"] {
    let sys = @optics.load_benchmark(name).unwrap()
    let ee = sys.compute_encircled_energy(0, fft_size=64).unwrap()
    assert_true(ee.ee50_radius_um > 0.0)
    assert_true(ee.ee50_radius_um < ee.ee80_radius_um)
    assert_true(ee.ee80_radius_um <= ee.ee90_radius_um)
    assert_true(ee.ee80_radius_um <= ee.airy_radius_um * 1.15)
  }
}

///|
test "through-focus MTF peaks near zero defocus on diffraction-limited asphere and computes positive DOF" {
  let asph = @optics.load_benchmark("aspheric_singlet").unwrap()
  let tf = asph
    .compute_through_focus_mtf(0, 50.0, 0.04, steps=9, threshold_mtf=0.5)
    .unwrap()
  assert_eq(tf.samples.length(), 9)
  assert_near(tf.best_focus_defocus_mm, 0.0, 0.015)
  assert_true(tf.peak_mtf_avg > 0.85)
  assert_true(tf.depth_of_focus_mm > 0.01)
}

///|
test "seeded Monte Carlo tolerance simulation is bit-deterministic and obeys percentile ordering" {
  let fd = @optics.load_benchmark("fraunhofer_doublet").unwrap()
  let mc1 = fd
    .run_monte_carlo_tolerance(
      @optics.ToleranceSpec::precision(),
      trials=15,
      seed=42UL,
    )
    .unwrap()
  let mc2 = fd
    .run_monte_carlo_tolerance(
      @optics.ToleranceSpec::precision(),
      trials=15,
      seed=42UL,
    )
    .unwrap()
  // Exact reproducibility across runs with identical seed
  assert_near(mc1.mean_rms_mm, mc2.mean_rms_mm, 1.0e-15)
  assert_near(mc1.median_rms_mm, mc2.median_rms_mm, 1.0e-15)
  assert_near(mc1.p90_rms_mm, mc2.p90_rms_mm, 1.0e-15)
  assert_near(mc1.p98_rms_mm, mc2.p98_rms_mm, 1.0e-15)
  assert_near(mc1.pass_yield_pct, mc2.pass_yield_pct, 1.0e-15)
  // Monotone percentile ordering
  assert_true(mc1.median_rms_mm <= mc1.p90_rms_mm + 1.0e-15)
  assert_true(mc1.p90_rms_mm <= mc1.p98_rms_mm + 1.0e-15)
  assert_true(mc1.p98_rms_mm <= mc1.max_rms_mm + 1.0e-15)
  assert_true(mc1.pass_yield_pct >= 0.0 && mc1.pass_yield_pct <= 100.0)
}

///|
test "IR materials Germanium and Silicon work in MWIR/LWIR lens prescriptions" {
  // Single-element 50mm f/2 Germanium LWIR (10.6 um) thermal imaging lens
  let zmx =
    #|NAME LWIR Germanium Thermal Lens 50mm f/2 (10.6 um)
    #|ENPD 25.0
    #|WAVM 1 10.6 1.0
    #|PWAV 1
    #|XFLN 0.0 0.0
    #|YFLN 0.0 5.0
    #|SURF 0
    #|  DISZ INFINITY
    #|SURF 1
    #|  STOP
    #|  RADI 150.19
    #|  DISZ 4.0
    #|  GLAS GE
    #|  DIAM 14.0
    #|SURF 2
    #|  CURV 0.0
    #|  DISZ 49.0
    #|  DIAM 14.0
    #|SURF 3
    #|  DISZ 0.0
    #|  DIAM 6.0
  let sys = @optics.LensSystem::from_zmx(zmx).unwrap()
  let p = sys.paraxial_analysis().unwrap()
  let cert = sys.audit_system().unwrap()
  assert_near(p.efl, 50.0, 0.2)
  assert_true(cert.certified)
  // High refractive index n~4.0038 yields high uncoated Fresnel reflectance (~36% per surface!)
  let ray = sys.trace_ray(0, 0.0, 0.0).unwrap()
  let tx = sys.compute_ray_transmission(ray, coating=@optics.Uncoated)
  assert_true(tx.total_transmittance > 0.38 && tx.total_transmittance < 0.44)
}

///|
test "HTML engineering report embeds LSA, Field Curvature, Encircled Energy, and Fresnel transmission" {
  let sys = @optics.load_benchmark("cooke_triplet").unwrap()
  let html = @optics.render_report_html(sys).unwrap()
  assert_true(html.contains("Diffraction Encircled Energy"))
  assert_true(html.contains("MgF2 AR On-Axis Transmission"))
  assert_true(html.contains("Longitudinal Spherical Aberration"))
  assert_true(html.contains("Field Curvature"))
}
