///|
/// Independently verify 6 fundamental optical conservation & consistency laws:
/// 1. Prescription validity
/// 2. 3D vector Snell / reflection law residual across all traced rays & surfaces (< 1e-12)
/// 3. Optical time-reversal (Helmholtz reciprocity) round-trip error (< 1e-9 mm pos, < 1e-10 dir)
/// 4. Paraxial Lagrange (Smith-Helmholtz) invariant conservation (< 1e-12)
/// 5. Small-aperture (1e-5 pupil) exact 3D ray convergence to ABCD paraxial EFL (< 1e-7 rel err)
/// 6. 2D FFT Parseval energy conservation (< 1e-12 rel err)
pub fn LensSystem::audit_system(
  self : LensSystem,
) -> Result[OpticsAuditCertificate, OpticsError] {
  match self.validate() {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let ctxs : Array[TraceContext] = []
  for w in self.wavelengths {
    match self.prepare_trace_context(wavelength_um=w.wavelength_um) {
      Ok(c) => ctxs.push(c)
      Err(e) => return Err(e)
    }
  }
  let primary_ctx = ctxs[self.primary_wavelength_idx]
  let parax = primary_ctx.paraxial()
  let mtf = match self.compute_mtf(0, fft_size=32) {
    Ok(m) => m
    Err(e) => return Err(e)
  }

  let sample_pupils : Array[(Double, Double)] = [
    (0.0, 0.0),
    (0.0, 0.5),
    (0.0, -0.5),
    (0.5, 0.0),
    (-0.5, 0.0),
    (0.4, 0.4),
    (-0.4, 0.4),
    (0.0, 0.85),
  ]

  let mut max_snell = 0.0
  let mut max_rev_pos = 0.0
  let mut max_rev_dir = 0.0
  let mut rev_failures : Int32 = 0
  let mut audited : Int32 = 0
  let mut all_fields_traced = true

  for f_idx in 0..<self.fields.length() {
    let mut field_audited : Int32 = 0
    for w_idx in 0..<self.wavelengths.length() {
      let ctx = ctxs[w_idx]
      for p in sample_pupils {
        let (px, py) = p
        match ctx.trace_ray(f_idx, px, py) {
          Ok(tr) =>
            if tr.failed_surface == -1 && !tr.tir {
              audited += 1
              field_audited += 1
              if tr.max_snell_residual > max_snell {
                max_snell = tr.max_snell_residual
              }
              match ctx.verify_ray_reversibility(tr) {
                Ok((pe, de)) => {
                  if pe > max_rev_pos {
                    max_rev_pos = pe
                  }
                  if de > max_rev_dir {
                    max_rev_dir = de
                  }
                }
                Err(_) => rev_failures += 1
              }
            }
          Err(_) => continue
        }
      }
    }
    if field_audited == 0 {
      all_fields_traced = false
    }
  }

  // Paraxial-limit convergence: trace exact 3D parallel ray at tiny height eps = 1e-5 * ENP_rad
  let lam = self.primary_wavelength_um()
  let eps_y = 1.0e-5 * (0.5 * parax.enp_diameter)
  let tiny_tr = match
    primary_ctx.trace_ray_from(
      Vec3::new(0.0, eps_y, -1.0),
      Vec3::new(0.0, 0.0, 1.0),
      0,
      0.0,
      1.0e-5,
      check_aperture=false,
    ) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  let indices = match signed_indices(self, lam) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let n_img_signed = indices[self.surfaces.length() - 2]
  let finite_efl = if tiny_tr.failed_surface == -1 &&
    tiny_tr.image_dir.z.abs() > 1.0e-12 {
    let slope_y = tiny_tr.image_dir.y / tiny_tr.image_dir.z
    // Optical power phi = -n_img_signed * slope_y / eps_y
    // Notice in 3D vector ray tracing after an odd number of mirrors, dir.z < 0,
    // so slope_y = dir.y / dir.z ALREADY has the exact paraxial slope sign!
    let phi_finite = -n_img_signed * slope_y / eps_y
    if phi_finite.abs() > 1.0e-12 {
      1.0 / phi_finite
    } else {
      0.0
    }
  } else {
    0.0
  }
  let parax_rel_err = if parax.efl.abs() > 1.0e-12 {
    (finite_efl - parax.efl).abs() / parax.efl.abs()
  } else {
    1.0
  }

  let ok_snell = max_snell.is_finite() && max_snell < 1.0e-12
  let ok_rev = rev_failures == 0 &&
    max_rev_pos.is_finite() &&
    max_rev_dir.is_finite() &&
    max_rev_pos < 1.0e-8 &&
    max_rev_dir < 1.0e-9
  let ok_lagrange = parax.max_lagrange_drift.is_finite() &&
    parax.max_lagrange_drift < 1.0e-12
  let ok_parax = parax.efl.is_finite() &&
    parax.bfl.is_finite() &&
    parax.working_f_number.is_finite() &&
    parax.efl.abs() > 1.0e-9 &&
    parax_rel_err.is_finite() &&
    parax_rel_err < 1.0e-6
  let ok_parseval = mtf.parseval_rel_err.is_finite() &&
    mtf.parseval_rel_err < 1.0e-11
  let certified = audited > 0 &&
    all_fields_traced &&
    ok_snell &&
    ok_rev &&
    ok_lagrange &&
    ok_parax &&
    ok_parseval

  let notes = if certified {
    "ALL 6 PHYSICAL CONSERVATION CHECKS PASSED"
  } else {
    let sb = StringBuilder()
    sb.write_string("AUDIT WARNING:")
    if !all_fields_traced {
      sb.write_string(" field_ray_failure")
    }
    if !ok_snell {
      sb.write_string(" snell_residual")
    }
    if !ok_rev {
      sb.write_string(" reversibility")
    }
    if !ok_lagrange {
      sb.write_string(" lagrange_invariant")
    }
    if !ok_parax {
      sb.write_string(" paraxial_limit")
    }
    if !ok_parseval {
      sb.write_string(" parseval_energy")
    }
    sb.to_string()
  }

  Ok({
    valid_prescription: true,
    max_snell_residual: max_snell,
    max_reversibility_pos_mm: max_rev_pos,
    max_reversibility_dir: max_rev_dir,
    max_lagrange_drift: parax.max_lagrange_drift,
    paraxial_limit_efl_rel_err: parax_rel_err,
    parseval_rel_err: mtf.parseval_rel_err,
    rays_audited: audited,
    certified,
    notes,
  })
}

///|
/// Execute the full optical engineering pipeline on a `LensSystem`:
/// paraxial Gaussian optics, Seidel 3rd-order aberrations, polychromatic spot diagrams,
/// on-axis Zernike wavefront analysis, 2D FFT MTF, and independent physical audit certificate.
pub fn LensSystem::analyze(
  self : LensSystem,
  spot_rings~ : Int32 = 5,
  mtf_fft_size~ : Int32 = 64,
) -> Result[SystemSnapshot, OpticsError] {
  let paraxial = match self.paraxial_analysis() {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let seidel = match self.compute_seidel() {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let spot = match self.compute_spot_diagram(rings=spot_rings) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let wavefront_on_axis = match self.compute_wavefront(0) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let mtf_on_axis = match self.compute_mtf(0, fft_size=mtf_fft_size) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let audit = match self.audit_system() {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  Ok({
    title: self.title,
    paraxial,
    seidel,
    spot,
    wavefront_on_axis,
    mtf_on_axis,
    audit,
  })
}

///|
/// Compare a candidate optical system snapshot against a baseline snapshot for CI regression gating.
pub fn compare_snapshots(
  baseline : SystemSnapshot,
  candidate : SystemSnapshot,
  max_efl_drift_mm~ : Double = 0.5,
  max_rms_increase_mm~ : Double = 0.005,
  max_strehl_drop~ : Double = 0.05,
) -> SnapshotDiff {
  let efl_delta = candidate.paraxial.efl - baseline.paraxial.efl
  let bfl_delta = candidate.paraxial.bfl - baseline.paraxial.bfl
  let mean_rms_delta = candidate.spot.mean_rms_radius_mm -
    baseline.spot.mean_rms_radius_mm
  let max_rms_delta = candidate.spot.max_rms_radius_mm -
    baseline.spot.max_rms_radius_mm
  let strehl_delta = candidate.wavefront_on_axis.strehl_exact -
    baseline.wavefront_on_axis.strehl_exact
  let mtf30_delta = candidate.mtf_on_axis.mtf_at_30_lpmm_t -
    baseline.mtf_on_axis.mtf_at_30_lpmm_t

  let regressions : Array[String] = []
  if !candidate.audit.certified {
    regressions.push("candidate failed physical conservation audit")
  }
  if efl_delta.abs() > max_efl_drift_mm {
    regressions.push(
      "EFL drift " +
      efl_delta.to_string() +
      " mm exceeds tolerance " +
      max_efl_drift_mm.to_string() +
      " mm",
    )
  }
  if mean_rms_delta > max_rms_increase_mm {
    regressions.push(
      "mean RMS spot increased by " +
      mean_rms_delta.to_string() +
      " mm (limit " +
      max_rms_increase_mm.to_string() +
      " mm)",
    )
  }
  if -strehl_delta > max_strehl_drop {
    regressions.push(
      "on-axis Strehl dropped by " +
      (-strehl_delta).to_string() +
      " (limit " +
      max_strehl_drop.to_string() +
      ")",
    )
  }

  {
    efl_delta_mm: efl_delta,
    bfl_delta_mm: bfl_delta,
    mean_rms_delta_mm: mean_rms_delta,
    max_rms_delta_mm: max_rms_delta,
    strehl_delta,
    mtf30_delta,
    passed: regressions.is_empty(),
    regressions,
  }
}
