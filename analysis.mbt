///|
/// Generate deterministic hexapolar pupil sample coordinates `(px, py)` inside the unit disk.
/// With `rings` concentric rings, produces `1 + 3 * rings * (rings + 1)` samples.
pub fn hexapolar_pupil_grid(rings : Int32) -> Array[(Double, Double)] {
  let pts : Array[(Double, Double)] = [(0.0, 0.0)]
  let two_pi = 2.0 * @math.PI
  for r_idx in 1..<=rings {
    let rho = r_idx.to_double() / rings.to_double()
    let n_ang = 6 * r_idx
    for k in 0..<n_ang {
      let theta = two_pi * k.to_double() / n_ang.to_double()
      pts.push((rho * @math.cos(theta), rho * @math.sin(theta)))
    }
  }
  pts
}

///|
fn field_display_label(f : FieldSpec) -> String {
  match f {
    AngleDeg(hx, hy) =>
      if hx == 0.0 {
        hy.to_string() + " deg"
      } else {
        "(" + hx.to_string() + ", " + hy.to_string() + ") deg"
      }
    ObjectHeightMm(ox, oy) =>
      if ox == 0.0 {
        oy.to_string() + " mm"
      } else {
        "(" + ox.to_string() + ", " + oy.to_string() + ") mm"
      }
  }
}

///|
/// Compute multi-field polychromatic spot diagram, Airy disk diffraction-limit check,
/// distortion percentage, and exact analytical through-focus best image shift.
pub fn LensSystem::compute_spot_diagram(
  self : LensSystem,
  rings~ : Int32 = 5,
) -> Result[SpotReport, OpticsError] {
  let ctxs : Array[TraceContext] = []
  for wspec in self.wavelengths {
    match self.prepare_trace_context(wavelength_um=wspec.wavelength_um) {
      Ok(c) => ctxs.push(c)
      Err(e) => return Err(e)
    }
  }
  let primary_ctx = ctxs[self.primary_wavelength_idx]
  let parax = primary_ctx.paraxial()
  let pupil = hexapolar_pupil_grid(rings)
  let lam_primary_mm = self.primary_wavelength_um() * 1.0e-3
  let airy_r = 1.22 * lam_primary_mm * parax.working_f_number
  let deg2rad = @math.PI / 180.0

  let field_results : Array[SpotFieldResult] = []
  let mut max_rms = 0.0
  let mut sum_rms = 0.0

  // Accumulators for analytical global best-focus shift dz* minimizing weighted variance
  let mut bf_num = 0.0
  let mut bf_den = 0.0

  // Also store per-ray (field_idx, weight, x, y, sx, sy) for exact best-focus RMS evaluation
  let bf_fidx : Array[Int32] = []
  let bf_w : Array[Double] = []
  let bf_x : Array[Double] = []
  let bf_y : Array[Double] = []
  let bf_sx : Array[Double] = []
  let bf_sy : Array[Double] = []

  for f_idx in 0..<self.fields.length() {
    let f = self.fields[f_idx]
    let chief = match primary_ctx.trace_ray(f_idx, 0.0, 0.0) {
      Ok(r) => r
      Err(e) => return Err(e)
    }
    let chief_x = chief.image_x
    let chief_y = chief.image_y

    let pts : Array[SpotRayPoint] = []
    let ray_w : Array[Double] = []
    let ray_sx : Array[Double] = []
    let ray_sy : Array[Double] = []
    let mut sum_w = 0.0
    let mut sum_wx = 0.0
    let mut sum_wy = 0.0
    let mut sum_wsx = 0.0
    let mut sum_wsy = 0.0
    let mut traced : Int32 = 0
    let mut vig_count : Int32 = 0

    for w_idx in 0..<self.wavelengths.length() {
      let wspec = self.wavelengths[w_idx]
      let ctx = ctxs[w_idx]
      for p in pupil {
        let (px, py) = p
        traced += 1
        match ctx.trace_ray(f_idx, px, py) {
          Ok(res) =>
            if res.failed_surface != -1 || res.tir || res.vignetted {
              vig_count += 1
            } else if res.image_dir.z.abs() > 1.0e-12 {
              let sx = res.image_dir.x / res.image_dir.z
              let sy = res.image_dir.y / res.image_dir.z
              pts.push({
                wavelength_idx: w_idx,
                px,
                py,
                x_mm: res.image_x,
                y_mm: res.image_y,
              })
              ray_w.push(wspec.weight)
              ray_sx.push(sx)
              ray_sy.push(sy)
              sum_w += wspec.weight
              sum_wx += wspec.weight * res.image_x
              sum_wy += wspec.weight * res.image_y
              sum_wsx += wspec.weight * sx
              sum_wsy += wspec.weight * sy
            } else {
              vig_count += 1
            }
          Err(_) => vig_count += 1
        }
      }
    }

    let (cx, cy, rms, geo) = if sum_w > 0.0 {
      let cx0 = sum_wx / sum_w
      let cy0 = sum_wy / sum_w
      let csx = sum_wsx / sum_w
      let csy = sum_wsy / sum_w
      let mut sum_r2 = 0.0
      let mut max_r2 = 0.0
      for i in 0..<pts.length() {
        let dx = pts[i].x_mm - cx0
        let dy = pts[i].y_mm - cy0
        let dsx = ray_sx[i] - csx
        let dsy = ray_sy[i] - csy
        let w = ray_w[i]
        let r2 = dx * dx + dy * dy
        sum_r2 += w * r2
        if r2 > max_r2 {
          max_r2 = r2
        }
        bf_num += w * (dx * dsx + dy * dsy)
        bf_den += w * (dsx * dsx + dsy * dsy)
        bf_fidx.push(f_idx)
        bf_w.push(w)
        bf_x.push(pts[i].x_mm)
        bf_y.push(pts[i].y_mm)
        bf_sx.push(ray_sx[i])
        bf_sy.push(ray_sy[i])
      }
      (cx0, cy0, (sum_r2 / sum_w).sqrt(), max_r2.sqrt())
    } else {
      (chief_x, chief_y, 0.0, 0.0)
    }

    // Paraxial reference image height for distortion (%)
    let distortion_pct = match f {
      AngleDeg(hx, hy) => {
        let r_deg = (hx * hx + hy * hy).sqrt()
        if r_deg < 1.0e-6 {
          0.0
        } else {
          let parax_r = (parax.efl * @math.tan(r_deg * deg2rad)).abs()
          let real_r = (chief_x * chief_x + chief_y * chief_y).sqrt()
          if parax_r < 1.0e-12 {
            0.0
          } else {
            100.0 * (real_r - parax_r) / parax_r
          }
        }
      }
      ObjectHeightMm(ox, oy) => {
        let r_obj = (ox * ox + oy * oy).sqrt()
        if r_obj < 1.0e-6 {
          0.0
        } else {
          let parax_r = (parax.magnification * r_obj).abs()
          let real_r = (chief_x * chief_x + chief_y * chief_y).sqrt()
          if parax_r < 1.0e-12 {
            0.0
          } else {
            100.0 * (real_r - parax_r) / parax_r
          }
        }
      }
    }

    if rms > max_rms {
      max_rms = rms
    }
    sum_rms += rms

    field_results.push({
      field_idx: f_idx,
      field_label: field_display_label(f),
      chief_x_mm: chief_x,
      chief_y_mm: chief_y,
      centroid_x_mm: cx,
      centroid_y_mm: cy,
      rms_radius_mm: rms,
      geo_radius_mm: geo,
      airy_radius_mm: airy_r,
      diffraction_limited: rms <= airy_r,
      distortion_pct,
      traced_rays: traced,
      vignetted_rays: vig_count,
      points: pts,
    })
  }

  let mean_rms = if field_results.is_empty() {
    0.0
  } else {
    sum_rms / field_results.length().to_double()
  }

  let best_dz = if bf_den > 1.0e-18 { -bf_num / bf_den } else { 0.0 }
  // Evaluate mean RMS at best_dz
  let n_fields = self.fields.length()
  let mut best_sum_rms = 0.0
  for f_idx in 0..<n_fields {
    let mut sw = 0.0
    let mut sx_sum = 0.0
    let mut sy_sum = 0.0
    for k in 0..<bf_fidx.length() {
      if bf_fidx[k] == f_idx {
        let w = bf_w[k]
        sw += w
        sx_sum += w * (bf_x[k] + bf_sx[k] * best_dz)
        sy_sum += w * (bf_y[k] + bf_sy[k] * best_dz)
      }
    }
    if sw > 0.0 {
      let cx = sx_sum / sw
      let cy = sy_sum / sw
      let mut sr2 = 0.0
      for k in 0..<bf_fidx.length() {
        if bf_fidx[k] == f_idx {
          let dx = bf_x[k] + bf_sx[k] * best_dz - cx
          let dy = bf_y[k] + bf_sy[k] * best_dz - cy
          sr2 += bf_w[k] * (dx * dx + dy * dy)
        }
      }
      best_sum_rms += (sr2 / sw).sqrt()
    }
  }
  let best_rms = if n_fields > 0 {
    best_sum_rms / n_fields.to_double()
  } else {
    0.0
  }

  Ok({
    fields: field_results,
    max_rms_radius_mm: max_rms,
    mean_rms_radius_mm: mean_rms,
    best_focus_shift_mm: best_dz,
    best_focus_rms_mm: best_rms,
  })
}

///|
/// Return a new `LensSystem` with the final optical thickness adjusted by the analytical
/// minimum-RMS polychromatic best-focus shift (`compute_spot_diagram().best_focus_shift_mm`).
pub fn LensSystem::solve_best_focus(
  self : LensSystem,
  rings~ : Int32 = 5,
) -> Result[LensSystem, OpticsError] {
  let spot = match self.compute_spot_diagram(rings~) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let last_opt = self.surfaces.length() - 2
  let surfs = self.surfaces.copy()
  let s = surfs[last_opt]
  surfs[last_opt] = { ..s, thickness: s.thickness + spot.best_focus_shift_mm, }
  Ok({ ..self, surfaces: surfs, })
}

///|
/// Compute Tangential (py sweep) and Sagittal (px sweep) transverse ray aberration fans
/// relative to the chief ray intercept for a given field and wavelength.
pub fn LensSystem::compute_ray_fan(
  self : LensSystem,
  field_idx : Int32,
  wavelength_idx? : Int32,
  samples~ : Int32 = 21,
) -> Result[RayFanResult, OpticsError] {
  let w_idx = match wavelength_idx {
    Some(i) => i
    None => self.primary_wavelength_idx
  }
  if w_idx < 0 || w_idx >= self.wavelengths.length() {
    return Err(ValidationError(0, "wavelength index out of bounds"))
  }
  let lam = self.wavelengths[w_idx].wavelength_um
  let ctx = match self.prepare_trace_context(wavelength_um=lam) {
    Ok(c) => c
    Err(e) => return Err(e)
  }
  let chief = match ctx.trace_ray(field_idx, 0.0, 0.0) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  let n = if samples < 3 { 3 } else { samples }
  let tang : Array[RayFanSample] = []
  let sagi : Array[RayFanSample] = []
  let mut max_abs = 0.0

  for i in 0..<n {
    let p = -1.0 + 2.0 * i.to_double() / (n - 1).to_double()
    match ctx.trace_ray(field_idx, 0.0, p) {
      Ok(r) =>
        if r.failed_surface == -1 && !r.tir && !r.vignetted {
          let ab = r.image_y - chief.image_y
          if ab.abs() > max_abs {
            max_abs = ab.abs()
          }
          tang.push({ pupil_coord: p, aberration_mm: ab, valid: true, })
        } else {
          tang.push({ pupil_coord: p, aberration_mm: 0.0, valid: false, })
        }
      Err(_) => tang.push({ pupil_coord: p, aberration_mm: 0.0, valid: false, })
    }
    match ctx.trace_ray(field_idx, p, 0.0) {
      Ok(r) =>
        if r.failed_surface == -1 && !r.tir && !r.vignetted {
          let ab = r.image_x - chief.image_x
          if ab.abs() > max_abs {
            max_abs = ab.abs()
          }
          sagi.push({ pupil_coord: p, aberration_mm: ab, valid: true, })
        } else {
          sagi.push({ pupil_coord: p, aberration_mm: 0.0, valid: false, })
        }
      Err(_) => sagi.push({ pupil_coord: p, aberration_mm: 0.0, valid: false, })
    }
  }

  Ok({
    field_idx,
    wavelength_idx: w_idx,
    wavelength_um: lam,
    tangential: tang,
    sagittal: sagi,
    max_abs_aberration_mm: max_abs,
  })
}

///|
/// Compute exact Optical Path Difference (OPD in waves) relative to the exit-pupil reference
/// sphere centered at the chief ray's image-plane intersection, using the cancellation-free
/// rationalized sphere intersection formula.
pub fn compute_ray_opd_waves(
  chief : RayTraceResult,
  ray : RayTraceResult,
  exp_z_from_image : Double,
  n_img_pos : Double,
  wavelength_um : Double,
) -> Double {
  let c_last = chief.hits[chief.hits.length() - 1]
  let r_last = ray.hits[ray.hits.length() - 1]
  let p_img = c_last.global_pos
  let q_img = r_last.global_pos
  let d_chief = c_last.dir_after
  let d_ray = r_last.dir_after

  // Reference sphere radius from image plane to exit pupil along chief ray
  let raw_r_ref = if d_chief.z.abs() < 1.0e-12 {
    1.0e5
  } else {
    (exp_z_from_image / d_chief.z).abs()
  }
  let r_ref = if raw_r_ref < 1.0 {
    100.0
  } else if raw_r_ref > 1.0e6 {
    1.0e6
  } else {
    raw_r_ref
  }
  // Sign: exit pupil is normally behind image along -d_chief (so s_chief = -r_ref)
  let delta = q_img.sub(p_img)
  let b = delta.dot(d_ray)
  let d2 = delta.dot(delta)
  let rad_arg = r_ref * r_ref + b * b - d2
  let s_plus_r = if rad_arg <= 0.0 {
    -b
  } else {
    // Rationalized form of: -b + (r_ref - sqrt(r_ref^2 + b^2 - d2))
    -b + (d2 - b * b) / (r_ref + rad_arg.sqrt())
  }
  let opl_diff_mm = chief.total_opl - (ray.total_opl + n_img_pos * s_plus_r)
  opl_diff_mm / (wavelength_um * 1.0e-3)
}

///|
/// Evaluate the 15 orthonormal Noll Zernike basis polynomials `Z1..Z15` at unit-disk point `(x, y)`.
pub fn eval_noll_zernike_15(x : Double, y : Double) -> Array[Double] {
  let x2 = x * x
  let y2 = y * y
  let r2 = x2 + y2
  let r4 = r2 * r2
  let s3 = (3.0 : Double).sqrt()
  let s5 = (5.0 : Double).sqrt()
  let s6 = (6.0 : Double).sqrt()
  let s8 = (8.0 : Double).sqrt()
  let s10 = (10.0 : Double).sqrt()
  [
    1.0, // Z1: Piston
    2.0 * x, // Z2: Tilt X
    2.0 * y, // Z3: Tilt Y
    s3 * (2.0 * r2 - 1.0), // Z4: Defocus
    s6 * (2.0 * x * y), // Z5: Oblique astigmatism
    s6 * (x2 - y2), // Z6: Vertical astigmatism
    s8 * (3.0 * r2 - 2.0) * y, // Z7: Vertical coma
    s8 * (3.0 * r2 - 2.0) * x, // Z8: Horizontal coma
    s8 * (3.0 * x2 * y - y2 * y), // Z9: Vertical trefoil
    s8 * (x2 * x - 3.0 * x * y2), // Z10: Oblique trefoil
    s5 * (6.0 * r4 - 6.0 * r2 + 1.0), // Z11: Primary spherical
    s10 * (4.0 * r2 - 3.0) * (x2 - y2), // Z12: Secondary vertical astigmatism
    s10 * (4.0 * r2 - 3.0) * (2.0 * x * y), // Z13: Secondary oblique astigmatism
    s10 * (x2 * x2 - 6.0 * x2 * y2 + y2 * y2), // Z14: Vertical quadrafoil
    s10 * (4.0 * x2 * x * y - 4.0 * x * y2 * y), // Z15: Oblique quadrafoil
  ]
}

///|
/// Compute exit-pupil OPD wavefront map, RMS/PV wavefront error, Marechal and exact Strehl ratios,
/// and 15-term Noll Zernike decomposition fitted via Householder QR least squares.
pub fn LensSystem::compute_wavefront(
  self : LensSystem,
  field_idx : Int32,
  wavelength_um? : Double,
  grid_size~ : Int32 = 21,
) -> Result[WavefrontReport, OpticsError] {
  let ctx = match self.prepare_trace_context(wavelength_um?) {
    Ok(c) => c
    Err(e) => return Err(e)
  }
  let lam = ctx.wavelength_um()
  let parax = ctx.paraxial()
  let n_img_pos = ctx.pos_indices[self.surfaces.length() - 2]
  let chief = match ctx.trace_ray(field_idx, 0.0, 0.0) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  if chief.failed_surface != -1 || chief.tir {
    return Err(RayTraceFailure(chief.failed_surface, "chief ray failed"))
  }

  let n = if grid_size < 9 { 9 } else { grid_size }
  let xs : Array[Double] = []
  let ys : Array[Double] = []
  let opds : Array[Double] = []

  for r in 0..<n {
    let py = -1.0 + 2.0 * (r.to_double() + 0.5) / n.to_double()
    for c in 0..<n {
      let px = -1.0 + 2.0 * (c.to_double() + 0.5) / n.to_double()
      if px * px + py * py > 1.0 {
        continue
      }
      match ctx.trace_ray(field_idx, px, py) {
        Ok(tr) =>
          if tr.failed_surface == -1 && !tr.tir && !tr.vignetted {
            let opd = compute_ray_opd_waves(
              chief,
              tr,
              parax.exp_z,
              n_img_pos,
              lam,
            )
            xs.push(px)
            ys.push(py)
            opds.push(opd)
          }
        Err(_) => continue
      }
    }
  }

  let m = opds.length()
  if m < 15 {
    return Err(
      NumericalError(
        "wavefront",
        "insufficient unvignetted pupil samples for 15-term Zernike fit: " +
        m.to_string(),
      ),
    )
  }

  let mut mean_opd = 0.0
  let mut min_opd = opds[0]
  let mut max_opd = opds[0]
  for v in opds {
    mean_opd += v
    if v < min_opd {
      min_opd = v
    }
    if v > max_opd {
      max_opd = v
    }
  }
  mean_opd /= m.to_double()

  let mut sum_var = 0.0
  let mut sum_cos = 0.0
  let mut sum_sin = 0.0
  let two_pi = 2.0 * @math.PI
  for v in opds {
    let d = v - mean_opd
    sum_var += d * d
    let phase = two_pi * d
    sum_cos += @math.cos(phase)
    sum_sin += @math.sin(phase)
  }
  let rms_wfe = (sum_var / m.to_double()).sqrt()
  let pv_wfe = max_opd - min_opd
  let strehl_exact = (sum_cos * sum_cos + sum_sin * sum_sin) /
    (m.to_double() * m.to_double())
  let strehl_marechal = @math.exp(-two_pi * two_pi * rms_wfe * rms_wfe)

  // Fit 15 Noll Zernike terms via Householder QR
  let num_z : Int32 = 15
  let mat = Array::make(m * num_z, 0.0)
  for i in 0..<m {
    let basis = eval_noll_zernike_15(xs[i], ys[i])
    let base = i * num_z
    for j in 0..<num_z {
      mat[base + j] = basis[j]
    }
  }
  let coeffs = match solve_least_squares_qr(m, num_z, mat, opds, "zernike") {
    Ok(c) => c
    Err(e) => return Err(e)
  }

  // Fit residual RMS
  let mut res_sq = 0.0
  for i in 0..<m {
    let mut pred = 0.0
    let base = i * num_z
    for j in 0..<num_z {
      pred += mat[base + j] * coeffs[j]
    }
    let e = opds[i] - pred
    res_sq += e * e
  }
  let fit_rms = (res_sq / m.to_double()).sqrt()

  let zernike : ZernikeCoefficients = {
    z1_piston: coeffs[0],
    z2_tilt_x: coeffs[1],
    z3_tilt_y: coeffs[2],
    z4_defocus: coeffs[3],
    z5_astig_oblique: coeffs[4],
    z6_astig_vertical: coeffs[5],
    z7_coma_y: coeffs[6],
    z8_coma_x: coeffs[7],
    z9_trefoil_y: coeffs[8],
    z10_trefoil_x: coeffs[9],
    z11_spherical: coeffs[10],
    z12_sec_astig_v: coeffs[11],
    z13_sec_astig_o: coeffs[12],
    z14_quadrafoil_x: coeffs[13],
    z15_quadrafoil_y: coeffs[14],
    fit_residual_rms_waves: fit_rms,
  }

  Ok({
    field_idx,
    wavelength_um: lam,
    grid_size: n,
    valid_samples: m,
    opd_pv_waves: pv_wfe,
    opd_rms_waves: rms_wfe,
    strehl_marechal,
    strehl_exact,
    diffraction_limited: rms_wfe <= 0.072, // Marechal lambda/14 criterion (~0.80 Strehl)
    zernike,
  })
}

///|
/// Exact analytical diffraction-limited MTF for a circular unobstructed aperture
/// at normalized spatial frequency `s = freq / cutoff` in `[0, 1]`.
pub fn diffraction_limited_mtf(s : Double) -> Double {
  if s <= 0.0 {
    return 1.0
  }
  if s >= 1.0 {
    return 0.0
  }
  2.0 / @math.PI * (@math.acos(s) - s * (1.0 - s * s).sqrt())
}

///|
fn interpolate_mtf_at(
  curve : Array[MtfPoint],
  target_freq : Double,
  tangential : Bool,
) -> Double {
  if curve.is_empty() {
    return 0.0
  }
  if target_freq <= curve[0].freq_lpmm {
    return if tangential {
      curve[0].mtf_tangential
    } else {
      curve[0].mtf_sagittal
    }
  }
  let last = curve[curve.length() - 1]
  if target_freq >= last.freq_lpmm {
    return 0.0
  }
  for i in 0..<(curve.length() - 1) {
    let a = curve[i]
    let b = curve[i + 1]
    if target_freq >= a.freq_lpmm && target_freq <= b.freq_lpmm {
      let span = b.freq_lpmm - a.freq_lpmm
      let t = if span > 1.0e-15 {
        (target_freq - a.freq_lpmm) / span
      } else {
        0.0
      }
      let va = if tangential { a.mtf_tangential } else { a.mtf_sagittal }
      let vb = if tangential { b.mtf_tangential } else { b.mtf_sagittal }
      return va + t * (vb - va)
    }
  }
  0.0
}

///|
/// Compute diffraction Point Spread Function (PSF) and Tangential/Sagittal Modulation Transfer
/// Function (MTF) via 2x zero-padded 2D Radix-2 Cooley-Tukey FFT on the complex exit-pupil
/// wavefront `P(px, py) = A * exp(i * 2*pi * OPD)`, including Parseval energy conservation check.
pub fn LensSystem::compute_mtf(
  self : LensSystem,
  field_idx : Int32,
  wavelength_um? : Double,
  fft_size~ : Int32 = 64,
) -> Result[MtfResult, OpticsError] {
  let ctx = match self.prepare_trace_context(wavelength_um?) {
    Ok(c) => c
    Err(e) => return Err(e)
  }
  let lam = ctx.wavelength_um()
  let parax = ctx.paraxial()
  let n_img_pos = ctx.pos_indices[self.surfaces.length() - 2]
  let chief = match ctx.trace_ray(field_idx, 0.0, 0.0) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  if chief.failed_surface != -1 || chief.tir {
    return Err(RayTraceFailure(chief.failed_surface, "chief ray failed"))
  }

  // Ensure power-of-two FFT size >= 32
  let mut n : Int32 = 32
  while n < fft_size && n < 256 {
    n = n * 2
  }
  let pupil_rad_pix = n.to_double() * 0.25 // 2x zero-padding: diameter = n / 2
  let half_n = n.to_double() * 0.5

  // Collect OPD across pupil pixels inside unit disk
  let valid_mask = Array::make(n * n, false)
  let opd_grid = Array::make(n * n, 0.0)
  let mut count_valid : Int32 = 0
  let mut sum_opd = 0.0

  for r in 0..<n {
    let py = (r.to_double() + 0.5 - half_n) / pupil_rad_pix
    if py.abs() > 1.0 {
      continue
    }
    for c in 0..<n {
      let px = (c.to_double() + 0.5 - half_n) / pupil_rad_pix
      if px * px + py * py > 1.0 {
        continue
      }
      match ctx.trace_ray(field_idx, px, py) {
        Ok(tr) =>
          if tr.failed_surface == -1 && !tr.tir && !tr.vignetted {
            let opd = compute_ray_opd_waves(
              chief,
              tr,
              parax.exp_z,
              n_img_pos,
              lam,
            )
            let idx = r * n + c
            valid_mask[idx] = true
            opd_grid[idx] = opd
            count_valid += 1
            sum_opd += opd
          }
        Err(_) => continue
      }
    }
  }

  if count_valid == 0 {
    return Err(NumericalError("mtf", "no unvignetted pupil pixels for FFT MTF"))
  }
  let mean_opd = sum_opd / count_valid.to_double()
  let two_pi = 2.0 * @math.PI

  // Build complex pupil function P(r, c)
  let re = Array::make(n * n, 0.0)
  let im = Array::make(n * n, 0.0)
  for idx in 0..<(n * n) {
    if valid_mask[idx] {
      let phase = two_pi * (opd_grid[idx] - mean_opd)
      re[idx] = @math.cos(phase)
      im[idx] = @math.sin(phase)
    }
  }
  let pupil_energy = count_valid.to_double()

  // 2D FFT -> PSF = |FFT(P)|^2
  fft_2d_inplace(n, re, im, false)
  let psf_re = Array::make(n * n, 0.0)
  let psf_im = Array::make(n * n, 0.0)
  let mut psf_sum = 0.0
  let mut psf_peak = 0.0
  for idx in 0..<(n * n) {
    let val = re[idx] * re[idx] + im[idx] * im[idx]
    psf_re[idx] = val
    psf_sum += val
    if val > psf_peak {
      psf_peak = val
    }
  }

  // Parseval check: sum(|FFT(P)|^2) / N^2 == sum(|P|^2)
  let n2 = (n * n).to_double()
  let parseval_energy = psf_sum / n2
  let parseval_rel_err = (parseval_energy - pupil_energy).abs() / pupil_energy
  let ideal_peak = pupil_energy * pupil_energy
  let strehl_psf = if ideal_peak > 0.0 { psf_peak / ideal_peak } else { 0.0 }

  // Inverse 2D FFT of PSF -> OTF
  fft_2d_inplace(n, psf_re, psf_im, true)
  let dc = (psf_re[0] * psf_re[0] + psf_im[0] * psf_im[0]).sqrt()
  if dc < 1.0e-30 {
    return Err(NumericalError("mtf", "zero OTF DC energy"))
  }

  let lam_mm = lam * 1.0e-3
  let cutoff = 1.0 / (lam_mm * parax.working_f_number)
  let max_bin = n / 2
  let curve : Array[MtfPoint] = []
  for k in 0..<=max_bin {
    let s = k.to_double() / max_bin.to_double()
    let freq = s * cutoff
    // Tangential = Y-frequency axis (row k, col 0)
    let t_idx = k * n
    let mtf_t = (psf_re[t_idx] * psf_re[t_idx] + psf_im[t_idx] * psf_im[t_idx]).sqrt() /
      dc
    // Sagittal = X-frequency axis (row 0, col k)
    let s_idx = k
    let mtf_s = (psf_re[s_idx] * psf_re[s_idx] + psf_im[s_idx] * psf_im[s_idx]).sqrt() /
      dc
    curve.push({
      freq_lpmm: freq,
      mtf_tangential: if mtf_t > 1.0 {
        1.0
      } else {
        mtf_t
      },
      mtf_sagittal: if mtf_s > 1.0 {
        1.0
      } else {
        mtf_s
      },
      mtf_diffraction_limit: diffraction_limited_mtf(s),
    })
  }

  Ok({
    field_idx,
    wavelength_um: lam,
    fft_size: n,
    cutoff_freq_lpmm: cutoff,
    strehl_psf,
    parseval_rel_err,
    mtf_at_30_lpmm_t: interpolate_mtf_at(curve, 30.0, true),
    mtf_at_30_lpmm_s: interpolate_mtf_at(curve, 30.0, false),
    mtf_at_50_lpmm_t: interpolate_mtf_at(curve, 50.0, true),
    mtf_at_50_lpmm_s: interpolate_mtf_at(curve, 50.0, false),
    curve,
  })
}

///|
priv struct MonoOtfSlice {
  weight : Double
  cutoff_lpmm : Double
  strehl_psf : Double
  chief_x_mm : Double
  chief_y_mm : Double
  otf_t_re : Array[Double]
  otf_t_im : Array[Double]
  otf_s_re : Array[Double]
  otf_s_im : Array[Double]
}

///|
fn interpolate_complex_otf(
  re : Array[Double],
  im : Array[Double],
  cutoff : Double,
  freq : Double,
) -> (Double, Double) {
  let max_bin = re.length() - 1
  if max_bin <= 0 || cutoff <= 1.0e-15 || freq >= cutoff {
    return (0.0, 0.0)
  }
  if freq <= 0.0 {
    return (re[0], im[0])
  }
  let pos = freq / cutoff * max_bin.to_double()
  let lo = pos.floor().to_int()
  if lo >= max_bin {
    return (re[max_bin], im[max_bin])
  }
  let hi = lo + 1
  let frac = pos - lo.to_double()
  (re[lo] + frac * (re[hi] - re[lo]), im[lo] + frac * (im[hi] - im[lo]))
}

///|
/// Compute Polychromatic Diffraction MTF across all declared wavelength channels by exact
/// Fourier-optics weighted superposition of monochromatic complex OTFs on a unified physical
/// spatial-frequency grid, incorporating lateral chromatic aberration linear phase shifts
/// `exp(-i * 2 * pi * f * delta_chief_mm)` relative to the primary wavelength chief ray.
pub fn LensSystem::compute_polychromatic_mtf(
  self : LensSystem,
  field_idx : Int32,
  fft_size~ : Int32 = 64,
) -> Result[MtfResult, OpticsError] {
  match self.validate() {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  if self.wavelengths.length() == 1 {
    return self.compute_mtf(field_idx, fft_size~)
  }

  let mut n : Int32 = 32
  while n < fft_size && n < 256 {
    n = n * 2
  }
  let pupil_rad_pix = n.to_double() * 0.25
  let half_n = n.to_double() * 0.5
  let max_bin = n / 2
  let two_pi = 2.0 * @math.PI

  let slices : Array[MonoOtfSlice] = []
  let mut sum_w = 0.0
  let mut max_cutoff = 0.0
  let mut max_parseval = 0.0
  let mut ref_cx = 0.0
  let mut ref_cy = 0.0

  for w_idx in 0..<self.wavelengths.length() {
    let wspec = self.wavelengths[w_idx]
    let lam = wspec.wavelength_um
    let ctx = match self.prepare_trace_context(wavelength_um=lam) {
      Ok(c) => c
      Err(e) => return Err(e)
    }
    let parax = ctx.paraxial()
    let n_img_pos = ctx.pos_indices[self.surfaces.length() - 2]
    let chief = match ctx.trace_ray(field_idx, 0.0, 0.0) {
      Ok(r) => r
      Err(e) => return Err(e)
    }
    if chief.failed_surface != -1 || chief.tir {
      return Err(RayTraceFailure(chief.failed_surface, "chief ray failed"))
    }
    if w_idx == self.primary_wavelength_idx {
      ref_cx = chief.image_x
      ref_cy = chief.image_y
    }

    let valid_mask = Array::make(n * n, false)
    let opd_grid = Array::make(n * n, 0.0)
    let mut count_valid : Int32 = 0
    let mut sum_opd = 0.0
    for r in 0..<n {
      let py = (r.to_double() + 0.5 - half_n) / pupil_rad_pix
      if py.abs() > 1.0 {
        continue
      }
      for c in 0..<n {
        let px = (c.to_double() + 0.5 - half_n) / pupil_rad_pix
        if px * px + py * py > 1.0 {
          continue
        }
        match ctx.trace_ray(field_idx, px, py) {
          Ok(tr) =>
            if tr.failed_surface == -1 && !tr.tir && !tr.vignetted {
              let opd = compute_ray_opd_waves(
                chief,
                tr,
                parax.exp_z,
                n_img_pos,
                lam,
              )
              let idx = r * n + c
              valid_mask[idx] = true
              opd_grid[idx] = opd
              count_valid += 1
              sum_opd += opd
            }
          Err(_) => continue
        }
      }
    }
    if count_valid == 0 {
      return Err(
        NumericalError(
          "polychromatic_mtf",
          "no unvignetted pupil pixels at wavelength " + lam.to_string(),
        ),
      )
    }
    let mean_opd = sum_opd / count_valid.to_double()
    let re = Array::make(n * n, 0.0)
    let im = Array::make(n * n, 0.0)
    for idx in 0..<(n * n) {
      if valid_mask[idx] {
        let phase = two_pi * (opd_grid[idx] - mean_opd)
        re[idx] = @math.cos(phase)
        im[idx] = @math.sin(phase)
      }
    }
    let pupil_energy = count_valid.to_double()
    fft_2d_inplace(n, re, im, false)
    let psf_re = Array::make(n * n, 0.0)
    let psf_im = Array::make(n * n, 0.0)
    let mut psf_sum = 0.0
    let mut psf_peak = 0.0
    for idx in 0..<(n * n) {
      let val = re[idx] * re[idx] + im[idx] * im[idx]
      psf_re[idx] = val
      psf_sum += val
      if val > psf_peak {
        psf_peak = val
      }
    }
    let n2 = (n * n).to_double()
    let parseval_err = (psf_sum / n2 - pupil_energy).abs() / pupil_energy
    if parseval_err > max_parseval {
      max_parseval = parseval_err
    }
    let ideal_peak = pupil_energy * pupil_energy
    let strehl_k = if ideal_peak > 0.0 { psf_peak / ideal_peak } else { 0.0 }

    fft_2d_inplace(n, psf_re, psf_im, true)
    let dc = psf_re[0]
    if dc.abs() < 1.0e-30 {
      return Err(NumericalError("polychromatic_mtf", "zero OTF DC energy"))
    }
    let inv_dc = 1.0 / dc
    let otf_t_re = Array::make(max_bin + 1, 0.0)
    let otf_t_im = Array::make(max_bin + 1, 0.0)
    let otf_s_re = Array::make(max_bin + 1, 0.0)
    let otf_s_im = Array::make(max_bin + 1, 0.0)
    for k in 0..<=max_bin {
      let t_idx = k * n
      otf_t_re[k] = psf_re[t_idx] * inv_dc
      otf_t_im[k] = psf_im[t_idx] * inv_dc
      otf_s_re[k] = psf_re[k] * inv_dc
      otf_s_im[k] = psf_im[k] * inv_dc
    }
    let cutoff_k = 1.0 / (lam * 1.0e-3 * parax.working_f_number)
    if cutoff_k > max_cutoff {
      max_cutoff = cutoff_k
    }
    sum_w += wspec.weight
    slices.push({
      weight: wspec.weight,
      cutoff_lpmm: cutoff_k,
      strehl_psf: strehl_k,
      chief_x_mm: chief.image_x,
      chief_y_mm: chief.image_y,
      otf_t_re,
      otf_t_im,
      otf_s_re,
      otf_s_im,
    })
  }

  let mut weighted_strehl = 0.0
  for sl in slices {
    weighted_strehl += sl.weight * sl.strehl_psf
  }
  weighted_strehl /= sum_w

  let curve : Array[MtfPoint] = []
  for b in 0..<=max_bin {
    let freq = b.to_double() / max_bin.to_double() * max_cutoff
    let mut sum_t_re = 0.0
    let mut sum_t_im = 0.0
    let mut sum_s_re = 0.0
    let mut sum_s_im = 0.0
    let mut sum_dl = 0.0

    for sl in slices {
      if freq < sl.cutoff_lpmm {
        let (tr, ti) = interpolate_complex_otf(
          sl.otf_t_re,
          sl.otf_t_im,
          sl.cutoff_lpmm,
          freq,
        )
        let (sr, si) = interpolate_complex_otf(
          sl.otf_s_re,
          sl.otf_s_im,
          sl.cutoff_lpmm,
          freq,
        )
        // Exact lateral-color Fourier shift theorem factor exp(-i * 2*pi * f * d_chief)
        let dcy = sl.chief_y_mm - ref_cy
        let dcx = sl.chief_x_mm - ref_cx
        let phi_t = -two_pi * freq * dcy
        let phi_s = -two_pi * freq * dcx
        let ct = @math.cos(phi_t)
        let st = @math.sin(phi_t)
        let cs = @math.cos(phi_s)
        let ss = @math.sin(phi_s)
        sum_t_re += sl.weight * (tr * ct - ti * st)
        sum_t_im += sl.weight * (tr * st + ti * ct)
        sum_s_re += sl.weight * (sr * cs - si * ss)
        sum_s_im += sl.weight * (sr * ss + si * cs)
        sum_dl += sl.weight * diffraction_limited_mtf(freq / sl.cutoff_lpmm)
      }
    }
    let mt_raw = (sum_t_re * sum_t_re + sum_t_im * sum_t_im).sqrt() / sum_w
    let ms_raw = (sum_s_re * sum_s_re + sum_s_im * sum_s_im).sqrt() / sum_w
    let dl = sum_dl / sum_w
    curve.push({
      freq_lpmm: freq,
      mtf_tangential: if mt_raw > 1.0 {
        1.0
      } else {
        mt_raw
      },
      mtf_sagittal: if ms_raw > 1.0 {
        1.0
      } else {
        ms_raw
      },
      mtf_diffraction_limit: if dl > 1.0 {
        1.0
      } else {
        dl
      },
    })
  }

  Ok({
    field_idx,
    wavelength_um: self.primary_wavelength_um(),
    fft_size: n,
    cutoff_freq_lpmm: max_cutoff,
    strehl_psf: weighted_strehl,
    parseval_rel_err: max_parseval,
    mtf_at_30_lpmm_t: interpolate_mtf_at(curve, 30.0, true),
    mtf_at_30_lpmm_s: interpolate_mtf_at(curve, 30.0, false),
    mtf_at_50_lpmm_t: interpolate_mtf_at(curve, 50.0, true),
    mtf_at_50_lpmm_s: interpolate_mtf_at(curve, 50.0, false),
    curve,
  })
}
