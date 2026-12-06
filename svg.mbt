///|
fn svg_escape(s : String) -> String {
  let sb = StringBuilder()
  for c in s {
    match c {
      '&' => sb.write_string("&amp;")
      '<' => sb.write_string("&lt;")
      '>' => sb.write_string("&gt;")
      '"' => sb.write_string("&quot;")
      _ => sb.write_char(c)
    }
  }
  sb.to_string()
}

///|
/// Format a Double rounded cleanly to `decimals` places for compact SVG/HTML output.
pub fn fmt_fixed(val : Double, decimals : Int32) -> String {
  if !val.is_finite() {
    return "NaN"
  }
  let mut factor = 1.0
  for _ in 0..<decimals {
    factor *= 10.0
  }
  let neg = val < 0.0
  let abs_v = val.abs()
  let scaled = (abs_v * factor + 0.5).floor()
  if decimals <= 0 {
    let i_part = scaled.to_int64()
    if neg && i_part > 0L {
      "-" + i_part.to_string()
    } else {
      i_part.to_string()
    }
  } else {
    let factor_i = factor.to_int64()
    let total = scaled.to_int64()
    let int_part = total / factor_i
    let frac_part = total % factor_i
    let frac_str = frac_part.to_string()
    let sb = StringBuilder()
    if neg && total > 0L {
      sb.write_char('-')
    }
    sb.write_string(int_part.to_string())
    sb.write_char('.')
    let pad = decimals - frac_str.length()
    for _ in 0..<pad {
      sb.write_char('0')
    }
    sb.write_string(frac_str)
    sb.to_string()
  }
}

///|
fn field_ray_color(field_idx : Int32) -> String {
  match field_idx % 4 {
    0 => "#2563eb" // Cobalt Blue (On-axis)
    1 => "#16a34a" // Emerald Green (Mid field)
    2 => "#dc2626" // Crimson Red (Full field)
    _ => "#9333ea" // Royal Violet (Extra field)
  }
}

///|
fn wavelength_dot_color(w_idx : Int32) -> String {
  match w_idx % 4 {
    0 => "#2563eb" // F-line blue
    1 => "#16a34a" // d-line green
    2 => "#dc2626" // C-line red
    _ => "#d97706" // amber
  }
}

///|
/// Render a true-scale 2D optical cross-section SVG diagram showing glass elements
/// (sampled along actual conic/aspheric sag profiles), mirrors, aperture stop bars,
/// optical axis, and traced multi-field ray fans.
pub fn render_layout_svg(
  sys : LensSystem,
  width~ : Int32 = 860,
  height~ : Int32 = 380,
) -> String {
  let w_f = width.to_double()
  let h_f = height.to_double()
  let zs = sys.surface_vertex_z()
  let n_surf = sys.surfaces.length()
  let last_opt = n_surf - 2
  let ctx_opt = match sys.prepare_trace_context() {
    Ok(c) => Some(c)
    Err(_) => None
  }
  let fallback_sd = match ctx_opt {
    Some(c) => {
      let r = 0.55 * c.paraxial().enp_diameter
      if r > 1.0 {
        r
      } else {
        5.0
      }
    }
    None => 5.0
  }
  let draw_sd = Array::make(n_surf, fallback_sd)
  for i in 0..<n_surf {
    let sd = sys.surfaces[i].semi_diameter
    draw_sd[i] = if sd > 0.0 { sd } else { fallback_sd }
  }

  // Compute physical bounding box across all surfaces and traced rays
  let mut z_min = zs[1]
  let mut z_max = zs[n_surf - 1]
  let mut y_max = 1.0
  for i in 1..<n_surf {
    let s = sys.surfaces[i]
    let sd_i = draw_sd[i]
    let z0 = zs[i]
    if z0 < z_min {
      z_min = z0
    }
    if z0 > z_max {
      z_max = z0
    }
    if sd_i > y_max {
      y_max = sd_i
    }
    match surface_sag(s, sd_i) {
      Ok(sag) => {
        let ze = z0 + sag
        if ze < z_min {
          z_min = ze
        }
        if ze > z_max {
          z_max = ze
        }
      }
      Err(_) => ()
    }
  }
  let z_span = if (z_max - z_min).abs() < 1.0 { 10.0 } else { z_max - z_min }
  let z_lead = z_span * 0.14
  let z_lo = z_min - z_lead
  let z_hi = z_max + z_span * 0.08
  let z_range = z_hi - z_lo
  let y_range = y_max * 2.4

  let pad_x = 44.0
  let pad_top = 48.0
  let pad_bot = 36.0
  let plot_w = w_f - 2.0 * pad_x
  let plot_h = h_f - pad_top - pad_bot
  let scale_x = plot_w / z_range
  let scale_y = plot_h / y_range
  let scale = if scale_x < scale_y { scale_x } else { scale_y }
  let cx_offset = pad_x + (plot_w - z_range * scale) * 0.5
  let cy_mid = pad_top + plot_h * 0.5

  let map_z = fn(z : Double) -> Double { cx_offset + (z - z_lo) * scale }
  let map_y = fn(y : Double) -> Double { cy_mid - y * scale }

  let sb = StringBuilder()
  sb.write_string("<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 ")
  sb.write_string(width.to_string())
  sb.write_char(' ')
  sb.write_string(height.to_string())
  sb.write_string("\" width=\"")
  sb.write_string(width.to_string())
  sb.write_string("\" height=\"")
  sb.write_string(height.to_string())
  sb.write_string("\">\n")

  // Background + subtle engineering grid frame
  sb.write_string(
    "  <rect width=\"100%\" height=\"100%\" fill=\"#f8fafc\" rx=\"10\"/>\n",
  )
  sb.write_string(
    "  <text x=\"22\" y=\"27\" font-family=\"system-ui,sans-serif\" font-size=\"14\" font-weight=\"700\" fill=\"#0f172a\">",
  )
  sb.write_string(svg_escape(sys.title))
  sb.write_string("</text>\n")

  // Optical axis dashed line
  sb.write_string("  <line x1=\"")
  sb.write_string(fmt_fixed(map_z(z_lo), 1))
  sb.write_string("\" y1=\"")
  sb.write_string(fmt_fixed(cy_mid, 1))
  sb.write_string("\" x2=\"")
  sb.write_string(fmt_fixed(map_z(z_hi), 1))
  sb.write_string("\" y2=\"")
  sb.write_string(fmt_fixed(cy_mid, 1))
  sb.write_string(
    "\" stroke=\"#94a3b8\" stroke-width=\"1\" stroke-dasharray=\"6,4\"/>\n",
  )

  // Draw glass lens polygons (pair surface i with surface i+1 when surface i is a refractive glass)
  let samples : Int32 = 24
  for i in 1..<=last_opt {
    let s = sys.surfaces[i]
    let is_glass = match s.glass {
      Air | Mirror => false
      _ => true
    }
    if is_glass && i < last_opt {
      let s_next = sys.surfaces[i + 1]
      let sd_i = draw_sd[i]
      let sd_next = draw_sd[i + 1]
      let r_edge = if sd_i > sd_next { sd_i } else { sd_next }
      sb.write_string("  <polygon points=\"")
      // Front surface from -r_edge to +r_edge
      for k in 0..<=samples {
        let y = -r_edge + 2.0 * r_edge * k.to_double() / samples.to_double()
        let r_clamp = if y.abs() < sd_i { y.abs() } else { sd_i }
        let sag = match surface_sag(s, r_clamp) {
          Ok(v) => v
          Err(_) => 0.0
        }
        sb.write_string(fmt_fixed(map_z(zs[i] + sag), 2))
        sb.write_char(',')
        sb.write_string(fmt_fixed(map_y(y), 2))
        sb.write_char(' ')
      }
      // Rear surface from +r_edge down to -r_edge
      let mut k = samples
      while k >= 0 {
        let y = -r_edge + 2.0 * r_edge * k.to_double() / samples.to_double()
        let r_clamp = if y.abs() < sd_next { y.abs() } else { sd_next }
        let sag = match surface_sag(s_next, r_clamp) {
          Ok(v) => v
          Err(_) => 0.0
        }
        sb.write_string(fmt_fixed(map_z(zs[i + 1] + sag), 2))
        sb.write_char(',')
        sb.write_string(fmt_fixed(map_y(y), 2))
        sb.write_char(' ')
        k -= 1
      }
      sb.write_string(
        "\" fill=\"#bae6fd\" fill-opacity=\"0.42\" stroke=\"#0284c7\" stroke-width=\"1.6\"/>\n",
      )
    } else if s.glass == Mirror {
      let sd_i = draw_sd[i]
      // Draw reflective mirror curve with thick dark metallic backing
      sb.write_string("  <polyline points=\"")
      for k in 0..<=samples {
        let y = -sd_i + 2.0 * sd_i * k.to_double() / samples.to_double()
        let sag = match surface_sag(s, y.abs()) {
          Ok(v) => v
          Err(_) => 0.0
        }
        sb.write_string(fmt_fixed(map_z(zs[i] + sag), 2))
        sb.write_char(',')
        sb.write_string(fmt_fixed(map_y(y), 2))
        sb.write_char(' ')
      }
      sb.write_string(
        "\" fill=\"none\" stroke=\"#0f172a\" stroke-width=\"3.2\" stroke-linecap=\"round\"/>\n",
      )
    }

    // Aperture stop tick bars
    if s.is_stop {
      let sd_i = draw_sd[i]
      let sag_edge = match surface_sag(s, sd_i) {
        Ok(v) => v
        Err(_) => 0.0
      }
      let sx = map_z(zs[i] + sag_edge)
      let y_top = map_y(sd_i)
      let y_bot = map_y(-sd_i)
      let tick = 14.0
      sb.write_string("  <line x1=\"")
      sb.write_string(fmt_fixed(sx, 2))
      sb.write_string("\" y1=\"")
      sb.write_string(fmt_fixed(y_top - tick, 2))
      sb.write_string("\" x2=\"")
      sb.write_string(fmt_fixed(sx, 2))
      sb.write_string("\" y2=\"")
      sb.write_string(fmt_fixed(y_top, 2))
      sb.write_string("\" stroke=\"#dc2626\" stroke-width=\"2.6\"/>\n")
      sb.write_string("  <line x1=\"")
      sb.write_string(fmt_fixed(sx, 2))
      sb.write_string("\" y1=\"")
      sb.write_string(fmt_fixed(y_bot, 2))
      sb.write_string("\" x2=\"")
      sb.write_string(fmt_fixed(sx, 2))
      sb.write_string("\" y2=\"")
      sb.write_string(fmt_fixed(y_bot + tick, 2))
      sb.write_string("\" stroke=\"#dc2626\" stroke-width=\"2.6\"/>\n")
    }
  }

  // Image plane line
  let img_surf = sys.surfaces[n_surf - 1]
  let img_r = if img_surf.semi_diameter > 0.0 {
    img_surf.semi_diameter
  } else {
    y_max * 0.6
  }
  let ix = map_z(zs[n_surf - 1])
  sb.write_string("  <line x1=\"")
  sb.write_string(fmt_fixed(ix, 2))
  sb.write_string("\" y1=\"")
  sb.write_string(fmt_fixed(map_y(img_r), 2))
  sb.write_string("\" x2=\"")
  sb.write_string(fmt_fixed(ix, 2))
  sb.write_string("\" y2=\"")
  sb.write_string(fmt_fixed(map_y(-img_r), 2))
  sb.write_string("\" stroke=\"#334155\" stroke-width=\"2.2\"/>\n")

  // Trace and draw 5-ray meridional fans for each field at primary wavelength
  let py_fan : Array[Double] = [-0.95, -0.48, 0.0, 0.48, 0.95]
  let deg2rad = @math.PI / 180.0
  for f_idx in 0..<sys.fields.length() {
    let color = field_ray_color(f_idx)
    let f = sys.fields[f_idx]
    for py in py_fan {
      let tr_res = match ctx_opt {
        Some(c) => c.trace_ray(f_idx, 0.0, py)
        None => sys.trace_ray(f_idx, 0.0, py)
      }
      match tr_res {
        Ok(tr) =>
          if tr.failed_surface == -1 && !tr.tir && !tr.hits.is_empty() {
            sb.write_string("  <polyline points=\"")
            // Incoming lead segment from z_lo to surface 1 hit
            let h0 = tr.hits[0].global_pos
            match f {
              AngleDeg(_, hy_deg) => {
                let slope = @math.tan(hy_deg * deg2rad)
                let y_start = h0.y - (h0.z - z_lo) * slope
                sb.write_string(fmt_fixed(map_z(z_lo), 2))
                sb.write_char(',')
                sb.write_string(fmt_fixed(map_y(y_start), 2))
                sb.write_char(' ')
              }
              ObjectHeightMm(_, oy) => {
                sb.write_string(fmt_fixed(map_z(z_lo), 2))
                sb.write_char(',')
                sb.write_string(fmt_fixed(map_y(oy), 2))
                sb.write_char(' ')
              }
            }
            for h in tr.hits {
              sb.write_string(fmt_fixed(map_z(h.global_pos.z), 2))
              sb.write_char(',')
              sb.write_string(fmt_fixed(map_y(h.global_pos.y), 2))
              sb.write_char(' ')
            }
            sb.write_string("\" fill=\"none\" stroke=\"")
            sb.write_string(color)
            sb.write_string(
              "\" stroke-width=\"1.2\" stroke-opacity=\"0.85\"/>\n",
            )
          }
        Err(_) => ()
      }
    }
  }

  // Legend in bottom footer
  let mut lx = 22.0
  let ly = h_f - 12.0
  for f_idx in 0..<sys.fields.length() {
    let col = field_ray_color(f_idx)
    sb.write_string("  <rect x=\"")
    sb.write_string(fmt_fixed(lx, 1))
    sb.write_string("\" y=\"")
    sb.write_string(fmt_fixed(ly - 9.0, 1))
    sb.write_string("\" width=\"12\" height=\"4\" fill=\"")
    sb.write_string(col)
    sb.write_string("\"/>\n")
    sb.write_string("  <text x=\"")
    sb.write_string(fmt_fixed(lx + 16.0, 1))
    sb.write_string("\" y=\"")
    sb.write_string(fmt_fixed(ly - 3.0, 1))
    sb.write_string(
      "\" font-family=\"system-ui,sans-serif\" font-size=\"11\" fill=\"#334155\">Field ",
    )
    sb.write_string((f_idx + 1).to_string())
    sb.write_string(": ")
    sb.write_string(svg_escape(field_display_label(sys.fields[f_idx])))
    sb.write_string("</text>\n")
    lx += 135.0
  }

  sb.write_string("</svg>\n")
  sb.to_string()
}

///|
/// Render a multi-field polychromatic Spot Diagram SVG with exact Airy disk overlay.
pub fn render_spot_svg(
  sys : LensSystem,
  spot : SpotReport,
  panel_size~ : Int32 = 220,
) -> String {
  let n_fields = spot.fields.length()
  let cols = if n_fields <= 0 { 1 } else { n_fields }
  let pad = 16
  let header_h = 36
  let footer_h = 46
  let width = cols * panel_size + (cols + 1) * pad
  let height = header_h + panel_size + footer_h

  let sb = StringBuilder()
  sb.write_string("<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 ")
  sb.write_string(width.to_string())
  sb.write_char(' ')
  sb.write_string(height.to_string())
  sb.write_string("\" width=\"")
  sb.write_string(width.to_string())
  sb.write_string("\" height=\"")
  sb.write_string(height.to_string())
  sb.write_string("\">\n")
  sb.write_string(
    "  <rect width=\"100%\" height=\"100%\" fill=\"#f8fafc\" rx=\"10\"/>\n",
  )
  sb.write_string(
    "  <text x=\"16\" y=\"24\" font-family=\"system-ui,sans-serif\" font-size=\"13\" font-weight=\"700\" fill=\"#0f172a\">Spot Diagrams — ",
  )
  sb.write_string(svg_escape(sys.title))
  sb.write_string("</text>\n")

  // Shared box half-width across panels for fair visual comparison
  let mut half_box = 0.005
  for f in spot.fields {
    let lim = if f.geo_radius_mm > f.airy_radius_mm * 1.5 {
      f.geo_radius_mm * 1.25
    } else {
      f.airy_radius_mm * 2.0
    }
    if lim > half_box {
      half_box = lim
    }
  }

  let ps_f = panel_size.to_double()
  for idx in 0..<n_fields {
    let f = spot.fields[idx]
    let x0 = (pad + idx * (panel_size + pad)).to_double()
    let y0 = header_h.to_double()
    let cx = x0 + ps_f * 0.5
    let cy = y0 + ps_f * 0.5
    let scale = ps_f * 0.44 / half_box

    sb.write_string("  <rect x=\"")
    sb.write_string(fmt_fixed(x0, 1))
    sb.write_string("\" y=\"")
    sb.write_string(fmt_fixed(y0, 1))
    sb.write_string("\" width=\"")
    sb.write_string(panel_size.to_string())
    sb.write_string("\" height=\"")
    sb.write_string(panel_size.to_string())
    sb.write_string(
      "\" fill=\"#ffffff\" stroke=\"#cbd5e1\" stroke-width=\"1\" rx=\"6\"/>\n",
    )
    // Crosshair
    sb.write_string("  <line x1=\"")
    sb.write_string(fmt_fixed(x0 + 8.0, 1))
    sb.write_string("\" y1=\"")
    sb.write_string(fmt_fixed(cy, 1))
    sb.write_string("\" x2=\"")
    sb.write_string(fmt_fixed(x0 + ps_f - 8.0, 1))
    sb.write_string("\" y2=\"")
    sb.write_string(fmt_fixed(cy, 1))
    sb.write_string("\" stroke=\"#e2e8f0\" stroke-width=\"1\"/>\n")
    sb.write_string("  <line x1=\"")
    sb.write_string(fmt_fixed(cx, 1))
    sb.write_string("\" y1=\"")
    sb.write_string(fmt_fixed(y0 + 8.0, 1))
    sb.write_string("\" x2=\"")
    sb.write_string(fmt_fixed(cx, 1))
    sb.write_string("\" y2=\"")
    sb.write_string(fmt_fixed(y0 + ps_f - 8.0, 1))
    sb.write_string("\" stroke=\"#e2e8f0\" stroke-width=\"1\"/>\n")

    // Ray dots centered at field centroid
    for pt in f.points {
      let px = cx + (pt.x_mm - f.centroid_x_mm) * scale
      let py = cy - (pt.y_mm - f.centroid_y_mm) * scale
      sb.write_string("  <circle cx=\"")
      sb.write_string(fmt_fixed(px, 2))
      sb.write_string("\" cy=\"")
      sb.write_string(fmt_fixed(py, 2))
      sb.write_string("\" r=\"1.6\" fill=\"")
      sb.write_string(wavelength_dot_color(pt.wavelength_idx))
      sb.write_string("\" fill-opacity=\"0.75\"/>\n")
    }

    // Airy disk reference circle
    let airy_px = f.airy_radius_mm * scale
    if airy_px > 0.5 && airy_px < ps_f * 0.48 {
      sb.write_string("  <circle cx=\"")
      sb.write_string(fmt_fixed(cx, 2))
      sb.write_string("\" cy=\"")
      sb.write_string(fmt_fixed(cy, 2))
      sb.write_string("\" r=\"")
      sb.write_string(fmt_fixed(airy_px, 2))
      sb.write_string(
        "\" fill=\"none\" stroke=\"#0f172a\" stroke-width=\"1.2\" stroke-dasharray=\"3,2\"/>\n",
      )
    }

    // Labels under panel
    sb.write_string("  <text x=\"")
    sb.write_string(fmt_fixed(cx, 1))
    sb.write_string("\" y=\"")
    sb.write_string(fmt_fixed(y0 + ps_f + 16.0, 1))
    sb.write_string(
      "\" text-anchor=\"middle\" font-family=\"system-ui,sans-serif\" font-size=\"11\" font-weight=\"600\" fill=\"#0f172a\">",
    )
    sb.write_string(svg_escape(f.field_label))
    sb.write_string("</text>\n")
    sb.write_string("  <text x=\"")
    sb.write_string(fmt_fixed(cx, 1))
    sb.write_string("\" y=\"")
    sb.write_string(fmt_fixed(y0 + ps_f + 32.0, 1))
    sb.write_string(
      "\" text-anchor=\"middle\" font-family=\"monospace\" font-size=\"10\" fill=\"#475569\">RMS ",
    )
    sb.write_string(fmt_fixed(f.rms_radius_mm * 1000.0, 2))
    sb.write_string(" um | Airy ")
    sb.write_string(fmt_fixed(f.airy_radius_mm * 1000.0, 2))
    sb.write_string(" um</text>\n")
  }

  sb.write_string("</svg>\n")
  sb.to_string()
}

///|
/// Render a Diffraction MTF SVG chart comparing Tangential (solid), Sagittal (dashed),
/// and analytical Diffraction-Limited MTF (black dotted) vs spatial frequency (lp/mm).
pub fn render_mtf_svg(
  sys : LensSystem,
  mtf : MtfResult,
  max_freq_lpmm? : Double,
  width~ : Int32 = 640,
  height~ : Int32 = 300,
) -> String {
  let w_f = width.to_double()
  let h_f = height.to_double()
  let pad_l = 56.0
  let pad_r = 24.0
  let pad_t = 40.0
  let pad_b = 44.0
  let pw = w_f - pad_l - pad_r
  let ph = h_f - pad_t - pad_b

  let f_max = match max_freq_lpmm {
    Some(v) => v
    None =>
      if mtf.cutoff_freq_lpmm > 120.0 {
        120.0
      } else {
        mtf.cutoff_freq_lpmm
      }
  }
  let fx = fn(f : Double) -> Double { pad_l + f / f_max * pw }
  let fy = fn(m : Double) -> Double { pad_t + (1.0 - m) * ph }

  let sb = StringBuilder()
  sb.write_string("<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 ")
  sb.write_string(width.to_string())
  sb.write_char(' ')
  sb.write_string(height.to_string())
  sb.write_string("\" width=\"")
  sb.write_string(width.to_string())
  sb.write_string("\" height=\"")
  sb.write_string(height.to_string())
  sb.write_string("\">\n")
  sb.write_string(
    "  <rect width=\"100%\" height=\"100%\" fill=\"#f8fafc\" rx=\"10\"/>\n",
  )
  sb.write_string(
    "  <text x=\"18\" y=\"24\" font-family=\"system-ui,sans-serif\" font-size=\"13\" font-weight=\"700\" fill=\"#0f172a\">Diffraction MTF (Field ",
  )
  sb.write_string((mtf.field_idx + 1).to_string())
  sb.write_string(") — ")
  sb.write_string(svg_escape(sys.title))
  sb.write_string("</text>\n")

  sb.write_string("  <rect x=\"")
  sb.write_string(fmt_fixed(pad_l, 1))
  sb.write_string("\" y=\"")
  sb.write_string(fmt_fixed(pad_t, 1))
  sb.write_string("\" width=\"")
  sb.write_string(fmt_fixed(pw, 1))
  sb.write_string("\" height=\"")
  sb.write_string(fmt_fixed(ph, 1))
  sb.write_string(
    "\" fill=\"#ffffff\" stroke=\"#cbd5e1\" stroke-width=\"1\"/>\n",
  )

  // Horizontal grid lines (0.0 to 1.0 in steps of 0.2)
  for k in 0..<=5 {
    let mv = k.to_double() * 0.2
    let y = fy(mv)
    sb.write_string("  <line x1=\"")
    sb.write_string(fmt_fixed(pad_l, 1))
    sb.write_string("\" y1=\"")
    sb.write_string(fmt_fixed(y, 1))
    sb.write_string("\" x2=\"")
    sb.write_string(fmt_fixed(pad_l + pw, 1))
    sb.write_string("\" y2=\"")
    sb.write_string(fmt_fixed(y, 1))
    sb.write_string("\" stroke=\"#e2e8f0\" stroke-width=\"1\"/>\n")
    sb.write_string("  <text x=\"")
    sb.write_string(fmt_fixed(pad_l - 8.0, 1))
    sb.write_string("\" y=\"")
    sb.write_string(fmt_fixed(y + 4.0, 1))
    sb.write_string(
      "\" text-anchor=\"end\" font-family=\"monospace\" font-size=\"10\" fill=\"#475569\">",
    )
    sb.write_string(fmt_fixed(mv, 1))
    sb.write_string("</text>\n")
  }

  // Vertical grid lines (0 to f_max)
  for k in 0..<=4 {
    let fv = f_max * k.to_double() * 0.25
    let x = fx(fv)
    sb.write_string("  <line x1=\"")
    sb.write_string(fmt_fixed(x, 1))
    sb.write_string("\" y1=\"")
    sb.write_string(fmt_fixed(pad_t, 1))
    sb.write_string("\" x2=\"")
    sb.write_string(fmt_fixed(x, 1))
    sb.write_string("\" y2=\"")
    sb.write_string(fmt_fixed(pad_t + ph, 1))
    sb.write_string("\" stroke=\"#e2e8f0\" stroke-width=\"1\"/>\n")
    sb.write_string("  <text x=\"")
    sb.write_string(fmt_fixed(x, 1))
    sb.write_string("\" y=\"")
    sb.write_string(fmt_fixed(pad_t + ph + 16.0, 1))
    sb.write_string(
      "\" text-anchor=\"middle\" font-family=\"monospace\" font-size=\"10\" fill=\"#475569\">",
    )
    sb.write_string(fmt_fixed(fv, 0))
    sb.write_string("</text>\n")
  }

  // Diffraction limit curve (dotted black)
  sb.write_string("  <polyline points=\"")
  for pt in mtf.curve {
    if pt.freq_lpmm <= f_max * 1.02 {
      let fc = if pt.freq_lpmm > f_max { f_max } else { pt.freq_lpmm }
      sb.write_string(fmt_fixed(fx(fc), 2))
      sb.write_char(',')
      sb.write_string(fmt_fixed(fy(pt.mtf_diffraction_limit), 2))
      sb.write_char(' ')
    }
  }
  sb.write_string(
    "\" fill=\"none\" stroke=\"#0f172a\" stroke-width=\"1.6\" stroke-dasharray=\"3,3\"/>\n",
  )

  // Tangential MTF (solid blue)
  sb.write_string("  <polyline points=\"")
  for pt in mtf.curve {
    if pt.freq_lpmm <= f_max * 1.02 {
      let fc = if pt.freq_lpmm > f_max { f_max } else { pt.freq_lpmm }
      sb.write_string(fmt_fixed(fx(fc), 2))
      sb.write_char(',')
      sb.write_string(fmt_fixed(fy(pt.mtf_tangential), 2))
      sb.write_char(' ')
    }
  }
  sb.write_string(
    "\" fill=\"none\" stroke=\"#2563eb\" stroke-width=\"2.2\"/>\n",
  )

  // Sagittal MTF (dashed emerald)
  sb.write_string("  <polyline points=\"")
  for pt in mtf.curve {
    if pt.freq_lpmm <= f_max * 1.02 {
      let fc = if pt.freq_lpmm > f_max { f_max } else { pt.freq_lpmm }
      sb.write_string(fmt_fixed(fx(fc), 2))
      sb.write_char(',')
      sb.write_string(fmt_fixed(fy(pt.mtf_sagittal), 2))
      sb.write_char(' ')
    }
  }
  sb.write_string(
    "\" fill=\"none\" stroke=\"#16a34a\" stroke-width=\"2.0\" stroke-dasharray=\"6,3\"/>\n",
  )

  // Axis title & legend
  sb.write_string("  <text x=\"")
  sb.write_string(fmt_fixed(pad_l + pw * 0.5, 1))
  sb.write_string("\" y=\"")
  sb.write_string(fmt_fixed(h_f - 8.0, 1))
  sb.write_string(
    "\" text-anchor=\"middle\" font-family=\"system-ui,sans-serif\" font-size=\"11\" fill=\"#334155\">Spatial Frequency (cycles/mm) — Solid: Tangential | Dashed: Sagittal | Dotted: Diffraction Limit</text>\n",
  )

  sb.write_string("</svg>\n")
  sb.to_string()
}

///|
/// Render a dual-panel SVG combining Longitudinal Spherical & Chromatic Aberration (LSA)
/// on the left and Tangential/Sagittal Astigmatic Field Curvature on the right.
pub fn render_aberration_curves_svg(
  sys : LensSystem,
  lsa : LsaReport,
  fc : FieldCurvatureReport,
  width~ : Int32 = 860,
  height~ : Int32 = 300,
) -> String {
  let w_f = width.to_double()
  let h_f = height.to_double()
  let half_w = w_f * 0.5
  let pad_t = 44.0
  let pad_b = 42.0
  let pad_l = 52.0
  let pad_r = 24.0
  let pw = half_w - pad_l - pad_r
  let ph = h_f - pad_t - pad_b

  let sb = StringBuilder()
  sb.write_string("<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 ")
  sb.write_string(width.to_string())
  sb.write_char(' ')
  sb.write_string(height.to_string())
  sb.write_string("\" width=\"")
  sb.write_string(width.to_string())
  sb.write_string("\" height=\"")
  sb.write_string(height.to_string())
  sb.write_string("\">\n")
  sb.write_string(
    "  <rect width=\"100%\" height=\"100%\" fill=\"#f8fafc\" rx=\"10\"/>\n",
  )
  sb.write_string(
    "  <text x=\"18\" y=\"25\" font-family=\"system-ui,sans-serif\" font-size=\"13\" font-weight=\"700\" fill=\"#0f172a\">Longitudinal Aberration (LSA) &amp; Astigmatic Field Curvature — ",
  )
  sb.write_string(svg_escape(sys.title))
  sb.write_string("</text>\n")

  // Panel 1: LSA (x = focus shift mm, y = normalized pupil 0..1)
  let lsa_span = if lsa.max_abs_lsa_mm > 0.01 {
    lsa.max_abs_lsa_mm * 1.2
  } else {
    0.05
  }
  let p1_x = fn(dz : Double) -> Double {
    pad_l + (dz + lsa_span) / (2.0 * lsa_span) * pw
  }
  let p1_y = fn(rho : Double) -> Double { pad_t + (1.0 - rho) * ph }

  sb.write_string("  <rect x=\"")
  sb.write_string(fmt_fixed(pad_l, 1))
  sb.write_string("\" y=\"")
  sb.write_string(fmt_fixed(pad_t, 1))
  sb.write_string("\" width=\"")
  sb.write_string(fmt_fixed(pw, 1))
  sb.write_string("\" height=\"")
  sb.write_string(fmt_fixed(ph, 1))
  sb.write_string(
    "\" fill=\"#ffffff\" stroke=\"#cbd5e1\" stroke-width=\"1\"/>\n",
  )
  // Zero focus axis
  sb.write_string("  <line x1=\"")
  sb.write_string(fmt_fixed(p1_x(0.0), 1))
  sb.write_string("\" y1=\"")
  sb.write_string(fmt_fixed(pad_t, 1))
  sb.write_string("\" x2=\"")
  sb.write_string(fmt_fixed(p1_x(0.0), 1))
  sb.write_string("\" y2=\"")
  sb.write_string(fmt_fixed(pad_t + ph, 1))
  sb.write_string(
    "\" stroke=\"#94a3b8\" stroke-width=\"1\" stroke-dasharray=\"4,3\"/>\n",
  )

  for c in lsa.curves {
    sb.write_string("  <polyline points=\"")
    sb.write_string(fmt_fixed(p1_x(c.paraxial_focus_shift_mm), 2))
    sb.write_char(',')
    sb.write_string(fmt_fixed(p1_y(0.0), 2))
    sb.write_char(' ')
    for s in c.samples {
      if s.valid {
        let clamped = if s.axial_shift_mm > lsa_span {
          lsa_span
        } else if s.axial_shift_mm < -lsa_span {
          -lsa_span
        } else {
          s.axial_shift_mm
        }
        sb.write_string(fmt_fixed(p1_x(clamped), 2))
        sb.write_char(',')
        sb.write_string(fmt_fixed(p1_y(s.pupil_zone), 2))
        sb.write_char(' ')
      }
    }
    sb.write_string("\" fill=\"none\" stroke=\"")
    sb.write_string(wavelength_dot_color(c.wavelength_idx))
    sb.write_string("\" stroke-width=\"2.0\"/>\n")
  }
  sb.write_string("  <text x=\"")
  sb.write_string(fmt_fixed(pad_l + pw * 0.5, 1))
  sb.write_string("\" y=\"")
  sb.write_string(fmt_fixed(h_f - 10.0, 1))
  sb.write_string(
    "\" text-anchor=\"middle\" font-family=\"system-ui,sans-serif\" font-size=\"11\" fill=\"#334155\">LSA Focus Shift (+/-",
  )
  sb.write_string(fmt_fixed(lsa_span, 3))
  sb.write_string(" mm) vs Pupil Zone</text>\n")

  // Panel 2: Field Curvature (x = T/S shift mm, y = field fraction 0..1)
  let x2_off = half_w + pad_l
  let mut fc_span = 0.05
  for s in fc.samples {
    if s.valid {
      if s.tangential_shift_mm.abs() * 1.2 > fc_span {
        fc_span = s.tangential_shift_mm.abs() * 1.2
      }
      if s.sagittal_shift_mm.abs() * 1.2 > fc_span {
        fc_span = s.sagittal_shift_mm.abs() * 1.2
      }
    }
  }
  let p2_x = fn(dz : Double) -> Double {
    x2_off + (dz + fc_span) / (2.0 * fc_span) * pw
  }
  let p2_y = fn(ff : Double) -> Double { pad_t + (1.0 - ff) * ph }

  sb.write_string("  <rect x=\"")
  sb.write_string(fmt_fixed(x2_off, 1))
  sb.write_string("\" y=\"")
  sb.write_string(fmt_fixed(pad_t, 1))
  sb.write_string("\" width=\"")
  sb.write_string(fmt_fixed(pw, 1))
  sb.write_string("\" height=\"")
  sb.write_string(fmt_fixed(ph, 1))
  sb.write_string(
    "\" fill=\"#ffffff\" stroke=\"#cbd5e1\" stroke-width=\"1\"/>\n",
  )
  sb.write_string("  <line x1=\"")
  sb.write_string(fmt_fixed(p2_x(0.0), 1))
  sb.write_string("\" y1=\"")
  sb.write_string(fmt_fixed(pad_t, 1))
  sb.write_string("\" x2=\"")
  sb.write_string(fmt_fixed(p2_x(0.0), 1))
  sb.write_string("\" y2=\"")
  sb.write_string(fmt_fixed(pad_t + ph, 1))
  sb.write_string(
    "\" stroke=\"#94a3b8\" stroke-width=\"1\" stroke-dasharray=\"4,3\"/>\n",
  )

  // Tangential curve (solid blue)
  sb.write_string("  <polyline points=\"")
  for s in fc.samples {
    if s.valid {
      sb.write_string(fmt_fixed(p2_x(s.tangential_shift_mm), 2))
      sb.write_char(',')
      sb.write_string(fmt_fixed(p2_y(s.field_fraction), 2))
      sb.write_char(' ')
    }
  }
  sb.write_string(
    "\" fill=\"none\" stroke=\"#2563eb\" stroke-width=\"2.0\"/>\n",
  )

  // Sagittal curve (dashed red)
  sb.write_string("  <polyline points=\"")
  for s in fc.samples {
    if s.valid {
      sb.write_string(fmt_fixed(p2_x(s.sagittal_shift_mm), 2))
      sb.write_char(',')
      sb.write_string(fmt_fixed(p2_y(s.field_fraction), 2))
      sb.write_char(' ')
    }
  }
  sb.write_string(
    "\" fill=\"none\" stroke=\"#dc2626\" stroke-width=\"2.0\" stroke-dasharray=\"5,3\"/>\n",
  )

  sb.write_string("  <text x=\"")
  sb.write_string(fmt_fixed(x2_off + pw * 0.5, 1))
  sb.write_string("\" y=\"")
  sb.write_string(fmt_fixed(h_f - 10.0, 1))
  sb.write_string(
    "\" text-anchor=\"middle\" font-family=\"system-ui,sans-serif\" font-size=\"11\" fill=\"#334155\">Field Curvature (+/-",
  )
  sb.write_string(fmt_fixed(fc_span, 3))
  sb.write_string(" mm) — Solid: T | Dashed: S</text>\n")

  sb.write_string("</svg>\n")
  sb.to_string()
}

///|
/// Render a side-by-side Tangential (`dy` vs `py`) and Sagittal (`dx` vs `px`)
/// transverse ray aberration fan SVG chart for a single field and wavelength.
pub fn render_ray_fan_svg(
  sys : LensSystem,
  fan : RayFanResult,
  width~ : Int32 = 860,
  height~ : Int32 = 300,
) -> String {
  let w_f = width.to_double()
  let h_f = height.to_double()
  let half_w = w_f * 0.5
  let pad_l = 52.0
  let pad_r = 24.0
  let pad_t = 44.0
  let pad_b = 40.0
  let pw = half_w - pad_l - pad_r
  let ph = h_f - pad_t - pad_b
  let span_um = if fan.max_abs_aberration_mm * 1000.0 * 1.15 > 1.0 {
    fan.max_abs_aberration_mm * 1000.0 * 1.15
  } else {
    1.0
  }

  let sb = StringBuilder()
  sb.write_string("<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 ")
  sb.write_string(width.to_string())
  sb.write_char(' ')
  sb.write_string(height.to_string())
  sb.write_string("\" width=\"")
  sb.write_string(width.to_string())
  sb.write_string("\" height=\"")
  sb.write_string(height.to_string())
  sb.write_string("\">\n")
  sb.write_string(
    "  <rect width=\"100%\" height=\"100%\" fill=\"#f8fafc\" rx=\"8\"/>\n",
  )
  sb.write_string(
    "  <text x=\"20\" y=\"26\" font-family=\"system-ui,sans-serif\" font-size=\"15\" font-weight=\"700\" fill=\"#0f172a\">Transverse Ray Fan — ",
  )
  sb.write_string(svg_escape(sys.title))
  sb.write_string(" (Field #")
  sb.write_string(fan.field_idx.to_string())
  sb.write_string(", ")
  sb.write_string(fmt_fixed(fan.wavelength_um * 1000.0, 1))
  sb.write_string(" nm)</text>\n")

  let draw_panel = fn(
    x_off : Double,
    samples : Array[RayFanSample],
    stroke : String,
    caption : String,
  ) {
    let map_x = fn(p : Double) -> Double { x_off + (p + 1.0) * 0.5 * pw }
    let map_y = fn(ab_um : Double) -> Double {
      let c = if ab_um > span_um {
        span_um
      } else if ab_um < -span_um {
        -span_um
      } else {
        ab_um
      }
      pad_t + (1.0 - (c + span_um) / (2.0 * span_um)) * ph
    }
    sb.write_string("  <rect x=\"")
    sb.write_string(fmt_fixed(x_off, 1))
    sb.write_string("\" y=\"")
    sb.write_string(fmt_fixed(pad_t, 1))
    sb.write_string("\" width=\"")
    sb.write_string(fmt_fixed(pw, 1))
    sb.write_string("\" height=\"")
    sb.write_string(fmt_fixed(ph, 1))
    sb.write_string(
      "\" fill=\"#ffffff\" stroke=\"#cbd5e1\" stroke-width=\"1\"/>\n",
    )
    // Zero crosshairs
    sb.write_string("  <line x1=\"")
    sb.write_string(fmt_fixed(x_off, 1))
    sb.write_string("\" y1=\"")
    sb.write_string(fmt_fixed(map_y(0.0), 1))
    sb.write_string("\" x2=\"")
    sb.write_string(fmt_fixed(x_off + pw, 1))
    sb.write_string("\" y2=\"")
    sb.write_string(fmt_fixed(map_y(0.0), 1))
    sb.write_string(
      "\" stroke=\"#94a3b8\" stroke-width=\"1\" stroke-dasharray=\"4,3\"/>\n",
    )
    sb.write_string("  <line x1=\"")
    sb.write_string(fmt_fixed(map_x(0.0), 1))
    sb.write_string("\" y1=\"")
    sb.write_string(fmt_fixed(pad_t, 1))
    sb.write_string("\" x2=\"")
    sb.write_string(fmt_fixed(map_x(0.0), 1))
    sb.write_string("\" y2=\"")
    sb.write_string(fmt_fixed(pad_t + ph, 1))
    sb.write_string(
      "\" stroke=\"#94a3b8\" stroke-width=\"1\" stroke-dasharray=\"4,3\"/>\n",
    )
    sb.write_string("  <polyline points=\"")
    for s in samples {
      if s.valid {
        sb.write_string(fmt_fixed(map_x(s.pupil_coord), 2))
        sb.write_char(',')
        sb.write_string(fmt_fixed(map_y(s.aberration_mm * 1000.0), 2))
        sb.write_char(' ')
      }
    }
    sb.write_string("\" fill=\"none\" stroke=\"")
    sb.write_string(stroke)
    sb.write_string("\" stroke-width=\"2.2\"/>\n")
    sb.write_string("  <text x=\"")
    sb.write_string(fmt_fixed(x_off + pw * 0.5, 1))
    sb.write_string("\" y=\"")
    sb.write_string(fmt_fixed(h_f - 10.0, 1))
    sb.write_string(
      "\" text-anchor=\"middle\" font-family=\"system-ui,sans-serif\" font-size=\"11\" fill=\"#334155\">",
    )
    sb.write_string(caption)
    sb.write_string(" (+/-")
    sb.write_string(fmt_fixed(span_um, 1))
    sb.write_string(" um)</text>\n")
  }

  draw_panel(pad_l, fan.tangential, "#2563eb", "Tangential dy(py)")
  draw_panel(half_w + pad_l, fan.sagittal, "#dc2626", "Sagittal dx(px)")
  sb.write_string("</svg>\n")
  sb.to_string()
}
