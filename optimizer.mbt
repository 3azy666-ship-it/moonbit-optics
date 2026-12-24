///|
/// Default DLS optimization configuration targeting spot minimization with physical thickness guards.
pub fn OptimizationConfig::default(
  variables : Array[OptimizationVariable],
  target_efl_mm? : Double,
) -> OptimizationConfig {
  {
    variables,
    target_efl_mm,
    efl_weight: 2.0,
    axial_color_weight: 0.2,
    min_glass_thickness_mm: 1.5,
    min_air_thickness_mm: 0.2,
    max_iterations: 30,
    initial_damping: 1.0e-2,
    convergence_tol: 1.0e-7,
  }
}

///|
fn get_opt_var_value(sys : LensSystem, v : OptimizationVariable) -> Double {
  match v {
    Curvature(i) => sys.surfaces[i].curvature
    Thickness(i) => sys.surfaces[i].thickness
    Conic(i) => sys.surfaces[i].conic
    AsphereA4(i) =>
      match sys.surfaces[i].surface_type {
        Standard => 0.0
        EvenAsphere(a4, _, _, _) => a4
      }
    AsphereA6(i) =>
      match sys.surfaces[i].surface_type {
        Standard => 0.0
        EvenAsphere(_, a6, _, _) => a6
      }
    AsphereA8(i) =>
      match sys.surfaces[i].surface_type {
        Standard => 0.0
        EvenAsphere(_, _, a8, _) => a8
      }
    AsphereA10(i) =>
      match sys.surfaces[i].surface_type {
        Standard => 0.0
        EvenAsphere(_, _, _, a10) => a10
      }
  }
}

///|
fn opt_var_step(v : OptimizationVariable) -> Double {
  match v {
    Curvature(_) => 1.0e-5
    Thickness(_) => 1.0e-4
    Conic(_) => 1.0e-4
    AsphereA4(_) => 1.0e-7
    AsphereA6(_) => 1.0e-9
    AsphereA8(_) => 1.0e-11
    AsphereA10(_) => 1.0e-13
  }
}

///|
/// Return a new `LensSystem` with `variables` updated to `values`.
pub fn apply_optimization_variables(
  sys : LensSystem,
  variables : Array[OptimizationVariable],
  values : Array[Double],
) -> LensSystem {
  let new_surfs : Array[Surface] = []
  for s in sys.surfaces {
    new_surfs.push(s)
  }
  for k in 0..<variables.length() {
    let val = values[k]
    match variables[k] {
      Curvature(i) => {
        let s = new_surfs[i]
        new_surfs[i] = { ..s, curvature: val, }
      }
      Thickness(i) => {
        let s = new_surfs[i]
        new_surfs[i] = { ..s, thickness: val, }
      }
      Conic(i) => {
        let s = new_surfs[i]
        new_surfs[i] = { ..s, conic: val, }
      }
      AsphereA4(i) => {
        let s = new_surfs[i]
        let st : SurfaceType = match s.surface_type {
          Standard => EvenAsphere(val, 0.0, 0.0, 0.0)
          EvenAsphere(_, a6, a8, a10) => EvenAsphere(val, a6, a8, a10)
        }
        new_surfs[i] = { ..s, surface_type: st, }
      }
      AsphereA6(i) => {
        let s = new_surfs[i]
        let st : SurfaceType = match s.surface_type {
          Standard => EvenAsphere(0.0, val, 0.0, 0.0)
          EvenAsphere(a4, _, a8, a10) => EvenAsphere(a4, val, a8, a10)
        }
        new_surfs[i] = { ..s, surface_type: st, }
      }
      AsphereA8(i) => {
        let s = new_surfs[i]
        let st : SurfaceType = match s.surface_type {
          Standard => EvenAsphere(0.0, 0.0, val, 0.0)
          EvenAsphere(a4, a6, _, a10) => EvenAsphere(a4, a6, val, a10)
        }
        new_surfs[i] = { ..s, surface_type: st, }
      }
      AsphereA10(i) => {
        let s = new_surfs[i]
        let st : SurfaceType = match s.surface_type {
          Standard => EvenAsphere(0.0, 0.0, 0.0, val)
          EvenAsphere(a4, a6, a8, _) => EvenAsphere(a4, a6, a8, val)
        }
        new_surfs[i] = { ..s, surface_type: st, }
      }
    }
  }
  { ..sys, surfaces: new_surfs, }
}

///|
/// Evaluate the optical merit residual vector `r(x)` for DLS optimization.
/// Returns `(residuals, merit_sum_sq, mean_rms_mm, efl_mm)`.
fn eval_merit_residuals(
  sys : LensSystem,
  cfg : OptimizationConfig,
  pupil : Array[(Double, Double)],
) -> Result[(Array[Double], Double, Double, Double), OpticsError] {
  let ctxs : Array[TraceContext] = []
  for wspec in sys.wavelengths {
    match sys.prepare_trace_context(wavelength_um=wspec.wavelength_um) {
      Ok(c) => ctxs.push(c)
      Err(e) => return Err(e)
    }
  }
  let parax = ctxs[sys.primary_wavelength_idx].paraxial()
  let residuals : Array[Double] = []
  let mut sum_rms = 0.0

  for f_idx in 0..<sys.fields.length() {
    let xs : Array[Double] = []
    let ys : Array[Double] = []
    let ws : Array[Double] = []
    let mut sum_w = 0.0
    let mut sum_wx = 0.0
    let mut sum_wy = 0.0

    for w_idx in 0..<sys.wavelengths.length() {
      let wspec = sys.wavelengths[w_idx]
      let ctx = ctxs[w_idx]
      for p in pupil {
        let (px, py) = p
        match ctx.trace_ray(f_idx, px, py, check_aperture=false) {
          Ok(tr) =>
            if tr.failed_surface == -1 && !tr.tir {
              xs.push(tr.image_x)
              ys.push(tr.image_y)
              ws.push(wspec.weight)
              sum_w += wspec.weight
              sum_wx += wspec.weight * tr.image_x
              sum_wy += wspec.weight * tr.image_y
            } else {
              // Strong penalty for missed surface / TIR
              xs.push(10.0)
              ys.push(10.0)
              ws.push(wspec.weight)
              sum_w += wspec.weight
            }
          Err(_) => {
            xs.push(10.0)
            ys.push(10.0)
            ws.push(wspec.weight)
            sum_w += wspec.weight
          }
        }
      }
    }

    let cx = if sum_w > 0.0 { sum_wx / sum_w } else { 0.0 }
    let cy = if sum_w > 0.0 { sum_wy / sum_w } else { 0.0 }
    let mut field_var = 0.0
    for k in 0..<xs.length() {
      let dx = xs[k] - cx
      let dy = ys[k] - cy
      let w_norm = if sum_w > 0.0 { ws[k] / sum_w } else { 1.0 }
      field_var += w_norm * (dx * dx + dy * dy)
      let sw = w_norm.sqrt()
      residuals.push(sw * dx)
      residuals.push(sw * dy)
    }
    sum_rms += field_var.sqrt()
  }

  let mean_rms = if sys.fields.is_empty() {
    0.0
  } else {
    sum_rms / sys.fields.length().to_double()
  }

  // Optional target EFL constraint
  match cfg.target_efl_mm {
    Some(target_efl) =>
      if target_efl.abs() > 1.0e-9 && cfg.efl_weight > 0.0 {
        residuals.push(cfg.efl_weight * (parax.efl - target_efl) / target_efl)
      }
    None => ()
  }

  // Optional Seidel axial color residual
  if cfg.axial_color_weight > 0.0 && sys.wavelengths.length() >= 2 {
    match sys.compute_seidel() {
      Ok(seid) =>
        residuals.push(cfg.axial_color_weight * seid.longitudinal_color_mm)
      Err(_) => residuals.push(cfg.axial_color_weight * 10.0)
    }
  }

  // Soft boundary constraints for positive glass/air thicknesses (skip mirrors with negative fold distances)
  let n_surf = sys.surfaces.length()
  let mut mirror_sign = 1.0
  for i in 1..<(n_surf - 1) {
    let s = sys.surfaces[i]
    match s.glass {
      Mirror => mirror_sign = -mirror_sign
      _ => ()
    }
    if mirror_sign > 0.0 {
      let is_glass = match s.glass {
        Air | Mirror => false
        _ => true
      }
      let min_t = if is_glass {
        cfg.min_glass_thickness_mm
      } else {
        cfg.min_air_thickness_mm
      }
      if s.thickness < min_t {
        residuals.push(20.0 * (min_t - s.thickness))
      } else {
        residuals.push(0.0)
      }
    } else {
      residuals.push(0.0)
    }
  }

  let mut merit_sq = 0.0
  for r in residuals {
    merit_sq += r * r
  }
  Ok((residuals, merit_sq.sqrt(), mean_rms, parax.efl))
}

///|
/// Optimize a `LensSystem` using Damped Least Squares (Levenberg-Marquardt)
/// with central-difference Jacobian, diagonal Marquardt scaling, and adaptive damping.
pub fn LensSystem::optimize_dls(
  self : LensSystem,
  cfg : OptimizationConfig,
) -> Result[OptimizationResult, OpticsError] {
  match self.validate() {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  if cfg.max_iterations < 1 {
    return Err(ValidationError(0, "optimization max_iterations must be >= 1"))
  }
  if !cfg.efl_weight.is_finite() ||
    cfg.efl_weight < 0.0 ||
    !cfg.axial_color_weight.is_finite() ||
    cfg.axial_color_weight < 0.0 ||
    !cfg.min_glass_thickness_mm.is_finite() ||
    cfg.min_glass_thickness_mm < 0.0 ||
    !cfg.min_air_thickness_mm.is_finite() ||
    cfg.min_air_thickness_mm < 0.0 ||
    !cfg.initial_damping.is_finite() ||
    !cfg.convergence_tol.is_finite() ||
    cfg.convergence_tol < 0.0 {
    return Err(
      ValidationError(
        0, "optimization configuration contains non-finite or negative parameter",
      ),
    )
  }
  match cfg.target_efl_mm {
    Some(te) =>
      if !te.is_finite() {
        return Err(
          ValidationError(0, "optimization target_efl_mm must be finite"),
        )
      }
    None => ()
  }
  let n_vars = cfg.variables.length()
  if n_vars == 0 {
    return Err(
      ValidationError(0, "optimization requires at least one variable"),
    )
  }
  let n_surf = self.surfaces.length()
  for v in cfg.variables {
    let idx = match v {
      Curvature(i)
      | Thickness(i)
      | Conic(i)
      | AsphereA4(i)
      | AsphereA6(i)
      | AsphereA8(i)
      | AsphereA10(i) => i
    }
    if idx <= 0 || idx >= n_surf - 1 {
      return Err(
        ValidationError(
          idx, "optimization variable surface index must be an interior optical surface",
        ),
      )
    }
  }

  let pupil = hexapolar_pupil_grid(4) // 61 rays across 4 radial zones overdetermines A4/A6/A8 cleanly
  let x = Array::make(n_vars, 0.0)
  for j in 0..<n_vars {
    x[j] = get_opt_var_value(self, cfg.variables[j])
  }

  let mut cur_sys = self
  let (r0, m0, rms0, efl0) = match eval_merit_residuals(cur_sys, cfg, pupil) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let mut cur_r = r0
  let mut cur_merit = m0
  let mut cur_rms = rms0
  let mut cur_efl = efl0
  let mut mu = if cfg.initial_damping > 0.0 {
    cfg.initial_damping
  } else {
    1.0e-2
  }
  let mut converged = false
  let history : Array[OptimizationIteration] = [
    {
      iteration: 0,
      merit: m0,
      mean_rms_spot_mm: rms0,
      efl_mm: efl0,
      damping: mu,
      accepted: true,
    },
  ]

  let mut iter_done : Int32 = 0
  for iter in 1..<=cfg.max_iterations {
    iter_done = iter
    let m_res = cur_r.length()
    // Build central-difference Jacobian J (m_res x n_vars)
    let jac = Array::make(m_res * n_vars, 0.0)
    for j in 0..<n_vars {
      let h = opt_var_step(cfg.variables[j])
      let x_plus = x.copy()
      let x_minus = x.copy()
      x_plus[j] += h
      x_minus[j] -= h
      let sys_p = apply_optimization_variables(self, cfg.variables, x_plus)
      let sys_m = apply_optimization_variables(self, cfg.variables, x_minus)
      let rp = match eval_merit_residuals(sys_p, cfg, pupil) {
        Ok((rv, _, _, _)) => rv
        Err(_) => cur_r
      }
      let rm = match eval_merit_residuals(sys_m, cfg, pupil) {
        Ok((rv, _, _, _)) => rv
        Err(_) => cur_r
      }
      let inv_2h = 1.0 / (2.0 * h)
      let lim = if rp.length() < m_res {
        rp.length()
      } else if rm.length() < m_res {
        rm.length()
      } else {
        m_res
      }
      for i in 0..<lim {
        jac[i * n_vars + j] = (rp[i] - rm[i]) * inv_2h
      }
    }

    // Column-equilibrate Jacobian J so variables spanning 10+ orders of magnitude
    // (e.g. Thickness ~ 10 mm, Curvature ~ 1e-2, A4 ~ 1e-5, A6 ~ 1e-8) have unit-norm
    // columns before forming normal equations H = J_hat^T J_hat (avoiding squaring scale ratios).
    let col_scales = Array::make(n_vars, 1.0)
    for j in 0..<n_vars {
      let mut norm_sq = 0.0
      for i in 0..<m_res {
        let v = jac[i * n_vars + j]
        norm_sq += v * v
      }
      let s = norm_sq.sqrt()
      col_scales[j] = if s > 1.0e-18 { s } else { 1.0 }
      if s > 1.0e-18 {
        let inv_s = 1.0 / s
        for i in 0..<m_res {
          jac[i * n_vars + j] *= inv_s
        }
      }
    }

    // Form equilibrated normal equations H = J_hat^T J_hat (unit diagonal) and g = -J_hat^T r
    let h_mat = Array::make(n_vars * n_vars, 0.0)
    let neg_g = Array::make(n_vars, 0.0)
    for j in 0..<n_vars {
      let mut gj = 0.0
      for i in 0..<m_res {
        gj += jac[i * n_vars + j] * cur_r[i]
      }
      neg_g[j] = -gj
      for k in j..<n_vars {
        let mut s = 0.0
        for i in 0..<m_res {
          s += jac[i * n_vars + j] * jac[i * n_vars + k]
        }
        h_mat[j * n_vars + k] = s
        h_mat[k * n_vars + j] = s
      }
    }

    // Adaptive Marquardt damping inner search
    let mut step_accepted = false
    let mut best_rel_improve = 0.0
    for _ in 0..<8 {
      let damped = h_mat.copy()
      for j in 0..<n_vars {
        damped[j * n_vars + j] += mu + 1.0e-12
      }
      match solve_linear_system(n_vars, damped, neg_g, "dls_optimizer") {
        Err(_) => mu = if mu * 10.0 < 1.0e10 { mu * 10.0 } else { 1.0e10 }
        Ok(dx_hat) => {
          let x_try = x.copy()
          for j in 0..<n_vars {
            x_try[j] += dx_hat[j] / col_scales[j]
          }
          let sys_try = apply_optimization_variables(self, cfg.variables, x_try)
          match eval_merit_residuals(sys_try, cfg, pupil) {
            Ok((r_try, m_try, rms_try, efl_try)) =>
              if m_try < cur_merit {
                best_rel_improve = if cur_merit > 1.0e-15 {
                  (cur_merit - m_try) / cur_merit
                } else {
                  0.0
                }
                for j in 0..<n_vars {
                  x[j] = x_try[j]
                }
                cur_sys = sys_try
                cur_r = r_try
                cur_merit = m_try
                cur_rms = rms_try
                cur_efl = efl_try
                mu = if mu / 3.0 > 1.0e-9 { mu / 3.0 } else { 1.0e-9 }
                step_accepted = true
                break
              } else {
                mu = if mu * 5.0 < 1.0e10 { mu * 5.0 } else { 1.0e10 }
              }
            Err(_) => mu = if mu * 5.0 < 1.0e10 { mu * 5.0 } else { 1.0e10 }
          }
        }
      }
    }

    history.push({
      iteration: iter,
      merit: cur_merit,
      mean_rms_spot_mm: cur_rms,
      efl_mm: cur_efl,
      damping: mu,
      accepted: step_accepted,
    })

    if !step_accepted || best_rel_improve < cfg.convergence_tol {
      converged = true
      break
    }
  }

  let denom_rms = if cur_rms > 1.0e-12 { cur_rms } else { 1.0e-12 }
  let improvement = if rms0 > 1.0e-15 { rms0 / denom_rms } else { 1.0 }
  Ok({
    initial_merit: m0,
    final_merit: cur_merit,
    initial_mean_rms_mm: rms0,
    final_mean_rms_mm: cur_rms,
    improvement_factor: improvement,
    iterations: iter_done,
    converged,
    history,
    optimized_system: cur_sys,
  })
}
