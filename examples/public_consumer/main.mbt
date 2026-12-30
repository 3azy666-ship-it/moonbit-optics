///|
/// Standalone external public-package consumer importing ONLY the public API of `3azy666-ship-it/optics`.
/// Exercises Zemax .zmx parsing (including UNIT CM dimensional scaling), full optical analysis,
/// physical conservation audit, polychromatic MTF, Abeles multilayer BBAR coating, Gaussian laser beam
/// propagation, DLS lens optimization, precision tolerancing, lossless round-trip diff, and SVG/HTML/RPT export.
fn run() -> Result[Unit, @optics.OpticsError] {
  // 1. Fraunhofer doublet analysis, conservation audit, lossless round-trip & snapshot diff
  let doub = match @optics.load_benchmark("fraunhofer_doublet") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let snap_a = match doub.analyze(spot_rings=4, mtf_fft_size=64) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let rt = match @optics.LensSystem::from_zmx(doub.to_zmx()) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let snap_b = match rt.analyze(spot_rings=4, mtf_fft_size=64) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let diff = @optics.compare_snapshots(snap_a, snap_b)

  // 2. Centimeter-unit Zemax prescription dimensional equivalence
  let cm_zmx =
    #|MODE SEQ
    #|NAME Centimeter Fraunhofer Doublet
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
  let cm_sys = match @optics.LensSystem::from_zmx(cm_zmx) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let cm_p = match cm_sys.paraxial_analysis() {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let cm_efl_err = (cm_p.efl - snap_a.paraxial.efl).abs()

  // 3. Cooke triplet polychromatic MTF, Abeles 3-layer BBAR coating, and Gaussian beam propagation
  let cooke = match @optics.load_benchmark("cooke_triplet") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let pmtf = match cooke.compute_polychromatic_mtf(0, fft_size=64) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let bbar = @optics.CoatingModel::broadband_ar_3layer(
    cooke.primary_wavelength_um(),
  )
  let ri = match cooke.compute_relative_illumination(coating=bbar) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let beam_in = @optics.GaussianBeamInput::new(
    1.5,
    cooke.primary_wavelength_um(),
  )
  let gb = match cooke.propagate_gaussian_beam(beam_in) {
    Ok(v) => v
    Err(e) => return Err(e)
  }

  // 4. DLS optimization + precision tolerancing on aberrated doublet
  let start = match @optics.load_benchmark("aberrated_doublet") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let cfg = @optics.OptimizationConfig::default(
    [
      @optics.Curvature(1),
      @optics.Curvature(2),
      @optics.Curvature(3),
      @optics.Thickness(3),
    ],
    target_efl_mm=100.0,
  )
  let opt = match start.optimize_dls(cfg) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let opt_audit = match opt.optimized_system.audit_system() {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let tol = match
    opt.optimized_system.run_tolerance_analysis(
      @optics.ToleranceSpec::precision(),
    ) {
    Ok(v) => v
    Err(e) => return Err(e)
  }

  // 5. Offline SVG (layout/spot/MTF/aberration/ray-fan), HTML dashboard, and plain-text .rpt exporters
  let rc = match @optics.load_benchmark("ritchey_chretien") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let rc_snap = match rc.analyze(spot_rings=3, mtf_fft_size=32) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let rc_lsa = match rc.compute_lsa() {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let rc_fc = match rc.compute_field_curves() {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let rc_fan = match rc.compute_ray_fan(0) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let svg = @optics.render_layout_svg(rc)
  let mtf_svg = @optics.render_mtf_svg(rc, rc_snap.mtf_on_axis)
  let aber_svg = @optics.render_aberration_curves_svg(rc, rc_lsa, rc_fc)
  let fan_svg = @optics.render_ray_fan_svg(rc, rc_fan)
  let html = match @optics.render_report_html(rc) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let rpt = @optics.format_prescription_report_text(rc, rc_snap)

  let ok = snap_a.audit.certified &&
    diff.passed &&
    cm_efl_err < 1.0e-9 &&
    pmtf.mtf_at_30_lpmm_t > 0.70 &&
    ri.on_axis_transmittance > 0.97 &&
    gb.bpp_conservation_rel_err < 1.0e-12 &&
    opt.improvement_factor > 5.0 &&
    opt_audit.certified &&
    tol.as_built_rss_rms_mm >= tol.nominal_mean_rms_mm &&
    rc_snap.audit.certified &&
    svg.has_prefix("<svg ") &&
    mtf_svg.has_prefix("<svg ") &&
    aber_svg.has_prefix("<svg ") &&
    fan_svg.has_prefix("<svg ") &&
    html.has_prefix("<!DOCTYPE html>") &&
    html.contains("15-Term Noll Zernike Decomposition") &&
    rpt.contains("Zernike Z11..Z15") &&
    rpt.contains("Audit Certificate            : CERTIFIED")

  let payload : Json = {
    "ok": ToJson::to_json(ok),
    "doublet_efl_mm": ToJson::to_json(snap_a.paraxial.efl),
    "cm_efl_err_mm": ToJson::to_json(cm_efl_err),
    "round_trip_passed": ToJson::to_json(diff.passed),
    "cooke_poly_mtf30_t": ToJson::to_json(pmtf.mtf_at_30_lpmm_t),
    "cooke_bbar_transmittance": ToJson::to_json(ri.on_axis_transmittance),
    "gaussian_output_waist_mm": ToJson::to_json(gb.output_waist_mm),
    "dls_improvement_factor": ToJson::to_json(opt.improvement_factor),
    "rc_certified": ToJson::to_json(rc_snap.audit.certified),
    "svg_bytes": ToJson::to_json(svg.length()),
    "html_bytes": ToJson::to_json(html.length()),
    "rpt_bytes": ToJson::to_json(rpt.length()),
  }
  println(payload.stringify())
  Ok(())
}

///|
fn main {
  if run() is Err(e) {
    let err_payload : Json = {
      "ok": ToJson::to_json(false),
      "error": ToJson::to_json(e),
    }
    println(err_payload.stringify())
  }
}
