///|
priv suberror ZmxParseFault {
  Bad(Int32, String, String)
}

///|
priv enum RawAperture {
  ApUnset
  ApEnpd(Double)
  ApFnum(Double)
  ApFloatByStop(Int32)
  ApObna(Double, Int32)
}

///|
fn zmx_strip_bom(text : String) -> String {
  if !text.is_empty() && text[0] == 0xFEFF {
    let sb = StringBuilder()
    let mut first = true
    for c in text {
      if first {
        first = false
      } else {
        sb.write_char(c)
      }
    }
    sb.to_string()
  } else {
    text
  }
}

///|
fn zmx_ascii_upper(s : String) -> String {
  let sb = StringBuilder()
  for c in s {
    if c >= 'a' && c <= 'z' {
      sb.write_char(Int32::unsafe_to_char(c.to_int() - 32))
    } else {
      sb.write_char(c)
    }
  }
  sb.to_string()
}

///|
fn zmx_trim(s : String) -> String {
  let chars : Array[Char] = []
  for c in s {
    chars.push(c)
  }
  let mut lo = 0
  let mut hi = chars.length()
  while lo < hi &&
        (
          chars[lo] == ' ' ||
          chars[lo] == '\t' ||
          chars[lo] == '\r' ||
          chars[lo] == '\n'
        ) {
    lo += 1
  }
  while hi > lo &&
        (
          chars[hi - 1] == ' ' ||
          chars[hi - 1] == '\t' ||
          chars[hi - 1] == '\r' ||
          chars[hi - 1] == '\n'
        ) {
    hi -= 1
  }
  let sb = StringBuilder()
  for i in lo..<hi {
    sb.write_char(chars[i])
  }
  sb.to_string()
}

///|
fn zmx_split_lines(input : String) -> Array[String] {
  let out : Array[String] = []
  let sb = StringBuilder()
  for c in input {
    if c == '\n' {
      out.push(sb.to_string())
      sb.reset()
    } else if c != '\r' {
      sb.write_char(c)
    }
  }
  out.push(sb.to_string())
  out
}

///|
fn zmx_split_tokens(line : String) -> Array[String] {
  let out : Array[String] = []
  let sb = StringBuilder()
  let mut in_tok = false
  for c in line {
    if c == ' ' || c == '\t' || c == '\r' {
      if in_tok {
        out.push(sb.to_string())
        sb.reset()
        in_tok = false
      }
    } else {
      sb.write_char(c)
      in_tok = true
    }
  }
  if in_tok {
    out.push(sb.to_string())
  }
  out
}

///|
fn zmx_rest_after_keyword(line : String) -> String {
  let trimmed = zmx_trim(line)
  let chars : Array[Char] = []
  for c in trimmed {
    chars.push(c)
  }
  let n = chars.length()
  let mut i = 0
  while i < n && chars[i] != ' ' && chars[i] != '\t' {
    i += 1
  }
  while i < n && (chars[i] == ' ' || chars[i] == '\t') {
    i += 1
  }
  let sb = StringBuilder()
  for j in i..<n {
    sb.write_char(chars[j])
  }
  sb.to_string()
}

///|
/// Normalize real-world Zemax/Fortran float formats before strict parsing:
/// supports leading `.5` / `-.5` / `+.5`, trailing `100.` / `100.E-2`, and `D`/`d` exponents.
fn zmx_normalize_float_token(raw : String) -> String {
  let chars : Array[Char] = []
  let mut has_digit = false
  for c in raw {
    if c >= '0' && c <= '9' {
      has_digit = true
    }
    chars.push(c)
  }
  let n = chars.length()
  if n == 0 || !has_digit {
    return raw
  }
  let sb = StringBuilder()
  let mut i = 0
  if chars[0] == '+' {
    i = 1
  } else if chars[0] == '-' {
    sb.write_char('-')
    i = 1
  }
  if i < n && chars[i] == '.' {
    sb.write_char('0')
  }
  while i < n {
    let c = chars[i]
    if c == 'D' || c == 'd' {
      sb.write_char('E')
    } else if c == '.' {
      sb.write_char('.')
      // Ensure at least one digit follows decimal point (`100.` -> `100.0`, `100.E-2` -> `100.0E-2`)
      let next_is_digit = i + 1 < n &&
        chars[i + 1] >= '0' &&
        chars[i + 1] <= '9'
      if !next_is_digit {
        sb.write_char('0')
      }
    } else {
      sb.write_char(c)
    }
    i += 1
  }
  sb.to_string()
}

///|
fn zmx_parse_f64(
  tok : String,
  line : Int32,
  kw : String,
  field : String,
) -> Double raise ZmxParseFault {
  let norm = zmx_normalize_float_token(tok)
  let v = @strings.parse_double(norm) catch {
    _ => raise Bad(line, kw, "invalid float for " + field + ": " + tok)
  }
  if !v.is_finite() {
    raise Bad(line, kw, "non-finite float for " + field + ": " + tok)
  }
  v
}

///|
fn zmx_parse_i32(
  tok : String,
  line : Int32,
  kw : String,
  field : String,
) -> Int32 raise ZmxParseFault {
  let v = @strings.parse_int(tok) catch {
    _ => raise Bad(line, kw, "invalid integer for " + field + ": " + tok)
  }
  v
}

///|
priv struct MutableSurface {
  mut comment : String
  mut curvature : Double
  mut thickness : Double
  mut is_inf_thickness : Bool
  mut inf_thickness_line : Int32
  mut glass : GlassModel
  mut semi_diameter : Double
  mut clap_max : Double?
  mut conic : Double
  mut is_asphere : Bool
  mut a4 : Double
  mut a6 : Double
  mut a8 : Double
  mut a10 : Double
  mut is_stop : Bool
  mut decenter_x : Double
  mut decenter_y : Double
  mut tilt_x_deg : Double
  mut tilt_y_deg : Double
}

///|
fn MutableSurface::default() -> MutableSurface {
  {
    comment: "",
    curvature: 0.0,
    thickness: 0.0,
    is_inf_thickness: false,
    inf_thickness_line: 0,
    glass: Air,
    semi_diameter: 0.0,
    clap_max: None,
    conic: 0.0,
    is_asphere: false,
    a4: 0.0,
    a6: 0.0,
    a8: 0.0,
    a10: 0.0,
    is_stop: false,
    decenter_x: 0.0,
    decenter_y: 0.0,
    tilt_x_deg: 0.0,
    tilt_y_deg: 0.0,
  }
}

///|
/// Convert raw lens-unit surface quantities into canonical internal millimeters.
/// Dimensional scaling for `unit_scale` (mm / lens_unit):
/// - curvature `c` [L^-1] -> `c / s`
/// - thickness, semi-diameter, decenter [L] -> `x * s`
/// - conic `k` [1] -> unchanged
/// - even asphere `A_{2m}` [L^(1-2m)] -> `A_{2m} / s^(2m-1)` (`A4/s^3`, `A6/s^5`, `A8/s^7`, `A10/s^9`).
fn MutableSurface::freeze_scaled(
  self : MutableSurface,
  idx : Int32,
  unit_scale : Double,
) -> Surface {
  let s2 = unit_scale * unit_scale
  let s3 = s2 * unit_scale
  let s5 = s3 * s2
  let s7 = s5 * s2
  let s9 = s7 * s2
  let a4 = self.a4 / s3
  let a6 = self.a6 / s5
  let a8 = self.a8 / s7
  let a10 = self.a10 / s9
  let st : SurfaceType = if self.is_asphere ||
    a4 != 0.0 ||
    a6 != 0.0 ||
    a8 != 0.0 ||
    a10 != 0.0 {
    EvenAsphere(a4, a6, a8, a10)
  } else {
    Standard
  }
  let thick_mm = if self.is_inf_thickness ||
    (idx == 0 && self.thickness >= 1.0e9) {
    1.0e12
  } else {
    self.thickness * unit_scale
  }
  let raw_sd = match self.clap_max {
    Some(cm) =>
      if self.semi_diameter <= 0.0 || cm < self.semi_diameter {
        cm
      } else {
        self.semi_diameter
      }
    None => self.semi_diameter
  }
  {
    index: idx,
    comment: self.comment,
    curvature: self.curvature / unit_scale,
    thickness: thick_mm,
    glass: self.glass,
    semi_diameter: raw_sd * unit_scale,
    conic: self.conic,
    surface_type: st,
    is_stop: self.is_stop,
    decenter_x: self.decenter_x * unit_scale,
    decenter_y: self.decenter_y * unit_scale,
    tilt_x_deg: self.tilt_x_deg,
    tilt_y_deg: self.tilt_y_deg,
  }
}

///|
/// Parse a 6-digit MIL-G-174 optical glass code (e.g. `517642` -> `nd = 1.517`, `Vd = 64.2`).
fn zmx_try_parse_mil_glass_code(tok : String) -> (Double, Double)? {
  let chars : Array[Char] = []
  for c in tok {
    if c < '0' || c > '9' {
      return None
    }
    chars.push(c)
  }
  if chars.length() != 6 {
    return None
  }
  let n_int = (chars[0].to_int() - 48) * 100 +
    (chars[1].to_int() - 48) * 10 +
    (chars[2].to_int() - 48)
  let v_int = (chars[3].to_int() - 48) * 100 +
    (chars[4].to_int() - 48) * 10 +
    (chars[5].to_int() - 48)
  let nd = 1.0 + n_int.to_double() / 1000.0
  let vd = v_int.to_double() / 10.0
  if nd > 1.0 && vd >= 0.0 {
    Some((nd, vd))
  } else {
    None
  }
}

///|
fn parse_zmx_inner(text : String) -> LensSystem raise ZmxParseFault {
  let clean_text = zmx_strip_bom(text)
  let lines = zmx_split_lines(clean_text)
  let mut title = "Untitled Optical System"
  let note_lines : Array[String] = []
  let mut unit_scale = 1.0 // mm per lens unit (MM=1, CM=10, IN=25.4, METER=1000)
  let mut raw_ap : RawAperture = ApUnset
  let mut enpd_zero_line : Int32 = 0
  let wav_indices : Array[Int32] = []
  let wav_specs : Array[WavelengthSpec] = []
  let mut wavm_seen = false
  let mut last_wavm_line : Int32 = 0
  let mut pwav_one_based : Int32 = 1
  let mut pwav_seen = false
  let mut pwav_line : Int32 = 0
  let mut field_type : Int32 = 0 // 0 = AngleDeg, 1 = ObjectHeight, 2 = ParaxialImageHeight
  let mut ftyp_line : Int32 = 0
  let mut ftyp_num_fields : Int32? = None
  let mut ftyp_num_waves : Int32? = None
  let xfln : Array[Double] = []
  let yfln : Array[Double] = []
  let mut_surfs : Array[MutableSurface] = []
  let mut cur_surf : MutableSurface? = None

  for idx in 0..<lines.length() {
    let line_num = idx + 1
    let raw = lines[idx]
    let trimmed = zmx_trim(raw)
    if trimmed.is_empty() {
      continue
    }
    let first_ch = trimmed[0]
    if first_ch == '!' || first_ch == '#' {
      continue
    }
    let toks = zmx_split_tokens(trimmed)
    if toks.is_empty() {
      continue
    }
    let kw = zmx_ascii_upper(toks[0])

    match kw {
      "MODE" => {
        if toks.length() < 2 {
          raise Bad(line_num, kw, "MODE requires SEQ")
        }
        let m = zmx_ascii_upper(toks[1])
        if m != "SEQ" {
          raise Bad(
            line_num,
            kw,
            "unsupported optical mode '" +
            m +
            "' (only sequential MODE SEQ is supported)",
          )
        }
      }
      "UNIT" => {
        if toks.length() < 2 {
          raise Bad(
            line_num, kw, "UNIT requires lens length unit (MM, CM, IN, or METER)",
          )
        }
        let u = zmx_ascii_upper(toks[1])
        match u {
          "MM" | "MILLIMETER" | "MILLIMETERS" => unit_scale = 1.0
          "CM" | "CENTIMETER" | "CENTIMETERS" => unit_scale = 10.0
          "IN" | "INCH" | "INCHES" => unit_scale = 25.4
          "M" | "METER" | "METERS" => unit_scale = 1000.0
          _ =>
            raise Bad(
              line_num,
              kw,
              "unsupported UNIT lens length unit '" +
              u +
              "' (supported: MM, CM, IN, METER)",
            )
        }
      }
      "AFOC" =>
        if toks.length() >= 2 {
          let flag = zmx_parse_i32(toks[1], line_num, kw, "afocal flag")
          if flag != 0 {
            raise Bad(
              line_num, kw, "afocal image space mode (AFOC != 0) is not supported",
            )
          }
        }
      "TELE" =>
        if toks.length() >= 2 {
          let flag = zmx_parse_i32(toks[1], line_num, kw, "telecentric flag")
          if flag != 0 {
            raise Bad(
              line_num, kw, "object-space telecentric mode (TELE != 0) is not supported",
            )
          }
        }
      "MNUM" =>
        if toks.length() >= 2 {
          let n_cfg = zmx_parse_i32(
            toks[1],
            line_num,
            kw,
            "configuration count",
          )
          if n_cfg > 1 {
            raise Bad(
              line_num,
              kw,
              "multi-configuration ZMX (MNUM=" +
              n_cfg.to_string() +
              ") is not supported",
            )
          }
        }
      "APOD" =>
        if toks.length() >= 3 {
          let atype = zmx_parse_i32(toks[1], line_num, kw, "apodization type")
          let afac = zmx_parse_f64(toks[2], line_num, kw, "apodization factor")
          if atype != 0 && afac.abs() > 0.0 {
            raise Bad(
              line_num, kw, "non-uniform pupil apodization (APOD) is not supported",
            )
          }
        }
      "NAME" => {
        let rest = zmx_rest_after_keyword(trimmed)
        if !rest.is_empty() {
          title = rest
        }
      }
      "NOTE" => {
        let rest = zmx_rest_after_keyword(trimmed)
        if !rest.is_empty() {
          if toks.length() >= 3 {
            let mut rest_idx = 0
            let sb = StringBuilder()
            for ti in 2..<toks.length() {
              if rest_idx > 0 {
                sb.write_char(' ')
              }
              sb.write_string(toks[ti])
              rest_idx += 1
            }
            let s = sb.to_string()
            if !s.is_empty() {
              note_lines.push(s)
            }
          } else if toks.length() == 2 {
            // Skip bare `NOTE 0` index-only lines OpticStudio writes for blank note slots
            let is_bare_idx = match
              (Some(@strings.parse_int(toks[1])) catch { _ => None }) {
              Some(_) => true
              None => false
            }
            if !is_bare_idx {
              note_lines.push(rest)
            }
          }
        }
      }
      "ENPD" => {
        if toks.length() < 2 {
          raise Bad(line_num, kw, "ENPD requires entrance pupil diameter")
        }
        let epd = zmx_parse_f64(
          toks[1],
          line_num,
          kw,
          "entrance pupil diameter",
        )
        if epd < 0.0 {
          raise Bad(line_num, kw, "ENPD must be positive")
        }
        if epd == 0.0 {
          // Real OpticStudio files may write `ENPD 0` when FLOA/FNUM/OBNA governs aperture
          enpd_zero_line = line_num
        } else {
          raw_ap = ApEnpd(epd)
        }
      }
      "FNUM" | "WFNO" => {
        if toks.length() < 2 {
          raise Bad(line_num, kw, "FNUM requires positive image-space F-number")
        }
        let fno = zmx_parse_f64(toks[1], line_num, kw, "image-space F-number")
        if fno <= 0.0 {
          raise Bad(line_num, kw, "FNUM must be positive")
        }
        raw_ap = ApFnum(fno)
      }
      "FLOA" => raw_ap = ApFloatByStop(line_num)
      "OBNA" => {
        if toks.length() < 2 {
          raise Bad(
            line_num, kw, "OBNA requires positive object-space numerical aperture",
          )
        }
        let na = zmx_parse_f64(toks[1], line_num, kw, "object-space NA")
        if na <= 0.0 {
          raise Bad(line_num, kw, "OBNA must be positive")
        }
        raw_ap = ApObna(na, line_num)
      }
      "APTP" => {
        if toks.length() < 2 {
          raise Bad(line_num, kw, "APTP requires aperture type code")
        }
        let acode = zmx_parse_i32(toks[1], line_num, kw, "aperture type")
        match acode {
          0 =>
            if toks.length() >= 3 {
              let v = zmx_parse_f64(toks[2], line_num, kw, "APTP ENPD")
              if v > 0.0 {
                raw_ap = ApEnpd(v)
              }
            }
          1 =>
            if toks.length() >= 3 {
              let v = zmx_parse_f64(toks[2], line_num, kw, "APTP FNUM")
              if v > 0.0 {
                raw_ap = ApFnum(v)
              }
            }
          2 =>
            if toks.length() >= 3 {
              let v = zmx_parse_f64(toks[2], line_num, kw, "APTP OBNA")
              if v > 0.0 {
                raw_ap = ApObna(v, line_num)
              }
            }
          3 => raw_ap = ApFloatByStop(line_num)
          _ =>
            raise Bad(
              line_num,
              kw,
              "unsupported APTP aperture type " + acode.to_string(),
            )
        }
      }
      "WAVM" => {
        if toks.length() < 3 {
          raise Bad(
            line_num, kw, "WAVM requires <index> <wavelength_um> [weight]",
          )
        }
        wavm_seen = true
        last_wavm_line = line_num
        let widx = zmx_parse_i32(toks[1], line_num, kw, "wavelength index")
        if widx < 1 {
          raise Bad(line_num, kw, "WAVM index must be >= 1")
        }
        let lam = zmx_parse_f64(toks[2], line_num, kw, "wavelength_um")
        let wt = if toks.length() >= 4 {
          zmx_parse_f64(toks[3], line_num, kw, "wavelength weight")
        } else {
          1.0
        }
        if lam < 0.0 {
          raise Bad(line_num, kw, "wavelength must be non-negative")
        }
        if wt < 0.0 {
          raise Bad(line_num, kw, "wavelength weight must be non-negative")
        }
        // OpticStudio exports all 24 WAVM slots with weight 0 on inactive slots
        if wt > 0.0 {
          if lam <= 0.0 {
            raise Bad(line_num, kw, "active wavelength must be positive")
          }
          wav_indices.push(widx)
          wav_specs.push({ wavelength_um: lam, weight: wt, })
        }
      }
      "PWAV" => {
        if toks.length() < 2 {
          raise Bad(
            line_num, kw, "PWAV requires 1-based primary wavelength index",
          )
        }
        pwav_one_based = zmx_parse_i32(
          toks[1],
          line_num,
          kw,
          "primary wavelength",
        )
        if pwav_one_based < 1 {
          raise Bad(line_num, kw, "PWAV must be >= 1")
        }
        pwav_seen = true
        pwav_line = line_num
      }
      "FTYP" => {
        if toks.length() < 2 {
          raise Bad(line_num, kw, "FTYP requires integer field type code")
        }
        field_type = zmx_parse_i32(toks[1], line_num, kw, "field type")
        ftyp_line = line_num
        if toks.length() >= 4 {
          let nf = zmx_parse_i32(toks[3], line_num, kw, "field count")
          if nf > 0 {
            ftyp_num_fields = Some(nf)
          }
        }
        if toks.length() >= 5 {
          let nw = zmx_parse_i32(toks[4], line_num, kw, "wavelength count")
          if nw > 0 {
            ftyp_num_waves = Some(nw)
          }
        }
      }
      "XFLN" | "FLDX" => {
        xfln.clear()
        for ti in 1..<toks.length() {
          xfln.push(zmx_parse_f64(toks[ti], line_num, kw, "x field value"))
        }
      }
      "YFLN" | "FLDY" => {
        yfln.clear()
        for ti in 1..<toks.length() {
          yfln.push(zmx_parse_f64(toks[ti], line_num, kw, "y field value"))
        }
      }
      "SURF" => {
        if toks.length() < 2 {
          raise Bad(line_num, kw, "SURF requires integer surface index")
        }
        let _ = zmx_parse_i32(toks[1], line_num, kw, "surface index")
        match cur_surf {
          Some(s) => mut_surfs.push(s)
          None => ()
        }
        cur_surf = Some(MutableSurface::default())
      }
      "TYPE" =>
        match cur_surf {
          None => raise Bad(line_num, kw, "TYPE encountered before SURF")
          Some(s) => {
            if toks.length() < 2 {
              raise Bad(line_num, kw, "TYPE requires surface type name")
            }
            let st = zmx_ascii_upper(toks[1])
            match st {
              "STANDARD" => s.is_asphere = false
              "EVENASPH" => s.is_asphere = true
              _ =>
                raise Bad(
                  line_num,
                  kw,
                  "unsupported surface TYPE '" +
                  st +
                  "' (supported: STANDARD, EVENASPH)",
                )
            }
          }
        }
      "COMM" =>
        match cur_surf {
          None => raise Bad(line_num, kw, "COMM encountered before SURF")
          Some(s) => s.comment = zmx_rest_after_keyword(trimmed)
        }
      "CURV" =>
        match cur_surf {
          None => raise Bad(line_num, kw, "CURV encountered before SURF")
          Some(s) => {
            if toks.length() < 2 {
              raise Bad(line_num, kw, "CURV requires curvature value")
            }
            s.curvature = zmx_parse_f64(toks[1], line_num, kw, "curvature")
          }
        }
      "RADI" =>
        match cur_surf {
          None => raise Bad(line_num, kw, "RADI encountered before SURF")
          Some(s) => {
            if toks.length() < 2 {
              raise Bad(line_num, kw, "RADI requires radius value or INF")
            }
            let up = zmx_ascii_upper(toks[1])
            if up == "INF" || up == "INFINITY" {
              s.curvature = 0.0
            } else {
              let rad = zmx_parse_f64(toks[1], line_num, kw, "radius")
              s.curvature = if rad.abs() < 1.0e-18 { 0.0 } else { 1.0 / rad }
            }
          }
        }
      "DISZ" =>
        match cur_surf {
          None => raise Bad(line_num, kw, "DISZ encountered before SURF")
          Some(s) => {
            if toks.length() < 2 {
              raise Bad(
                line_num, kw, "DISZ requires thickness value or INFINITY",
              )
            }
            let up = zmx_ascii_upper(toks[1])
            if up == "INFINITY" || up == "INF" {
              s.thickness = 1.0e12
              s.is_inf_thickness = true
              s.inf_thickness_line = line_num
            } else {
              let t = zmx_parse_f64(toks[1], line_num, kw, "thickness")
              s.thickness = t
              s.is_inf_thickness = false
              s.inf_thickness_line = 0
            }
          }
        }
      "GLAS" =>
        match cur_surf {
          None => raise Bad(line_num, kw, "GLAS encountered before SURF")
          Some(s) =>
            if toks.length() < 2 {
              s.glass = Air
            } else {
              let raw_g = toks[1]
              let unquoted_g = if raw_g.length() >= 2 &&
                raw_g[0] == '"' &&
                raw_g[raw_g.length() - 1] == '"' {
                let sb = StringBuilder()
                let gchars : Array[Char] = []
                for gc in raw_g {
                  gchars.push(gc)
                }
                for gi in 1..<(gchars.length() - 1) {
                  sb.write_char(gchars[gi])
                }
                sb.to_string()
              } else {
                raw_g
              }
              let gname = zmx_ascii_upper(unquoted_g)
              if gname.is_empty() ||
                gname == "AIR" ||
                gname == "NONE" ||
                gname == "VACUUM" {
                s.glass = Air
              } else if gname == "MIRROR" {
                s.glass = Mirror
              } else if gname == "MODEL" {
                if toks.length() < 4 {
                  raise Bad(line_num, kw, "GLAS MODEL requires <nd> <vd>")
                }
                let nd = zmx_parse_f64(toks[2], line_num, kw, "model nd")
                let vd = zmx_parse_f64(toks[3], line_num, kw, "model vd")
                if nd < 1.0 {
                  raise Bad(line_num, kw, "GLAS MODEL requires nd >= 1.0")
                }
                if vd < 0.0 {
                  raise Bad(line_num, kw, "GLAS MODEL requires vd >= 0.0")
                }
                s.glass = ModelGlass("MODEL", nd, vd)
              } else if gname == "SELLMEIER" {
                if toks.length() < 9 {
                  raise Bad(
                    line_num, kw, "GLAS SELLMEIER requires <name> <b1> <b2> <b3> <c1> <c2> <c3>",
                  )
                }
                let sname = toks[2]
                let b1 = zmx_parse_f64(toks[3], line_num, kw, "b1")
                let b2 = zmx_parse_f64(toks[4], line_num, kw, "b2")
                let b3 = zmx_parse_f64(toks[5], line_num, kw, "b3")
                let c1 = zmx_parse_f64(toks[6], line_num, kw, "c1")
                let c2 = zmx_parse_f64(toks[7], line_num, kw, "c2")
                let c3 = zmx_parse_f64(toks[8], line_num, kw, "c3")
                s.glass = Sellmeier(sname, b1, b2, b3, c1, c2, c3)
              } else if (gname == "___BLANK" || gname == "BLANK") &&
                toks.length() >= 6 {
                let nd = zmx_parse_f64(toks[4], line_num, kw, "model nd")
                let vd = zmx_parse_f64(toks[5], line_num, kw, "model vd")
                if nd <= 0.0 || (nd - 1.0).abs() < 1.0e-9 {
                  s.glass = Air
                } else {
                  if nd < 1.0 || vd < 0.0 {
                    raise Bad(
                      line_num, kw, "Zemax model glass requires nd >= 1.0 and vd >= 0.0",
                    )
                  }
                  s.glass = ModelGlass("MODEL", nd, vd)
                }
              } else {
                // Real OpticStudio format: `GLAS <name> <status> <pickup> <nd> <vd> ...`
                // status == 1 explicitly selects a Model glass regardless of name.
                let is_zemax_model = if toks.length() >= 6 {
                  let st_code = zmx_parse_i32(
                    toks[2],
                    line_num,
                    kw,
                    "glass status",
                  )
                  st_code == 1
                } else {
                  false
                }
                if is_zemax_model {
                  let nd = zmx_parse_f64(toks[4], line_num, kw, "model nd")
                  let vd = zmx_parse_f64(toks[5], line_num, kw, "model vd")
                  if nd <= 1.0 || vd < 0.0 {
                    raise Bad(
                      line_num, kw, "Zemax model glass requires nd > 1.0 and vd >= 0.0",
                    )
                  }
                  s.glass = ModelGlass(unquoted_g, nd, vd)
                } else {
                  match lookup_glass(unquoted_g) {
                    Some(entry) => s.glass = Catalog(entry.name)
                    None =>
                      if toks.length() >= 6 {
                        let nd = zmx_parse_f64(
                          toks[4],
                          line_num,
                          kw,
                          "fallback nd",
                        )
                        let vd = zmx_parse_f64(
                          toks[5],
                          line_num,
                          kw,
                          "fallback vd",
                        )
                        if nd > 1.0 && vd >= 0.0 {
                          s.glass = ModelGlass(unquoted_g, nd, vd)
                        } else {
                          match zmx_try_parse_mil_glass_code(unquoted_g) {
                            Some((m_nd, m_vd)) =>
                              s.glass = ModelGlass(unquoted_g, m_nd, m_vd)
                            None => s.glass = Catalog(unquoted_g)
                          }
                        }
                      } else {
                        match zmx_try_parse_mil_glass_code(unquoted_g) {
                          Some((m_nd, m_vd)) =>
                            s.glass = ModelGlass(unquoted_g, m_nd, m_vd)
                          None => s.glass = Catalog(unquoted_g)
                        }
                      }
                  }
                }
              }
            }
        }
      "DIAM" | "SDIA" =>
        match cur_surf {
          None => raise Bad(line_num, kw, "DIAM encountered before SURF")
          Some(s) => {
            if toks.length() < 2 {
              raise Bad(line_num, kw, "DIAM requires semi-diameter")
            }
            let sd = zmx_parse_f64(toks[1], line_num, kw, "semi-diameter")
            if sd < 0.0 {
              raise Bad(line_num, kw, "DIAM must be non-negative")
            }
            s.semi_diameter = sd
          }
        }
      "CLAP" | "FLAP" =>
        match cur_surf {
          None => raise Bad(line_num, kw, kw + " encountered before SURF")
          Some(s) =>
            if toks.length() >= 3 {
              let r_min = zmx_parse_f64(toks[1], line_num, kw, kw + " min")
              let r_max = zmx_parse_f64(toks[2], line_num, kw, kw + " max")
              if r_min < 0.0 || r_max < 0.0 {
                raise Bad(line_num, kw, kw + " radii must be non-negative")
              }
              if r_min > 1.0e-12 {
                raise Bad(
                  line_num,
                  kw,
                  "annular " +
                  kw +
                  " inner obscuration (min > 0) is not supported",
                )
              }
              if toks.length() >= 4 {
                let dx = zmx_parse_f64(
                  toks[3],
                  line_num,
                  kw,
                  kw + " decenter_x",
                )
                if dx.abs() > 1.0e-12 {
                  raise Bad(
                    line_num,
                    kw,
                    "decentered " + kw + " aperture is not supported",
                  )
                }
              }
              if toks.length() >= 5 {
                let dy = zmx_parse_f64(
                  toks[4],
                  line_num,
                  kw,
                  kw + " decenter_y",
                )
                if dy.abs() > 1.0e-12 {
                  raise Bad(
                    line_num,
                    kw,
                    "decentered " + kw + " aperture is not supported",
                  )
                }
              }
              if r_max > 0.0 {
                s.clap_max = match s.clap_max {
                  Some(prev) => Some(if r_max < prev { r_max } else { prev })
                  None => Some(r_max)
                }
              }
            }
        }
      "APDX" | "APDY" =>
        if toks.length() >= 2 {
          let dv = zmx_parse_f64(toks[1], line_num, kw, "aperture decenter")
          if dv.abs() > 1.0e-12 {
            raise Bad(
              line_num,
              kw,
              "decentered surface aperture (" + kw + " != 0) is not supported",
            )
          }
        }
      "OBSC" =>
        if toks.length() >= 3 {
          let r_max = zmx_parse_f64(toks[2], line_num, kw, "OBSC max")
          if r_max.abs() > 1.0e-12 {
            raise Bad(
              line_num, kw, "central aperture obscuration (OBSC) is not supported",
            )
          }
        }
      "SQAP" | "ELAP" | "SQOB" | "ELOB" | "SPID" | "USAP" =>
        raise Bad(
          line_num,
          kw,
          "non-circular or custom aperture keyword '" +
          kw +
          "' is not supported",
        )
      "GRIN" | "GRAD" | "STAR" | "DIFF" | "HOLO" | "PHAS" =>
        raise Bad(
          line_num,
          kw,
          "unsupported non-homogeneous/diffractive/FEA keyword '" + kw + "'",
        )
      "CONI" =>
        match cur_surf {
          None => raise Bad(line_num, kw, "CONI encountered before SURF")
          Some(s) => {
            if toks.length() < 2 {
              raise Bad(line_num, kw, "CONI requires conic constant")
            }
            s.conic = zmx_parse_f64(toks[1], line_num, kw, "conic constant")
          }
        }
      "PARM" =>
        match cur_surf {
          None => raise Bad(line_num, kw, "PARM encountered before SURF")
          Some(s) => {
            if toks.length() < 3 {
              raise Bad(line_num, kw, "PARM requires <index> <value>")
            }
            let pidx = zmx_parse_i32(toks[1], line_num, kw, "PARM index")
            let pval = zmx_parse_f64(toks[2], line_num, kw, "PARM value")
            // Zemax EVENASPH convention: PARM 2 = A4, PARM 3 = A6, PARM 4 = A8, PARM 5 = A10.
            // Zero-valued PARM 1 / PARM 6..8 are routinely emitted by OpticStudio; reject non-zero unsupported terms.
            match pidx {
              2 => s.a4 = pval
              3 => s.a6 = pval
              4 => s.a8 = pval
              5 => s.a10 = pval
              _ =>
                if pval.abs() > 0.0 {
                  raise Bad(
                    line_num,
                    kw,
                    "unsupported non-zero PARM " +
                    pidx.to_string() +
                    " (supported EVENASPH terms: PARM 2..5 for A4..A10)",
                  )
                }
            }
          }
        }
      "STOP" =>
        match cur_surf {
          None => raise Bad(line_num, kw, "STOP encountered before SURF")
          Some(s) => s.is_stop = true
        }
      "DECE" =>
        match cur_surf {
          None => raise Bad(line_num, kw, "DECE encountered before SURF")
          Some(s) => {
            if toks.length() < 3 {
              raise Bad(line_num, kw, "DECE requires <dx> <dy>")
            }
            s.decenter_x = zmx_parse_f64(toks[1], line_num, kw, "decenter_x")
            s.decenter_y = zmx_parse_f64(toks[2], line_num, kw, "decenter_y")
          }
        }
      "TILT" =>
        match cur_surf {
          None => raise Bad(line_num, kw, "TILT encountered before SURF")
          Some(s) => {
            if toks.length() < 3 {
              raise Bad(line_num, kw, "TILT requires <tilt_x_deg> <tilt_y_deg>")
            }
            s.tilt_x_deg = zmx_parse_f64(toks[1], line_num, kw, "tilt_x_deg")
            s.tilt_y_deg = zmx_parse_f64(toks[2], line_num, kw, "tilt_y_deg")
          }
        }
      // Standard benign Zemax OpticStudio metadata, UI, drawing, and tolerancing keywords
      "VERS"
      | "PFIL"
      | "GCAT"
      | "RAIM"
      | "OPDX"
      | "ENVD"
      | "GFAC"
      | "TEMP"
      | "PRES"
      | "HIDE"
      | "MIRR"
      | "COAT"
      | "POLS"
      | "GSTD"
      | "SCAT"
      | "POPS"
      | "XDAT"
      | "FIMP"
      | "LANG"
      | "VDSZ"
      | "GANG"
      | "ROPD"
      | "PICT"
      | "PICB"
      | "GLRS"
      | "SLAB"
      | "MEMA"
      | "SDMA"
      | "PPAR"
      | "VPAR"
      | "FWGN"
      | "VDXN"
      | "VDYN"
      | "VCXN"
      | "VCYN"
      | "VANN"
      | "ZVDX"
      | "ZVDY"
      | "ZVCX"
      | "ZVCY"
      | "ZVAN"
      | "TCE"
      | "TCED"
      | "DMFS"
      | "PUSH"
      | "BLNK"
      | "TOL"
      | "TOLE"
      | "MOFF"
      | "CONF"
      | "GDAT"
      | "NPRO"
      | "OPDZ"
      | "EFFL"
      | "WAVL"
      | "SNET"
      | "SNAT"
      | "CHZN"
      | "PZUP"
      | "SCBD"
      | "SCOM"
      | "SUSS"
      | "SUTY"
      | "DRWR"
      | "DRAW"
      | "DFOC"
      | "IPOL"
      | "TCOC"
      | "TCOM"
      | "EDGE"
      | "OPDC"
      | "MFOQ"
      | "GOLD"
      | "GCRS"
      | "NSCD"
      | "COFN"
      | "OPTH"
      | "FLWT"
      | "SCLR"
      | "SCOL"
      | "MCOM"
      | "CLAB"
      | "CHIP"
      | "FCON"
      | "MAZH"
      | "MAZV"
      | "PRXY"
      | "SFLG"
      | "APMX"
      | "TOLF"
      | "GIND"
      | "GABB" => ()
      _ => raise Bad(line_num, kw, "unrecognized Zemax keyword '" + kw + "'")
    }
  }

  match cur_surf {
    Some(s) => mut_surfs.push(s)
    None => ()
  }

  // Validate FTYP code strictly (never silently misinterpret unsupported image-height/theodolite codes)
  if field_type != 0 && field_type != 1 && field_type != 2 {
    raise Bad(
      ftyp_line,
      "FTYP",
      "unsupported field type " +
      field_type.to_string() +
      " (supported: 0=AngleDeg, 1=ObjectHeight, 2=ParaxialImageHeight)",
    )
  }

  // Filter and sort wavelengths by WAVM index; respect FTYP active count when declared
  if wavm_seen && wav_specs.is_empty() {
    raise Bad(
      last_wavm_line, "WAVM", "at least one active wavelength with weight > 0 is required",
    )
  }
  let wavelengths : Array[WavelengthSpec] = []
  let mut primary_idx : Int32 = 0
  if wav_specs.is_empty() {
    wavelengths.push({ wavelength_um: lambda_d_um, weight: 1.0, })
    primary_idx = 0
  } else {
    let kept_idx : Array[Int32] = []
    let kept_spec : Array[WavelengthSpec] = []
    match ftyp_num_waves {
      Some(nw) => {
        for i in 0..<wav_specs.length() {
          if wav_indices[i] >= 1 && wav_indices[i] <= nw {
            kept_idx.push(wav_indices[i])
            kept_spec.push(wav_specs[i])
          }
        }
        if kept_spec.is_empty() {
          for i in 0..<wav_specs.length() {
            kept_idx.push(wav_indices[i])
            kept_spec.push(wav_specs[i])
          }
        }
      }
      None =>
        for i in 0..<wav_specs.length() {
          kept_idx.push(wav_indices[i])
          kept_spec.push(wav_specs[i])
        }
    }
    let order = Array::make(kept_spec.length(), 0)
    for i in 0..<order.length() {
      order[i] = i
    }
    for i in 1..<order.length() {
      let key = order[i]
      let mut j = i - 1
      while j >= 0 && kept_idx[order[j]] > kept_idx[key] {
        order[j + 1] = order[j]
        j -= 1
      }
      order[j + 1] = key
    }
    let mut found_primary = false
    for pos in 0..<order.length() {
      let oi = order[pos]
      wavelengths.push(kept_spec[oi])
      if kept_idx[oi] == pwav_one_based {
        primary_idx = pos
        found_primary = true
      }
    }
    if !found_primary {
      if pwav_seen {
        raise Bad(
          pwav_line,
          "PWAV",
          "primary wavelength index " +
          pwav_one_based.to_string() +
          " does not match any active wavelength",
        )
      }
      primary_idx = 0
    }
  }

  // Freeze all surfaces converted from lens units (`unit_scale`) to canonical millimeters
  let surfaces : Array[Surface] = []
  for i in 0..<mut_surfs.length() {
    if i > 0 && mut_surfs[i].is_inf_thickness {
      raise Bad(
        mut_surfs[i].inf_thickness_line,
        "DISZ",
        "INFINITY thickness is only valid on object surface SURF 0",
      )
    }
    surfaces.push(mut_surfs[i].freeze_scaled(i, unit_scale))
  }

  // Extract raw field pairs using explicit FTYP field count when declared, else up to last non-zero entry
  let raw_field_pairs : Array[(Double, Double)] = []
  let n_fields = if yfln.length() > xfln.length() {
    yfln.length()
  } else {
    xfln.length()
  }
  if n_fields == 0 {
    raw_field_pairs.push((0.0, 0.0))
  } else {
    let active = match ftyp_num_fields {
      Some(nf) => if nf <= n_fields { nf } else { n_fields }
      None => {
        let mut last_nz = 1
        for i in 0..<n_fields {
          let xv = if i < xfln.length() { xfln[i] } else { 0.0 }
          let yv = if i < yfln.length() { yfln[i] } else { 0.0 }
          if i == 0 || xv != 0.0 || yv != 0.0 {
            last_nz = i + 1
          }
        }
        last_nz
      }
    }
    for i in 0..<active {
      let xv = if i < xfln.length() { xfln[i] } else { 0.0 }
      let yv = if i < yfln.length() { yfln[i] } else { 0.0 }
      raw_field_pairs.push((xv, yv))
    }
  }

  let notes_sb = StringBuilder()
  for i in 0..<note_lines.length() {
    if i > 0 {
      notes_sb.write_char('\n')
    }
    notes_sb.write_string(note_lines[i])
  }
  let notes_str = notes_sb.to_string()

  // Resolve aperture in canonical millimeters (including FLOA Float-By-Stop-Size and OBNA)
  let prelim_fields : Array[FieldSpec] = [AngleDeg(0.0, 0.0)]
  let prelim_sys : LensSystem = {
    title,
    notes: notes_str,
    aperture: EntrancePupilDiameter(10.0),
    wavelengths,
    primary_wavelength_idx: primary_idx,
    fields: prelim_fields,
    surfaces,
  }
  let aperture : ApertureSpec = match raw_ap {
    ApEnpd(d) => EntrancePupilDiameter(d * unit_scale)
    ApFnum(fno) => ImageSpaceFNumber(fno)
    ApUnset =>
      if enpd_zero_line > 0 {
        raise Bad(
          enpd_zero_line, "ENPD", "ENPD must be positive when FLOA/FNUM/OBNA is not active",
        )
      } else {
        EntrancePupilDiameter(10.0)
      }
    ApFloatByStop(ap_line) => {
      let stop_idx = prelim_sys.stop_index()
      if stop_idx <= 0 || stop_idx >= surfaces.length() - 1 {
        raise Bad(
          ap_line, "FLOA", "Float-by-stop-size requires an interior STOP surface",
        )
      }
      let stop_sd = surfaces[stop_idx].semi_diameter
      if stop_sd <= 0.0 {
        raise Bad(
          ap_line, "FLOA", "Float-by-stop-size requires positive STOP surface DIAM",
        )
      }
      let lam_p = wavelengths[primary_idx].wavelength_um
      let indices = match signed_indices(prelim_sys, lam_p) {
        Ok(v) => v
        Err(_) =>
          raise Bad(
            ap_line, "FLOA", "failed to evaluate refractive indices for FLOA stop imaging",
          )
      }
      let m_front = if stop_idx > 1 {
        system_abcd_range(prelim_sys, indices, 1, stop_idx - 1, true)
      } else {
        abcd_identity()
      }
      if m_front.a.abs() < 1.0e-12 {
        raise Bad(
          ap_line, "FLOA", "front group is telecentric (cannot image stop to finite ENP)",
        )
      }
      EntrancePupilDiameter(2.0 * stop_sd / m_front.a.abs())
    }
    ApObna(na, ap_line) => {
      if prelim_sys.is_infinite_conjugate() {
        raise Bad(
          ap_line, "OBNA", "object-space NA requires a finite object distance on SURF 0",
        )
      }
      let stop_idx = prelim_sys.stop_index()
      if stop_idx <= 0 || stop_idx >= surfaces.length() - 1 {
        raise Bad(ap_line, "OBNA", "OBNA requires an interior STOP surface")
      }
      let lam_p = wavelengths[primary_idx].wavelength_um
      let indices = match signed_indices(prelim_sys, lam_p) {
        Ok(v) => v
        Err(_) =>
          raise Bad(
            ap_line, "OBNA", "failed to evaluate refractive indices for OBNA",
          )
      }
      let n0 = indices[0].abs()
      if na >= n0 {
        raise Bad(
          ap_line, "OBNA", "object-space NA must be less than object refractive index",
        )
      }
      let sin_u = na / n0
      let tan_u = sin_u / (1.0 - sin_u * sin_u).sqrt()
      let m_front = if stop_idx > 1 {
        system_abcd_range(prelim_sys, indices, 1, stop_idx - 1, true)
      } else {
        abcd_identity()
      }
      if m_front.a.abs() < 1.0e-12 {
        raise Bad(
          ap_line, "OBNA", "front group is telecentric (cannot locate finite ENP)",
        )
      }
      let enp_z = indices[0] * m_front.b / m_front.a
      let dist = (surfaces[0].thickness + enp_z).abs()
      if dist < 1.0e-12 {
        raise Bad(ap_line, "OBNA", "object plane coincides with entrance pupil")
      }
      EntrancePupilDiameter(2.0 * dist * tan_u)
    }
  }

  // Construct final FieldSpec array in degrees (FTYP 0) or canonical mm (FTYP 1 / converted FTYP 2)
  let fields : Array[FieldSpec] = []
  if field_type == 0 {
    for pair in raw_field_pairs {
      fields.push(AngleDeg(pair.0, pair.1))
    }
  } else if field_type == 1 {
    for pair in raw_field_pairs {
      fields.push(ObjectHeightMm(pair.0 * unit_scale, pair.1 * unit_scale))
    }
  } else {
    // FTYP 2: Paraxial Image Height (lens units -> mm) converted via exact paraxial EFL / magnification
    let parax_sys : LensSystem = { ..prelim_sys, aperture, }
    let parax = match parax_sys.paraxial_analysis() {
      Ok(p) => p
      Err(_) =>
        raise Bad(
          ftyp_line, "FTYP", "failed to solve paraxial scaling for FTYP 2 (Paraxial Image Height)",
        )
    }
    let rad2deg = 180.0 / @math.PI
    if parax.is_infinite_conjugate {
      let efl_abs = parax.efl.abs()
      if efl_abs < 1.0e-12 {
        raise Bad(ftyp_line, "FTYP", "zero EFL for FTYP 2 conversion")
      }
      for pair in raw_field_pairs {
        let hx_mm = pair.0 * unit_scale
        let hy_mm = pair.1 * unit_scale
        fields.push(
          AngleDeg(
            @math.atan(hx_mm / efl_abs) * rad2deg,
            @math.atan(hy_mm / efl_abs) * rad2deg,
          ),
        )
      }
    } else {
      let mag_abs = parax.magnification.abs()
      if mag_abs < 1.0e-12 {
        raise Bad(ftyp_line, "FTYP", "zero magnification for FTYP 2 conversion")
      }
      for pair in raw_field_pairs {
        let hx_mm = pair.0 * unit_scale
        let hy_mm = pair.1 * unit_scale
        fields.push(ObjectHeightMm(hx_mm / mag_abs, hy_mm / mag_abs))
      }
    }
  }

  {
    title,
    notes: notes_str,
    aperture,
    wavelengths,
    primary_wavelength_idx: primary_idx,
    fields,
    surfaces,
  }
}

///|
/// Strictly decode raw Zemax `.zmx` bytes supporting UTF-8 (with optional UTF-8 BOM)
/// as well as native OpticStudio UTF-16 LE (`FF FE`) and UTF-16 BE (`FE FF`) with BOM.
/// Rejects empty payloads, truncated/invalid UTF-8 or UTF-16 sequences, unpaired surrogates, and NUL bytes.
pub fn decode_zmx_bytes(raw : Bytes) -> Result[String, OpticsError] {
  let len = raw.length()
  if len == 0 {
    return Err(ParseError(0, "ENCODING", "empty .zmx byte payload"))
  }
  // UTF-16 LE BOM (FF FE) or UTF-16 BE BOM (FE FF)
  if len >= 2 &&
    (
      (raw[0] == b'\xFF' && raw[1] == b'\xFE') ||
      (raw[0] == b'\xFE' && raw[1] == b'\xFF')
    ) {
    let is_le = raw[0] == b'\xFF'
    if len % 2 != 0 {
      return Err(
        ParseError(0, "ENCODING", "invalid odd byte length for UTF-16 .zmx"),
      )
    }
    let sb = StringBuilder()
    let mut i = 2
    while i < len {
      let b0 = raw[i].to_int()
      let b1 = raw[i + 1].to_int()
      let cu = if is_le { b0 | (b1 << 8) } else { (b0 << 8) | b1 }
      i += 2
      if cu == 0 {
        return Err(
          ParseError(0, "ENCODING", "unexpected NUL code unit in UTF-16 .zmx"),
        )
      }
      if cu >= 0xD800 && cu <= 0xDBFF {
        if i + 1 >= len {
          return Err(
            ParseError(0, "ENCODING", "truncated UTF-16 high surrogate"),
          )
        }
        let lb0 = raw[i].to_int()
        let lb1 = raw[i + 1].to_int()
        let lo = if is_le { lb0 | (lb1 << 8) } else { (lb0 << 8) | lb1 }
        i += 2
        if lo < 0xDC00 || lo > 0xDFFF {
          return Err(ParseError(0, "ENCODING", "invalid UTF-16 low surrogate"))
        }
        let cp = 0x10000 + ((cu - 0xD800) << 10) + (lo - 0xDC00)
        sb.write_char(Int32::unsafe_to_char(cp))
      } else if cu >= 0xDC00 && cu <= 0xDFFF {
        return Err(ParseError(0, "ENCODING", "unpaired UTF-16 low surrogate"))
      } else {
        sb.write_char(Int32::unsafe_to_char(cu))
      }
    }
    return Ok(sb.to_string())
  }
  // Strict UTF-8 (with optional UTF-8 BOM EF BB BF)
  let mut i = if len >= 3 &&
    raw[0] == b'\xEF' &&
    raw[1] == b'\xBB' &&
    raw[2] == b'\xBF' {
    3
  } else {
    0
  }
  let sb = StringBuilder()
  while i < len {
    let b0 = raw[i].to_int()
    if b0 == 0 {
      return Err(ParseError(0, "ENCODING", "unexpected NUL byte in UTF-8 .zmx"))
    } else if b0 < 0x80 {
      sb.write_char(Int32::unsafe_to_char(b0))
      i += 1
    } else if b0 >= 0xC2 && b0 <= 0xDF {
      if i + 1 >= len {
        return Err(ParseError(0, "ENCODING", "truncated 2-byte UTF-8 sequence"))
      }
      let b1 = raw[i + 1].to_int()
      if (b1 & 0xC0) != 0x80 {
        return Err(ParseError(0, "ENCODING", "invalid UTF-8 continuation byte"))
      }
      let cp = ((b0 & 0x1F) << 6) | (b1 & 0x3F)
      sb.write_char(Int32::unsafe_to_char(cp))
      i += 2
    } else if b0 >= 0xE0 && b0 <= 0xEF {
      if i + 2 >= len {
        return Err(ParseError(0, "ENCODING", "truncated 3-byte UTF-8 sequence"))
      }
      let b1 = raw[i + 1].to_int()
      let b2 = raw[i + 2].to_int()
      if (b1 & 0xC0) != 0x80 || (b2 & 0xC0) != 0x80 {
        return Err(ParseError(0, "ENCODING", "invalid UTF-8 continuation byte"))
      }
      if (b0 == 0xE0 && b1 < 0xA0) || (b0 == 0xED && b1 >= 0xA0) {
        return Err(
          ParseError(
            0, "ENCODING", "overlong or surrogate 3-byte UTF-8 sequence",
          ),
        )
      }
      let cp = ((b0 & 0x0F) << 12) | ((b1 & 0x3F) << 6) | (b2 & 0x3F)
      sb.write_char(Int32::unsafe_to_char(cp))
      i += 3
    } else if b0 >= 0xF0 && b0 <= 0xF4 {
      if i + 3 >= len {
        return Err(ParseError(0, "ENCODING", "truncated 4-byte UTF-8 sequence"))
      }
      let b1 = raw[i + 1].to_int()
      let b2 = raw[i + 2].to_int()
      let b3 = raw[i + 3].to_int()
      if (b1 & 0xC0) != 0x80 || (b2 & 0xC0) != 0x80 || (b3 & 0xC0) != 0x80 {
        return Err(ParseError(0, "ENCODING", "invalid UTF-8 continuation byte"))
      }
      if (b0 == 0xF0 && b1 < 0x90) || (b0 == 0xF4 && b1 > 0x8F) {
        return Err(ParseError(0, "ENCODING", "out-of-range 4-byte UTF-8"))
      }
      let cp = ((b0 & 0x07) << 18) |
        ((b1 & 0x3F) << 12) |
        ((b2 & 0x3F) << 6) |
        (b3 & 0x3F)
      sb.write_char(Int32::unsafe_to_char(cp))
      i += 4
    } else {
      return Err(
        ParseError(0, "ENCODING", "invalid UTF-8 lead byte 0x" + b0.to_string()),
      )
    }
  }
  Ok(sb.to_string())
}

///|
/// Parse raw Zemax `.zmx` bytes (UTF-8, UTF-8 BOM, or OpticStudio UTF-16 LE/BE with BOM)
/// directly into a validated canonical-millimeter `LensSystem`.
pub fn LensSystem::from_zmx_bytes(
  raw : Bytes,
) -> Result[LensSystem, OpticsError] {
  match decode_zmx_bytes(raw) {
    Err(e) => Err(e)
    Ok(text) => LensSystem::from_zmx(text)
  }
}

///|
/// Parse a Zemax `.zmx` sequential optical prescription into a validated `LensSystem`
/// normalized to canonical millimeters (automatically converting `UNIT` CM / IN / METER).
pub fn LensSystem::from_zmx(text : String) -> Result[LensSystem, OpticsError] {
  let sys = parse_zmx_inner(text) catch {
    Bad(line, kw, msg) => return Err(ParseError(line, kw, msg))
  }
  match sys.validate() {
    Ok(_) => Ok(sys)
    Err(e) => Err(e)
  }
}
