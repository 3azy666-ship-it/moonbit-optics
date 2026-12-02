///|
/// Compute global axial vertex z-coordinates for every surface `0 ..< n_surf`,
/// with surface 1 fixed at `z = 0.0`.
pub fn LensSystem::surface_vertex_z(self : LensSystem) -> Array[Double] {
  let n_surf = self.surfaces.length()
  let zs = Array::make(n_surf, 0.0)
  if n_surf == 0 {
    return zs
  }
  zs[0] = if self.is_infinite_conjugate() {
    -1.0e12
  } else {
    -self.surfaces[0].thickness
  }
  let mut z = 0.0
  for i in 1..<n_surf {
    zs[i] = z
    if i < n_surf - 1 {
      z += self.surfaces[i].thickness
    }
  }
  zs
}

///|
/// Evaluate exact surface sag `z(r)` (mm) for any Standard (flat/sphere/conic)
/// or EvenAsphere surface at radial height `r = sqrt(x^2 + y^2)`.
pub fn surface_sag(surf : Surface, r : Double) -> Result[Double, OpticsError] {
  let r2 = r * r
  let c = surf.curvature
  let base = if c.abs() < 1.0e-18 {
    0.0
  } else {
    let disc = 1.0 - (1.0 + surf.conic) * c * c * r2
    if disc <= 0.0 {
      return Err(
        RayTraceFailure(
          surf.index,
          "radial coordinate exceeds conic domain at r=" + r.to_string(),
        ),
      )
    }
    c * r2 / (1.0 + disc.sqrt())
  }
  match surf.surface_type {
    Standard => Ok(base)
    EvenAsphere(a4, a6, a8, a10) => {
      let r4 = r2 * r2
      let r6 = r4 * r2
      let r8 = r4 * r4
      let r10 = r8 * r2
      Ok(base + a4 * r4 + a6 * r6 + a8 * r8 + a10 * r10)
    }
  }
}

///|
/// Evaluate `(1 / r) * d(sag)/dr` cleanly without a `0 / 0` singularity at `r = 0`.
fn surface_sag_slope_over_r(
  surf : Surface,
  r2 : Double,
) -> Result[Double, OpticsError] {
  let c = surf.curvature
  let base = if c.abs() < 1.0e-18 {
    0.0
  } else {
    let disc = 1.0 - (1.0 + surf.conic) * c * c * r2
    if disc <= 1.0e-15 {
      return Err(
        RayTraceFailure(
          surf.index,
          "radial coordinate hits conic tangent singularity",
        ),
      )
    }
    c / disc.sqrt()
  }
  match surf.surface_type {
    Standard => Ok(base)
    EvenAsphere(a4, a6, a8, a10) => {
      let r4 = r2 * r2
      let r6 = r4 * r2
      let r8 = r4 * r4
      Ok(base + 4.0 * a4 * r2 + 6.0 * a6 * r4 + 8.0 * a8 * r6 + 10.0 * a10 * r8)
    }
  }
}

///|
/// Compute global-to-local rotation matrix `R = Ry(ty) * Rx(tx)` columns,
/// returning `(r00, r01, r02, r10, r11, r12, r20, r21, r22)`.
fn tilt_matrix(
  tx_deg : Double,
  ty_deg : Double,
) -> (Double, Double, Double, Double, Double, Double, Double, Double, Double) {
  let deg2rad = @math.PI / 180.0
  let tx = tx_deg * deg2rad
  let ty = ty_deg * deg2rad
  let cx = @math.cos(tx)
  let sx = @math.sin(tx)
  let cy = @math.cos(ty)
  let sy = @math.sin(ty)
  // Ry(ty) * Rx(tx)
  (cy, sy * sx, sy * cx, 0.0, cx, -sx, -sy, cy * sx, cy * cx)
}

///|
fn mat_mul_vec(
  m : (Double, Double, Double, Double, Double, Double, Double, Double, Double),
  v : Vec3,
) -> Vec3 {
  let (m00, m01, m02, m10, m11, m12, m20, m21, m22) = m
  {
    x: m00 * v.x + m01 * v.y + m02 * v.z,
    y: m10 * v.x + m11 * v.y + m12 * v.z,
    z: m20 * v.x + m21 * v.y + m22 * v.z,
  }
}

///|
fn mat_transpose_mul_vec(
  m : (Double, Double, Double, Double, Double, Double, Double, Double, Double),
  v : Vec3,
) -> Vec3 {
  let (m00, m01, m02, m10, m11, m12, m20, m21, m22) = m
  {
    x: m00 * v.x + m10 * v.y + m20 * v.z,
    y: m01 * v.x + m11 * v.y + m21 * v.z,
    z: m02 * v.x + m12 * v.y + m22 * v.z,
  }
}

///|
/// Exact local intersection of ray `p0 + t * dir` with a flat, spherical, conic,
/// or even-asphere surface centered at local `(0, 0, 0)`.
/// Returns `(t, local_hit, local_unit_normal_toward_plus_z)`.
fn intersect_surface_local(
  surf : Surface,
  p0 : Vec3,
  dir : Vec3,
) -> Result[(Double, Vec3, Vec3), OpticsError] {
  let c = surf.curvature
  let kp1 = 1.0 + surf.conic

  // Base conic / sphere / plane intersection:
  // c*(x^2 + y^2 + (1+k)*z^2) - 2*z = 0 => F*t^2 - 2*G*t + E = 0
  let e_term = c * (p0.x * p0.x + p0.y * p0.y + kp1 * p0.z * p0.z) - 2.0 * p0.z
  let g_term = dir.z - c * (p0.x * dir.x + p0.y * dir.y + kp1 * p0.z * dir.z)
  let f_term = c * (dir.x * dir.x + dir.y * dir.y + kp1 * dir.z * dir.z)
  let disc = g_term * g_term - f_term * e_term
  if disc < 0.0 {
    return Err(
      RayTraceFailure(surf.index, "ray missed conic/spherical surface"),
    )
  }
  let sqrt_disc = disc.sqrt()
  let denom = if g_term >= 0.0 {
    g_term + sqrt_disc
  } else {
    g_term - sqrt_disc
  }
  let t1 = if denom.abs() < 1.0e-30 {
    if f_term.abs() < 1.0e-30 {
      return Err(RayTraceFailure(surf.index, "ray parallel to flat surface"))
    }
    2.0 * g_term / f_term
  } else {
    e_term / denom
  }
  // For any conic surface (sphere, ellipsoid, hyperboloid), the true optical vertex branch
  // z = c*r^2 / (1 + sqrt(1 - (1+k)*c^2*r^2)) uniquely satisfies `1 - (1+k)*c*z >= 0`.
  // On hyperboloids (1+k < 0) or steep spheres, the quadratic's other root `t2 = denom / f_term`
  // can belong to the vertex branch while `t1` lies on the phantom second sheet / back hemisphere.
  let mut t = t1
  if f_term.abs() > 1.0e-30 && denom.abs() > 1.0e-30 {
    let z1 = p0.z + t1 * dir.z
    let branch1 = 1.0 - kp1 * c * z1
    let t2 = denom / f_term
    let z2 = p0.z + t2 * dir.z
    let branch2 = 1.0 - kp1 * c * z2
    if branch1 < -1.0e-9 && branch2 >= -1.0e-9 {
      t = t2
    } else if branch1 >= -1.0e-9 && branch2 >= -1.0e-9 {
      // Both roots on vertex branch (e.g. near-grazing): pick closer to vertex z=0 along forward path
      if z2.abs() < z1.abs() && t1 < 0.0 && t2 >= 0.0 {
        t = t2
      }
    }
  }

  // Refine with safeguarded Newton-Raphson when surface is an EvenAsphere
  match surf.surface_type {
    Standard => ()
    EvenAsphere(_, _, _, _) => {
      let mut converged = false
      for _ in 0..<40 {
        let px = p0.x + t * dir.x
        let py = p0.y + t * dir.y
        let pz = p0.z + t * dir.z
        let r2 = px * px + py * py
        let r = r2.sqrt()
        let sag = match surface_sag(surf, r) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        let residual = pz - sag
        if residual.abs() < 1.0e-14 {
          converged = true
          break
        }
        let slope_r = match surface_sag_slope_over_r(surf, r2) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        let df_dt = dir.z - slope_r * (px * dir.x + py * dir.y)
        if df_dt.abs() < 1.0e-14 {
          return Err(
            RayTraceFailure(
              surf.index,
              "grazing tangent during asphere Newton iteration",
            ),
          )
        }
        let step = residual / df_dt
        t -= step
        if step.abs() < 1.0e-14 {
          converged = true
          break
        }
      }
      if !converged {
        return Err(
          RayTraceFailure(
            surf.index,
            "asphere Newton intersection failed to converge",
          ),
        )
      }
    }
  }

  let hit = p0.add(dir.scale(t))
  let r2 = hit.x * hit.x + hit.y * hit.y
  let slope_r = match surface_sag_slope_over_r(surf, r2) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let normal = Vec3::new(-slope_r * hit.x, -slope_r * hit.y, 1.0).normalize()
  Ok((t, hit, normal))
}

///|
/// Exact 3D vector Snell refraction or mirror reflection.
/// `dir` and `surf_normal` must be unit vectors; `n1` and `n2` are positive refractive indices.
/// Returns `(dir_after, snell_residual, is_tir)`.
pub fn refract_or_reflect_3d(
  dir : Vec3,
  surf_normal : Vec3,
  n1 : Double,
  n2 : Double,
  is_mirror : Bool,
) -> (Vec3, Double, Bool) {
  // Orient normal to oppose incoming ray so cos_i = -n . d >= 0
  let dot_nd = surf_normal.dot(dir)
  let n_hat = if dot_nd <= 0.0 { surf_normal } else { surf_normal.scale(-1.0) }
  let cos_i = -n_hat.dot(dir)
  if is_mirror {
    let d_out = dir.add(n_hat.scale(2.0 * cos_i)).normalize()
    // Reflection law check: d_out x n_hat == d_in x n_hat
    let res = d_out.cross(n_hat).sub(dir.cross(n_hat)).norm()
    return (d_out, res, false)
  }
  let eta = n1 / n2
  let sin2_t = eta * eta * (1.0 - cos_i * cos_i)
  if sin2_t > 1.0 {
    return (dir, 0.0, true)
  }
  let cos_t = (1.0 - sin2_t).sqrt()
  let d_out = dir.scale(eta).add(n_hat.scale(eta * cos_i - cos_t)).normalize()
  // Exact 3D vector Snell law residual: |d_out x n - (n1/n2)*(d_in x n)|
  let res = d_out.cross(n_hat).sub(dir.cross(n_hat).scale(eta)).norm()
  (d_out, res, false)
}

///|
/// Precomputed per-wavelength ray-tracing context caching paraxial pupils,
/// positive refractive indices, axial surface vertices, and 3x3 tilt rotation matrices.
/// Reuse across spot diagrams, wavefronts, FFT MTF, tolerancing, and DLS optimization
/// to avoid redundant per-ray paraxial and dispersion recomputation.
pub struct TraceContext {
  sys : LensSystem
  wavelength_um : Double
  parax : ParaxialSummary
  pos_indices : Array[Double]
  vertex_z : Array[Double]
  stop_radius : Double
  has_tilt : Array[Bool]
  tilt_mats : Array[
    (Double, Double, Double, Double, Double, Double, Double, Double, Double),
  ]
}

///|
/// Build a reusable `TraceContext` for `wavelength_um` (defaults to primary wavelength).
pub fn LensSystem::prepare_trace_context(
  self : LensSystem,
  wavelength_um? : Double,
) -> Result[TraceContext, OpticsError] {
  let lam = match wavelength_um {
    Some(v) => v
    None => self.primary_wavelength_um()
  }
  let parax = match self.paraxial_analysis(wavelength_um=lam) {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  let pos_indices = match positive_indices(self, lam) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let vertex_z = self.surface_vertex_z()
  let stop_radius = if parax.stop_surface > 1 {
    match self.paraxial_stop_radius(lam) {
      Ok(r) => r
      Err(e) => return Err(e)
    }
  } else {
    0.5 * parax.enp_diameter
  }
  let n_surf = self.surfaces.length()
  let has_tilt : Array[Bool] = []
  let tilt_mats : Array[
    (Double, Double, Double, Double, Double, Double, Double, Double, Double),
  ] = []
  let ident = (1.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0)
  for i in 0..<n_surf {
    let s = self.surfaces[i]
    let tilted = s.tilt_x_deg != 0.0 || s.tilt_y_deg != 0.0
    has_tilt.push(tilted)
    tilt_mats.push(
      if tilted {
        tilt_matrix(s.tilt_x_deg, s.tilt_y_deg)
      } else {
        ident
      },
    )
  }
  Ok({
    sys: self,
    wavelength_um: lam,
    parax,
    pos_indices,
    vertex_z,
    stop_radius,
    has_tilt,
    tilt_mats,
  })
}

///|
/// Return the cached paraxial summary associated with this `TraceContext`.
pub fn TraceContext::paraxial(self : TraceContext) -> ParaxialSummary {
  self.parax
}

///|
/// Return the wavelength (in micrometers) associated with this `TraceContext`.
pub fn TraceContext::wavelength_um(self : TraceContext) -> Double {
  self.wavelength_um
}

///|
/// Allocation-free internal ray trace stopping immediately at `stop_idx` local hit coordinates,
/// used inside the 2D Newton physical-stop ray-aiming loop.
fn TraceContext::trace_to_stop_hit(
  self : TraceContext,
  origin : Vec3,
  dir : Vec3,
  stop_idx : Int32,
) -> Vec3? {
  let mut p = origin
  let mut d = dir.normalize()
  for i in 1..<=stop_idx {
    let surf = self.sys.surfaces[i]
    let vertex = Vec3::new(surf.decenter_x, surf.decenter_y, self.vertex_z[i])
    let tilted = self.has_tilt[i]
    let rot = self.tilt_mats[i]
    let p_rel = p.sub(vertex)
    let p_loc = if tilted { mat_transpose_mul_vec(rot, p_rel) } else { p_rel }
    let d_loc = if tilted { mat_transpose_mul_vec(rot, d) } else { d }
    let (_, hit_loc, normal_loc) = match
      intersect_surface_local(surf, p_loc, d_loc) {
      Ok(v) => v
      Err(_) => return None
    }
    if i == stop_idx {
      return Some(hit_loc)
    }
    let hit_glob = if tilted {
      mat_mul_vec(rot, hit_loc).add(vertex)
    } else {
      hit_loc.add(vertex)
    }
    let normal_glob = if tilted {
      mat_mul_vec(rot, normal_loc).normalize()
    } else {
      normal_loc
    }
    let is_mirror = match surf.glass {
      Mirror => true
      _ => false
    }
    let (d_after, _, is_tir) = refract_or_reflect_3d(
      d,
      normal_glob,
      self.pos_indices[i - 1],
      self.pos_indices[i],
      is_mirror,
    )
    if is_tir {
      return None
    }
    p = hit_glob
    d = d_after
  }
  None
}

///|
/// Trace a single 3D ray using precomputed context tables from initial global `(origin, dir)`.
pub fn TraceContext::trace_ray_from(
  self : TraceContext,
  origin : Vec3,
  dir : Vec3,
  field_idx : Int32,
  px : Double,
  py : Double,
  max_surface? : Int32,
  check_aperture~ : Bool = true,
) -> Result[RayTraceResult, OpticsError] {
  let n_surf = self.sys.surfaces.length()
  let end_surf = match max_surface {
    Some(m) => if m < n_surf - 1 { m } else { n_surf - 1 }
    None => n_surf - 1
  }
  let mut p = origin
  let mut d = dir.normalize()
  let mut opl = 0.0
  let mut max_snell = 0.0
  let mut any_vig = false
  let hits : Array[SurfaceHit] = []

  for i in 1..<=end_surf {
    let surf = self.sys.surfaces[i]
    let vertex = Vec3::new(surf.decenter_x, surf.decenter_y, self.vertex_z[i])
    let tilted = self.has_tilt[i]
    let rot = self.tilt_mats[i]
    let p_rel = p.sub(vertex)
    let p_loc = if tilted { mat_transpose_mul_vec(rot, p_rel) } else { p_rel }
    let d_loc = if tilted { mat_transpose_mul_vec(rot, d) } else { d }

    let (t, hit_loc, normal_loc) = match
      intersect_surface_local(surf, p_loc, d_loc) {
      Ok(v) => v
      Err(_) =>
        return Ok({
          wavelength_um: self.wavelength_um,
          field_idx,
          px,
          py,
          hits,
          image_x: 0.0,
          image_y: 0.0,
          image_dir: d,
          total_opl: opl,
          max_snell_residual: max_snell,
          vignetted: true,
          tir: false,
          failed_surface: i,
        })
    }

    let n_before = self.pos_indices[i - 1]
    let n_after = self.pos_indices[i]
    opl += t * n_before

    let hit_glob = if tilted {
      mat_mul_vec(rot, hit_loc).add(vertex)
    } else {
      hit_loc.add(vertex)
    }
    let normal_glob = if tilted {
      mat_mul_vec(rot, normal_loc).normalize()
    } else {
      normal_loc
    }

    let r_hit = (hit_loc.x * hit_loc.x + hit_loc.y * hit_loc.y).sqrt()
    let vig_here = check_aperture &&
      i < n_surf - 1 &&
      surf.semi_diameter > 0.0 &&
      r_hit > surf.semi_diameter * (1.0 + 1.0e-7)
    if vig_here {
      any_vig = true
    }

    let is_image = i == n_surf - 1
    let is_mirror = match surf.glass {
      Mirror => true
      _ => false
    }
    let (d_after, snell_res, is_tir) = if is_image {
      (d, 0.0, false)
    } else {
      refract_or_reflect_3d(d, normal_glob, n_before, n_after, is_mirror)
    }
    if snell_res > max_snell {
      max_snell = snell_res
    }

    hits.push({
      surface_index: i,
      global_pos: hit_glob,
      local_pos: hit_loc,
      normal: normal_glob,
      dir_after: d_after,
      n_before,
      n_after,
      snell_residual: snell_res,
      cumulative_opl: opl,
      vignetted: vig_here,
    })

    if is_tir {
      return Ok({
        wavelength_um: self.wavelength_um,
        field_idx,
        px,
        py,
        hits,
        image_x: hit_glob.x,
        image_y: hit_glob.y,
        image_dir: d,
        total_opl: opl,
        max_snell_residual: max_snell,
        vignetted: true,
        tir: true,
        failed_surface: i,
      })
    }
    p = hit_glob
    d = d_after
  }

  let last_hit = hits[hits.length() - 1]
  Ok({
    wavelength_um: self.wavelength_um,
    field_idx,
    px,
    py,
    hits,
    image_x: last_hit.local_pos.x,
    image_y: last_hit.local_pos.y,
    image_dir: last_hit.dir_after,
    total_opl: opl,
    max_snell_residual: max_snell,
    vignetted: any_vig,
    tir: false,
    failed_surface: -1,
  })
}

///|
/// Trace a 3D ray for an arbitrary `FieldSpec` using cached `TraceContext` and zero-allocation
/// 2D Newton physical-stop ray aiming.
pub fn TraceContext::trace_ray_for_field(
  self : TraceContext,
  field : FieldSpec,
  field_idx : Int32,
  px : Double,
  py : Double,
  use_ray_aiming~ : Bool = true,
  check_aperture~ : Bool = true,
) -> Result[RayTraceResult, OpticsError] {
  let enp_rad = 0.5 * self.parax.enp_diameter
  let mut x_enp = px * enp_rad
  let mut y_enp = py * enp_rad

  let stop_idx = self.parax.stop_surface
  if use_ray_aiming && stop_idx > 1 {
    let tx_stop = px * self.stop_radius
    let ty_stop = py * self.stop_radius
    let eps = if enp_rad > 1.0e-3 { enp_rad * 1.0e-5 } else { 1.0e-6 }

    for _ in 0..<12 {
      let (o0, d0) = launch_ray_for_enp(
        self.sys,
        self.parax,
        field,
        x_enp,
        y_enp,
      )
      let stop_hit = match self.trace_to_stop_hit(o0, d0, stop_idx) {
        Some(h) => h
        None => break
      }
      let ex = stop_hit.x - tx_stop
      let ey = stop_hit.y - ty_stop
      if ex.abs() + ey.abs() < 1.0e-11 {
        break
      }

      let (ox, dx) = launch_ray_for_enp(
        self.sys,
        self.parax,
        field,
        x_enp + eps,
        y_enp,
      )
      let (oy, dy) = launch_ray_for_enp(
        self.sys,
        self.parax,
        field,
        x_enp,
        y_enp + eps,
      )
      let hx = match self.trace_to_stop_hit(ox, dx, stop_idx) {
        Some(h) => h
        None => break
      }
      let hy = match self.trace_to_stop_hit(oy, dy, stop_idx) {
        Some(h) => h
        None => break
      }
      let j00 = (hx.x - stop_hit.x) / eps
      let j10 = (hx.y - stop_hit.y) / eps
      let j01 = (hy.x - stop_hit.x) / eps
      let j11 = (hy.y - stop_hit.y) / eps
      let det = j00 * j11 - j01 * j10
      if det.abs() < 1.0e-14 {
        break
      }
      let step_x = (j11 * ex - j01 * ey) / det
      let step_y = (-j10 * ex + j00 * ey) / det
      let max_step = enp_rad * 0.5
      let step_norm = (step_x * step_x + step_y * step_y).sqrt()
      let scale = if step_norm > max_step && max_step > 0.0 {
        max_step / step_norm
      } else {
        1.0
      }
      x_enp -= step_x * scale
      y_enp -= step_y * scale
    }
  }

  let (origin, dir) = launch_ray_for_enp(
    self.sys,
    self.parax,
    field,
    x_enp,
    y_enp,
  )
  self.trace_ray_from(origin, dir, field_idx, px, py, check_aperture~)
}

///|
/// Trace a 3D ray for declared field `field_idx` using this precomputed `TraceContext`.
pub fn TraceContext::trace_ray(
  self : TraceContext,
  field_idx : Int32,
  px : Double,
  py : Double,
  use_ray_aiming~ : Bool = true,
  check_aperture~ : Bool = true,
) -> Result[RayTraceResult, OpticsError] {
  if field_idx < 0 || field_idx >= self.sys.fields.length() {
    return Err(
      ValidationError(0, "field index out of bounds: " + field_idx.to_string()),
    )
  }
  self.trace_ray_for_field(
    self.sys.fields[field_idx],
    field_idx,
    px,
    py,
    use_ray_aiming~,
    check_aperture~,
  )
}

///|
/// Verify Helmholtz optical time-reversal reciprocity using cached `TraceContext` tables.
pub fn TraceContext::verify_ray_reversibility(
  self : TraceContext,
  forward : RayTraceResult,
) -> Result[(Double, Double), OpticsError] {
  if forward.failed_surface != -1 || forward.hits.length() < 2 {
    return Err(
      RayTraceFailure(0, "cannot check reversibility of a failed forward ray"),
    )
  }
  let n_surf = self.sys.surfaces.length()
  let last_hit = forward.hits[forward.hits.length() - 1]
  let mut p = last_hit.global_pos
  let mut d = last_hit.dir_after.scale(-1.0).normalize()

  let mut i = n_surf - 2
  while i >= 1 {
    let surf = self.sys.surfaces[i]
    let vertex = Vec3::new(surf.decenter_x, surf.decenter_y, self.vertex_z[i])
    let tilted = self.has_tilt[i]
    let rot = self.tilt_mats[i]
    let p_rel = p.sub(vertex)
    let p_loc = if tilted { mat_transpose_mul_vec(rot, p_rel) } else { p_rel }
    let d_loc = if tilted { mat_transpose_mul_vec(rot, d) } else { d }
    let (_, hit_loc, normal_loc) = match
      intersect_surface_local(surf, p_loc, d_loc) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    let hit_glob = if tilted {
      mat_mul_vec(rot, hit_loc).add(vertex)
    } else {
      hit_loc.add(vertex)
    }
    let normal_glob = if tilted {
      mat_mul_vec(rot, normal_loc).normalize()
    } else {
      normal_loc
    }
    let is_mirror = match surf.glass {
      Mirror => true
      _ => false
    }
    let (d_out, _, is_tir) = refract_or_reflect_3d(
      d,
      normal_glob,
      self.pos_indices[i],
      self.pos_indices[i - 1],
      is_mirror,
    )
    if is_tir {
      return Err(RayTraceFailure(i, "unexpected TIR on reversed ray"))
    }
    p = hit_glob
    d = d_out
    i -= 1
  }

  let fwd_first = forward.hits[0]
  let pos_err = p.sub(fwd_first.global_pos).norm()
  let fwd_surf1 = self.sys.surfaces[1]
  let is_m1 = match fwd_surf1.glass {
    Mirror => true
    _ => false
  }
  let (expected_rev_dir, _, _) = refract_or_reflect_3d(
    fwd_first.dir_after.scale(-1.0),
    fwd_first.normal,
    self.pos_indices[1],
    self.pos_indices[0],
    is_m1,
  )
  let dir_err = d.sub(expected_rev_dir).norm()
  Ok((pos_err, dir_err))
}

///|
/// Trace a single 3D ray specified by initial global position `origin`, unit direction `dir`,
/// and `wavelength_um` through surfaces `1 ..< end_surface` (inclusive).
pub fn LensSystem::trace_ray_from(
  self : LensSystem,
  origin : Vec3,
  dir : Vec3,
  wavelength_um : Double,
  field_idx : Int32,
  px : Double,
  py : Double,
  max_surface? : Int32,
  check_aperture~ : Bool = true,
) -> Result[RayTraceResult, OpticsError] {
  let n_surf = self.surfaces.length()
  let end_surf = match max_surface {
    Some(m) => if m < n_surf - 1 { m } else { n_surf - 1 }
    None => n_surf - 1
  }
  let pos_idx = match positive_indices(self, wavelength_um) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let zs = self.surface_vertex_z()

  let mut p = origin
  let mut d = dir.normalize()
  let mut opl = 0.0
  let mut max_snell = 0.0
  let mut any_vig = false
  let hits : Array[SurfaceHit] = []

  for i in 1..<=end_surf {
    let surf = self.surfaces[i]
    let vertex = Vec3::new(surf.decenter_x, surf.decenter_y, zs[i])
    let has_tilt = surf.tilt_x_deg != 0.0 || surf.tilt_y_deg != 0.0
    let rot = if has_tilt {
      tilt_matrix(surf.tilt_x_deg, surf.tilt_y_deg)
    } else {
      (1.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0)
    }
    let p_rel = p.sub(vertex)
    let p_loc = if has_tilt { mat_transpose_mul_vec(rot, p_rel) } else { p_rel }
    let d_loc = if has_tilt { mat_transpose_mul_vec(rot, d) } else { d }

    let (t, hit_loc, normal_loc) = match
      intersect_surface_local(surf, p_loc, d_loc) {
      Ok(v) => v
      Err(_) =>
        return Ok({
          wavelength_um,
          field_idx,
          px,
          py,
          hits,
          image_x: 0.0,
          image_y: 0.0,
          image_dir: d,
          total_opl: opl,
          max_snell_residual: max_snell,
          vignetted: true,
          tir: false,
          failed_surface: i,
        })
    }

    let n_before = pos_idx[i - 1]
    let n_after = pos_idx[i]
    opl += t * n_before

    let hit_glob = if has_tilt {
      mat_mul_vec(rot, hit_loc).add(vertex)
    } else {
      hit_loc.add(vertex)
    }
    let normal_glob = if has_tilt {
      mat_mul_vec(rot, normal_loc).normalize()
    } else {
      normal_loc
    }

    let r_hit = (hit_loc.x * hit_loc.x + hit_loc.y * hit_loc.y).sqrt()
    let vig_here = check_aperture &&
      i < n_surf - 1 &&
      surf.semi_diameter > 0.0 &&
      r_hit > surf.semi_diameter * (1.0 + 1.0e-7)
    if vig_here {
      any_vig = true
    }

    let is_image = i == n_surf - 1
    let is_mirror = match surf.glass {
      Mirror => true
      _ => false
    }
    let (d_after, snell_res, is_tir) = if is_image {
      (d, 0.0, false)
    } else {
      refract_or_reflect_3d(d, normal_glob, n_before, n_after, is_mirror)
    }
    if snell_res > max_snell {
      max_snell = snell_res
    }

    hits.push({
      surface_index: i,
      global_pos: hit_glob,
      local_pos: hit_loc,
      normal: normal_glob,
      dir_after: d_after,
      n_before,
      n_after,
      snell_residual: snell_res,
      cumulative_opl: opl,
      vignetted: vig_here,
    })

    if is_tir {
      return Ok({
        wavelength_um,
        field_idx,
        px,
        py,
        hits,
        image_x: hit_glob.x,
        image_y: hit_glob.y,
        image_dir: d,
        total_opl: opl,
        max_snell_residual: max_snell,
        vignetted: true,
        tir: true,
        failed_surface: i,
      })
    }
    p = hit_glob
    d = d_after
  }

  let last_hit = hits[hits.length() - 1]
  Ok({
    wavelength_um,
    field_idx,
    px,
    py,
    hits,
    image_x: last_hit.local_pos.x,
    image_y: last_hit.local_pos.y,
    image_dir: last_hit.dir_after,
    total_opl: opl,
    max_snell_residual: max_snell,
    vignetted: any_vig,
    tir: false,
    failed_surface: -1,
  })
}

///|
/// Construct the exact initial `(origin, dir)` on the entrance wavefront reference plane
/// given entrance-pupil intersection coordinates `(x_enp, y_enp)` at `z = enp_z`.
fn launch_ray_for_enp(
  sys : LensSystem,
  parax : ParaxialSummary,
  field : FieldSpec,
  x_enp : Double,
  y_enp : Double,
) -> (Vec3, Vec3) {
  let deg2rad = @math.PI / 180.0
  match field {
    AngleDeg(hx_deg, hy_deg) => {
      let tx = @math.tan(hx_deg * deg2rad)
      let ty = @math.tan(hy_deg * deg2rad)
      let dir = Vec3::new(tx, ty, 1.0).normalize()
      // Project onto exact flat incident wavefront passing through (0, 0, enp_z) perp to `dir`
      let p_enp = Vec3::new(x_enp, y_enp, parax.enp_z)
      let center_enp = Vec3::new(0.0, 0.0, parax.enp_z)
      let shift = p_enp.sub(center_enp).dot(dir)
      let origin = p_enp.sub(dir.scale(shift))
      (origin, dir)
    }
    ObjectHeightMm(ox, oy) => {
      let d0 = sys.surfaces[0].thickness
      let origin = Vec3::new(ox, oy, -d0)
      let target = Vec3::new(x_enp, y_enp, parax.enp_z)
      let dir = target.sub(origin).normalize()
      (origin, dir)
    }
  }
}

///|
/// Trace a 3D ray for `(field_idx, px, py)` at `wavelength_um` using iterative pupil ray aiming
/// onto the real physical aperture stop (eliminating pupil spherical aberration mismatch on wide-angle lenses).
pub fn LensSystem::trace_ray(
  self : LensSystem,
  field_idx : Int32,
  px : Double,
  py : Double,
  wavelength_um? : Double,
  use_ray_aiming~ : Bool = true,
  check_aperture~ : Bool = true,
) -> Result[RayTraceResult, OpticsError] {
  let ctx = match self.prepare_trace_context(wavelength_um?) {
    Ok(c) => c
    Err(e) => return Err(e)
  }
  ctx.trace_ray(field_idx, px, py, use_ray_aiming~, check_aperture~)
}

///|
/// Trace a forward-traced ray backward (time-reversed) from the image plane through every
/// surface back to surface 1, verifying Helmholtz optical reciprocity.
/// Returns `(pos_error_mm, dir_error)` comparing the reversed hit at surface 1 against the forward hit.
pub fn LensSystem::verify_ray_reversibility(
  self : LensSystem,
  forward : RayTraceResult,
) -> Result[(Double, Double), OpticsError] {
  let ctx = match
    self.prepare_trace_context(wavelength_um=forward.wavelength_um) {
    Ok(c) => c
    Err(e) => return Err(e)
  }
  ctx.verify_ray_reversibility(forward)
}
