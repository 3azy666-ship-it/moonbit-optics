///|
fn strip_bom(text : String) -> String {
  if !text.is_empty() && text[0] == 0xFEFF {
    text.exact_view(start=1, end=text.length()).to_owned()
  } else {
    text
  }
}

///|
fn ok_envelope(key : String, payload : Json) -> String {
  let obj : Map[String, Json] = {
    "ok": ToJson::to_json(true),
    "schema": ToJson::to_json("moonbit.optics.v1"),
  }
  obj.set(key, payload)
  Json::object(obj).stringify()
}

///|
fn err_envelope(e : @optics.OpticsError) -> String {
  let out : Json = {
    "ok": ToJson::to_json(false),
    "schema": ToJson::to_json("moonbit.optics.v1"),
    "error": ToJson::to_json(e),
  }
  out.stringify()
}

///|
/// Parse a Zemax `.zmx` prescription and run full paraxial, Seidel, spot, wavefront, MTF, and audit analysis.
#export_name("analyze_zmx_json")
pub fn analyze_zmx_json(zmx_text : String) -> String {
  match @optics.LensSystem::from_zmx(strip_bom(zmx_text)) {
    Err(e) => err_envelope(e)
    Ok(sys) =>
      match sys.analyze() {
        Err(e) => err_envelope(e)
        Ok(snap) => ok_envelope("snapshot", ToJson::to_json(snap))
      }
  }
}

///|
/// Compute Longitudinal Spherical Aberration (LSA) & Chromatic Focal Shift from `.zmx`.
#export_name("lsa_zmx_json")
pub fn lsa_zmx_json(zmx_text : String) -> String {
  match @optics.LensSystem::from_zmx(strip_bom(zmx_text)) {
    Err(e) => err_envelope(e)
    Ok(sys) =>
      match sys.compute_lsa() {
        Err(e) => err_envelope(e)
        Ok(rep) => ok_envelope("lsa", ToJson::to_json(rep))
      }
  }
}

///|
/// Compute Tangential/Sagittal Astigmatic Field Curvature and Distortion curves from `.zmx`.
#export_name("field_curves_zmx_json")
pub fn field_curves_zmx_json(zmx_text : String) -> String {
  match @optics.LensSystem::from_zmx(strip_bom(zmx_text)) {
    Err(e) => err_envelope(e)
    Ok(sys) =>
      match sys.compute_field_curves() {
        Err(e) => err_envelope(e)
        Ok(rep) => ok_envelope("field_curves", ToJson::to_json(rep))
      }
  }
}

///|
/// Compute 2D FFT Diffraction Encircled Energy (`EE50`, `EE80`, `EE90`) for field `field_idx`.
#export_name("encircled_energy_zmx_json")
pub fn encircled_energy_zmx_json(
  zmx_text : String,
  field_idx : Int32,
) -> String {
  match @optics.LensSystem::from_zmx(strip_bom(zmx_text)) {
    Err(e) => err_envelope(e)
    Ok(sys) =>
      match sys.compute_encircled_energy(field_idx) {
        Err(e) => err_envelope(e)
        Ok(rep) => ok_envelope("encircled_energy", ToJson::to_json(rep))
      }
  }
}

///|
/// Compute Relative Illumination and Fresnel surface transmission (uncoated or MgF2 AR coated).
#export_name("transmission_zmx_json")
pub fn transmission_zmx_json(zmx_text : String, mgf2_coated : Bool) -> String {
  match @optics.LensSystem::from_zmx(strip_bom(zmx_text)) {
    Err(e) => err_envelope(e)
    Ok(sys) => {
      let coating : @optics.CoatingModel = if mgf2_coated {
        @optics.SingleLayerMgF2(sys.primary_wavelength_um())
      } else {
        @optics.Uncoated
      }
      match sys.compute_relative_illumination(coating~) {
        Err(e) => err_envelope(e)
        Ok(rep) => ok_envelope("relative_illumination", ToJson::to_json(rep))
      }
    }
  }
}

///|
/// Compute Through-Focus MTF sweep and Depth of Focus at `target_freq_lpmm`.
#export_name("through_focus_zmx_json")
pub fn through_focus_zmx_json(
  zmx_text : String,
  target_freq_lpmm : Double,
  half_span_mm : Double,
) -> String {
  match @optics.LensSystem::from_zmx(strip_bom(zmx_text)) {
    Err(e) => err_envelope(e)
    Ok(sys) =>
      match sys.compute_through_focus_mtf(0, target_freq_lpmm, half_span_mm) {
        Err(e) => err_envelope(e)
        Ok(rep) => ok_envelope("through_focus", ToJson::to_json(rep))
      }
  }
}

///|
/// Parse a `.zmx` file and run manufacturing tolerance sensitivity & RSS budget analysis.
#export_name("tolerance_zmx_json")
pub fn tolerance_zmx_json(zmx_text : String, precision_grade : Bool) -> String {
  let spec = if precision_grade {
    @optics.ToleranceSpec::precision()
  } else {
    @optics.ToleranceSpec::commercial()
  }
  match @optics.LensSystem::from_zmx(strip_bom(zmx_text)) {
    Err(e) => err_envelope(e)
    Ok(sys) =>
      match sys.run_tolerance_analysis(spec) {
        Err(e) => err_envelope(e)
        Ok(rep) => ok_envelope("tolerance", ToJson::to_json(rep))
      }
  }
}

///|
/// Run deterministic seeded Monte Carlo tolerance yield simulation.
#export_name("mc_tolerance_zmx_json")
pub fn mc_tolerance_zmx_json(
  zmx_text : String,
  precision_grade : Bool,
  trials : Int32,
) -> String {
  let spec = if precision_grade {
    @optics.ToleranceSpec::precision()
  } else {
    @optics.ToleranceSpec::commercial()
  }
  match @optics.LensSystem::from_zmx(strip_bom(zmx_text)) {
    Err(e) => err_envelope(e)
    Ok(sys) =>
      match sys.run_monte_carlo_tolerance(spec, trials~) {
        Err(e) => err_envelope(e)
        Ok(rep) => ok_envelope("monte_carlo", ToJson::to_json(rep))
      }
  }
}

///|
/// Run deterministic seeded Monte Carlo tolerance yield simulation with custom seed and optional RMS spec limit (`<= 0` uses default).
#export_name("mc_tolerance_seeded_zmx_json")
pub fn mc_tolerance_seeded_zmx_json(
  zmx_text : String,
  precision_grade : Bool,
  trials : Int32,
  seed : Int32,
  spec_limit_rms_mm : Double,
) -> String {
  let spec = if precision_grade {
    @optics.ToleranceSpec::precision()
  } else {
    @optics.ToleranceSpec::commercial()
  }
  let seed_u64 = seed.to_int64().reinterpret_as_uint64()
  match @optics.LensSystem::from_zmx(strip_bom(zmx_text)) {
    Err(e) => err_envelope(e)
    Ok(sys) => {
      let res = if spec_limit_rms_mm > 0.0 {
        sys.run_monte_carlo_tolerance(
          spec,
          trials~,
          seed=seed_u64,
          spec_limit_rms_mm~,
        )
      } else {
        sys.run_monte_carlo_tolerance(spec, trials~, seed=seed_u64)
      }
      match res {
        Err(e) => err_envelope(e)
        Ok(rep) => ok_envelope("monte_carlo", ToJson::to_json(rep))
      }
    }
  }
}

///|
/// Parse a `.zmx` file and optimize powered curvatures, back focus, and conic/even-asphere (`A4..A10`) terms via DLS.
#export_name("optimize_asphere_zmx_json")
pub fn optimize_asphere_zmx_json(
  zmx_text : String,
  target_efl_mm : Double,
) -> String {
  match @optics.LensSystem::from_zmx(strip_bom(zmx_text)) {
    Err(e) => err_envelope(e)
    Ok(sys) => {
      let vars : Array[@optics.OptimizationVariable] = []
      let last_opt = sys.surfaces.length() - 2
      for i in 1..<=last_opt {
        let s = sys.surfaces[i]
        let is_asph = match s.surface_type {
          @optics.EvenAsphere(_, _, _, _) => true
          @optics.Standard => false
        }
        if is_asph {
          vars.push(@optics.Conic(i))
          vars.push(@optics.AsphereA4(i))
          vars.push(@optics.AsphereA6(i))
          vars.push(@optics.AsphereA8(i))
          vars.push(@optics.AsphereA10(i))
        } else if s.curvature.abs() > 1.0e-12 {
          vars.push(@optics.Curvature(i))
        }
      }
      if vars.is_empty() {
        vars.push(@optics.Conic(1))
        vars.push(@optics.AsphereA4(1))
        vars.push(@optics.AsphereA6(1))
        vars.push(@optics.AsphereA8(1))
        vars.push(@optics.AsphereA10(1))
      }
      vars.push(@optics.Thickness(last_opt))
      let cfg = if target_efl_mm > 0.0 {
        @optics.OptimizationConfig::default(vars, target_efl_mm~)
      } else {
        @optics.OptimizationConfig::default(vars)
      }
      match sys.optimize_dls(cfg) {
        Err(e) => err_envelope(e)
        Ok(res) => {
          let out : Json = {
            "ok": ToJson::to_json(true),
            "schema": ToJson::to_json("moonbit.optics.v1"),
            "result": ToJson::to_json(res),
            "optimized_zmx": ToJson::to_json(res.optimized_system.to_zmx()),
          }
          out.stringify()
        }
      }
    }
  }
}

///|
/// Parse a `.zmx` file and optimize all powered interior curvatures + back-focus thickness via DLS.
#export_name("optimize_zmx_json")
pub fn optimize_zmx_json(zmx_text : String, target_efl_mm : Double) -> String {
  match @optics.LensSystem::from_zmx(strip_bom(zmx_text)) {
    Err(e) => err_envelope(e)
    Ok(sys) => {
      let vars : Array[@optics.OptimizationVariable] = []
      let last_opt = sys.surfaces.length() - 2
      for i in 1..<=last_opt {
        if sys.surfaces[i].curvature.abs() > 1.0e-12 {
          vars.push(@optics.Curvature(i))
        }
      }
      vars.push(@optics.Thickness(last_opt))
      let cfg = if target_efl_mm > 0.0 {
        @optics.OptimizationConfig::default(vars, target_efl_mm~)
      } else {
        @optics.OptimizationConfig::default(vars)
      }
      match sys.optimize_dls(cfg) {
        Err(e) => err_envelope(e)
        Ok(res) => {
          let out : Json = {
            "ok": ToJson::to_json(true),
            "schema": ToJson::to_json("moonbit.optics.v1"),
            "result": ToJson::to_json(res),
            "optimized_zmx": ToJson::to_json(res.optimized_system.to_zmx()),
          }
          out.stringify()
        }
      }
    }
  }
}

///|
/// Compare two `.zmx` designs (baseline vs candidate) for CI regression gating
/// over EFL drift, RMS spot increase, and Strehl drop tolerances.
#export_name("diff_zmx_json")
pub fn diff_zmx_json(
  baseline_zmx : String,
  candidate_zmx : String,
  max_efl_drift_mm : Double,
  max_rms_increase_mm : Double,
  max_strehl_drop : Double,
) -> String {
  match
    (
      @optics.LensSystem::from_zmx(strip_bom(baseline_zmx)),
      @optics.LensSystem::from_zmx(strip_bom(candidate_zmx)),
    ) {
    (Err(e), _) | (_, Err(e)) => err_envelope(e)
    (Ok(base_sys), Ok(cand_sys)) =>
      match (base_sys.analyze(), cand_sys.analyze()) {
        (Err(e), _) | (_, Err(e)) => err_envelope(e)
        (Ok(b_snap), Ok(c_snap)) => {
          let diff = @optics.compare_snapshots(
            b_snap,
            c_snap,
            max_efl_drift_mm~,
            max_rms_increase_mm~,
            max_strehl_drop~,
          )
          ok_envelope("diff", ToJson::to_json(diff))
        }
      }
  }
}

///|
/// Compute Tangential/Sagittal transverse ray aberration fan for `field_idx` from `.zmx`.
#export_name("ray_fan_zmx_json")
pub fn ray_fan_zmx_json(zmx_text : String, field_idx : Int32) -> String {
  match @optics.LensSystem::from_zmx(strip_bom(zmx_text)) {
    Err(e) => err_envelope(e)
    Ok(sys) =>
      match sys.compute_ray_fan(field_idx) {
        Err(e) => err_envelope(e)
        Ok(rep) => ok_envelope("ray_fan", ToJson::to_json(rep))
      }
  }
}

///|
/// Render a 2D FFT Diffraction MTF curve SVG for `field_idx` from `.zmx` text.
#export_name("render_mtf_svg_from_zmx")
pub fn render_mtf_svg_from_zmx(zmx_text : String, field_idx : Int32) -> String {
  match @optics.LensSystem::from_zmx(strip_bom(zmx_text)) {
    Err(e) => err_envelope(e)
    Ok(sys) =>
      match sys.compute_mtf(field_idx) {
        Err(e) => err_envelope(e)
        Ok(mtf) => @optics.render_mtf_svg(sys, mtf)
      }
  }
}

///|
/// Render a dual-panel LSA + Astigmatic Field Curvature / Distortion SVG from `.zmx` text.
#export_name("render_aberration_svg_from_zmx")
pub fn render_aberration_svg_from_zmx(zmx_text : String) -> String {
  match @optics.LensSystem::from_zmx(strip_bom(zmx_text)) {
    Err(e) => err_envelope(e)
    Ok(sys) =>
      match (sys.compute_lsa(), sys.compute_field_curves()) {
        (Err(e), _) | (_, Err(e)) => err_envelope(e)
        (Ok(lsa), Ok(fc)) => @optics.render_aberration_curves_svg(sys, lsa, fc)
      }
  }
}

///|
/// Render a Tangential/Sagittal Transverse Ray Fan SVG for `field_idx` from `.zmx` text.
#export_name("render_ray_fan_svg_from_zmx")
pub fn render_ray_fan_svg_from_zmx(
  zmx_text : String,
  field_idx : Int32,
) -> String {
  match @optics.LensSystem::from_zmx(strip_bom(zmx_text)) {
    Err(e) => err_envelope(e)
    Ok(sys) =>
      match sys.compute_ray_fan(field_idx) {
        Err(e) => err_envelope(e)
        Ok(fan) => @optics.render_ray_fan_svg(sys, fan)
      }
  }
}

///|
/// Render a 2D optical cross-section SVG from `.zmx` text.
#export_name("render_layout_svg_from_zmx")
pub fn render_layout_svg_from_zmx(zmx_text : String) -> String {
  match @optics.LensSystem::from_zmx(strip_bom(zmx_text)) {
    Err(e) => err_envelope(e)
    Ok(sys) => @optics.render_layout_svg(sys)
  }
}

///|
/// Render a multi-field Spot Diagram SVG from `.zmx` text.
#export_name("render_spot_svg_from_zmx")
pub fn render_spot_svg_from_zmx(zmx_text : String) -> String {
  match @optics.LensSystem::from_zmx(strip_bom(zmx_text)) {
    Err(e) => err_envelope(e)
    Ok(sys) =>
      match sys.compute_spot_diagram() {
        Err(e) => err_envelope(e)
        Ok(spot) => @optics.render_spot_svg(sys, spot)
      }
  }
}

///|
/// Compute Relative Illumination and Fresnel surface transmission using a 3-layer Q-H-Q BBAR stack.
#export_name("transmission_bbar_zmx_json")
pub fn transmission_bbar_zmx_json(zmx_text : String) -> String {
  match @optics.LensSystem::from_zmx(strip_bom(zmx_text)) {
    Err(e) => err_envelope(e)
    Ok(sys) => {
      let coating = @optics.CoatingModel::broadband_ar_3layer(
        sys.primary_wavelength_um(),
      )
      match sys.compute_relative_illumination(coating~) {
        Err(e) => err_envelope(e)
        Ok(rep) => ok_envelope("relative_illumination", ToJson::to_json(rep))
      }
    }
  }
}

///|
/// Compute Polychromatic Diffraction MTF across all declared wavelength channels for `field_idx`.
#export_name("poly_mtf_zmx_json")
pub fn poly_mtf_zmx_json(zmx_text : String, field_idx : Int32) -> String {
  match @optics.LensSystem::from_zmx(strip_bom(zmx_text)) {
    Err(e) => err_envelope(e)
    Ok(sys) =>
      match sys.compute_polychromatic_mtf(field_idx) {
        Err(e) => err_envelope(e)
        Ok(rep) => ok_envelope("polychromatic_mtf", ToJson::to_json(rep))
      }
  }
}

///|
/// Propagate a Gaussian laser beam (`waist_radius_mm`, `waist_z_mm`, `m2`) at primary wavelength.
#export_name("gaussian_zmx_json")
pub fn gaussian_zmx_json(
  zmx_text : String,
  waist_radius_mm : Double,
  waist_z_mm : Double,
  m2 : Double,
) -> String {
  match @optics.LensSystem::from_zmx(strip_bom(zmx_text)) {
    Err(e) => err_envelope(e)
    Ok(sys) => {
      let inp = @optics.GaussianBeamInput::new(
        waist_radius_mm,
        sys.primary_wavelength_um(),
        waist_z_mm~,
        m2~,
      )
      match sys.propagate_gaussian_beam(inp) {
        Err(e) => err_envelope(e)
        Ok(rep) => ok_envelope("gaussian_beam", ToJson::to_json(rep))
      }
    }
  }
}

///|
/// Parse and validate a Zemax `.zmx` prescription, returning canonical millimeter system metadata.
#export_name("validate_zmx_json")
pub fn validate_zmx_json(zmx_text : String) -> String {
  match @optics.LensSystem::from_zmx(strip_bom(zmx_text)) {
    Err(e) => err_envelope(e)
    Ok(sys) =>
      match sys.paraxial_analysis() {
        Err(e) => err_envelope(e)
        Ok(parax) => {
          let summary : Json = {
            "title": ToJson::to_json(sys.title),
            "surface_count": ToJson::to_json(sys.surfaces.length()),
            "wavelength_count": ToJson::to_json(sys.wavelengths.length()),
            "field_count": ToJson::to_json(sys.fields.length()),
            "stop_surface": ToJson::to_json(parax.stop_surface),
            "is_infinite_conjugate": ToJson::to_json(
              parax.is_infinite_conjugate,
            ),
            "primary_wavelength_um": ToJson::to_json(parax.wavelength_um),
            "enp_diameter_mm": ToJson::to_json(parax.enp_diameter),
            "efl_mm": ToJson::to_json(parax.efl),
            "bfl_mm": ToJson::to_json(parax.bfl),
            "working_f_number": ToJson::to_json(parax.working_f_number),
          }
          ok_envelope("summary", summary)
        }
      }
  }
}

///|
/// Render a Zemax/CODE V-style ASCII optical engineering report from `.zmx` text.
#export_name("format_report_text_from_zmx")
pub fn format_report_text_from_zmx(zmx_text : String) -> String {
  match @optics.LensSystem::from_zmx(strip_bom(zmx_text)) {
    Err(e) => err_envelope(e)
    Ok(sys) =>
      match sys.format_report_text() {
        Err(e) => err_envelope(e)
        Ok(rpt) => rpt
      }
  }
}

///|
/// Render a self-contained offline HTML Optical Engineering Report from `.zmx` text.
#export_name("render_report_html_from_zmx")
pub fn render_report_html_from_zmx(zmx_text : String) -> String {
  match @optics.LensSystem::from_zmx(strip_bom(zmx_text)) {
    Err(e) => err_envelope(e)
    Ok(sys) =>
      match @optics.render_report_html(sys) {
        Err(e) => err_envelope(e)
        Ok(html) => html
      }
  }
}
