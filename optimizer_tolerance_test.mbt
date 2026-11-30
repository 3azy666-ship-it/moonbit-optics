///|
test "dls optimizer reduces aberrated doublet RMS spot by over 50x and hits target EFL" {
  let start = @optics.load_benchmark("aberrated_doublet").unwrap()
  let cfg = @optics.OptimizationConfig::default(
    [
      @optics.Curvature(1),
      @optics.Curvature(2),
      @optics.Curvature(3),
      @optics.Thickness(3),
    ],
    target_efl_mm=100.0,
  )
  let res = start.optimize_dls(cfg).unwrap()
  assert_true(res.converged)
  assert_true(res.final_merit < res.initial_merit * 0.02)
  assert_true(res.improvement_factor > 50.0)
  let opt_parax = res.optimized_system.paraxial_analysis().unwrap()
  assert_near(opt_parax.efl, 100.0, 0.25)
  let audit = res.optimized_system.audit_system().unwrap()
  assert_true(audit.certified)
}

///|
test "dls optimizer turns a spherical singlet into a diffraction-limited asphere" {
  // Start with a strongly aberrated f/2 spherical fused-silica singlet (pure sphere, A4=0, A6=0)
  let zmx =
    #|NAME Unoptimized Spherical Singlet 25mm f/2
    #|ENPD 12.5
    #|WAVM 1 0.6328 1.0
    #|PWAV 1
    #|XFLN 0.0
    #|YFLN 0.0
    #|SURF 0
    #|  DISZ INFINITY
    #|SURF 1
    #|  TYPE EVENASPH
    #|  STOP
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
  let sys = @optics.LensSystem::from_zmx(zmx).unwrap()
  let before_wf = sys.compute_wavefront(0).unwrap()
  assert_true(!before_wf.diffraction_limited)

  let cfg : @optics.OptimizationConfig = {
    ..@optics.OptimizationConfig::default([
      @optics.AsphereA4(1),
      @optics.AsphereA6(1),
      @optics.AsphereA8(1),
    ]),
    max_iterations: 45,
    convergence_tol: 1.0e-10,
  }
  let opt = sys.optimize_dls(cfg).unwrap()
  let after_wf = opt.optimized_system.compute_wavefront(0).unwrap()
  assert_true(opt.improvement_factor > 100.0)
  assert_true(after_wf.diffraction_limited)
  assert_true(after_wf.strehl_exact > 0.995)
}

///|
test "manufacturing tolerance analysis ranks sensitivities and obeys nominal <= RSS <= worst-case" {
  let sys = @optics.load_benchmark("fraunhofer_doublet").unwrap()
  let comm = sys
    .run_tolerance_analysis(@optics.ToleranceSpec::commercial())
    .unwrap()
  let prec = sys
    .run_tolerance_analysis(@optics.ToleranceSpec::precision())
    .unwrap()
  assert_true(!comm.sensitivities.is_empty())
  assert_true(comm.as_built_rss_rms_mm >= comm.nominal_mean_rms_mm - 1.0e-12)
  assert_true(comm.worst_case_rms_mm >= comm.as_built_rss_rms_mm - 1.0e-12)
  // Precision tolerances must yield strictly smaller degradation than commercial tolerances
  assert_true(prec.rss_degradation_mm < comm.rss_degradation_mm)
  // Sensitivities must be sorted descending by max_rms_degradation_mm
  for i in 0..<(comm.sensitivities.length() - 1) {
    assert_true(
      comm.sensitivities[i].max_rms_degradation_mm >=
      comm.sensitivities[i + 1].max_rms_degradation_mm - 1.0e-15,
    )
  }
}
