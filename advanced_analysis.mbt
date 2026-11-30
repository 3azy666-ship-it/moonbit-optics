///|
/// Compute Longitudinal Spherical Aberration (LSA) and Chromatic Focal Shift across
/// normalized pupil zones `[1/zones .. 1.0]` for every declared wavelength channel.
/// Axial shift is measured relative to the nominal image plane (`+` = focus behind image plane).
pub fn LensSystem::compute_lsa(
  self : LensSystem,
  zones~ : Int32 = 10,
) -> Result[LsaReport, OpticsError] {
  match self.validate() {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let n_zones = if zones < 3 { 3 } else { zones }
  let curves : Array[LsaWavelengthCurve] = []
  let mut max_abs = 0.0
  let mut min_parax = 1.0e30
  let mut max_parax = -1.0e30

  for w_idx in 0..<self.wavelengths.length() {
    let lam = self.wavelengths[w_idx].wavelength_um
    let parax = match self.paraxial_analysis(wavelength_um=lam) {
      Ok(p) => p
      Err(e) => return Err(e)
    }
    let p_shift = parax.paraxial_focus_shift
    if p_shift < min_parax {
      min_parax = p_shift
    }
    if p_shift > max_parax {
      max_parax = p_shift
    }
    if p_shift.abs() > max_abs {
      max_abs = p_shift.abs()
    }

    let samples : Array[LsaSample] = []
    let mut marg_shift = p_shift
    for k in 1..<=n_zones {
      let rho = k.to_double() / n_zones.to_double()
      match
        self.trace_ray(0, 0.0, rho, wavelength_um=lam, check_aperture=false) {
        Ok(tr) =>
          if tr.failed_surface == -1 &&
            !tr.tir &&
            tr.image_dir.y.abs() > 1.0e-12 {
            // On-axis ray crosses optical axis at y + dz * (dy/dz) = 0 => dz = -y * dz / dy
            let dz = -tr.image_y * tr.image_dir.z / tr.image_dir.y
            if dz.abs() > max_abs {
              max_abs = dz.abs()
            }
            if k == n_zones {
              marg_shift = dz
            }
            samples.push({ pupil_zone: rho, axial_shift_mm: dz, valid: true, })
          } else {
            samples.push({ pupil_zone: rho, axial_shift_mm: 0.0, valid: false, })
          }
        Err(_) =>
          samples.push({ pupil_zone: rho, axial_shift_mm: 0.0, valid: false, })
      }
    }
    curves.push({
      wavelength_idx: w_idx,
      wavelength_um: lam,
      paraxial_focus_shift_mm: p_shift,
      marginal_focus_shift_mm: marg_shift,
      samples,
    })
  }

  let chrom_shift = if curves.length() >= 2 {
    max_parax - min_parax
  } else {
    0.0
  }
  Ok({ curves, max_abs_lsa_mm: max_abs, chromatic_focal_shift_mm: chrom_shift, })
}

///|
/// Compute finite-ray Tangential (T) and Sagittal (S) astigmatic field curvature and optical
/// distortion curves across the field of view via differential close-ray tracing along the
/// exact aimed chief ray.
pub fn LensSystem::compute_field_curves(
  self : LensSystem,
  field_steps~ : Int32 = 10,
  wavelength_um? : Double,
) -> Result[FieldCurvatureReport, OpticsError] {
  let lam = match wavelength_um {
    Some(v) => v
    None => self.primary_wavelength_um()
  }
  let parax = match self.paraxial_analysis(wavelength_um=lam) {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  let mut is_ang = true
  let mut max_f = 0.0
  for f in self.fields {
    match f {
      AngleDeg(hx, hy) => {
        is_ang = true
        let r = (hx * hx + hy * hy).sqrt()
        if r > max_f {
          max_f = r
        }
      }
      ObjectHeightMm(ox, oy) => {
        is_ang = false
        let r = (ox * ox + oy * oy).sqrt()
        if r > max_f {
          max_f = r
        }
      }
    }
  }
  if max_f < 1.0e-6 {
    max_f = 1.0
  }

  let steps = if field_steps < 2 { 2 } else { field_steps }
  let deg2rad = @math.PI / 180.0
  let eps_p = 1.0e-3
  let samples : Array[FieldCurveSample] = []
  let mut max_astig = 0.0
  let mut max_dist = 0.0

  for k in 0..<=steps {
    let frac = k.to_double() / steps.to_double()
    let fval = frac * max_f
    let probe_field : FieldSpec = if is_ang {
      AngleDeg(0.0, fval)
    } else {
      ObjectHeightMm(0.0, fval)
    }
    let probe_sys : LensSystem = { ..self, fields: [probe_field], }

    let r_c = probe_sys.trace_ray(
      0,
      0.0,
      0.0,
      wavelength_um=lam,
      check_aperture=false,
    )
    let r_tp = probe_sys.trace_ray(
      0,
      0.0,
      eps_p,
      wavelength_um=lam,
      check_aperture=false,
    )
    let r_tm = probe_sys.trace_ray(
      0,
      0.0,
      -eps_p,
      wavelength_um=lam,
      check_aperture=false,
    )
    let r_sp = probe_sys.trace_ray(
      0,
      eps_p,
      0.0,
      wavelength_um=lam,
      check_aperture=false,
    )
    match (r_c, r_tp, r_tm, r_sp) {
      (Ok(rc), Ok(rtp), Ok(rtm), Ok(rsp)) =>
        if rc.failed_surface == -1 &&
          rtp.failed_surface == -1 &&
          rtm.failed_surface == -1 &&
          rsp.failed_surface == -1 {
          // Tangential intersection of +eps and -eps rays in Y-Z plane:
          // y_p + dz_t * sy_p = y_m + dz_t * sy_m => dz_t = -(y_p - y_m) / (sy_p - sy_m)
          let syp = rtp.image_dir.y / rtp.image_dir.z
          let sym = rtm.image_dir.y / rtm.image_dir.z
          let dsy = syp - sym
          let dz_t = if dsy.abs() > 1.0e-14 {
            -(rtp.image_y - rtm.image_y) / dsy
          } else {
            0.0
          }
          // Sagittal focus in X-Z plane (symmetric in X for Y-field):
          // x_s + dz_s * sx_s = 0 => dz_s = -x_s / sx_s
          let sxs = rsp.image_dir.x / rsp.image_dir.z
          let dz_s = if sxs.abs() > 1.0e-14 { -rsp.image_x / sxs } else { 0.0 }
          let astig = (dz_t - dz_s).abs()
          if astig > max_astig {
            max_astig = astig
          }

          let dist_pct = if frac < 1.0e-9 {
            0.0
          } else if is_ang {
            let parax_y = (parax.efl * @math.tan(fval * deg2rad)).abs()
            if parax_y > 1.0e-12 {
              100.0 * (rc.image_y.abs() - parax_y) / parax_y
            } else {
              0.0
            }
          } else {
            let parax_y = (parax.magnification * fval).abs()
            if parax_y > 1.0e-12 {
              100.0 * (rc.image_y.abs() - parax_y) / parax_y
            } else {
              0.0
            }
          }
          if dist_pct.abs() > max_dist {
            max_dist = dist_pct.abs()
          }
          samples.push({
            field_fraction: frac,
            field_value: fval,
            tangential_shift_mm: dz_t,
            sagittal_shift_mm: dz_s,
            astigmatism_mm: astig,
            distortion_pct: dist_pct,
            valid: true,
          })
        } else {
          samples.push({
            field_fraction: frac,
            field_value: fval,
            tangential_shift_mm: 0.0,
            sagittal_shift_mm: 0.0,
            astigmatism_mm: 0.0,
            distortion_pct: 0.0,
            valid: false,
          })
        }
      _ =>
        samples.push({
          field_fraction: frac,
          field_value: fval,
          tangential_shift_mm: 0.0,
          sagittal_shift_mm: 0.0,
          astigmatism_mm: 0.0,
          distortion_pct: 0.0,
          valid: false,
        })
    }
  }

  Ok({
    is_angular_field: is_ang,
    max_field_value: max_f,
    max_astigmatism_mm: max_astig,
    max_abs_distortion_pct: max_dist,
    samples,
  })
}

///|
/// Compute exact s-polarized and p-polarized Fresnel power reflectance `(Rs, Rp)`
/// at a dielectric interface `n1 -> n2` for incident angle cosine `cos_i in [0, 1]`,
/// supporting bare interfaces (`Uncoated`), single-layer quarter-wave MgF2 AR coatings
/// (`SingleLayerMgF2`), and fixed reflectance coatings (`FixedReflectance`).
pub fn fresnel_interface_reflectance(
  cos_i : Double,
  n1 : Double,
  n2 : Double,
  coating : CoatingModel,
  wavelength_um : Double,
) -> (Double, Double) {
  let ci = if cos_i < 0.0 { 0.0 } else if cos_i > 1.0 { 1.0 } else { cos_i }
  let sin2_i = 1.0 - ci * ci
  let sin2_t = n1 * n1 * sin2_i / (n2 * n2)
  if sin2_t >= 1.0 {
    return (1.0, 1.0) // Total internal reflection
  }
  let ct = (1.0 - sin2_t).sqrt()

  match coating {
    FixedReflectance(r) => {
      let rc = if r < 0.0 { 0.0 } else if r > 1.0 { 1.0 } else { r }
      (rc, rc)
    }
    Uncoated => {
      let rs_num = n1 * ci - n2 * ct
      let rs_den = n1 * ci + n2 * ct
      let rp_num = n2 * ci - n1 * ct
      let rp_den = n2 * ci + n1 * ct
      let rs = if rs_den.abs() < 1.0e-18 {
        0.0
      } else {
        let q = rs_num / rs_den
        q * q
      }
      let rp = if rp_den.abs() < 1.0e-18 {
        0.0
      } else {
        let q = rp_num / rp_den
        q * q
      }
      (rs, rp)
    }
    SingleLayerMgF2(ref_lam) => {
      // Exact single-layer thin-film Airy interference reflectance for quarter-wave MgF2
      // Only applies at air-glass (or glass-air) boundaries; cemented glass-glass uses bare Fresnel.
      let is_air_boundary = (n1 - 1.0).abs() < 1.0e-3 ||
        (n2 - 1.0).abs() < 1.0e-3
      if !is_air_boundary {
        return fresnel_interface_reflectance(
          ci,
          n1,
          n2,
          Uncoated,
          wavelength_um,
        )
      }
      let nc = match refractive_index(Catalog("MGF2"), wavelength_um) {
        Ok(v) => v
        Err(_) => 1.38
      }
      let sin2_c = n1 * n1 * sin2_i / (nc * nc)
      if sin2_c >= 1.0 {
        return (1.0, 1.0)
      }
      let cc = (1.0 - sin2_c).sqrt()
      // Quarter-wave optical thickness at ref_lam: n_c(ref) * d = ref_lam / 4
      let nc_ref = match refractive_index(Catalog("MGF2"), ref_lam) {
        Ok(v) => v
        Err(_) => 1.38
      }
      let d_um = ref_lam / (4.0 * nc_ref)
      let delta = 2.0 * @math.PI * nc * d_um * cc / wavelength_um
      let cos_2d = @math.cos(2.0 * delta)

      let r1s = (n1 * ci - nc * cc) / (n1 * ci + nc * cc)
      let r2s = (nc * cc - n2 * ct) / (nc * cc + n2 * ct)
      let rs = (r1s * r1s + r2s * r2s + 2.0 * r1s * r2s * cos_2d) /
        (1.0 + r1s * r1s * r2s * r2s + 2.0 * r1s * r2s * cos_2d)

      let r1p = (nc * ci - n1 * cc) / (nc * ci + n1 * cc)
      let r2p = (n2 * cc - nc * ct) / (n2 * cc + nc * ct)
      let rp = (r1p * r1p + r2p * r2p + 2.0 * r1p * r2p * cos_2d) /
        (1.0 + r1p * r1p * r2p * r2p + 2.0 * r1p * r2p * cos_2d)
      (rs, rp)
    }
  }
}

///|
/// Evaluate surface-by-surface and cumulative Fresnel power transmittance along a traced 3D ray.
pub fn LensSystem::compute_ray_transmission(
  self : LensSystem,
  ray : RayTraceResult,
  coating~ : CoatingModel = Uncoated,
  mirror_reflectance~ : Double = 0.96,
) -> RayTransmissionResult {
  let n_surf = self.surfaces.length()
  let rad2deg = 180.0 / @math.PI
  let mut total_t = 1.0
  let details : Array[FresnelSurfaceMetrics] = []
  let mut prev_dir = if ray.hits.length() >= 2 {
    // Reconstruct incoming direction at surface 1 from hit 0 normal and outgoing dir
    let h0 = ray.hits[0]
    let s1 = self.surfaces[1]
    let is_m = s1.glass == Mirror
    let (rev_in, _, _) = refract_or_reflect_3d(
      h0.dir_after.scale(-1.0),
      h0.normal,
      h0.n_after,
      h0.n_before,
      is_m,
    )
    rev_in.scale(-1.0)
  } else {
    Vec3::new(0.0, 0.0, 1.0)
  }

  for h in ray.hits {
    let i = h.surface_index
    if i >= n_surf - 1 {
      break
    }
    let s = self.surfaces[i]
    let cos_i = h.normal.dot(prev_dir).abs()
    let ci_clamped = if cos_i > 1.0 { 1.0 } else { cos_i }
    let inc_deg = @math.acos(ci_clamped) * rad2deg
    if s.glass == Mirror {
      let r_m = match coating {
        FixedReflectance(r) => r
        _ => mirror_reflectance
      }
      total_t *= r_m
      details.push({
        surface_index: i,
        incidence_deg: inc_deg,
        rs: r_m,
        rp: r_m,
        r_unpolarized: r_m,
        t_unpolarized: r_m,
      })
    } else if (h.n_before - h.n_after).abs() < 1.0e-12 {
      // Dummy air-air surface (e.g. standalone aperture stop)
      details.push({
        surface_index: i,
        incidence_deg: inc_deg,
        rs: 0.0,
        rp: 0.0,
        r_unpolarized: 0.0,
        t_unpolarized: 1.0,
      })
    } else {
      let (rs, rp) = fresnel_interface_reflectance(
        ci_clamped,
        h.n_before,
        h.n_after,
        coating,
        ray.wavelength_um,
      )
      let r_avg = 0.5 * (rs + rp)
      let t_avg = 1.0 - r_avg
      total_t *= t_avg
      details.push({
        surface_index: i,
        incidence_deg: inc_deg,
        rs,
        rp,
        r_unpolarized: r_avg,
        t_unpolarized: t_avg,
      })
    }
    prev_dir = h.dir_after
  }
  {
    wavelength_um: ray.wavelength_um,
    total_transmittance: total_t,
    total_reflectance_loss: 1.0 - total_t,
    surfaces: details,
  }
}

///|
/// Compute Relative Illumination across the field of view combining physical pupil vignetting,
/// exact Fresnel transmission, and off-axis cos^4(theta) cosine falloff.
pub fn LensSystem::compute_relative_illumination(
  self : LensSystem,
  coating~ : CoatingModel = Uncoated,
  field_steps~ : Int32 = 6,
  pupil_rings~ : Int32 = 3,
) -> Result[RelativeIlluminationReport, OpticsError] {
  match self.validate() {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let lam = self.primary_wavelength_um()
  let pupil = hexapolar_pupil_grid(pupil_rings)
  let n_rays = pupil.length().to_double()
  let mut is_ang = true
  let mut max_f = 0.0
  for f in self.fields {
    match f {
      AngleDeg(hx, hy) => {
        is_ang = true
        let r = (hx * hx + hy * hy).sqrt()
        if r > max_f {
          max_f = r
        }
      }
      ObjectHeightMm(ox, oy) => {
        is_ang = false
        let r = (ox * ox + oy * oy).sqrt()
        if r > max_f {
          max_f = r
        }
      }
    }
  }
  let steps = if field_steps < 2 { 2 } else { field_steps }
  let deg2rad = @math.PI / 180.0
  let raw_illum : Array[(Double, Double, Double, Double, Double)] = []

  for k in 0..<=steps {
    let frac = k.to_double() / steps.to_double()
    let fval = frac * max_f
    let probe_field : FieldSpec = if is_ang {
      AngleDeg(0.0, fval)
    } else {
      ObjectHeightMm(0.0, fval)
    }
    let probe_sys : LensSystem = { ..self, fields: [probe_field], }
    let mut sum_t = 0.0
    let mut unvig : Int32 = 0
    for p in pupil {
      let (px, py) = p
      match probe_sys.trace_ray(0, px, py, wavelength_um=lam) {
        Ok(tr) =>
          if tr.failed_surface == -1 && !tr.tir && !tr.vignetted {
            unvig += 1
            let tx = probe_sys.compute_ray_transmission(tr, coating~)
            sum_t += tx.total_transmittance
          }
        Err(_) => ()
      }
    }
    let unvig_frac = unvig.to_double() / n_rays
    let mean_t = if unvig > 0 { sum_t / unvig.to_double() } else { 0.0 }
    let cos_factor = if is_ang {
      let c = @math.cos(fval * deg2rad)
      c * c * c * c
    } else {
      1.0
    }
    let eff = unvig_frac * mean_t * cos_factor
    raw_illum.push((frac, fval, eff, unvig_frac, mean_t))
  }

  let on_axis_eff = if raw_illum.length() > 0 && raw_illum[0].2 > 1.0e-12 {
    raw_illum[0].2
  } else {
    1.0
  }
  let on_axis_t = if raw_illum.length() > 0 { raw_illum[0].4 } else { 1.0 }
  let samples : Array[RelativeIlluminationPoint] = []
  let mut min_ri = 1.0
  for item in raw_illum {
    let (frac, fval, eff, unvig_frac, mean_t) = item
    let ri = eff / on_axis_eff
    if ri < min_ri {
      min_ri = ri
    }
    samples.push({
      field_fraction: frac,
      field_value: fval,
      relative_illumination: ri,
      unvignetted_fraction: unvig_frac,
      mean_fresnel_transmittance: mean_t,
    })
  }
  Ok({
    on_axis_transmittance: on_axis_t,
    min_relative_illumination: min_ri,
    samples,
  })
}

///|
/// Compute 2D FFT Diffraction Encircled Energy curve and exact `EE50`, `EE80`, `EE90`
/// spot radii (in micrometers) centered at the PSF centroid.
pub fn LensSystem::compute_encircled_energy(
  self : LensSystem,
  field_idx : Int32,
  wavelength_um? : Double,
  fft_size~ : Int32 = 64,
) -> Result[EncircledEnergyReport, OpticsError] {
  let lam = match wavelength_um {
    Some(v) => v
    None => self.primary_wavelength_um()
  }
  let parax = match self.paraxial_analysis(wavelength_um=lam) {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  let pos_idx = match positive_indices(self, lam) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let n_img_pos = pos_idx[self.surfaces.length() - 2]
  let chief = match self.trace_ray(field_idx, 0.0, 0.0, wavelength_um=lam) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  if chief.failed_surface != -1 || chief.tir {
    return Err(RayTraceFailure(chief.failed_surface, "chief ray failed"))
  }

  let mut n : Int32 = 32
  while n < fft_size && n < 256 {
    n = n * 2
  }
  let pupil_rad_pix = n.to_double() * 0.25
  let half_n = n.to_double() * 0.5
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
      match self.trace_ray(field_idx, px, py, wavelength_um=lam) {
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
        Err(_) => ()
      }
    }
  }
  if count_valid == 0 {
    return Err(NumericalError("encircled_energy", "no valid pupil rays"))
  }
  let mean_opd = sum_opd / count_valid.to_double()
  let two_pi = 2.0 * @math.PI
  let re = Array::make(n * n, 0.0)
  let im = Array::make(n * n, 0.0)
  for idx in 0..<(n * n) {
    if valid_mask[idx] {
      let phase = two_pi * (opd_grid[idx] - mean_opd)
      re[idx] = @math.cos(phase)
      im[idx] = @math.sin(phase)
    }
  }
  fft_2d_inplace(n, re, im, false)

  // FFT-shifted PSF pixel spacing in image space:
  // Because pupil diameter = N/2 pixels, Nyquist sampling is delta_x = 0.5 * lambda * F/# (um)!
  let dx_um = 0.5 * lam * parax.working_f_number
  let airy_um = 1.22 * lam * parax.working_f_number
  let half_i = n / 2

  // Compute fftshift PSF energy and centroid around center
  let psf = Array::make(n * n, 0.0)
  let mut total_e = 0.0
  let mut cx_sum = 0.0
  let mut cy_sum = 0.0
  for r in 0..<n {
    let sr = (r + half_i) % n
    let y_um = (sr - half_i).to_double() * dx_um
    for c in 0..<n {
      let sc = (c + half_i) % n
      let x_um = (sc - half_i).to_double() * dx_um
      let idx = r * n + c
      let e = re[idx] * re[idx] + im[idx] * im[idx]
      psf[sr * n + sc] = e
      total_e += e
      cx_sum += e * x_um
      cy_sum += e * y_um
    }
  }
  let cx_um = if total_e > 0.0 { cx_sum / total_e } else { 0.0 }
  let cy_um = if total_e > 0.0 { cy_sum / total_e } else { 0.0 }

  // Radial cumulative histogram up to max_r = (n/2) * dx_um
  let n_bins : Int32 = 40
  let max_r_um = half_n * dx_um
  let bin_e = Array::make(n_bins + 1, 0.0)
  for sr in 0..<n {
    let y_um = (sr - half_i).to_double() * dx_um - cy_um
    for sc in 0..<n {
      let x_um = (sc - half_i).to_double() * dx_um - cx_um
      let rad = (x_um * x_um + y_um * y_um).sqrt()
      let b_raw = (rad / max_r_um * n_bins.to_double()).floor().to_int()
      let b = if b_raw < 0 {
        0
      } else if b_raw >= n_bins {
        n_bins
      } else {
        b_raw
      }
      bin_e[b] += psf[sr * n + sc]
    }
  }

  let curve : Array[EncircledEnergyPoint] = [
    { radius_um: 0.0, enclosed_fraction: 0.0, },
  ]
  let mut cum = 0.0
  for b in 0..<n_bins {
    cum += bin_e[b]
    let r_edge = (b + 1).to_double() / n_bins.to_double() * max_r_um
    let frac = if total_e > 0.0 { cum / total_e } else { 0.0 }
    curve.push({
      radius_um: r_edge,
      enclosed_fraction: if frac > 1.0 {
        1.0
      } else {
        frac
      },
    })
  }

  let find_ee_radius = fn(target : Double) -> Double {
    for i in 0..<(curve.length() - 1) {
      let a = curve[i]
      let b = curve[i + 1]
      if target >= a.enclosed_fraction && target <= b.enclosed_fraction {
        let df = b.enclosed_fraction - a.enclosed_fraction
        let t = if df > 1.0e-15 {
          (target - a.enclosed_fraction) / df
        } else {
          0.0
        }
        return a.radius_um + t * (b.radius_um - a.radius_um)
      }
    }
    max_r_um
  }

  Ok({
    field_idx,
    wavelength_um: lam,
    airy_radius_um: airy_um,
    ee50_radius_um: find_ee_radius(0.50),
    ee80_radius_um: find_ee_radius(0.80),
    ee90_radius_um: find_ee_radius(0.90),
    curve,
  })
}

///|
/// Sweep image-plane defocus `[-half_span_mm, +half_span_mm]` and compute Tangential/Sagittal
/// Diffraction MTF at `target_freq_lpmm`, returning peak focus shift and Depth of Focus (DOF)
/// where average MTF remains at or above `threshold_mtf`.
pub fn LensSystem::compute_through_focus_mtf(
  self : LensSystem,
  field_idx : Int32,
  target_freq_lpmm : Double,
  half_span_mm : Double,
  steps~ : Int32 = 11,
  threshold_mtf~ : Double = 0.30,
  fft_size~ : Int32 = 32,
) -> Result[ThroughFocusMtfReport, OpticsError] {
  let lam = self.primary_wavelength_um()
  let n_steps = if steps < 3 { 3 } else { steps }
  let last_opt = self.surfaces.length() - 2
  let base_thick = self.surfaces[last_opt].thickness
  let samples : Array[ThroughFocusMtfSample] = []
  let mut best_dz = 0.0
  let mut peak_avg = -1.0

  for k in 0..<n_steps {
    let dz = -half_span_mm +
      2.0 * half_span_mm * k.to_double() / (n_steps - 1).to_double()
    let surfs = self.surfaces.copy()
    surfs[last_opt] = { ..surfs[last_opt], thickness: base_thick + dz, }
    let shifted : LensSystem = { ..self, surfaces: surfs, }
    let mtf = match
      shifted.compute_mtf(field_idx, wavelength_um=lam, fft_size~) {
      Ok(m) => m
      Err(e) => return Err(e)
    }
    let mt = interpolate_mtf_at(mtf.curve, target_freq_lpmm, true)
    let ms = interpolate_mtf_at(mtf.curve, target_freq_lpmm, false)
    let avg = 0.5 * (mt + ms)
    if avg > peak_avg {
      peak_avg = avg
      best_dz = dz
    }
    samples.push({
      defocus_mm: dz,
      mtf_tangential: mt,
      mtf_sagittal: ms,
      strehl_psf: mtf.strehl_psf,
    })
  }

  // Estimate Depth of Focus (span where avg MTF >= threshold_mtf)
  let mut lo_set = false
  let mut dof_lo = 0.0
  let mut dof_hi = 0.0
  for s in samples {
    let avg = 0.5 * (s.mtf_tangential + s.mtf_sagittal)
    if avg >= threshold_mtf {
      if !lo_set {
        dof_lo = s.defocus_mm
        lo_set = true
      }
      dof_hi = s.defocus_mm
    }
  }
  let dof = if lo_set { dof_hi - dof_lo } else { 0.0 }

  Ok({
    field_idx,
    wavelength_um: lam,
    target_freq_lpmm,
    threshold_mtf,
    best_focus_defocus_mm: best_dz,
    peak_mtf_avg: if peak_avg < 0.0 {
      0.0
    } else {
      peak_avg
    },
    depth_of_focus_mm: dof,
    samples,
  })
}
