///|
/// Demonstrate Damped Least Squares (Levenberg-Marquardt) automatic optical optimization:
/// 1. Driving an aberrated 100mm f/4 starting doublet into an achromatic doublet (>110x RMS reduction).
/// 2. Driving an uncorrected f/2 Fused Silica spherical singlet into a diffraction-limited even-asphere (Strehl > 0.995).
fn main {
  // Demo 1: Achromatic doublet curvature + back-focus DLS optimization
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

  // Demo 2: f/2 Fused Silica spherical singlet -> Conic + A4/A6/A8/A10 even-asphere laser collimator
  let sphere_zmx =
    #|MODE SEQ
    #|NAME Uncorrected f/2 Fused Silica Singlet
    #|UNIT MM X W X CM MR CPMM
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
  let s_start = @optics.LensSystem::from_zmx(sphere_zmx).unwrap()
  let s_before = s_start.analyze(spot_rings=4, mtf_fft_size=64).unwrap()
  let s_cfg = @optics.OptimizationConfig::default([
    @optics.Conic(1),
    @optics.AsphereA4(1),
    @optics.AsphereA6(1),
    @optics.AsphereA8(1),
    @optics.AsphereA10(1),
  ])
  let s_opt = s_start.optimize_dls(s_cfg).unwrap()
  let s_after = s_opt.optimized_system
    .analyze(spot_rings=4, mtf_fft_size=64)
    .unwrap()

  let out : Json = {
    "demo": ToJson::to_json("dls_achromatic_doublet_and_asphere_optimization"),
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
    "aspheric_singlet_demo": {
      "iterations": ToJson::to_json(s_opt.iterations),
      "before_mean_rms_um": ToJson::to_json(
        s_before.spot.mean_rms_radius_mm * 1000.0,
      ),
      "after_mean_rms_um": ToJson::to_json(
        s_after.spot.mean_rms_radius_mm * 1000.0,
      ),
      "improvement_factor": ToJson::to_json(s_opt.improvement_factor),
      "before_strehl": ToJson::to_json(s_before.wavefront_on_axis.strehl_exact),
      "after_strehl": ToJson::to_json(s_after.wavefront_on_axis.strehl_exact),
      "after_certified": ToJson::to_json(s_after.audit.certified),
    },
  }
  println(out.stringify())
}
