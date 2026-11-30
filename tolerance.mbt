///|
/// Standard commercial-grade optical manufacturing tolerances (ISO 10110-inspired).
pub fn ToleranceSpec::commercial() -> ToleranceSpec {
  {
    radius_pct: 0.2, // +/- 0.2% radius of curvature
    thickness_mm: 0.05, // +/- 50 um center thickness / air space
    index_delta: 0.0005, // +/- 0.0005 glass refractive index
    decenter_mm: 0.025, // +/- 25 um surface decenter
    tilt_deg: 0.03, // +/- 0.03 deg (~1.8 arcmin) surface tilt
    use_back_focus_compensator: true,
  }
}

///|
/// Precision-grade optical manufacturing tolerances.
pub fn ToleranceSpec::precision() -> ToleranceSpec {
  {
    radius_pct: 0.1,
    thickness_mm: 0.02,
    index_delta: 0.0002,
    decenter_mm: 0.01,
    tilt_deg: 0.015,
    use_back_focus_compensator: true,
  }
}

///|
fn eval_tolerance_metric(
  sys : LensSystem,
  use_bf_comp : Bool,
) -> Result[(Double, Double), OpticsError] {
  let parax = match sys.paraxial_analysis() {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  let spot = match sys.compute_spot_diagram(rings=3) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let rms = if use_bf_comp {
    spot.best_focus_rms_mm
  } else {
    spot.mean_rms_radius_mm
  }
  Ok((rms, parax.efl))
}

///|
fn with_surface_replaced(
  sys : LensSystem,
  idx : Int32,
  new_surf : Surface,
) -> LensSystem {
  let surfs = sys.surfaces.copy()
  surfs[idx] = new_surf
  { ..sys, surfaces: surfs, }
}

///|
fn perturb_glass_index(
  glass : GlassModel,
  delta_n : Double,
) -> Result[GlassModel, OpticsError] {
  match glass {
    Air | Mirror => Ok(glass)
    _ => {
      let nd = match refractive_index(glass, lambda_d_um) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      let vd = match abbe_number_vd(glass) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      Ok(ModelGlass(glass_label(glass), nd + delta_n, vd))
    }
  }
}

///|
/// Run one-at-a-time manufacturing tolerance sensitivity analysis across all optical surfaces
/// and compute RSS and worst-case as-built RMS spot degradation budgets, sorted by severity.
pub fn LensSystem::run_tolerance_analysis(
  self : LensSystem,
  spec : ToleranceSpec,
) -> Result[ToleranceReport, OpticsError] {
  let (nom_rms, nom_efl) = match
    eval_tolerance_metric(self, spec.use_back_focus_compensator) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let n_surf = self.surfaces.length()
  let last_opt = n_surf - 2
  let sens : Array[ToleranceSensitivity] = []

  for i in 1..<=last_opt {
    let s = self.surfaces[i]

    // 1. Radius tolerance (+/- radius_pct %)
    if spec.radius_pct > 0.0 && s.curvature.abs() > 1.0e-12 {
      let frac = spec.radius_pct / 100.0
      let sys_p = with_surface_replaced(self, i, {
        ..s,
        curvature: s.curvature / (1.0 + frac),
      })
      let sys_m = with_surface_replaced(self, i, {
        ..s,
        curvature: s.curvature / (1.0 - frac),
      })
      let (rp, ep) = match
        eval_tolerance_metric(sys_p, spec.use_back_focus_compensator) {
        Ok(v) => v
        Err(_) => (nom_rms + 1.0, nom_efl)
      }
      let (rm, em) = match
        eval_tolerance_metric(sys_m, spec.use_back_focus_compensator) {
        Ok(v) => v
        Err(_) => (nom_rms + 1.0, nom_efl)
      }
      let dp = rp - nom_rms
      let dm = rm - nom_rms
      let deg = if dp > dm {
        if dp > 0.0 {
          dp
        } else {
          0.0
        }
      } else if dm > 0.0 {
        dm
      } else {
        0.0
      }
      let efl_d = if (ep - nom_efl).abs() > (em - nom_efl).abs() {
        ep - nom_efl
      } else {
        em - nom_efl
      }
      sens.push({
        surface_index: i,
        parameter: "radius_pct",
        delta_value: spec.radius_pct,
        rms_change_plus_mm: dp,
        rms_change_minus_mm: dm,
        max_rms_degradation_mm: deg,
        efl_change_mm: efl_d,
      })
    }

    // 2. Thickness tolerance (skip final back-focus thickness if back-focus compensator is enabled)
    if spec.thickness_mm > 0.0 &&
      (i < last_opt || !spec.use_back_focus_compensator) &&
      s.thickness.abs() > 1.0e-9 {
      let sys_p = with_surface_replaced(self, i, {
        ..s,
        thickness: s.thickness + spec.thickness_mm,
      })
      let sys_m = with_surface_replaced(self, i, {
        ..s,
        thickness: s.thickness - spec.thickness_mm,
      })
      let (rp, ep) = match
        eval_tolerance_metric(sys_p, spec.use_back_focus_compensator) {
        Ok(v) => v
        Err(_) => (nom_rms + 1.0, nom_efl)
      }
      let (rm, em) = match
        eval_tolerance_metric(sys_m, spec.use_back_focus_compensator) {
        Ok(v) => v
        Err(_) => (nom_rms + 1.0, nom_efl)
      }
      let dp = rp - nom_rms
      let dm = rm - nom_rms
      let deg = if dp > dm {
        if dp > 0.0 {
          dp
        } else {
          0.0
        }
      } else if dm > 0.0 {
        dm
      } else {
        0.0
      }
      let efl_d = if (ep - nom_efl).abs() > (em - nom_efl).abs() {
        ep - nom_efl
      } else {
        em - nom_efl
      }
      sens.push({
        surface_index: i,
        parameter: "thickness_mm",
        delta_value: spec.thickness_mm,
        rms_change_plus_mm: dp,
        rms_change_minus_mm: dm,
        max_rms_degradation_mm: deg,
        efl_change_mm: efl_d,
      })
    }

    // 3. Glass refractive index tolerance
    let is_refractive_glass = match s.glass {
      Air | Mirror => false
      _ => true
    }
    if spec.index_delta > 0.0 && is_refractive_glass {
      match
        (
          perturb_glass_index(s.glass, spec.index_delta),
          perturb_glass_index(s.glass, -spec.index_delta),
        ) {
        (Ok(gp), Ok(gm)) => {
          let sys_p = with_surface_replaced(self, i, { ..s, glass: gp, })
          let sys_m = with_surface_replaced(self, i, { ..s, glass: gm, })
          let (rp, ep) = match
            eval_tolerance_metric(sys_p, spec.use_back_focus_compensator) {
            Ok(v) => v
            Err(_) => (nom_rms + 1.0, nom_efl)
          }
          let (rm, em) = match
            eval_tolerance_metric(sys_m, spec.use_back_focus_compensator) {
            Ok(v) => v
            Err(_) => (nom_rms + 1.0, nom_efl)
          }
          let dp = rp - nom_rms
          let dm = rm - nom_rms
          let deg = if dp > dm {
            if dp > 0.0 {
              dp
            } else {
              0.0
            }
          } else if dm > 0.0 {
            dm
          } else {
            0.0
          }
          let efl_d = if (ep - nom_efl).abs() > (em - nom_efl).abs() {
            ep - nom_efl
          } else {
            em - nom_efl
          }
          sens.push({
            surface_index: i,
            parameter: "index_delta",
            delta_value: spec.index_delta,
            rms_change_plus_mm: dp,
            rms_change_minus_mm: dm,
            max_rms_degradation_mm: deg,
            efl_change_mm: efl_d,
          })
        }
        _ => ()
      }
    }

    // 4. Surface decenter tolerance (only affects powered surfaces)
    if spec.decenter_mm > 0.0 && s.curvature.abs() > 1.0e-12 {
      let sys_p = with_surface_replaced(self, i, {
        ..s,
        decenter_y: s.decenter_y + spec.decenter_mm,
      })
      let sys_m = with_surface_replaced(self, i, {
        ..s,
        decenter_y: s.decenter_y - spec.decenter_mm,
      })
      let (rp, _) = match
        eval_tolerance_metric(sys_p, spec.use_back_focus_compensator) {
        Ok(v) => v
        Err(_) => (nom_rms + 1.0, nom_efl)
      }
      let (rm, _) = match
        eval_tolerance_metric(sys_m, spec.use_back_focus_compensator) {
        Ok(v) => v
        Err(_) => (nom_rms + 1.0, nom_efl)
      }
      let dp = rp - nom_rms
      let dm = rm - nom_rms
      let deg = if dp > dm {
        if dp > 0.0 {
          dp
        } else {
          0.0
        }
      } else if dm > 0.0 {
        dm
      } else {
        0.0
      }
      sens.push({
        surface_index: i,
        parameter: "decenter_y_mm",
        delta_value: spec.decenter_mm,
        rms_change_plus_mm: dp,
        rms_change_minus_mm: dm,
        max_rms_degradation_mm: deg,
        efl_change_mm: 0.0,
      })
    }

    // 5. Surface tilt tolerance
    if spec.tilt_deg > 0.0 &&
      (s.curvature.abs() > 1.0e-12 || is_refractive_glass || s.glass == Mirror) {
      let sys_p = with_surface_replaced(self, i, {
        ..s,
        tilt_x_deg: s.tilt_x_deg + spec.tilt_deg,
      })
      let sys_m = with_surface_replaced(self, i, {
        ..s,
        tilt_x_deg: s.tilt_x_deg - spec.tilt_deg,
      })
      let (rp, _) = match
        eval_tolerance_metric(sys_p, spec.use_back_focus_compensator) {
        Ok(v) => v
        Err(_) => (nom_rms + 1.0, nom_efl)
      }
      let (rm, _) = match
        eval_tolerance_metric(sys_m, spec.use_back_focus_compensator) {
        Ok(v) => v
        Err(_) => (nom_rms + 1.0, nom_efl)
      }
      let dp = rp - nom_rms
      let dm = rm - nom_rms
      let deg = if dp > dm {
        if dp > 0.0 {
          dp
        } else {
          0.0
        }
      } else if dm > 0.0 {
        dm
      } else {
        0.0
      }
      sens.push({
        surface_index: i,
        parameter: "tilt_x_deg",
        delta_value: spec.tilt_deg,
        rms_change_plus_mm: dp,
        rms_change_minus_mm: dm,
        max_rms_degradation_mm: deg,
        efl_change_mm: 0.0,
      })
    }
  }

  // Sort descending by max_rms_degradation_mm (insertion sort for determinism)
  for i in 1..<sens.length() {
    let key = sens[i]
    let mut j = i - 1
    while j >= 0 && sens[j].max_rms_degradation_mm < key.max_rms_degradation_mm {
      sens[j + 1] = sens[j]
      j -= 1
    }
    sens[j + 1] = key
  }

  let mut sum_sq = 0.0
  let mut sum_abs = 0.0
  for item in sens {
    sum_sq += item.max_rms_degradation_mm * item.max_rms_degradation_mm
    sum_abs += item.max_rms_degradation_mm
  }
  let rss_deg = sum_sq.sqrt()
  let as_built_rss = (nom_rms * nom_rms + sum_sq).sqrt()

  Ok({
    nominal_mean_rms_mm: nom_rms,
    rss_degradation_mm: rss_deg,
    as_built_rss_rms_mm: as_built_rss,
    worst_case_rms_mm: nom_rms + sum_abs,
    sensitivities: sens,
  })
}
