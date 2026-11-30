///|
/// Demonstrate Damped Least Squares (Levenberg-Marquardt) automatic optical optimization
/// driving an aberrated 100mm f/4 starting doublet into an achromatic, diffraction-limited lens.
fn main {
  let start = @optics.load_benchmark("aberrated_doublet").unwrap()
  let before = start.analyze(spot_rings=4, mtf_fft_size=64).unwrap()
  let cfg = @optics.OptimizationConfig::default(
    [
      @optics.Curvature(1),
      @optics.Curvature(2),
      @optics.Curvature(3),
      @optics.Thickness(3),
    ],
    target_efl_mm=100.0,
  )
  let opt = start.optimize_dls(cfg).unwrap()
  let after = opt.optimized_system
    .analyze(spot_rings=4, mtf_fft_size=64)
    .unwrap()
  let out : Json = {
    "demo": ToJson::to_json("dls_achromatic_doublet_optimization"),
    "iterations": ToJson::to_json(opt.iterations),
    "converged": ToJson::to_json(opt.converged),
    "before_efl_mm": ToJson::to_json(before.paraxial.efl),
    "after_efl_mm": ToJson::to_json(after.paraxial.efl),
    "before_mean_rms_um": ToJson::to_json(
      before.spot.mean_rms_radius_mm * 1000.0,
    ),
    "after_mean_rms_um": ToJson::to_json(after.spot.mean_rms_radius_mm * 1000.0),
    "improvement_factor": ToJson::to_json(opt.improvement_factor),
    "before_on_axis_strehl": ToJson::to_json(
      before.wavefront_on_axis.strehl_exact,
    ),
    "after_on_axis_strehl": ToJson::to_json(
      after.wavefront_on_axis.strehl_exact,
    ),
    "after_certified": ToJson::to_json(after.audit.certified),
  }
  println(out.stringify())
}
