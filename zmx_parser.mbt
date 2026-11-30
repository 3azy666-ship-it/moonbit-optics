///|
priv suberror ZmxParseFault {
  Bad(Int32, String, String)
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
fn zmx_parse_f64(
  tok : String,
  line : Int32,
  kw : String,
  field : String,
) -> Double raise ZmxParseFault {
  let v = @strings.parse_double(tok) catch {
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
  mut index : Int32
  mut comment : String
  mut curvature : Double
  mut thickness : Double
  mut glass : GlassModel
  mut semi_diameter : Double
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
fn MutableSurface::default(idx : Int32) -> MutableSurface {
  {
    index: idx,
    comment: "",
    curvature: 0.0,
    thickness: 0.0,
    glass: Air,
    semi_diameter: 10.0,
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
fn MutableSurface::freeze(self : MutableSurface) -> Surface {
  let st : SurfaceType = if self.is_asphere ||
    self.a4 != 0.0 ||
    self.a6 != 0.0 ||
    self.a8 != 0.0 ||
    self.a10 != 0.0 {
    EvenAsphere(self.a4, self.a6, self.a8, self.a10)
  } else {
    Standard
  }
  {
    index: self.index,
    comment: self.comment,
    curvature: self.curvature,
    thickness: self.thickness,
    glass: self.glass,
    semi_diameter: self.semi_diameter,
    conic: self.conic,
    surface_type: st,
    is_stop: self.is_stop,
    decenter_x: self.decenter_x,
    decenter_y: self.decenter_y,
    tilt_x_deg: self.tilt_x_deg,
    tilt_y_deg: self.tilt_y_deg,
  }
}

///|
fn parse_zmx_inner(text : String) -> LensSystem raise ZmxParseFault {
  let lines = zmx_split_lines(text)
  let mut title = "Untitled Optical System"
  let note_lines : Array[String] = []
  let mut aperture : ApertureSpec = EntrancePupilDiameter(10.0)
  let wav_indices : Array[Int32] = []
  let wav_specs : Array[WavelengthSpec] = []
  let mut pwav_one_based : Int32 = 1
  let mut field_type : Int32 = 0 // 0 = AngleDeg, 1 = ObjectHeightMm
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
      "NAME" => {
        let rest = zmx_rest_after_keyword(trimmed)
        if !rest.is_empty() {
          title = rest
        }
      }
      "NOTE" => {
        let rest = zmx_rest_after_keyword(trimmed)
        if !rest.is_empty() {
          // Strip optional leading note index token like `NOTE 0 text`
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
          } else {
            note_lines.push(rest)
          }
        }
      }
      "ENPD" => {
        if toks.length() < 2 {
          raise Bad(line_num, kw, "ENPD requires entrance pupil diameter in mm")
        }
        let epd = zmx_parse_f64(
          toks[1],
          line_num,
          kw,
          "entrance pupil diameter",
        )
        if epd <= 0.0 {
          raise Bad(line_num, kw, "ENPD must be positive")
        }
        aperture = EntrancePupilDiameter(epd)
      }
      "FNUM" | "WFNO" => {
        if toks.length() < 2 {
          raise Bad(line_num, kw, "FNUM requires positive image-space F-number")
        }
        let fno = zmx_parse_f64(toks[1], line_num, kw, "image-space F-number")
        if fno <= 0.0 {
          raise Bad(line_num, kw, "FNUM must be positive")
        }
        aperture = ImageSpaceFNumber(fno)
      }
      "WAVM" => {
        if toks.length() < 3 {
          raise Bad(
            line_num, kw, "WAVM requires <index> <wavelength_um> [weight]",
          )
        }
        let widx = zmx_parse_i32(toks[1], line_num, kw, "wavelength index")
        let lam = zmx_parse_f64(toks[2], line_num, kw, "wavelength_um")
        let wt = if toks.length() >= 4 {
          zmx_parse_f64(toks[3], line_num, kw, "wavelength weight")
        } else {
          1.0
        }
        if lam <= 0.0 {
          raise Bad(line_num, kw, "wavelength must be positive")
        }
        if wt <= 0.0 {
          raise Bad(line_num, kw, "wavelength weight must be positive")
        }
        wav_indices.push(widx)
        wav_specs.push({ wavelength_um: lam, weight: wt, })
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
      }
      "FTYP" => {
        if toks.length() < 2 {
          raise Bad(line_num, kw, "FTYP requires integer field type code")
        }
        field_type = zmx_parse_i32(toks[1], line_num, kw, "field type")
      }
      "XFLN" => {
        xfln.clear()
        for ti in 1..<toks.length() {
          xfln.push(zmx_parse_f64(toks[ti], line_num, kw, "x field value"))
        }
      }
      "YFLN" => {
        yfln.clear()
        for ti in 1..<toks.length() {
          yfln.push(zmx_parse_f64(toks[ti], line_num, kw, "y field value"))
        }
      }
      "SURF" => {
        if toks.length() < 2 {
          raise Bad(line_num, kw, "SURF requires integer surface index")
        }
        let sidx = zmx_parse_i32(toks[1], line_num, kw, "surface index")
        match cur_surf {
          Some(s) => mut_surfs.push(s)
          None => ()
        }
        cur_surf = Some(MutableSurface::default(sidx))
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
              raise Bad(line_num, kw, "CURV requires curvature value (mm^-1)")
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
            } else {
              s.thickness = zmx_parse_f64(toks[1], line_num, kw, "thickness")
            }
          }
        }
      "GLAS" =>
        match cur_surf {
          None => raise Bad(line_num, kw, "GLAS encountered before SURF")
          Some(s) => {
            if toks.length() < 2 {
              raise Bad(line_num, kw, "GLAS requires medium name")
            }
            let gname = zmx_ascii_upper(toks[1])
            if gname == "AIR" || gname == "NONE" {
              s.glass = Air
            } else if gname == "MIRROR" {
              s.glass = Mirror
            } else if gname == "MODEL" {
              if toks.length() < 4 {
                raise Bad(line_num, kw, "GLAS MODEL requires <nd> <vd>")
              }
              let nd = zmx_parse_f64(toks[2], line_num, kw, "model nd")
              let vd = zmx_parse_f64(toks[3], line_num, kw, "model vd")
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
              s.glass = ModelGlass("MODEL", nd, vd)
            } else {
              match lookup_glass(toks[1]) {
                Some(entry) => s.glass = Catalog(entry.name)
                None =>
                  // Zemax fallback: if 6 tokens include nd/vd (`GLAS NAME code status nd vd`)
                  if toks.length() >= 6 {
                    let nd = zmx_parse_f64(toks[4], line_num, kw, "fallback nd")
                    let vd = zmx_parse_f64(toks[5], line_num, kw, "fallback vd")
                    s.glass = ModelGlass(toks[1], nd, vd)
                  } else {
                    s.glass = Catalog(toks[1])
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
              raise Bad(line_num, kw, "DIAM requires semi-diameter in mm")
            }
            s.semi_diameter = zmx_parse_f64(
              toks[1],
              line_num,
              kw,
              "semi-diameter",
            )
          }
        }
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
            // Zemax EVENASPH convention: PARM 2 = A4, PARM 3 = A6, PARM 4 = A8, PARM 5 = A10
            match pidx {
              2 => s.a4 = pval
              3 => s.a6 = pval
              4 => s.a8 = pval
              5 => s.a10 = pval
              _ => ()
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
              raise Bad(line_num, kw, "DECE requires <dx_mm> <dy_mm>")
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
      // Standard benign Zemax metadata keywords safely ignored
      "VERS"
      | "MODE"
      | "UNIT"
      | "FLOA"
      | "GCAT"
      | "RAIM"
      | "OPDX"
      | "ENVD"
      | "TEMP"
      | "PRES"
      | "HIDE"
      | "MIRR"
      | "COAT"
      | "CLAP"
      | "SQAP"
      | "FLAP"
      | "POLS"
      | "GSTD"
      | "SCAT"
      | "POPS"
      | "XDAT"
      | "FIMP"
      | "MNUM"
      | "LANG"
      | "VDSZ"
      | "GANG"
      | "ROPD"
      | "APOD"
      | "PICT"
      | "GLRS" => ()
      _ => raise Bad(line_num, kw, "unrecognized Zemax keyword '" + kw + "'")
    }
  }

  match cur_surf {
    Some(s) => mut_surfs.push(s)
    None => ()
  }

  // Default wavelength (Fraunhofer d-line) if none specified
  let wavelengths : Array[WavelengthSpec] = []
  let mut primary_idx : Int32 = 0
  if wav_specs.is_empty() {
    wavelengths.push({ wavelength_um: lambda_d_um, weight: 1.0, })
    primary_idx = 0
  } else {
    // Sort by WAVM index (insertion sort, small array)
    let order = Array::make(wav_specs.length(), 0)
    for i in 0..<order.length() {
      order[i] = i
    }
    for i in 1..<order.length() {
      let key = order[i]
      let mut j = i - 1
      while j >= 0 && wav_indices[order[j]] > wav_indices[key] {
        order[j + 1] = order[j]
        j -= 1
      }
      order[j + 1] = key
    }
    let mut found_primary = false
    for pos in 0..<order.length() {
      let oi = order[pos]
      wavelengths.push(wav_specs[oi])
      if wav_indices[oi] == pwav_one_based {
        primary_idx = pos
        found_primary = true
      }
    }
    if !found_primary {
      let fallback = pwav_one_based - 1
      if fallback >= 0 && fallback < wavelengths.length() {
        primary_idx = fallback
      } else {
        primary_idx = 0
      }
    }
  }

  // Construct fields
  let fields : Array[FieldSpec] = []
  let n_fields = if yfln.length() > xfln.length() {
    yfln.length()
  } else {
    xfln.length()
  }
  if n_fields == 0 {
    fields.push(AngleDeg(0.0, 0.0))
  } else {
    // Drop trailing duplicate zero padding Zemax writes in XFLN/YFLN beyond first non-zero count
    // Preserve explicit single (0,0) and all declared fields up to last non-zero (or all if user listed them)
    let mut active = 1
    for i in 0..<n_fields {
      let xv = if i < xfln.length() { xfln[i] } else { 0.0 }
      let yv = if i < yfln.length() { yfln[i] } else { 0.0 }
      if i == 0 || xv != 0.0 || yv != 0.0 {
        active = i + 1
      }
    }
    for i in 0..<active {
      let xv = if i < xfln.length() { xfln[i] } else { 0.0 }
      let yv = if i < yfln.length() { yfln[i] } else { 0.0 }
      if field_type == 1 {
        fields.push(ObjectHeightMm(xv, yv))
      } else {
        fields.push(AngleDeg(xv, yv))
      }
    }
  }

  let surfaces : Array[Surface] = []
  for i in 0..<mut_surfs.length() {
    let s = mut_surfs[i]
    s.index = i
    surfaces.push(s.freeze())
  }

  let notes_sb = StringBuilder()
  for i in 0..<note_lines.length() {
    if i > 0 {
      notes_sb.write_char('\n')
    }
    notes_sb.write_string(note_lines[i])
  }

  {
    title,
    notes: notes_sb.to_string(),
    aperture,
    wavelengths,
    primary_wavelength_idx: primary_idx,
    fields,
    surfaces,
  }
}

///|
/// Parse a Zemax `.zmx` sequential optical prescription into a validated `LensSystem`.
pub fn LensSystem::from_zmx(text : String) -> Result[LensSystem, OpticsError] {
  let sys = parse_zmx_inner(text) catch {
    Bad(line, kw, msg) => return Err(ParseError(line, kw, msg))
  }
  match sys.validate() {
    Ok(_) => Ok(sys)
    Err(e) => Err(e)
  }
}
