///|
/// Construct a default diffraction-limited (`M^2 = 1.0`) Gaussian laser beam input
/// with waist `waist_radius_mm` located at `waist_z_mm` relative to surface 1 (`z = 0`).
pub fn GaussianBeamInput::new(
  waist_radius_mm : Double,
  wavelength_um : Double,
  waist_z_mm~ : Double = 0.0,
  m2~ : Double = 1.0,
) -> GaussianBeamInput {
  { waist_radius_mm, waist_z_mm, wavelength_um, m2, }
}

///|
/// Propagate a paraxial Gaussian laser beam through every surface of a `LensSystem`
/// using exact unimodular reduced-coordinate ABCD complex `q`-parameter transfer
/// (`q_r = q / n`, `1 / q_r = n / R - i * M^2 * lambda / (pi * w^2)`), tracking
/// surface beam radii, wavefront radii of curvature, cumulative Gouy phase,
/// aperture clear-clipping ratios (`semi_diameter / w`), output waist parameters,
/// and symplectic beam-parameter-product conservation error.
pub fn LensSystem::propagate_gaussian_beam(
  self : LensSystem,
  input : GaussianBeamInput,
) -> Result[GaussianBeamReport, OpticsError] {
  match self.validate() {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  if !input.waist_radius_mm.is_finite() || input.waist_radius_mm <= 0.0 {
    return Err(
      ValidationError(
        0, "Gaussian beam waist_radius_mm must be positive finite",
      ),
    )
  }
  if !input.waist_z_mm.is_finite() {
    return Err(ValidationError(0, "Gaussian beam waist_z_mm must be finite"))
  }
  if !input.wavelength_um.is_finite() ||
    input.wavelength_um < 0.15 ||
    input.wavelength_um > 20.0 {
    return Err(
      ValidationError(
        0, "Gaussian beam wavelength_um out of optical range [0.15, 20.0] um",
      ),
    )
  }
  if !input.m2.is_finite() || input.m2 < 1.0 {
    return Err(ValidationError(0, "Gaussian beam M^2 factor must be >= 1.0"))
  }

  let indices = match signed_indices(self, input.wavelength_um) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let zs = self.surface_vertex_z()
  let n_surf = self.surfaces.length()
  let last_opt = n_surf - 2
  let n0 = indices[0]
  let n_img = indices[last_opt]
  let lam_mm = input.wavelength_um * 1.0e-3
  let bpp_const = input.m2 * lam_mm / @math.PI // M^2 * lambda / pi

  // Input reduced complex beam parameter q_r = q / n at input waist z = waist_z_mm:
  // z_R_in = |n0| * pi * w0^2 / (M^2 * lam), so qr_im_in = w0^2 / bpp_const
  let qr_im_in = input.waist_radius_mm * input.waist_radius_mm / bpp_const
  let z_r_in = n0.abs() * qr_im_in

  // Transfer from input waist (z = waist_z_mm) to surface 1 vertex (z = 0)
  let d_init = -input.waist_z_mm
  let mut qr_re = d_init / n0
  let mut qr_im = qr_im_in
  let mut gouy = @math.atan2(qr_re, qr_im)

  // Accumulate exact overall unimodular ABCD matrix from surface 1 to image plane
  let mut m_tot = abcd_identity()
  let qr_re_s1 = qr_re
  let qr_im_s1 = qr_im

  let beam_radius = fn(re : Double, im : Double) -> Double {
    (bpp_const * (re * re + im * im) / im).sqrt()
  }
  let wavefront_rad = fn(
    re : Double,
    im : Double,
    n_signed : Double,
  ) -> Double {
    if re.abs() < 1.0e-12 {
      1.0e12
    } else {
      n_signed * (re * re + im * im) / re
    }
  }

  let surf_reports : Array[GaussianBeamSurface] = []
  let mut min_clip = 1.0e30

  for i in 1..<=last_opt {
    let s = self.surfaces[i]
    let n_before = indices[i - 1]
    let n_after = indices[i]

    // Record beam radius on arrival at surface i (beam radius is continuous across refraction)
    let w_i = beam_radius(qr_re, qr_im)
    let clip_i = if w_i > 1.0e-15 { s.semi_diameter / w_i } else { 1.0e12 }
    if clip_i < min_clip {
      min_clip = clip_i
    }

    // Apply exact reduced-coordinate refraction / reflection: 1 / q_r' = 1 / q_r + C
    let c_pow = -s.curvature * (n_after - n_before)
    let mag2 = qr_re * qr_re + qr_im * qr_im
    if mag2 < 1.0e-30 {
      return Err(
        NumericalError(
          "gaussian_beam",
          "degenerate q-parameter at surface " + i.to_string(),
        ),
      )
    }
    let inv_re = qr_re / mag2 + c_pow
    let inv_im = -qr_im / mag2
    let inv_mag2 = inv_re * inv_re + inv_im * inv_im
    if inv_mag2 < 1.0e-30 {
      return Err(
        NumericalError(
          "gaussian_beam",
          "singular 1/q after surface " + i.to_string(),
        ),
      )
    }
    qr_re = inv_re / inv_mag2
    qr_im = -inv_im / inv_mag2
    let r_after = wavefront_rad(qr_re, qr_im, n_after)

    surf_reports.push({
      surface_index: i,
      z_mm: zs[i],
      beam_radius_mm: w_i,
      wavefront_radius_mm: r_after,
      gouy_phase_rad: gouy,
      aperture_clip_ratio: clip_i,
    })

    // Accumulate surface refraction into total ABCD
    m_tot = abcd_mul(abcd_refract(s.curvature, n_before, n_after), m_tot)

    // Transfer across s.thickness in medium n_after
    let psi_before = @math.atan2(qr_re, qr_im)
    qr_re += s.thickness / n_after
    let psi_after = @math.atan2(qr_re, qr_im)
    gouy += psi_after - psi_before
    m_tot = abcd_mul(abcd_transfer(s.thickness, n_after), m_tot)
  }

  // Record beam state at image plane (surface n_surf - 1)
  let w_img = beam_radius(qr_re, qr_im)
  let r_img = wavefront_rad(qr_re, qr_im, n_img)
  let img_surf = self.surfaces[n_surf - 1]
  let clip_img = if w_img > 1.0e-15 && img_surf.semi_diameter > 0.0 {
    img_surf.semi_diameter / w_img
  } else {
    1.0e12
  }
  surf_reports.push({
    surface_index: n_surf - 1,
    z_mm: zs[n_surf - 1],
    beam_radius_mm: w_img,
    wavefront_radius_mm: r_img,
    gouy_phase_rad: gouy,
    aperture_clip_ratio: clip_img,
  })

  // Output waist parameters in image space
  let w0_out = (bpp_const * qr_im).sqrt()
  let z_r_out = n_img.abs() * qr_im
  let dz_waist_from_img = -n_img * qr_re
  let div_rad = if w0_out > 1.0e-15 {
    bpp_const / (n_img.abs() * w0_out)
  } else {
    0.0
  }

  // Independent symplectic conservation check:
  // Im(q_out) from step-by-step complex propagation vs unimodular ABCD Mobius invariant
  // Im(q_out) = Im(q_s1) / |C * q_s1 + D|^2 (exact iff det(ABCD) == 1 and BPP is conserved)
  let den_re = m_tot.c * qr_re_s1 + m_tot.d
  let den_im = m_tot.c * qr_im_s1
  let expected_qr_im = qr_im_s1 / (den_re * den_re + den_im * den_im)
  let bpp_err = if expected_qr_im.abs() > 1.0e-30 {
    (qr_im - expected_qr_im).abs() / expected_qr_im.abs()
  } else {
    0.0
  }

  Ok({
    wavelength_um: input.wavelength_um,
    m2: input.m2,
    input_waist_mm: input.waist_radius_mm,
    input_rayleigh_mm: z_r_in,
    output_waist_mm: w0_out,
    output_waist_z_from_image_mm: dz_waist_from_img,
    output_rayleigh_mm: z_r_out,
    output_divergence_mrad: div_rad * 1000.0,
    image_plane_radius_mm: w_img,
    min_clip_ratio: if min_clip >= 1.0e29 {
      0.0
    } else {
      min_clip
    },
    bpp_conservation_rel_err: bpp_err,
    surfaces: surf_reports,
  })
}
