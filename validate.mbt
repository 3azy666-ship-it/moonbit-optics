///|
/// Validate physical, geometric, and optical consistency of a `LensSystem`.
pub fn LensSystem::validate(self : LensSystem) -> Result[Unit, OpticsError] {
  let n_surf = self.surfaces.length()
  if n_surf < 3 {
    return Err(
      ValidationError(
        0,
        "optical system requires at least 3 surfaces (object, optical surface, image); got " +
        n_surf.to_string(),
      ),
    )
  }
  match self.aperture {
    EntrancePupilDiameter(d) =>
      if d <= 0.0 || !d.is_finite() {
        return Err(
          ValidationError(0, "entrance pupil diameter must be positive finite"),
        )
      }
    ImageSpaceFNumber(fno) =>
      if fno <= 0.0 || !fno.is_finite() {
        return Err(
          ValidationError(0, "image-space F-number must be positive finite"),
        )
      }
  }
  if self.wavelengths.is_empty() {
    return Err(ValidationError(0, "at least one wavelength is required"))
  }
  if self.primary_wavelength_idx < 0 ||
    self.primary_wavelength_idx >= self.wavelengths.length() {
    return Err(
      ValidationError(
        0,
        "primary wavelength index out of bounds: " +
        self.primary_wavelength_idx.to_string(),
      ),
    )
  }
  for w in self.wavelengths {
    if !w.wavelength_um.is_finite() ||
      w.wavelength_um < 0.15 ||
      w.wavelength_um > 20.0 {
      return Err(
        ValidationError(
          0,
          "wavelength out of physical optical range [0.15, 20.0] um: " +
          w.wavelength_um.to_string(),
        ),
      )
    }
    if !w.weight.is_finite() || w.weight <= 0.0 {
      return Err(
        ValidationError(0, "wavelength weight must be positive finite"),
      )
    }
  }
  if self.fields.is_empty() {
    return Err(
      ValidationError(0, "at least one field specification is required"),
    )
  }
  for f in self.fields {
    match f {
      AngleDeg(hx, hy) =>
        if !hx.is_finite() ||
          !hy.is_finite() ||
          hx.abs() >= 89.0 ||
          hy.abs() >= 89.0 {
          return Err(
            ValidationError(
              0, "field angles must be finite and within (-89, 89) deg",
            ),
          )
        }
      ObjectHeightMm(ox, oy) =>
        if !ox.is_finite() || !oy.is_finite() {
          return Err(ValidationError(0, "object heights must be finite"))
        }
    }
  }

  let mut stop_count : Int32 = 0
  let mut prop_sign = 1.0
  for i in 0..<n_surf {
    let s = self.surfaces[i]
    if !s.curvature.is_finite() {
      return Err(ValidationError(i, "non-finite surface curvature"))
    }
    if !s.thickness.is_finite() {
      return Err(ValidationError(i, "non-finite surface thickness"))
    }
    if i > 0 && i < n_surf - 1 && s.thickness.abs() >= 1.0e9 {
      return Err(
        ValidationError(
          i, "interior optical surface cannot have infinite thickness",
        ),
      )
    }
    if !s.conic.is_finite() {
      return Err(ValidationError(i, "non-finite conic constant"))
    }
    if !s.semi_diameter.is_finite() || s.semi_diameter < 0.0 {
      return Err(
        ValidationError(i, "surface semi-diameter must be non-negative finite"),
      )
    }
    if !s.decenter_x.is_finite() ||
      !s.decenter_y.is_finite() ||
      !s.tilt_x_deg.is_finite() ||
      !s.tilt_y_deg.is_finite() {
      return Err(ValidationError(i, "non-finite surface tilt or decenter"))
    }
    match s.surface_type {
      Standard => ()
      EvenAsphere(a4, a6, a8, a10) =>
        if !a4.is_finite() ||
          !a6.is_finite() ||
          !a8.is_finite() ||
          !a10.is_finite() {
          return Err(ValidationError(i, "non-finite even asphere coefficient"))
        }
    }
    if s.is_stop {
      if i == 0 || i == n_surf - 1 {
        return Err(
          ValidationError(i, "aperture stop cannot be object or image surface"),
        )
      }
      stop_count += 1
    }
    match s.glass {
      Air => ()
      Mirror => prop_sign = -prop_sign
      ModelGlass(_, nd, vd) => {
        if !nd.is_finite() || nd < 1.0 || !vd.is_finite() || vd < 0.0 {
          return Err(
            ValidationError(
              i, "model glass requires finite nd >= 1.0 and vd >= 0.0",
            ),
          )
        }
        if i > 0 && i < n_surf - 1 && prop_sign * s.thickness < -1.0e-9 {
          return Err(
            ValidationError(
              i, "solid optical glass cannot have negative thickness along propagation direction",
            ),
          )
        }
      }
      Sellmeier(_, b1, b2, b3, c1, c2, c3) => {
        if !b1.is_finite() ||
          !b2.is_finite() ||
          !b3.is_finite() ||
          !c1.is_finite() ||
          !c2.is_finite() ||
          !c3.is_finite() {
          return Err(
            ValidationError(i, "non-finite Sellmeier dispersion coefficient"),
          )
        }
        if i > 0 && i < n_surf - 1 && prop_sign * s.thickness < -1.0e-9 {
          return Err(
            ValidationError(
              i, "solid optical glass cannot have negative thickness along propagation direction",
            ),
          )
        }
      }
      Catalog(name) => {
        if i > 0 && i < n_surf - 1 && prop_sign * s.thickness < -1.0e-9 {
          return Err(
            ValidationError(
              i, "solid optical glass cannot have negative thickness along propagation direction",
            ),
          )
        }
        match lookup_glass(name) {
          None => return Err(UnknownGlass(name))
          Some(entry) =>
            for w in self.wavelengths {
              if w.wavelength_um < entry.min_um * 0.85 ||
                w.wavelength_um > entry.max_um * 1.15 {
                return Err(
                  ValidationError(
                    i,
                    "wavelength " +
                    w.wavelength_um.to_string() +
                    " um is outside physical transmission band [" +
                    entry.min_um.to_string() +
                    ", " +
                    entry.max_um.to_string() +
                    "] um of catalog glass " +
                    entry.name,
                  ),
                )
              }
            }
        }
      }
    }
    for w in self.wavelengths {
      match refractive_index(s.glass, w.wavelength_um) {
        Ok(_) => ()
        Err(e) => return Err(e)
      }
    }
  }
  if stop_count != 1 {
    return Err(
      ValidationError(
        0,
        "optical system must mark exactly one interior surface as STOP; found " +
        stop_count.to_string(),
      ),
    )
  }
  Ok(())
}

///|
/// Return the primary wavelength in micrometers.
pub fn LensSystem::primary_wavelength_um(self : LensSystem) -> Double {
  self.wavelengths[self.primary_wavelength_idx].wavelength_um
}

///|
/// Return the interior surface index marked as the aperture stop (`-1` if absent).
pub fn LensSystem::stop_index(self : LensSystem) -> Int32 {
  for i in 0..<self.surfaces.length() {
    if self.surfaces[i].is_stop {
      return i
    }
  }
  -1
}

///|
/// Whether surface 0 represents an infinite object conjugate (`thickness >= 1e9 mm`).
pub fn LensSystem::is_infinite_conjugate(self : LensSystem) -> Bool {
  self.surfaces.length() > 0 && self.surfaces[0].thickness >= 1.0e9
}
