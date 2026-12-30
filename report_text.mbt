///|
fn rpt_pad_right(s : String, width : Int32) -> String {
  let len = s.length()
  if len >= width {
    s
  } else {
    let sb = StringBuilder()
    sb.write_string(s)
    for _ in len..<width {
      sb.write_char(' ')
    }
    sb.to_string()
  }
}

///|
fn rpt_pad_left(s : String, width : Int32) -> String {
  let len = s.length()
  if len >= width {
    s
  } else {
    let sb = StringBuilder()
    for _ in len..<width {
      sb.write_char(' ')
    }
    sb.write_string(s)
    sb.to_string()
  }
}

///|
fn rpt_num(val : Double, decimals : Int32, width : Int32) -> String {
  rpt_pad_left(fmt_fixed(val, decimals), width)
}

///|
fn rpt_sci(val : Double) -> String {
  if !val.is_finite() {
    return "NaN"
  }
  if val == 0.0 {
    return "0.00e+00"
  }
  let sign = if val < 0.0 { "-" } else { "" }
  let mut a = val.abs()
  let mut exp : Int32 = 0
  while a >= 10.0 && exp < 300 {
    a /= 10.0
    exp += 1
  }
  while a < 1.0 && exp > -300 {
    a *= 10.0
    exp -= 1
  }
  let esign = if exp >= 0 { "+" } else { "-" }
  let eabs = if exp >= 0 { exp } else { -exp }
  let epad = if eabs < 10 { "0" + eabs.to_string() } else { eabs.to_string() }
  sign + fmt_fixed(a, 2) + "e" + esign + epad
}

///|
/// Format a Zemax/CODE V-style ASCII optical engineering report from a `LensSystem`
/// and its evaluated `SystemSnapshot` (prescription table, Gaussian paraxial summary,
/// Seidel 3rd-order aberrations, multi-field spot diagram, wavefront/MTF, and audit certificate).
pub fn format_prescription_report_text(
  sys : LensSystem,
  snap : SystemSnapshot,
) -> String {
  let p = snap.paraxial
  let sei = snap.seidel
  let wf = snap.wavefront_on_axis
  let mtf = snap.mtf_on_axis
  let aud = snap.audit
  let sb = StringBuilder()

  sb.write_string(
    "================================================================================\n",
  )
  sb.write_string(
    "  MOONBIT OPTICS -- OPTICAL ENGINEERING PRESCRIPTION & AUDIT REPORT\n",
  )
  sb.write_string(
    "================================================================================\n",
  )
  sb.write_string("System Title : ")
  sb.write_string(sys.title)
  sb.write_char('\n')
  if !sys.notes.is_empty() {
    sb.write_string("Notes        : ")
    sb.write_string(sys.notes.replace_all(old="\n", new=" | "))
    sb.write_char('\n')
  }
  sb.write_string(
    "Units        : Canonical Millimeters (mm), Wavelengths (um)\n",
  )
  sb.write_string("Aperture     : ")
  match sys.aperture {
    EntrancePupilDiameter(d) =>
      sb.write_string("ENPD = " + fmt_fixed(d, 4) + " mm\n")
    ImageSpaceFNumber(fno) =>
      sb.write_string("F/# = " + fmt_fixed(fno, 4) + "\n")
  }
  sb.write_string("Wavelengths  : ")
  for i in 0..<sys.wavelengths.length() {
    if i > 0 {
      sb.write_string(", ")
    }
    let w = sys.wavelengths[i]
    sb.write_string(fmt_fixed(w.wavelength_um, 4) + " um")
    if i == sys.primary_wavelength_idx {
      sb.write_string(" (P)")
    }
  }
  sb.write_char('\n')
  sb.write_string("Audit Status : ")
  sb.write_string(if aud.certified { "CERTIFIED" } else { "AUDIT WARNING" })
  sb.write_string(" -- ")
  sb.write_string(aud.notes)
  sb.write_string("\n\n")

  // 1. Surface Prescription Table
  sb.write_string("1. SURFACE PRESCRIPTION DATA (MM)\n")
  sb.write_string(
    "--------------------------------------------------------------------------------\n",
  )
  sb.write_string(
    "Surf  Type      Radius (mm)   Thickness     Glass         Semi-Dia    Conic     Comment\n",
  )
  sb.write_string(
    "----  --------  ------------  ------------  ------------  ----------  --------  ----------------\n",
  )
  for i in 0..<sys.surfaces.length() {
    let s = sys.surfaces[i]
    let tag = if s.is_stop {
      rpt_pad_left(i.to_string() + "*", 4)
    } else {
      rpt_pad_left(i.to_string(), 4)
    }
    let stype = match s.surface_type {
      Standard => "STANDARD"
      EvenAsphere(_, _, _, _) => "EVENASPH"
    }
    let rad_str = if s.curvature.abs() < 1.0e-12 {
      rpt_pad_left("Infinity", 12)
    } else {
      rpt_num(1.0 / s.curvature, 4, 12)
    }
    let thk_str = if i == 0 && s.thickness >= 1.0e9 {
      rpt_pad_left("Infinity", 12)
    } else {
      rpt_num(s.thickness, 4, 12)
    }
    let g_str = rpt_pad_right(glass_label(s.glass), 12)
    let sd_str = rpt_num(s.semi_diameter, 4, 10)
    let k_str = rpt_num(s.conic, 4, 8)
    sb.write_string(tag)
    sb.write_string("  ")
    sb.write_string(stype)
    sb.write_string("  ")
    sb.write_string(rad_str)
    sb.write_string("  ")
    sb.write_string(thk_str)
    sb.write_string("  ")
    sb.write_string(g_str)
    sb.write_string("  ")
    sb.write_string(sd_str)
    sb.write_string("  ")
    sb.write_string(k_str)
    sb.write_string("  ")
    sb.write_string(s.comment)
    sb.write_char('\n')
  }
  sb.write_char('\n')

  // 2. Paraxial Gaussian Summary
  sb.write_string("2. PARAXIAL GAUSSIAN OPTICS (PRIMARY WAVELENGTH ")
  sb.write_string(fmt_fixed(p.wavelength_um, 4))
  sb.write_string(" UM)\n")
  sb.write_string(
    "--------------------------------------------------------------------------------\n",
  )
  sb.write_string(
    "  Effective Focal Length (EFL) : " + rpt_num(p.efl, 6, 14) + " mm\n",
  )
  sb.write_string(
    "  Back Focal Length (BFL)      : " + rpt_num(p.bfl, 6, 14) + " mm\n",
  )
  sb.write_string(
    "  Front Focal Length (FFL)     : " + rpt_num(p.ffl, 6, 14) + " mm\n",
  )
  sb.write_string(
    "  Total Track Length           : " +
    rpt_num(p.total_track, 6, 14) +
    " mm\n",
  )
  sb.write_string(
    "  Working F-Number / Image NA  : F/" +
    fmt_fixed(p.working_f_number, 4) +
    "  (NA = " +
    fmt_fixed(p.image_na, 5) +
    ")\n",
  )
  sb.write_string(
    "  Entrance Pupil (Pos / Dia)   : z = " +
    fmt_fixed(p.enp_z, 4) +
    " mm, D = " +
    fmt_fixed(p.enp_diameter, 4) +
    " mm\n",
  )
  sb.write_string(
    "  Exit Pupil (Pos / Dia)       : z = " +
    fmt_fixed(p.exp_z, 4) +
    " mm, D = " +
    fmt_fixed(p.exp_diameter, 4) +
    " mm\n",
  )
  sb.write_string(
    "  Petzval Sum / Radius         : P = " +
    rpt_sci(p.petzval_sum) +
    " mm^-1, R_p = " +
    fmt_fixed(p.petzval_radius, 3) +
    " mm\n",
  )
  sb.write_string(
    "  Lagrange Invariant / Drift   : H = " +
    fmt_fixed(p.lagrange_invariant, 6) +
    " mm, max|dH| = " +
    rpt_sci(p.max_lagrange_drift) +
    "\n",
  )
  sb.write_string(
    "  ABCD Transfer Matrix         : [A=" +
    fmt_fixed(p.abcd_a, 6) +
    ", B=" +
    fmt_fixed(p.abcd_b, 6) +
    "; C=" +
    fmt_fixed(p.abcd_c, 6) +
    ", D=" +
    fmt_fixed(p.abcd_d, 6) +
    "]\n\n",
  )

  // 3. Seidel 3rd-Order Aberrations
  sb.write_string("3. SEIDEL 3RD-ORDER & CHROMATIC ABERRATION SUMS\n")
  sb.write_string(
    "--------------------------------------------------------------------------------\n",
  )
  sb.write_string(
    "  S1 Spherical  = " +
    rpt_sci(sei.sum_s1) +
    " mm  (W040 = " +
    fmt_fixed(sei.w040_spherical_waves, 4) +
    " waves)\n",
  )
  sb.write_string(
    "  S2 Coma       = " +
    rpt_sci(sei.sum_s2) +
    " mm  (W131 = " +
    fmt_fixed(sei.w131_coma_waves, 4) +
    " waves)\n",
  )
  sb.write_string(
    "  S3 Astigmat.  = " +
    rpt_sci(sei.sum_s3) +
    " mm  (W222 = " +
    fmt_fixed(sei.w222_astigmatism_waves, 4) +
    " waves)\n",
  )
  sb.write_string(
    "  S4 Petzval    = " +
    rpt_sci(sei.sum_s4) +
    " mm  (W220 = " +
    fmt_fixed(sei.w220_field_curvature_waves, 4) +
    " waves)\n",
  )
  sb.write_string(
    "  S5 Distortion = " +
    rpt_sci(sei.sum_s5) +
    " mm  (W311 = " +
    fmt_fixed(sei.w311_distortion_waves, 4) +
    " waves)\n",
  )
  sb.write_string(
    "  CL Axial Col. = " +
    rpt_sci(sei.sum_cl) +
    " mm  (dF_FC = " +
    fmt_fixed(sei.longitudinal_color_mm, 5) +
    " mm)\n",
  )
  sb.write_string("  CT Lat. Col.  = " + rpt_sci(sei.sum_ct) + " mm\n\n")

  // 4. Multi-Field Polychromatic Spot Diagram
  sb.write_string("4. MULTI-FIELD POLYCHROMATIC SPOT DIAGRAM\n")
  sb.write_string(
    "--------------------------------------------------------------------------------\n",
  )
  sb.write_string(
    "Field             RMS (um)    GEO (um)    Airy (um)   Dist (%)   Diff-Lim  Vignetted\n",
  )
  sb.write_string(
    "----------------  ----------  ----------  ----------  ---------  --------  ---------\n",
  )
  for f in snap.spot.fields {
    sb.write_string(rpt_pad_right(f.field_label, 16))
    sb.write_string("  ")
    sb.write_string(rpt_num(f.rms_radius_mm * 1000.0, 3, 10))
    sb.write_string("  ")
    sb.write_string(rpt_num(f.geo_radius_mm * 1000.0, 3, 10))
    sb.write_string("  ")
    sb.write_string(rpt_num(f.airy_radius_mm * 1000.0, 3, 10))
    sb.write_string("  ")
    sb.write_string(rpt_num(f.distortion_pct, 3, 9))
    sb.write_string("  ")
    sb.write_string(
      rpt_pad_right(if f.diffraction_limited { "YES" } else { "NO" }, 8),
    )
    sb.write_string("  ")
    sb.write_string(
      f.vignetted_rays.to_string() + "/" + f.traced_rays.to_string(),
    )
    sb.write_char('\n')
  }
  sb.write_string(
    "  Mean RMS = " +
    fmt_fixed(snap.spot.mean_rms_radius_mm * 1000.0, 3) +
    " um | Best Focus Shift = " +
    fmt_fixed(snap.spot.best_focus_shift_mm, 5) +
    " mm (RMS = " +
    fmt_fixed(snap.spot.best_focus_rms_mm * 1000.0, 3) +
    " um)\n\n",
  )

  // 5. Wavefront & Diffraction MTF
  let zc = wf.zernike
  sb.write_string(
    "5. ON-AXIS WAVEFRONT (15-TERM NOLL ZERNIKE) & 2D FFT DIFFRACTION MTF\n",
  )
  sb.write_string(
    "--------------------------------------------------------------------------------\n",
  )
  sb.write_string(
    "  Wavefront OPD (P-V / RMS)    : " +
    fmt_fixed(wf.opd_pv_waves, 4) +
    " / " +
    fmt_fixed(wf.opd_rms_waves, 4) +
    " waves (Strehl = " +
    fmt_fixed(wf.strehl_exact, 4) +
    ", Marechal = " +
    fmt_fixed(wf.strehl_marechal, 4) +
    ")\n",
  )
  sb.write_string(
    "  Zernike Z1..Z5 (waves)       : Z1=" +
    fmt_fixed(zc.z1_piston, 4) +
    ", Z2=" +
    fmt_fixed(zc.z2_tilt_x, 4) +
    ", Z3=" +
    fmt_fixed(zc.z3_tilt_y, 4) +
    ", Z4=" +
    fmt_fixed(zc.z4_defocus, 4) +
    ", Z5=" +
    fmt_fixed(zc.z5_astig_oblique, 4) +
    "\n",
  )
  sb.write_string(
    "  Zernike Z6..Z10 (waves)      : Z6=" +
    fmt_fixed(zc.z6_astig_vertical, 4) +
    ", Z7=" +
    fmt_fixed(zc.z7_coma_y, 4) +
    ", Z8=" +
    fmt_fixed(zc.z8_coma_x, 4) +
    ", Z9=" +
    fmt_fixed(zc.z9_trefoil_y, 4) +
    ", Z10=" +
    fmt_fixed(zc.z10_trefoil_x, 4) +
    "\n",
  )
  sb.write_string(
    "  Zernike Z11..Z15 (waves)     : Z11=" +
    fmt_fixed(zc.z11_spherical, 4) +
    ", Z12=" +
    fmt_fixed(zc.z12_sec_astig_v, 4) +
    ", Z13=" +
    fmt_fixed(zc.z13_sec_astig_o, 4) +
    ", Z14=" +
    fmt_fixed(zc.z14_quadrafoil_x, 4) +
    ", Z15=" +
    fmt_fixed(zc.z15_quadrafoil_y, 4) +
    " (fit RMS=" +
    fmt_fixed(zc.fit_residual_rms_waves, 5) +
    ")\n",
  )
  sb.write_string(
    "  Incoherent Cutoff Frequency  : " +
    fmt_fixed(mtf.cutoff_freq_lpmm, 2) +
    " lp/mm\n",
  )
  sb.write_string(
    "  MTF @ 30 lp/mm (T / S)       : " +
    fmt_fixed(mtf.mtf_at_30_lpmm_t, 4) +
    " / " +
    fmt_fixed(mtf.mtf_at_30_lpmm_s, 4) +
    "\n",
  )
  sb.write_string(
    "  MTF @ 50 lp/mm (T / S)       : " +
    fmt_fixed(mtf.mtf_at_50_lpmm_t, 4) +
    " / " +
    fmt_fixed(mtf.mtf_at_50_lpmm_s, 4) +
    "\n",
  )
  match sys.compute_encircled_energy(0, fft_size=mtf.fft_size) {
    Ok(ee) =>
      sb.write_string(
        "  Encircled Energy (EE50/80/90): " +
        fmt_fixed(ee.ee50_radius_um, 2) +
        " / " +
        fmt_fixed(ee.ee80_radius_um, 2) +
        " / " +
        fmt_fixed(ee.ee90_radius_um, 2) +
        " um (Airy=" +
        fmt_fixed(ee.airy_radius_um, 2) +
        " um)\n",
      )
    Err(e) =>
      sb.write_string(
        "  Encircled Energy (EE50/80/90): N/A (" +
        ToJson::to_json(e).stringify() +
        ")\n",
      )
  }
  match sys.trace_ray(0, 0.0, 0.0) {
    Ok(chief) => {
      let lam_p = sys.primary_wavelength_um()
      let t_unc = sys.compute_ray_transmission(chief, coating=Uncoated).total_transmittance
      let t_mgf2 = sys.compute_ray_transmission(
          chief,
          coating=SingleLayerMgF2(lam_p),
        ).total_transmittance
      let t_bbar = sys.compute_ray_transmission(
          chief,
          coating=CoatingModel::broadband_ar_3layer(lam_p),
        ).total_transmittance
      sb.write_string(
        "  On-Axis Fresnel Transmission : Uncoated=" +
        fmt_fixed(t_unc * 100.0, 2) +
        "% | MgF2=" +
        fmt_fixed(t_mgf2 * 100.0, 2) +
        "% | 3-Layer BBAR=" +
        fmt_fixed(t_bbar * 100.0, 2) +
        "%\n",
      )
    }
    Err(e) =>
      sb.write_string(
        "  On-Axis Fresnel Transmission : N/A (" +
        ToJson::to_json(e).stringify() +
        ")\n",
      )
  }
  sb.write_char('\n')

  // 6. Independent Physical Conservation Audit Certificate
  sb.write_string("6. INDEPENDENT PHYSICAL CONSERVATION AUDIT CERTIFICATE\n")
  sb.write_string(
    "--------------------------------------------------------------------------------\n",
  )
  sb.write_string(
    "  Audit Certificate            : " +
    (if aud.certified { "CERTIFIED" } else { "FAILED" }) +
    "\n",
  )
  sb.write_string(
    "  Rays Audited                 : " + aud.rays_audited.to_string() + "\n",
  )
  sb.write_string(
    "  Max 3D Vector Snell Residual : " + rpt_sci(aud.max_snell_residual) + "\n",
  )
  sb.write_string(
    "  Time-Reversal Pos / Dir Err  : " +
    rpt_sci(aud.max_reversibility_pos_mm) +
    " mm / " +
    rpt_sci(aud.max_reversibility_dir) +
    "\n",
  )
  sb.write_string(
    "  Max Lagrange Invariant Drift : " + rpt_sci(aud.max_lagrange_drift) + "\n",
  )
  sb.write_string(
    "  Paraxial-Limit EFL Rel. Err  : " +
    rpt_sci(aud.paraxial_limit_efl_rel_err) +
    "\n",
  )
  sb.write_string(
    "  2D FFT Parseval Energy Err   : " + rpt_sci(aud.parseval_rel_err) + "\n",
  )
  sb.write_string(
    "================================================================================\n",
  )
  sb.to_string()
}

///|
/// Run full optical analysis and return a formatted Zemax/CODE V-style ASCII engineering report.
pub fn LensSystem::format_report_text(
  self : LensSystem,
  spot_rings~ : Int32 = 4,
  mtf_fft_size~ : Int32 = 64,
) -> Result[String, OpticsError] {
  match self.analyze(spot_rings~, mtf_fft_size~) {
    Ok(snap) => Ok(format_prescription_report_text(self, snap))
    Err(e) => Err(e)
  }
}
