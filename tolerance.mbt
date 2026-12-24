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
fn validate_tolerance_spec(spec : ToleranceSpec) -> Result[Unit, OpticsError] {
  if !spec.radius_pct.is_finite() ||
    spec.radius_pct < 0.0 ||
    spec.radius_pct >= 50.0 {
    return Err(
      ValidationError(0, "tolerance radius_pct must be finite in [0, 50)"),
    )
  }
  if !spec.thickness_mm.is_finite() || spec.thickness_mm < 0.0 {
    return Err(
      ValidationError(0, "tolerance thickness_mm must be non-negative finite"),
    )
  }
  if !spec.index_delta.is_finite() || spec.index_delta < 0.0 {
    return Err(
      ValidationError(0, "tolerance index_delta must be non-negative finite"),
    )
  }
  if !spec.decenter_mm.is_finite() || spec.decenter_mm < 0.0 {
    return Err(
      ValidationError(0, "tolerance decenter_mm must be non-negative finite"),
    )
  }
  if !spec.tilt_deg.is_finite() || spec.tilt_deg < 0.0 {
    return Err(
      ValidationError(0, "tolerance tilt_deg must be non-negative finite"),
    )
  }
  Ok(())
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
  for f in spot.fields {
    if f.points.is_empty() {
      return Err(
        RayTraceFailure(
          0,
          "all rays vignetted/failed on field " + f.field_idx.to_string(),
        ),
      )
    }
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
  primary_wavelength_um : Double,
) -> Result[GlassModel, OpticsError] {
  match glass {
    Air | Mirror => Ok(glass)
    ModelGlass(name, nd, vd) => {
      let n_new = nd + delta_n
      if n_new <= 1.0 {
        Err(NumericalError("tolerance", "perturbed index <= 1.0"))
      } else {
        Ok(ModelGlass(name, n_new, vd))
      }
    }
    _ =>
      // Use exact visible F/d/C Cauchy preservation when in visible band, and fall back to
      // primary-wavelength constant-offset index perturbation for UV/IR materials (e.g. Ge/Si/CaF2).
      if primary_wavelength_um >= 0.38 && primary_wavelength_um <= 0.78 {
        match (refractive_index(glass, lambda_d_um), abbe_number_vd(glass)) {
          (Ok(nd), Ok(vd)) =>
            if nd + delta_n > 1.0 {
              Ok(ModelGlass(glass_label(glass), nd + delta_n, vd))
            } else {
              Err(NumericalError("tolerance", "perturbed index <= 1.0"))
            }
          _ =>
            match refractive_index(glass, primary_wavelength_um) {
              Ok(np) =>
                if np + delta_n > 1.0 {
                  Ok(ModelGlass(glass_label(glass), np + delta_n, 0.0))
                } else {
                  Err(NumericalError("tolerance", "perturbed index <= 1.0"))
                }
              Err(e) => Err(e)
            }
        }
      } else {
        match refractive_index(glass, primary_wavelength_um) {
          Ok(np) =>
            if np + delta_n > 1.0 {
              Ok(ModelGlass(glass_label(glass), np + delta_n, 0.0))
            } else {
              Err(NumericalError("tolerance", "perturbed index <= 1.0"))
            }
          Err(e) => Err(e)
        }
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
  match validate_tolerance_spec(spec) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let lam_p = self.primary_wavelength_um()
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
          perturb_glass_index(s.glass, spec.index_delta, lam_p),
          perturb_glass_index(s.glass, -spec.index_delta, lam_p),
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

///|
/// Deterministic SplitMix64 PRNG state (bit-identical across JS, Wasm-GC, and Native).
priv struct SplitMix64 {
  mut state : UInt64
}

///|
fn SplitMix64::next_u64(self : SplitMix64) -> UInt64 {
  self.state = self.state + 0x9E3779B97F4A7C15UL
  let mut z = self.state
  z = (z ^ (z >> 30)) * 0xBF58476D1CE4E5B9UL
  z = (z ^ (z >> 27)) * 0x94D049BB133111EBUL
  z ^ (z >> 31)
}

///|
/// Uniform double in `(0, 1)`.
fn SplitMix64::next_unit(self : SplitMix64) -> Double {
  let u = self.next_u64() >> 11
  let v = u.to_double() * (1.0 / 9007199254740992.0) // 2^-53
  if v < 1.0e-15 {
    1.0e-15
  } else if v > 1.0 - 1.0e-15 {
    1.0 - 1.0e-15
  } else {
    v
  }
}

///|
/// Truncated standard normal sample `N(0, 1)` clamped to `[-2.5, +2.5]` (Box-Muller),
/// representing realistic +/-2-sigma manufacturing tolerance bounds (divided by 2.0 => sigma = tol/2).
fn SplitMix64::next_tol_factor(self : SplitMix64) -> Double {
  let u1 = self.next_unit()
  let u2 = self.next_unit()
  let z = (-2.0 * @math.ln(u1)).sqrt() * @math.cos(2.0 * @math.PI * u2)
  let clamped = if z > 2.5 { 2.5 } else if z < -2.5 { -2.5 } else { z }
  clamped * 0.5 // 2-sigma = +/- 1.0 * spec
}

///|
/// Run a deterministic seeded Monte Carlo manufacturing tolerance simulation perturbing
/// all optical surface radii, thicknesses, refractive indices, decenters, and tilts
/// simultaneously across `trials` random builds.
pub fn LensSystem::run_monte_carlo_tolerance(
  self : LensSystem,
  spec : ToleranceSpec,
  trials~ : Int32 = 40,
  seed~ : UInt64 = 20261130UL,
  spec_limit_rms_mm? : Double,
) -> Result[MonteCarloToleranceReport, OpticsError] {
  match validate_tolerance_spec(spec) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  match spec_limit_rms_mm {
    Some(v) =>
      if !v.is_finite() || v <= 0.0 {
        return Err(
          ValidationError(0, "spec_limit_rms_mm must be positive finite"),
        )
      }
    None => ()
  }
  let lam_p = self.primary_wavelength_um()
  let n_trials = if trials < 5 { 5 } else { trials }
  let (nom_rms, _) = match
    eval_tolerance_metric(self, spec.use_back_focus_compensator) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let limit = match spec_limit_rms_mm {
    Some(v) => v
    None => if nom_rms > 0.005 { nom_rms * 1.5 } else { nom_rms + 0.01 }
  }
  let n_surf = self.surfaces.length()
  let last_opt = n_surf - 2
  let rng : SplitMix64 = { state: seed, }
  let results : Array[Double] = []
  let mut passed_count : Int32 = 0
  let mut sum_rms = 0.0

  for _ in 0..<n_trials {
    let surfs = self.surfaces.copy()
    for i in 1..<=last_opt {
      let mut s = surfs[i]
      if spec.radius_pct > 0.0 && s.curvature.abs() > 1.0e-12 {
        let frac = spec.radius_pct / 100.0 * rng.next_tol_factor()
        s = { ..s, curvature: s.curvature / (1.0 + frac), }
      }
      if spec.thickness_mm > 0.0 &&
        (i < last_opt || !spec.use_back_focus_compensator) &&
        s.thickness.abs() > 1.0e-9 {
        let dt = spec.thickness_mm * rng.next_tol_factor()
        s = { ..s, thickness: s.thickness + dt, }
      }
      let is_glass = match s.glass {
        Air | Mirror => false
        _ => true
      }
      if spec.index_delta > 0.0 && is_glass {
        let dn = spec.index_delta * rng.next_tol_factor()
        match perturb_glass_index(s.glass, dn, lam_p) {
          Ok(g2) => s = { ..s, glass: g2, }
          Err(_) => ()
        }
      }
      if spec.decenter_mm > 0.0 && s.curvature.abs() > 1.0e-12 {
        s = {
          ..s,
          decenter_x: s.decenter_x + spec.decenter_mm * rng.next_tol_factor(),
          decenter_y: s.decenter_y + spec.decenter_mm * rng.next_tol_factor(),
        }
      }
      if spec.tilt_deg > 0.0 &&
        (s.curvature.abs() > 1.0e-12 || is_glass || s.glass == Mirror) {
        s = {
          ..s,
          tilt_x_deg: s.tilt_x_deg + spec.tilt_deg * rng.next_tol_factor(),
          tilt_y_deg: s.tilt_y_deg + spec.tilt_deg * rng.next_tol_factor(),
        }
      }
      surfs[i] = s
    }
    let trial_sys : LensSystem = { ..self, surfaces: surfs, }
    let r_val = match
      eval_tolerance_metric(trial_sys, spec.use_back_focus_compensator) {
      Ok((r, _)) => r
      Err(_) => limit * 2.0
    }
    results.push(r_val)
    sum_rms += r_val
    if r_val <= limit {
      passed_count += 1
    }
  }

  // Insertion sort ascending for exact percentiles
  for i in 1..<results.length() {
    let key = results[i]
    let mut j = i - 1
    while j >= 0 && results[j] > key {
      results[j + 1] = results[j]
      j -= 1
    }
    results[j + 1] = key
  }

  let pct_at = fn(p : Double) -> Double {
    let idx_f = p * (results.length() - 1).to_double()
    let lo = idx_f.floor().to_int()
    let hi = if lo + 1 < results.length() { lo + 1 } else { lo }
    let frac = idx_f - lo.to_double()
    results[lo] + frac * (results[hi] - results[lo])
  }

  Ok({
    trials: n_trials,
    seed,
    nominal_rms_mm: nom_rms,
    mean_rms_mm: sum_rms / n_trials.to_double(),
    median_rms_mm: pct_at(0.50),
    p90_rms_mm: pct_at(0.90),
    p98_rms_mm: pct_at(0.98),
    max_rms_mm: results[results.length() - 1],
    spec_limit_rms_mm: limit,
    pass_yield_pct: 100.0 * passed_count.to_double() / n_trials.to_double(),
  })
}
