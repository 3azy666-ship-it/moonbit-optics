///|
/// Signed refractive indices after each surface `0 ..< n_surf` following optical sign convention
/// (index sign flips at every `Mirror` surface).
pub fn signed_indices(
  sys : LensSystem,
  wavelength_um : Double,
) -> Result[Array[Double], OpticsError] {
  let n_surf = sys.surfaces.length()
  let out = Array::make(n_surf, 1.0)
  let mut sign = 1.0
  let mut cur_mag = 1.0
  for i in 0..<n_surf {
    let g = sys.surfaces[i].glass
    match g {
      Mirror => {
        sign = -sign
        out[i] = sign * cur_mag
      }
      _ => {
        let mag = match refractive_index(g, wavelength_um) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        cur_mag = mag
        out[i] = sign * mag
      }
    }
  }
  Ok(out)
}

///|
/// Positive physical refractive index magnitudes after each surface `0 ..< n_surf`.
/// For a `Mirror` surface, the medium magnitude stays equal to the preceding space's medium.
pub fn positive_indices(
  sys : LensSystem,
  wavelength_um : Double,
) -> Result[Array[Double], OpticsError] {
  let n_surf = sys.surfaces.length()
  let out = Array::make(n_surf, 1.0)
  let mut cur_mag = 1.0
  for i in 0..<n_surf {
    let g = sys.surfaces[i].glass
    match g {
      Mirror => out[i] = cur_mag
      _ => {
        let mag = match refractive_index(g, wavelength_um) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        cur_mag = mag
        out[i] = mag
      }
    }
  }
  Ok(out)
}

///|
priv struct Abcd2x2 {
  a : Double
  b : Double
  c : Double
  d : Double
}

///|
fn abcd_identity() -> Abcd2x2 {
  { a: 1.0, b: 0.0, c: 0.0, d: 1.0, }
}

///|
/// Left-multiply `m2 * m1` (apply `m1` first, then `m2`).
fn abcd_mul(m2 : Abcd2x2, m1 : Abcd2x2) -> Abcd2x2 {
  {
    a: m2.a * m1.a + m2.b * m1.c,
    b: m2.a * m1.b + m2.b * m1.d,
    c: m2.c * m1.a + m2.d * m1.c,
    d: m2.c * m1.b + m2.d * m1.d,
  }
}

///|
fn abcd_refract(
  curvature : Double,
  n_before : Double,
  n_after : Double,
) -> Abcd2x2 {
  // In reduced coordinates (y, alpha = n * u):
  // alpha' = alpha - c * (n' - n) * y
  { a: 1.0, b: 0.0, c: -curvature * (n_after - n_before), d: 1.0, }
}

///|
fn abcd_transfer(thickness : Double, n_medium : Double) -> Abcd2x2 {
  // y_next = y + (d / n) * alpha
  { a: 1.0, b: thickness / n_medium, c: 0.0, d: 1.0, }
}

///|
/// Compute the reduced-coordinate ABCD transfer matrix from surface `start_surf` (inclusive)
/// through `end_surf` (inclusive). If `include_last_transfer` is true, also includes transfer
/// across `surfaces[end_surf].thickness`.
fn system_abcd_range(
  sys : LensSystem,
  indices : Array[Double],
  start_surf : Int32,
  end_surf : Int32,
  include_last_transfer : Bool,
) -> Abcd2x2 {
  let mut m = abcd_identity()
  if start_surf > end_surf {
    return m
  }
  for i in start_surf..<=end_surf {
    let s = sys.surfaces[i]
    let n_before = indices[i - 1]
    let n_after = indices[i]
    m = abcd_mul(abcd_refract(s.curvature, n_before, n_after), m)
    if i < end_surf || include_last_transfer {
      m = abcd_mul(abcd_transfer(s.thickness, n_after), m)
    }
  }
  m
}

///|
/// Trace a paraxial ray `(y, u)` starting just before surface 1 through all optical surfaces
/// `1 ..< n_surf - 1` and onto image surface `n_surf - 1`.
/// Returns arrays `(y_at_surf, u_before, u_after)` indexed `0 ..< n_surf`.
fn trace_paraxial_ray(
  sys : LensSystem,
  indices : Array[Double],
  y1 : Double,
  u1_before : Double,
) -> (Array[Double], Array[Double], Array[Double]) {
  let n_surf = sys.surfaces.length()
  let ys = Array::make(n_surf, 0.0)
  let u_bef = Array::make(n_surf, 0.0)
  let u_aft = Array::make(n_surf, 0.0)
  let mut y = y1
  let mut u = u1_before
  if !sys.is_infinite_conjugate() {
    let d0 = sys.surfaces[0].thickness
    ys[0] = y1 - d0 * u1_before
    u_bef[0] = u1_before
    u_aft[0] = u1_before
  }
  for i in 1..<(n_surf - 1) {
    let s = sys.surfaces[i]
    let n_before = indices[i - 1]
    let n_after = indices[i]
    ys[i] = y
    u_bef[i] = u
    let u_next = (n_before * u - y * s.curvature * (n_after - n_before)) /
      n_after
    u_aft[i] = u_next
    y = y + s.thickness * u_next
    u = u_next
  }
  ys[n_surf - 1] = y
  u_bef[n_surf - 1] = u
  u_aft[n_surf - 1] = u
  (ys, u_bef, u_aft)
}

///|
/// Determine the largest off-axis field value used for paraxial chief ray and Seidel sums.
/// Returns `(is_angle, value)` where `value` is tan(theta) for angular fields or object height (mm).
/// If all declared fields are on-axis, defaults to 1.0 degree (or 1.0 mm for finite conjugate)
/// so Seidel off-axis coefficients remain well-defined.
fn max_paraxial_field(sys : LensSystem) -> (Bool, Double) {
  let deg2rad = @math.PI / 180.0
  let mut is_angle = true
  let mut max_val = 0.0
  for f in sys.fields {
    match f {
      AngleDeg(hx, hy) => {
        is_angle = true
        let r = (hx * hx + hy * hy).sqrt()
        if r > max_val {
          max_val = r
        }
      }
      ObjectHeightMm(ox, oy) => {
        is_angle = false
        let r = (ox * ox + oy * oy).sqrt()
        if r > max_val {
          max_val = r
        }
      }
    }
  }
  if is_angle {
    let ang_deg = if max_val < 1.0e-6 { 1.0 } else { max_val }
    (true, @math.tan(ang_deg * deg2rad))
  } else {
    let h_mm = if max_val < 1.0e-6 { 1.0 } else { max_val }
    (false, h_mm)
  }
}

///|
/// Compute exact paraxial Gaussian optical properties, ABCD matrix, pupils, and Lagrange invariant
/// at `wavelength_um` (defaults to primary wavelength when omitted).
pub fn LensSystem::paraxial_analysis(
  self : LensSystem,
  wavelength_um? : Double,
) -> Result[ParaxialSummary, OpticsError] {
  match self.validate() {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let lam = match wavelength_um {
    Some(v) => v
    None => self.primary_wavelength_um()
  }
  let indices = match signed_indices(self, lam) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let n_surf = self.surfaces.length()
  let last_opt = n_surf - 2
  let stop_idx = self.stop_index()
  let n0 = indices[0]
  let n_img = indices[last_opt]

  // Overall optical group ABCD from surface 1 to just after surface last_opt
  let m_all = system_abcd_range(self, indices, 1, last_opt, false)
  let phi = -m_all.c
  if phi.abs() < 1.0e-12 {
    return Err(
      NumericalError("paraxial", "afocal or zero-power optical system (C == 0)"),
    )
  }
  let efl = 1.0 / phi
  let bfl = -n_img * m_all.a / m_all.c
  let ffl = n0 * m_all.d / m_all.c

  // Entrance pupil from front group (surfaces 1 ..< stop_idx, including transfer into stop)
  let m_front = if stop_idx > 1 {
    system_abcd_range(self, indices, 1, stop_idx - 1, true)
  } else {
    abcd_identity()
  }
  if m_front.a.abs() < 1.0e-12 {
    return Err(
      NumericalError(
        "paraxial", "entrance pupil lies at infinity (telecentric front group)",
      ),
    )
  }
  let enp_z = n0 * m_front.b / m_front.a

  // Exit pupil from rear group (surfaces stop_idx ..<= last_opt, excluding final transfer to image)
  let m_rear = system_abcd_range(self, indices, stop_idx, last_opt, false)
  let exp_z_from_last = if m_rear.d.abs() < 1.0e-12 {
    1.0e12
  } else {
    -n_img * m_rear.b / m_rear.d
  }
  let exp_z_from_image = exp_z_from_last - self.surfaces[last_opt].thickness

  // Entrance pupil diameter from ApertureSpec
  let is_inf = self.is_infinite_conjugate()
  let enp_diameter = match self.aperture {
    EntrancePupilDiameter(d) => d
    ImageSpaceFNumber(fno) =>
      if is_inf {
        efl.abs() / fno
      } else {
        // For finite conjugate, solve marginal ray height at ENP from image-space NA = 1/(2*F/#)
        let d0 = self.surfaces[0].thickness
        let dist_obj_enp = d0 + enp_z
        if dist_obj_enp.abs() < 1.0e-12 {
          return Err(
            NumericalError(
              "paraxial", "object plane coincides with entrance pupil",
            ),
          )
        }
        let u0_unit = 1.0 / dist_obj_enp
        let (_, _, u_aft_unit) = trace_paraxial_ray(
          self,
          indices,
          1.0 - enp_z * u0_unit,
          u0_unit,
        )
        let u_img_unit = u_aft_unit[last_opt]
        let target_u_img = 1.0 / (2.0 * fno * n_img.abs())
        if u_img_unit.abs() < 1.0e-14 {
          10.0
        } else {
          2.0 * target_u_img / u_img_unit.abs()
        }
      }
  }
  let enp_radius = 0.5 * enp_diameter

  // Marginal ray launch at surface 1
  let (marg_y1, marg_u1) = if is_inf {
    (enp_radius, 0.0)
  } else {
    let d0 = self.surfaces[0].thickness
    let dist_obj_enp = d0 + enp_z
    if dist_obj_enp.abs() < 1.0e-12 {
      return Err(
        NumericalError("paraxial", "object plane coincides with entrance pupil"),
      )
    }
    let u0 = enp_radius / dist_obj_enp
    (d0 * u0, u0)
  }
  let (my, _, mu_aft) = trace_paraxial_ray(self, indices, marg_y1, marg_u1)
  let stop_radius_parax = my[stop_idx].abs()
  let exp_diameter = if m_rear.d.abs() < 1.0e-12 {
    2.0 * stop_radius_parax
  } else {
    2.0 * stop_radius_parax / m_rear.d.abs()
  }

  // Chief ray launch at surface 1 (passes through center of ENP at z = enp_z)
  let (is_angle_field, field_val) = max_paraxial_field(self)
  let (chief_y1, chief_u1) = if is_inf || is_angle_field {
    let u_bar = field_val
    // Ray through (y=0, z=enp_z) has y1 + enp_z * u_bar = 0 => y1 = -enp_z * u_bar
    (-enp_z * u_bar, u_bar)
  } else {
    let d0 = self.surfaces[0].thickness
    let u_bar = -field_val / (d0 + enp_z)
    (field_val + d0 * u_bar, u_bar)
  }
  let (cy, _, cu_aft) = trace_paraxial_ray(self, indices, chief_y1, chief_u1)

  // Verify Lagrange invariant H = n * (y_bar * u - y * u_bar) conservation across every surface
  let h_ref = n0 * (chief_y1 * marg_u1 - marg_y1 * chief_u1)
  let mut max_h_drift = 0.0
  for i in 1..<=last_opt {
    let h_after = indices[i] * (cy[i] * mu_aft[i] - my[i] * cu_aft[i])
    let drift = (h_after - h_ref).abs()
    if drift > max_h_drift {
      max_h_drift = drift
    }
  }

  // Petzval sum P = -sum( c_i * (1/n'_i - 1/n_i) ) = sum( c_i * (n'_i - n_i) / (n_i * n'_i) )
  let mut petzval_sum = 0.0
  for i in 1..<=last_opt {
    let c_i = self.surfaces[i].curvature
    let n_bef = indices[i - 1]
    let n_aft = indices[i]
    petzval_sum += c_i * (n_aft - n_bef) / (n_bef * n_aft)
  }
  let petzval_radius = if petzval_sum.abs() < 1.0e-15 {
    1.0e12
  } else {
    -1.0 / petzval_sum
  }

  // Total track from surface 1 vertex to image surface vertex
  let mut total_track = 0.0
  for i in 1..<=last_opt {
    total_track += self.surfaces[i].thickness
  }

  let u_img = mu_aft[last_opt]
  let image_na = (n_img * u_img).abs()
  let working_f_number = if image_na < 1.0e-14 {
    1.0e12
  } else {
    1.0 / (2.0 * image_na)
  }
  let magnification = if is_inf {
    0.0
  } else if u_img.abs() < 1.0e-14 {
    0.0
  } else {
    n0 * marg_u1 / (n_img * u_img)
  }
  let paraxial_focus_shift = if u_img.abs() < 1.0e-14 {
    0.0
  } else {
    -my[n_surf - 1] / u_img
  }

  Ok({
    wavelength_um: lam,
    efl,
    bfl,
    ffl,
    total_track,
    enp_z,
    enp_diameter,
    exp_z: exp_z_from_image,
    exp_diameter,
    working_f_number,
    image_na,
    magnification,
    petzval_sum,
    petzval_radius,
    lagrange_invariant: h_ref,
    max_lagrange_drift: max_h_drift,
    paraxial_image_height: cy[n_surf - 1],
    paraxial_focus_shift,
    abcd_a: m_all.a,
    abcd_b: m_all.b,
    abcd_c: m_all.c,
    abcd_d: m_all.d,
    stop_surface: stop_idx,
    is_infinite_conjugate: is_inf,
  })
}

///|
/// Return a new `LensSystem` whose final optical thickness (back focal distance) is solved
/// analytically to place the image plane at exact paraxial marginal focus (`paraxial_focus_shift == 0`).
pub fn LensSystem::solve_paraxial_focus(
  self : LensSystem,
  wavelength_um? : Double,
) -> Result[LensSystem, OpticsError] {
  let parax = match self.paraxial_analysis(wavelength_um?) {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  let last_opt = self.surfaces.length() - 2
  let surfs = self.surfaces.copy()
  let s = surfs[last_opt]
  surfs[last_opt] = {
    ..s,
    thickness: s.thickness + parax.paraxial_focus_shift,
  }
  Ok({ ..self, surfaces: surfs, })
}

///|
/// Return the paraxial marginal ray height on the aperture stop surface (in mm).
pub fn LensSystem::paraxial_stop_radius(
  self : LensSystem,
  wavelength_um : Double,
) -> Result[Double, OpticsError] {
  let parax = match self.paraxial_analysis(wavelength_um~) {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  let indices = match signed_indices(self, wavelength_um) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let enp_radius = 0.5 * parax.enp_diameter
  let (marg_y1, marg_u1) = if parax.is_infinite_conjugate {
    (enp_radius, 0.0)
  } else {
    let d0 = self.surfaces[0].thickness
    let u0 = enp_radius / (d0 + parax.enp_z)
    (d0 * u0, u0)
  }
  let (my, _, _) = trace_paraxial_ray(self, indices, marg_y1, marg_u1)
  Ok(my[parax.stop_surface].abs())
}

///|
/// Compute exact surface-by-surface and summed 3rd-order Seidel aberrations
/// (S1 Spherical, S2 Coma, S3 Astigmatism, S4 Petzval, S5 Distortion, including conic & A4 asphere terms)
/// and primary chromatic aberrations (CL Axial Color, CT Lateral Color).
pub fn LensSystem::compute_seidel(
  self : LensSystem,
) -> Result[SeidelReport, OpticsError] {
  let parax = match self.paraxial_analysis() {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  let lam_d = parax.wavelength_um
  let indices = match signed_indices(self, lam_d) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  // Choose spectral bracket (short, long) for primary axial & lateral chromatic aberrations:
  // - Polychromatic systems: exact min/max declared wavelengths (equals Fraunhofer F/C on visible F/d/C systems)
  // - Monochromatic visible systems: standard Fraunhofer F/C lines when valid
  // - Monochromatic UV/IR systems (e.g. Germanium 10 um): local +/-5% dispersion bracket
  let (lam_short, lam_long) = if self.wavelengths.length() >= 2 {
    let mut lo = self.wavelengths[0].wavelength_um
    let mut hi = self.wavelengths[0].wavelength_um
    for w in self.wavelengths {
      if w.wavelength_um < lo {
        lo = w.wavelength_um
      }
      if w.wavelength_um > hi {
        hi = w.wavelength_um
      }
    }
    (lo, hi)
  } else if lam_d >= 0.38 && lam_d <= 0.78 {
    match
      (positive_indices(self, lambda_f_um), positive_indices(self, lambda_c_um)) {
      (Ok(_), Ok(_)) => (lambda_f_um, lambda_c_um)
      _ => (lam_d * 0.95, lam_d * 1.05)
    }
  } else {
    (lam_d * 0.95, lam_d * 1.05)
  }
  let idx_f = match positive_indices(self, lam_short) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let idx_c = match positive_indices(self, lam_long) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let idx_d_pos = match positive_indices(self, lam_d) {
    Ok(v) => v
    Err(e) => return Err(e)
  }

  let n_surf = self.surfaces.length()
  let last_opt = n_surf - 2
  let enp_radius = 0.5 * parax.enp_diameter

  let (marg_y1, marg_u1) = if parax.is_infinite_conjugate {
    (enp_radius, 0.0)
  } else {
    let d0 = self.surfaces[0].thickness
    let u0 = enp_radius / (d0 + parax.enp_z)
    (d0 * u0, u0)
  }
  let (my, mu_bef, mu_aft) = trace_paraxial_ray(self, indices, marg_y1, marg_u1)

  let (is_angle_field, field_val) = max_paraxial_field(self)
  let (chief_y1, chief_u1) = if parax.is_infinite_conjugate || is_angle_field {
    (-parax.enp_z * field_val, field_val)
  } else {
    let d0 = self.surfaces[0].thickness
    let u_bar = -field_val / (d0 + parax.enp_z)
    (field_val + d0 * u_bar, u_bar)
  }
  let (cy, cu_bef, cu_aft) = trace_paraxial_ray(
    self, indices, chief_y1, chief_u1,
  )

  let h_inv = parax.lagrange_invariant
  let per_surf : Array[SurfaceSeidel] = []
  let mut sum_s1 = 0.0
  let mut sum_s2 = 0.0
  let mut sum_s3 = 0.0
  let mut sum_s4 = 0.0
  let mut sum_s5 = 0.0
  let mut sum_cl = 0.0
  let mut sum_ct = 0.0

  for i in 1..<=last_opt {
    let s = self.surfaces[i]
    let c = s.curvature
    let n = indices[i - 1]
    let np = indices[i]
    let y = my[i]
    let u = mu_bef[i]
    let up = mu_aft[i]
    let yb = cy[i]
    let ub = cu_bef[i]
    let ubp = cu_aft[i]

    let a_marg = n * (y * c + u)
    let a_chief = n * (yb * c + ub)
    let du_over_n = up / np - u / n
    let dub_over_n = ubp / np - ub / n
    let d_inv_n = 1.0 / np - 1.0 / n

    // Spherical base contributions (singularity-free Welford formulation)
    let s1_sph = -a_marg * a_marg * y * du_over_n
    let s2_sph = -a_marg * a_chief * y * du_over_n
    let s3_sph = -a_chief * a_chief * y * du_over_n
    let s4 = -h_inv * h_inv * c * d_inv_n
    let s5_sph = -a_chief * (a_chief * yb * du_over_n - h_inv * dub_over_n)

    // Conic + 4th-order even asphere departure contributions
    let a4 = match s.surface_type {
      Standard => 0.0
      EvenAsphere(v4, _, _, _) => v4
    }
    let asph_coeff = (np - n) * (s.conic * c * c * c + 8.0 * a4)
    let s1 = s1_sph + asph_coeff * y * y * y * y
    let s2 = s2_sph + asph_coeff * y * y * y * yb
    let s3 = s3_sph + asph_coeff * y * y * yb * yb
    let s5 = s5_sph + asph_coeff * y * yb * yb * yb

    // Primary chromatic aberration (F - C dispersion)
    let disp_bef = (idx_f[i - 1] - idx_c[i - 1]) / idx_d_pos[i - 1]
    let disp_aft = (idx_f[i] - idx_c[i]) / idx_d_pos[i]
    let d_disp = disp_aft - disp_bef
    let cl = a_marg * y * d_disp
    let ct = a_chief * y * d_disp

    sum_s1 += s1
    sum_s2 += s2
    sum_s3 += s3
    sum_s4 += s4
    sum_s5 += s5
    sum_cl += cl
    sum_ct += ct

    per_surf.push({
      surface_index: i,
      comment: s.comment,
      s1_spherical: s1,
      s2_coma: s2,
      s3_astigmatism: s3,
      s4_petzval: s4,
      s5_distortion: s5,
      cl_axial_color: cl,
      ct_lateral_color: ct,
      marginal_y: y,
      marginal_u_after: up,
      chief_y: yb,
      chief_u_after: ubp,
    })
  }

  let lam_mm = lam_d * 1.0e-3
  let n_img = indices[last_opt]
  let u_img = mu_aft[last_opt]
  let transverse_spherical_mm = if (n_img * u_img).abs() < 1.0e-14 {
    0.0
  } else {
    -sum_s1 / (2.0 * n_img * u_img)
  }
  let longitudinal_color_mm = if (n_img * u_img * u_img).abs() < 1.0e-14 {
    0.0
  } else {
    -sum_cl / (n_img * u_img * u_img)
  }

  Ok({
    wavelength_um: lam_d,
    surfaces: per_surf,
    sum_s1,
    sum_s2,
    sum_s3,
    sum_s4,
    sum_s5,
    sum_cl,
    sum_ct,
    w040_spherical_waves: sum_s1 / (8.0 * lam_mm),
    w131_coma_waves: sum_s2 / (2.0 * lam_mm),
    w222_astigmatism_waves: sum_s3 / (2.0 * lam_mm),
    w220_field_curvature_waves: (sum_s3 + sum_s4) / (4.0 * lam_mm),
    w311_distortion_waves: sum_s5 / (2.0 * lam_mm),
    transverse_spherical_mm,
    longitudinal_color_mm,
  })
}
