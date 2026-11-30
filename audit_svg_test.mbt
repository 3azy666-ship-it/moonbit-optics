///|
test "all six built-in benchmarks pass full 6-law physical conservation audit" {
  for name in @optics.benchmark_names() {
    let sys = @optics.load_benchmark(name).unwrap()
    let cert = sys.audit_system().unwrap()
    assert_true(cert.valid_prescription)
    assert_true(cert.certified)
    assert_true(cert.max_snell_residual < 1.0e-13)
    assert_true(cert.max_reversibility_pos_mm < 1.0e-10)
    assert_true(cert.max_reversibility_dir < 1.0e-11)
    assert_true(cert.max_lagrange_drift < 1.0e-13)
    assert_true(cert.paraxial_limit_efl_rel_err < 1.0e-9)
    assert_true(cert.parseval_rel_err < 1.0e-13)
    assert_true(cert.rays_audited > 0)
  }
}

///|
test "snapshot diff passes identical designs and flags intentional optical regressions" {
  let base = @optics.load_benchmark("fraunhofer_doublet").unwrap()
  let base_snap = base.analyze(spot_rings=3, mtf_fft_size=32).unwrap()
  let same_diff = @optics.compare_snapshots(base_snap, base_snap)
  assert_true(same_diff.passed)
  assert_true(same_diff.regressions.is_empty())

  // Defocus candidate by +1.5 mm and alter radius to trigger EFL + RMS regression
  let bad_surfs = base.surfaces.copy()
  bad_surfs[1] = { ..bad_surfs[1], curvature: bad_surfs[1].curvature * 1.08, }
  bad_surfs[3] = { ..bad_surfs[3], thickness: bad_surfs[3].thickness + 1.5, }
  let bad_sys : @optics.LensSystem = { ..base, surfaces: bad_surfs, }
  let bad_snap = bad_sys.analyze(spot_rings=3, mtf_fft_size=32).unwrap()
  let reg_diff = @optics.compare_snapshots(base_snap, bad_snap)
  assert_true(!reg_diff.passed)
  assert_true(reg_diff.regressions.length() >= 2)
}

///|
test "svg layout spot mtf and offline html report render well-formed engineering artifacts" {
  let sys = @optics.load_benchmark("cooke_triplet").unwrap()
  let snap = sys.analyze(spot_rings=3, mtf_fft_size=32).unwrap()

  let layout_svg = @optics.render_layout_svg(sys)
  assert_true(layout_svg.contains("<svg "))
  assert_true(layout_svg.contains("</svg>"))
  assert_true(layout_svg.contains("<polygon "))
  assert_true(layout_svg.contains("<polyline "))

  let spot_svg = @optics.render_spot_svg(sys, snap.spot)
  assert_true(spot_svg.contains("<svg "))
  assert_true(spot_svg.contains("<circle "))
  assert_true(spot_svg.contains("Airy"))

  let mtf_svg = @optics.render_mtf_svg(sys, snap.mtf_on_axis)
  assert_true(mtf_svg.contains("<svg "))
  assert_true(mtf_svg.contains("Diffraction MTF"))

  let html = @optics.render_report_html(sys).unwrap()
  assert_true(html.contains("<!DOCTYPE html>"))
  assert_true(html.contains("CERTIFIED:"))
  assert_true(html.contains("3rd-Order Seidel"))
  assert_true(
    html.contains("Independent Physical Conservation Audit Certificate"),
  )
  assert_true(html.contains("Manufacturing Tolerance Budget"))

  // Verify reflective telescope layout draws mirror curves
  let rc = @optics.load_benchmark("ritchey_chretien").unwrap()
  let rc_svg = @optics.render_layout_svg(rc)
  assert_true(rc_svg.contains("<svg "))
  assert_true(rc_svg.contains("Ritchey-Chretien"))
}
