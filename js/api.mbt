///|
fn strip_bom(text : String) -> String {
  if !text.is_empty() && text[0] == 0xFEFF {
    text.exact_view(start=1, end=text.length()).to_owned()
  } else {
    text
  }
}

///|
/// Parse a Zemax `.zmx` prescription and run full paraxial, Seidel, spot, wavefront, MTF, and audit analysis.
#export_name("analyze_zmx_json")
pub fn analyze_zmx_json(zmx_text : String) -> String {
  let clean = strip_bom(zmx_text)
  let out : Json = match @optics.LensSystem::from_zmx(clean) {
    Err(e) => { "ok": ToJson::to_json(false), "error": ToJson::to_json(e) }
    Ok(sys) =>
      match sys.analyze() {
        Err(e) => { "ok": ToJson::to_json(false), "error": ToJson::to_json(e) }
        Ok(snap) =>
          { "ok": ToJson::to_json(true), "snapshot": ToJson::to_json(snap) }
      }
  }
  out.stringify()
}

///|
/// Parse a `.zmx` file and run manufacturing tolerance sensitivity & RSS budget analysis.
#export_name("tolerance_zmx_json")
pub fn tolerance_zmx_json(zmx_text : String, precision_grade : Bool) -> String {
  let clean = strip_bom(zmx_text)
  let spec = if precision_grade {
    @optics.ToleranceSpec::precision()
  } else {
    @optics.ToleranceSpec::commercial()
  }
  let out : Json = match @optics.LensSystem::from_zmx(clean) {
    Err(e) => { "ok": ToJson::to_json(false), "error": ToJson::to_json(e) }
    Ok(sys) =>
      match sys.run_tolerance_analysis(spec) {
        Err(e) => { "ok": ToJson::to_json(false), "error": ToJson::to_json(e) }
        Ok(rep) =>
          { "ok": ToJson::to_json(true), "tolerance": ToJson::to_json(rep) }
      }
  }
  out.stringify()
}

///|
/// Parse a `.zmx` file and optimize all powered interior curvatures + back-focus thickness via DLS.
#export_name("optimize_zmx_json")
pub fn optimize_zmx_json(zmx_text : String, target_efl_mm : Double) -> String {
  let clean = strip_bom(zmx_text)
  let out : Json = match @optics.LensSystem::from_zmx(clean) {
    Err(e) => { "ok": ToJson::to_json(false), "error": ToJson::to_json(e) }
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
        Err(e) => { "ok": ToJson::to_json(false), "error": ToJson::to_json(e) }
        Ok(res) =>
          {
            "ok": ToJson::to_json(true),
            "result": ToJson::to_json(res),
            "optimized_zmx": ToJson::to_json(res.optimized_system.to_zmx()),
          }
      }
    }
  }
  out.stringify()
}

///|
/// Compare two `.zmx` designs (baseline vs candidate) for CI regression gating.
#export_name("diff_zmx_json")
pub fn diff_zmx_json(
  baseline_zmx : String,
  candidate_zmx : String,
  max_efl_drift_mm : Double,
  max_rms_increase_mm : Double,
) -> String {
  let out : Json = match
    (
      @optics.LensSystem::from_zmx(strip_bom(baseline_zmx)),
      @optics.LensSystem::from_zmx(strip_bom(candidate_zmx)),
    ) {
    (Err(e), _) | (_, Err(e)) =>
      { "ok": ToJson::to_json(false), "error": ToJson::to_json(e) }
    (Ok(base_sys), Ok(cand_sys)) =>
      match (base_sys.analyze(), cand_sys.analyze()) {
        (Err(e), _) | (_, Err(e)) =>
          { "ok": ToJson::to_json(false), "error": ToJson::to_json(e) }
        (Ok(b_snap), Ok(c_snap)) => {
          let diff = @optics.compare_snapshots(
            b_snap,
            c_snap,
            max_efl_drift_mm~,
            max_rms_increase_mm~,
          )
          { "ok": ToJson::to_json(true), "diff": ToJson::to_json(diff) }
        }
      }
  }
  out.stringify()
}

///|
/// Render a 2D optical cross-section SVG from `.zmx` text.
#export_name("render_layout_svg_from_zmx")
pub fn render_layout_svg_from_zmx(zmx_text : String) -> String {
  match @optics.LensSystem::from_zmx(strip_bom(zmx_text)) {
    Err(e) => {
      let err : Json = {
        "ok": ToJson::to_json(false),
        "error": ToJson::to_json(e),
      }
      err.stringify()
    }
    Ok(sys) => @optics.render_layout_svg(sys)
  }
}

///|
/// Render a multi-field Spot Diagram SVG from `.zmx` text.
#export_name("render_spot_svg_from_zmx")
pub fn render_spot_svg_from_zmx(zmx_text : String) -> String {
  match @optics.LensSystem::from_zmx(strip_bom(zmx_text)) {
    Err(e) => {
      let err : Json = {
        "ok": ToJson::to_json(false),
        "error": ToJson::to_json(e),
      }
      err.stringify()
    }
    Ok(sys) =>
      match sys.compute_spot_diagram() {
        Err(e) => {
          let err : Json = {
            "ok": ToJson::to_json(false),
            "error": ToJson::to_json(e),
          }
          err.stringify()
        }
        Ok(spot) => @optics.render_spot_svg(sys, spot)
      }
  }
}

///|
/// Render a self-contained offline HTML Optical Engineering Report from `.zmx` text.
#export_name("render_report_html_from_zmx")
pub fn render_report_html_from_zmx(zmx_text : String) -> String {
  match @optics.LensSystem::from_zmx(strip_bom(zmx_text)) {
    Err(e) => {
      let err : Json = {
        "ok": ToJson::to_json(false),
        "error": ToJson::to_json(e),
      }
      err.stringify()
    }
    Ok(sys) =>
      match @optics.render_report_html(sys) {
        Err(e) => {
          let err : Json = {
            "ok": ToJson::to_json(false),
            "error": ToJson::to_json(e),
          }
          err.stringify()
        }
        Ok(html) => html
      }
  }
}
