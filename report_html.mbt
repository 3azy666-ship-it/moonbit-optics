///|
/// Render a self-contained, zero-dependency offline HTML Optical Engineering Report
/// combining Executive KPI cards, Physical Conservation Audit badge, embedded 2D Layout SVG,
/// Spot Diagram SVG, Diffraction MTF SVG, Prescription Table, Seidel Surface-by-Surface Table,
/// Zernike Wavefront Table, and Manufacturing Tolerance Budget Table.
pub fn render_report_html(
  sys : LensSystem,
  tol_spec? : ToleranceSpec,
) -> Result[String, OpticsError] {
  let snap = match sys.analyze() {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let layout_svg = render_layout_svg(sys)
  let spot_svg = render_spot_svg(sys, snap.spot)
  let mtf_svg = render_mtf_svg(sys, snap.mtf_on_axis)
  let aber_svg_opt = match (sys.compute_lsa(), sys.compute_field_curves()) {
    (Ok(lsa), Ok(fc)) => Some(render_aberration_curves_svg(sys, lsa, fc))
    _ => None
  }
  let rayfan_svg_opt = match sys.compute_ray_fan(0) {
    Ok(fan) => Some(render_ray_fan_svg(sys, fan))
    Err(_) => None
  }
  let poly_mtf_opt = if sys.wavelengths.length() > 1 {
    match sys.compute_polychromatic_mtf(0, fft_size=64) {
      Ok(pm) => Some(pm)
      Err(_) => None
    }
  } else {
    None
  }
  let ee_opt = match sys.compute_encircled_energy(0, fft_size=64) {
    Ok(v) => Some(v)
    Err(_) => None
  }
  let ri_opt = match
    sys.compute_relative_illumination(
      coating=SingleLayerMgF2(sys.primary_wavelength_um()),
    ) {
    Ok(v) => Some(v)
    Err(_) => None
  }
  let bbar_tx_opt = match sys.trace_ray(0, 0.0, 0.0) {
    Ok(chief) =>
      Some(
        sys.compute_ray_transmission(
          chief,
          coating=CoatingModel::broadband_ar_3layer(sys.primary_wavelength_um()),
        ).total_transmittance,
      )
    Err(_) => None
  }
  let tol_opt = match tol_spec {
    Some(ts) =>
      match sys.run_tolerance_analysis(ts) {
        Ok(rep) => Some(rep)
        Err(_) => None
      }
    None =>
      match sys.run_tolerance_analysis(ToleranceSpec::commercial()) {
        Ok(rep) => Some(rep)
        Err(_) => None
      }
  }

  let sb = StringBuilder()
  sb.write_string(
    "<!DOCTYPE html>\n<html lang=\"en\">\n<head>\n<meta charset=\"utf-8\"/>\n",
  )
  sb.write_string("<title>MoonBit Optics Report — ")
  sb.write_string(svg_escape(sys.title))
  sb.write_string("</title>\n<style>\n")
  sb.write_string(
    "body{font-family:system-ui,-apple-system,sans-serif;background:#f1f5f9;color:#0f172a;margin:0;padding:24px;line-height:1.5}\n",
  )
  sb.write_string(
    ".wrap{max-width:1080px;margin:0 auto;display:grid;gap:20px}\n",
  )
  sb.write_string(
    ".card{background:#fff;border:1px solid #e2e8f0;border-radius:12px;padding:20px;box-shadow:0 1px 3px rgba(15,23,42,.05)}\n",
  )
  sb.write_string(
    ".kpis{display:grid;grid-template-columns:repeat(auto-fit,minmax(160px,1fr));gap:12px}\n",
  )
  sb.write_string(
    ".kpi{background:#f8fafc;border:1px solid #e2e8f0;border-radius:8px;padding:12px}\n",
  )
  sb.write_string(
    ".kpi span{display:block;font-size:11px;color:#64748b;text-transform:uppercase;letter-spacing:.05em}\n",
  )
  sb.write_string(".kpi strong{font-size:20px;color:#0f172a}\n")
  sb.write_string(
    ".badge-ok{display:inline-block;background:#dcfce7;color:#166534;font-weight:700;padding:4px 10px;border-radius:999px;font-size:12px}\n",
  )
  sb.write_string(
    ".badge-warn{display:inline-block;background:#fee2e2;color:#991b1b;font-weight:700;padding:4px 10px;border-radius:999px;font-size:12px}\n",
  )
  sb.write_string(
    "table{width:100%;border-collapse:collapse;font-size:12px;font-family:ui-monospace,Consolas,monospace}\n",
  )
  sb.write_string(
    "th,td{padding:6px 8px;border-bottom:1px solid #e2e8f0;text-align:right}\n",
  )
  sb.write_string(
    "th{background:#f8fafc;color:#334155;font-weight:700} td:first-child,th:first-child,td.txt,th.txt{text-align:left}\n",
  )
  sb.write_string("svg{max-width:100%;height:auto;display:block}\n")
  sb.write_string(
    "h1{margin:0 0 6px;font-size:22px} h2{margin:0 0 12px;font-size:16px}\n",
  )
  sb.write_string("</style>\n</head>\n<body>\n<div class=\"wrap\">\n")

  // Header & Audit Badge
  sb.write_string("<div class=\"card\">\n<h1>")
  sb.write_string(svg_escape(sys.title))
  sb.write_string("</h1>\n<p style=\"margin:0 0 12px;color:#475569\">")
  sb.write_string(svg_escape(sys.notes))
  sb.write_string("</p>\n")
  if snap.audit.certified {
    sb.write_string("<span class=\"badge-ok\">CERTIFIED: ")
    sb.write_string(svg_escape(snap.audit.notes))
    sb.write_string("</span>\n")
  } else {
    sb.write_string("<span class=\"badge-warn\">")
    sb.write_string(svg_escape(snap.audit.notes))
    sb.write_string("</span>\n")
  }
  sb.write_string("<div class=\"kpis\" style=\"margin-top:16px\">\n")
  let add_kpi = fn(label : String, value : String) {
    sb.write_string("<div class=\"kpi\"><span>")
    sb.write_string(label)
    sb.write_string("</span><strong>")
    sb.write_string(value)
    sb.write_string("</strong></div>\n")
  }
  add_kpi("Effective Focal Length", fmt_fixed(snap.paraxial.efl, 3) + " mm")
  add_kpi("Back Focal Length", fmt_fixed(snap.paraxial.bfl, 3) + " mm")
  add_kpi("Working F/#", "f/" + fmt_fixed(snap.paraxial.working_f_number, 2))
  add_kpi(
    "Mean RMS Spot",
    fmt_fixed(snap.spot.mean_rms_radius_mm * 1000.0, 2) + " um",
  )
  add_kpi("On-Axis Strehl", fmt_fixed(snap.wavefront_on_axis.strehl_exact, 4))
  add_kpi(
    "On-Axis WFE RMS",
    fmt_fixed(snap.wavefront_on_axis.opd_rms_waves, 4) + " waves",
  )
  sb.write_string("</div>\n</div>\n")

  // Embedded SVG Diagrams
  sb.write_string(
    "<div class=\"card\"><h2>2D Optical Cross-Section &amp; Ray Trace</h2>\n",
  )
  sb.write_string(layout_svg)
  sb.write_string("</div>\n")

  sb.write_string("<div class=\"card\"><h2>Polychromatic Spot Diagrams</h2>\n")
  sb.write_string(spot_svg)
  sb.write_string("</div>\n")

  sb.write_string(
    "<div class=\"card\"><h2>Diffraction MTF (2D Radix-2 FFT)</h2>\n",
  )
  sb.write_string(mtf_svg)
  match ee_opt {
    Some(ee) => {
      sb.write_string(
        "<p style=\"font-size:13px;color:#475569;margin-top:10px\">Diffraction Encircled Energy (On-Axis): Airy Radius = <b>",
      )
      sb.write_string(fmt_fixed(ee.airy_radius_um, 2))
      sb.write_string(" um</b> | EE50 = <b>")
      sb.write_string(fmt_fixed(ee.ee50_radius_um, 2))
      sb.write_string(" um</b> | EE80 = <b>")
      sb.write_string(fmt_fixed(ee.ee80_radius_um, 2))
      sb.write_string(" um</b> | EE90 = <b>")
      sb.write_string(fmt_fixed(ee.ee90_radius_um, 2))
      sb.write_string(" um</b>")
      match ri_opt {
        Some(ri) => {
          sb.write_string(" | MgF2 AR On-Axis Transmission = <b>")
          sb.write_string(fmt_fixed(ri.on_axis_transmittance * 100.0, 2))
          sb.write_string("%</b> (Min RI = ")
          sb.write_string(fmt_fixed(ri.min_relative_illumination * 100.0, 1))
          sb.write_string("%)")
        }
        None => ()
      }
      match bbar_tx_opt {
        Some(bt) => {
          sb.write_string(" | 3-Layer BBAR = <b>")
          sb.write_string(fmt_fixed(bt * 100.0, 2))
          sb.write_string("%</b>")
        }
        None => ()
      }
      match poly_mtf_opt {
        Some(pm) => {
          sb.write_string(" | Polychromatic MTF@30 lp/mm = <b>")
          sb.write_string(fmt_fixed(pm.mtf_at_30_lpmm_t, 3))
          sb.write_string("</b> (MTF@50 = ")
          sb.write_string(fmt_fixed(pm.mtf_at_50_lpmm_t, 3))
          sb.write_string(")")
        }
        None => ()
      }
      sb.write_string("</p>\n")
    }
    None => ()
  }
  sb.write_string("</div>\n")

  match rayfan_svg_opt {
    Some(svg_rf) => {
      sb.write_string(
        "<div class=\"card\"><h2>Transverse Ray Aberration Fan</h2>\n",
      )
      sb.write_string(svg_rf)
      sb.write_string("</div>\n")
    }
    None => ()
  }

  match aber_svg_opt {
    Some(svg_ab) => {
      sb.write_string(
        "<div class=\"card\"><h2>Longitudinal Spherical Aberration &amp; Astigmatic Field Curvature</h2>\n",
      )
      sb.write_string(svg_ab)
      sb.write_string("</div>\n")
    }
    None => ()
  }

  // Optical Prescription Table
  sb.write_string(
    "<div class=\"card\"><h2>Surface Prescription</h2>\n<table><thead><tr>",
  )
  sb.write_string(
    "<th>Surf</th><th class=\"txt\">Comment</th><th>Radius (mm)</th><th>Thickness (mm)</th><th class=\"txt\">Glass</th><th>Semi-Dia</th><th>Conic k</th></tr></thead><tbody>\n",
  )
  for s in sys.surfaces {
    sb.write_string("<tr><td>")
    sb.write_string(s.index.to_string())
    if s.is_stop {
      sb.write_string(" (STOP)")
    }
    sb.write_string("</td><td class=\"txt\">")
    sb.write_string(svg_escape(s.comment))
    sb.write_string("</td><td>")
    if s.curvature.abs() < 1.0e-12 {
      sb.write_string("INF")
    } else {
      sb.write_string(fmt_fixed(1.0 / s.curvature, 4))
    }
    sb.write_string("</td><td>")
    if s.index == 0 && s.thickness >= 1.0e9 {
      sb.write_string("INF")
    } else {
      sb.write_string(fmt_fixed(s.thickness, 4))
    }
    sb.write_string("</td><td class=\"txt\">")
    sb.write_string(svg_escape(glass_label(s.glass)))
    sb.write_string("</td><td>")
    sb.write_string(fmt_fixed(s.semi_diameter, 3))
    sb.write_string("</td><td>")
    sb.write_string(fmt_fixed(s.conic, 4))
    sb.write_string("</td></tr>\n")
  }
  sb.write_string("</tbody></table></div>\n")

  // Seidel Table
  sb.write_string(
    "<div class=\"card\"><h2>3rd-Order Seidel &amp; Chromatic Aberrations (mm)</h2>\n<table><thead><tr>",
  )
  sb.write_string(
    "<th>Surf</th><th>S1 (Sph)</th><th>S2 (Coma)</th><th>S3 (Astig)</th><th>S4 (Petz)</th><th>S5 (Dist)</th><th>CL (AxCol)</th><th>CT (LatCol)</th></tr></thead><tbody>\n",
  )
  for ss in snap.seidel.surfaces {
    sb.write_string("<tr><td>")
    sb.write_string(ss.surface_index.to_string())
    sb.write_string("</td><td>")
    sb.write_string(fmt_fixed(ss.s1_spherical, 5))
    sb.write_string("</td><td>")
    sb.write_string(fmt_fixed(ss.s2_coma, 5))
    sb.write_string("</td><td>")
    sb.write_string(fmt_fixed(ss.s3_astigmatism, 5))
    sb.write_string("</td><td>")
    sb.write_string(fmt_fixed(ss.s4_petzval, 5))
    sb.write_string("</td><td>")
    sb.write_string(fmt_fixed(ss.s5_distortion, 5))
    sb.write_string("</td><td>")
    sb.write_string(fmt_fixed(ss.cl_axial_color, 5))
    sb.write_string("</td><td>")
    sb.write_string(fmt_fixed(ss.ct_lateral_color, 5))
    sb.write_string("</td></tr>\n")
  }
  sb.write_string(
    "<tr style=\"font-weight:700;background:#f8fafc\"><td>SUM</td><td>",
  )
  sb.write_string(fmt_fixed(snap.seidel.sum_s1, 5))
  sb.write_string("</td><td>")
  sb.write_string(fmt_fixed(snap.seidel.sum_s2, 5))
  sb.write_string("</td><td>")
  sb.write_string(fmt_fixed(snap.seidel.sum_s3, 5))
  sb.write_string("</td><td>")
  sb.write_string(fmt_fixed(snap.seidel.sum_s4, 5))
  sb.write_string("</td><td>")
  sb.write_string(fmt_fixed(snap.seidel.sum_s5, 5))
  sb.write_string("</td><td>")
  sb.write_string(fmt_fixed(snap.seidel.sum_cl, 5))
  sb.write_string("</td><td>")
  sb.write_string(fmt_fixed(snap.seidel.sum_ct, 5))
  sb.write_string("</td></tr></tbody></table></div>\n")

  // 15-Term Noll Zernike Wavefront Decomposition Table
  let wf = snap.wavefront_on_axis
  let zc = wf.zernike
  sb.write_string(
    "<div class=\"card\"><h2>On-Axis Wavefront &amp; 15-Term Noll Zernike Decomposition</h2>\n",
  )
  sb.write_string("<p style=\"font-size:13px;color:#475569\">OPD P-V: <b>")
  sb.write_string(fmt_fixed(wf.opd_pv_waves, 4))
  sb.write_string(" waves</b> | OPD RMS: <b>")
  sb.write_string(fmt_fixed(wf.opd_rms_waves, 4))
  sb.write_string(" waves</b> | Exact Strehl: <b>")
  sb.write_string(fmt_fixed(wf.strehl_exact, 4))
  sb.write_string("</b> | Marechal Strehl: <b>")
  sb.write_string(fmt_fixed(wf.strehl_marechal, 4))
  sb.write_string("</b> | QR Fit Residual RMS: <b>")
  sb.write_string(fmt_fixed(zc.fit_residual_rms_waves, 5))
  sb.write_string(" waves</b></p>\n")
  sb.write_string(
    "<table><thead><tr><th>Noll</th><th class=\"txt\">Aberration Term</th><th>Coeff (waves)</th><th>Noll</th><th class=\"txt\">Aberration Term</th><th>Coeff (waves)</th></tr></thead><tbody>\n",
  )
  let z_pairs : Array[(String, String, Double, String, String, Double)] = [
    ("Z1", "Piston", zc.z1_piston, "Z9", "Vertical Trefoil", zc.z9_trefoil_y),
    ("Z2", "Tilt X", zc.z2_tilt_x, "Z10", "Oblique Trefoil", zc.z10_trefoil_x),
    ("Z3", "Tilt Y", zc.z3_tilt_y, "Z11", "Primary Spherical", zc.z11_spherical),
    (
      "Z4",
      "Defocus",
      zc.z4_defocus,
      "Z12",
      "Secondary Astigmatism V",
      zc.z12_sec_astig_v,
    ),
    (
      "Z5",
      "Oblique Astigmatism",
      zc.z5_astig_oblique,
      "Z13",
      "Secondary Astigmatism O",
      zc.z13_sec_astig_o,
    ),
    (
      "Z6",
      "Vertical Astigmatism",
      zc.z6_astig_vertical,
      "Z14",
      "Vertical Quadrafoil",
      zc.z14_quadrafoil_x,
    ),
    (
      "Z7",
      "Vertical Coma",
      zc.z7_coma_y,
      "Z15",
      "Oblique Quadrafoil",
      zc.z15_quadrafoil_y,
    ),
  ]
  for zp in z_pairs {
    sb.write_string("<tr><td>")
    sb.write_string(zp.0)
    sb.write_string("</td><td class=\"txt\">")
    sb.write_string(zp.1)
    sb.write_string("</td><td>")
    sb.write_string(fmt_fixed(zp.2, 5))
    sb.write_string("</td><td>")
    sb.write_string(zp.3)
    sb.write_string("</td><td class=\"txt\">")
    sb.write_string(zp.4)
    sb.write_string("</td><td>")
    sb.write_string(fmt_fixed(zp.5, 5))
    sb.write_string("</td></tr>\n")
  }
  sb.write_string("<tr><td>Z8</td><td class=\"txt\">Horizontal Coma</td><td>")
  sb.write_string(fmt_fixed(zc.z8_coma_x, 5))
  sb.write_string("</td><td></td><td class=\"txt\"></td><td></td></tr>\n")
  sb.write_string("</tbody></table></div>\n")

  // Conservation Audit Certificate Table
  sb.write_string(
    "<div class=\"card\"><h2>Independent Physical Conservation Audit Certificate</h2>\n<table><tbody>\n",
  )
  sb.write_string(
    "<tr><td class=\"txt\">Max 3D Vector Snell / Reflection Residual</td><td>",
  )
  sb.write_string(snap.audit.max_snell_residual.to_string())
  sb.write_string("</td></tr>\n")
  sb.write_string(
    "<tr><td class=\"txt\">Time-Reversal Reciprocity Position Error (mm)</td><td>",
  )
  sb.write_string(snap.audit.max_reversibility_pos_mm.to_string())
  sb.write_string("</td></tr>\n")
  sb.write_string(
    "<tr><td class=\"txt\">Time-Reversal Reciprocity Direction Error</td><td>",
  )
  sb.write_string(snap.audit.max_reversibility_dir.to_string())
  sb.write_string("</td></tr>\n")
  sb.write_string(
    "<tr><td class=\"txt\">Paraxial Lagrange Invariant Max Drift</td><td>",
  )
  sb.write_string(snap.audit.max_lagrange_drift.to_string())
  sb.write_string("</td></tr>\n")
  sb.write_string(
    "<tr><td class=\"txt\">Small-Aperture Finite vs Paraxial EFL Rel. Err</td><td>",
  )
  sb.write_string(snap.audit.paraxial_limit_efl_rel_err.to_string())
  sb.write_string("</td></tr>\n")
  sb.write_string(
    "<tr><td class=\"txt\">2D FFT Parseval Energy Conservation Rel. Err</td><td>",
  )
  sb.write_string(snap.audit.parseval_rel_err.to_string())
  sb.write_string("</td></tr>\n")
  sb.write_string("</tbody></table></div>\n")

  // Optional Tolerance Budget Table (Top 8 Sensitivities)
  match tol_opt {
    Some(tol) => {
      sb.write_string(
        "<div class=\"card\"><h2>Manufacturing Tolerance Budget (Top Sensitivities)</h2>\n",
      )
      sb.write_string(
        "<p style=\"font-size:13px;color:#475569\">Nominal RMS: <b>",
      )
      sb.write_string(fmt_fixed(tol.nominal_mean_rms_mm * 1000.0, 2))
      sb.write_string(" um</b> | RSS As-Built RMS: <b>")
      sb.write_string(fmt_fixed(tol.as_built_rss_rms_mm * 1000.0, 2))
      sb.write_string(" um</b> | Worst-Case RMS: <b>")
      sb.write_string(fmt_fixed(tol.worst_case_rms_mm * 1000.0, 2))
      sb.write_string(" um</b></p>\n")
      sb.write_string(
        "<table><thead><tr><th>Surf</th><th class=\"txt\">Parameter</th><th>Delta</th><th>+RMS (um)</th><th>-RMS (um)</th><th>Worst (um)</th><th>EFL Shift (mm)</th></tr></thead><tbody>\n",
      )
      let show_n = if tol.sensitivities.length() < 8 {
        tol.sensitivities.length()
      } else {
        8
      }
      for i in 0..<show_n {
        let s = tol.sensitivities[i]
        sb.write_string("<tr><td>")
        sb.write_string(s.surface_index.to_string())
        sb.write_string("</td><td class=\"txt\">")
        sb.write_string(svg_escape(s.parameter))
        sb.write_string("</td><td>")
        sb.write_string(fmt_fixed(s.delta_value, 4))
        sb.write_string("</td><td>")
        sb.write_string(fmt_fixed(s.rms_change_plus_mm * 1000.0, 2))
        sb.write_string("</td><td>")
        sb.write_string(fmt_fixed(s.rms_change_minus_mm * 1000.0, 2))
        sb.write_string("</td><td>")
        sb.write_string(fmt_fixed(s.max_rms_degradation_mm * 1000.0, 2))
        sb.write_string("</td><td>")
        sb.write_string(fmt_fixed(s.efl_change_mm, 4))
        sb.write_string("</td></tr>\n")
      }
      sb.write_string("</tbody></table></div>\n")
    }
    None => ()
  }

  sb.write_string("</div>\n</body>\n</html>\n")
  Ok(sb.to_string())
}
