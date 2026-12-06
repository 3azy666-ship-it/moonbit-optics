///|
/// Serialize a `LensSystem` back into a clean, lossless Zemax `.zmx` ASCII prescription
/// that round-trips cleanly through `LensSystem::from_zmx`.
pub fn LensSystem::to_zmx(self : LensSystem) -> String {
  let sb = StringBuilder()
  sb.write_string("VERS 261130\n")
  sb.write_string("MODE SEQ\n")
  sb.write_string("NAME ")
  sb.write_string(self.title)
  sb.write_char('\n')
  if !self.notes.is_empty() {
    let line_sb = StringBuilder()
    for c in self.notes {
      if c == '\n' {
        let ln = line_sb.to_string()
        if !ln.is_empty() {
          sb.write_string("NOTE 0 ")
          sb.write_string(ln)
          sb.write_char('\n')
        }
        line_sb.reset()
      } else if c != '\r' {
        line_sb.write_char(c)
      }
    }
    let last_ln = line_sb.to_string()
    if !last_ln.is_empty() {
      sb.write_string("NOTE 0 ")
      sb.write_string(last_ln)
      sb.write_char('\n')
    }
  }
  sb.write_string("UNIT MM X W X CM MR CPMM\n")
  match self.aperture {
    EntrancePupilDiameter(d) => {
      sb.write_string("ENPD ")
      sb.write_string(d.to_string())
      sb.write_char('\n')
    }
    ImageSpaceFNumber(fno) => {
      sb.write_string("FNUM ")
      sb.write_string(fno.to_string())
      sb.write_char('\n')
    }
  }
  for i in 0..<self.wavelengths.length() {
    let w = self.wavelengths[i]
    sb.write_string("WAVM ")
    sb.write_string((i + 1).to_string())
    sb.write_char(' ')
    sb.write_string(w.wavelength_um.to_string())
    sb.write_char(' ')
    sb.write_string(w.weight.to_string())
    sb.write_char('\n')
  }
  sb.write_string("PWAV ")
  sb.write_string((self.primary_wavelength_idx + 1).to_string())
  sb.write_char('\n')

  let is_obj_height = match self.fields[0] {
    ObjectHeightMm(_, _) => true
    AngleDeg(_, _) => false
  }
  sb.write_string("FTYP ")
  sb.write_string(if is_obj_height { "1" } else { "0" })
  sb.write_char('\n')
  sb.write_string("XFLN")
  for f in self.fields {
    let x = match f {
      AngleDeg(fx, _) => fx
      ObjectHeightMm(ox, _) => ox
    }
    sb.write_char(' ')
    sb.write_string(x.to_string())
  }
  sb.write_char('\n')
  sb.write_string("YFLN")
  for f in self.fields {
    let y = match f {
      AngleDeg(_, fy) => fy
      ObjectHeightMm(_, oy) => oy
    }
    sb.write_char(' ')
    sb.write_string(y.to_string())
  }
  sb.write_char('\n')

  for i in 0..<self.surfaces.length() {
    let s = self.surfaces[i]
    sb.write_string("SURF ")
    sb.write_string(i.to_string())
    sb.write_char('\n')
    match s.surface_type {
      Standard => sb.write_string("  TYPE STANDARD\n")
      EvenAsphere(_, _, _, _) => sb.write_string("  TYPE EVENASPH\n")
    }
    if !s.comment.is_empty() {
      sb.write_string("  COMM ")
      sb.write_string(s.comment)
      sb.write_char('\n')
    }
    if s.is_stop {
      sb.write_string("  STOP\n")
    }
    sb.write_string("  CURV ")
    sb.write_string(s.curvature.to_string())
    sb.write_char('\n')
    sb.write_string("  DISZ ")
    if i == 0 && s.thickness >= 1.0e9 {
      sb.write_string("INFINITY\n")
    } else {
      sb.write_string(s.thickness.to_string())
      sb.write_char('\n')
    }
    match s.glass {
      Air => ()
      Mirror => sb.write_string("  GLAS MIRROR\n")
      Catalog(name) => {
        sb.write_string("  GLAS ")
        sb.write_string(name)
        sb.write_char('\n')
      }
      ModelGlass(_, nd, vd) => {
        sb.write_string("  GLAS MODEL ")
        sb.write_string(nd.to_string())
        sb.write_char(' ')
        sb.write_string(vd.to_string())
        sb.write_char('\n')
      }
      Sellmeier(name, b1, b2, b3, c1, c2, c3) => {
        sb.write_string("  GLAS SELLMEIER ")
        sb.write_string(name)
        sb.write_char(' ')
        sb.write_string(b1.to_string())
        sb.write_char(' ')
        sb.write_string(b2.to_string())
        sb.write_char(' ')
        sb.write_string(b3.to_string())
        sb.write_char(' ')
        sb.write_string(c1.to_string())
        sb.write_char(' ')
        sb.write_string(c2.to_string())
        sb.write_char(' ')
        sb.write_string(c3.to_string())
        sb.write_char('\n')
      }
    }
    sb.write_string("  DIAM ")
    sb.write_string(s.semi_diameter.to_string())
    sb.write_char('\n')
    if s.conic != 0.0 {
      sb.write_string("  CONI ")
      sb.write_string(s.conic.to_string())
      sb.write_char('\n')
    }
    match s.surface_type {
      Standard => ()
      EvenAsphere(a4, a6, a8, a10) => {
        if a4 != 0.0 {
          sb.write_string("  PARM 2 ")
          sb.write_string(a4.to_string())
          sb.write_char('\n')
        }
        if a6 != 0.0 {
          sb.write_string("  PARM 3 ")
          sb.write_string(a6.to_string())
          sb.write_char('\n')
        }
        if a8 != 0.0 {
          sb.write_string("  PARM 4 ")
          sb.write_string(a8.to_string())
          sb.write_char('\n')
        }
        if a10 != 0.0 {
          sb.write_string("  PARM 5 ")
          sb.write_string(a10.to_string())
          sb.write_char('\n')
        }
      }
    }
    if s.decenter_x != 0.0 || s.decenter_y != 0.0 {
      sb.write_string("  DECE ")
      sb.write_string(s.decenter_x.to_string())
      sb.write_char(' ')
      sb.write_string(s.decenter_y.to_string())
      sb.write_char('\n')
    }
    if s.tilt_x_deg != 0.0 || s.tilt_y_deg != 0.0 {
      sb.write_string("  TILT ")
      sb.write_string(s.tilt_x_deg.to_string())
      sb.write_char(' ')
      sb.write_string(s.tilt_y_deg.to_string())
      sb.write_char('\n')
    }
  }
  sb.to_string()
}
