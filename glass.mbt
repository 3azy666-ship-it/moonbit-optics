///|
/// Standard Fraunhofer and laser reference wavelengths in micrometers (um).
pub let lambda_g_um : Double = 0.4358343

///|
pub let lambda_f_um : Double = 0.4861327

///|
pub let lambda_e_um : Double = 0.5460740

///|
pub let lambda_d_um : Double = 0.5875618

///|
pub let lambda_c_um : Double = 0.6562725

///|
pub let lambda_r_um : Double = 0.7065188

///|
pub let lambda_hene_um : Double = 0.6328

///|
pub let lambda_ndyag_um : Double = 1.064

///|
/// Sellmeier dispersion entry in the built-in optical glass catalog.
#derive(Debug, Eq, ToJson)
pub(all) struct GlassCatalogEntry {
  name : String
  manufacturer : String
  b1 : Double
  b2 : Double
  b3 : Double
  c1 : Double
  c2 : Double
  c3 : Double
  min_um : Double
  max_um : Double
}

///|
fn normalize_glass_key(raw : String) -> String {
  let sb = StringBuilder()
  for c in raw {
    if c == ' ' || c == '\t' || c == '\r' || c == '\n' {
      continue
    }
    if c >= 'a' && c <= 'z' {
      sb.write_char(Int32::unsafe_to_char(c.to_int() - 32))
    } else if c == '_' {
      sb.write_char('-')
    } else {
      sb.write_char(c)
    }
  }
  sb.to_string()
}

///|
/// Built-in catalog of 25 real optical glasses and UV/visible/IR optical materials
/// with published Schott AG / Malitson / Dodge / Tatian / Barnes-Piltch / Salzberg-Villa
/// 3-term Sellmeier coefficients.
pub fn catalog_glasses() -> Array[GlassCatalogEntry] {
  [
    {
      name: "N-BK7",
      manufacturer: "SCHOTT",
      b1: 1.03961212,
      b2: 0.231792344,
      b3: 1.01046945,
      c1: 0.00600069867,
      c2: 0.0200179144,
      c3: 103.560653,
      min_um: 0.30,
      max_um: 2.50,
    },
    {
      name: "N-K5",
      manufacturer: "SCHOTT",
      b1: 1.08511833,
      b2: 0.199562005,
      b3: 0.930511663,
      c1: 0.006610995,
      c2: 0.024110866,
      c3: 111.982777,
      min_um: 0.31,
      max_um: 2.50,
    },
    {
      name: "N-SK2",
      manufacturer: "SCHOTT",
      b1: 1.28189012,
      b2: 0.257738258,
      b3: 0.968186040,
      c1: 0.00727191640,
      c2: 0.0242823527,
      c3: 110.377773,
      min_um: 0.33,
      max_um: 2.50,
    },
    {
      name: "N-SK16",
      manufacturer: "SCHOTT",
      b1: 1.34317774,
      b2: 0.241144399,
      b3: 0.994317969,
      c1: 0.00704687339,
      c2: 0.0229005000,
      c3: 92.7508526,
      min_um: 0.31,
      max_um: 2.50,
    },
    {
      name: "N-LAK9",
      manufacturer: "SCHOTT",
      b1: 1.46231905,
      b2: 0.344399589,
      b3: 1.15508372,
      c1: 0.00724270156,
      c2: 0.0243353131,
      c3: 85.4686868,
      min_um: 0.33,
      max_um: 2.50,
    },
    {
      name: "N-LAF2",
      manufacturer: "SCHOTT",
      b1: 1.80984227,
      b2: 0.15729555,
      b3: 1.0930037,
      c1: 0.0101711622,
      c2: 0.0442431765,
      c3: 100.687748,
      min_um: 0.35,
      max_um: 2.50,
    },
    {
      name: "N-BAF10",
      manufacturer: "SCHOTT",
      b1: 1.58514950,
      b2: 0.143559385,
      b3: 1.08521269,
      c1: 0.00926681282,
      c2: 0.0424489805,
      c3: 105.613573,
      min_um: 0.35,
      max_um: 2.50,
    },
    {
      name: "N-FK51A",
      manufacturer: "SCHOTT",
      b1: 0.971247817,
      b2: 0.216901417,
      b3: 0.904651666,
      c1: 0.00472301995,
      c2: 0.0153575612,
      c3: 168.681330,
      min_um: 0.30,
      max_um: 2.50,
    },
    {
      name: "N-F2",
      manufacturer: "SCHOTT",
      b1: 1.39757037,
      b2: 0.159201403,
      b3: 1.26865430,
      c1: 0.00995906143,
      c2: 0.0546931752,
      c3: 119.248346,
      min_um: 0.34,
      max_um: 2.50,
    },
    {
      name: "N-SF2",
      manufacturer: "SCHOTT",
      b1: 1.47343127,
      b2: 0.163681849,
      b3: 1.36920899,
      c1: 0.0109019098,
      c2: 0.0585683687,
      c3: 127.404933,
      min_um: 0.36,
      max_um: 2.50,
    },
    {
      name: "N-SF5",
      manufacturer: "SCHOTT",
      b1: 1.52481889,
      b2: 0.187085527,
      b3: 1.42729015,
      c1: 0.0112547560,
      c2: 0.0588995392,
      c3: 129.141675,
      min_um: 0.36,
      max_um: 2.50,
    },
    {
      name: "N-SF6",
      manufacturer: "SCHOTT",
      b1: 1.77931763,
      b2: 0.338149866,
      b3: 2.08734474,
      c1: 0.0133714182,
      c2: 0.0617533621,
      c3: 174.017590,
      min_um: 0.38,
      max_um: 2.50,
    },
    {
      name: "N-SF11",
      manufacturer: "SCHOTT",
      b1: 1.73759695,
      b2: 0.313747346,
      b3: 1.89878101,
      c1: 0.0131887070,
      c2: 0.0623068142,
      c3: 155.236290,
      min_um: 0.38,
      max_um: 2.50,
    },
    {
      name: "FUSED-SILICA",
      manufacturer: "MALITSON-1965",
      b1: 0.6961663,
      b2: 0.4079426,
      b3: 0.8974794,
      c1: 0.00467914825849,
      c2: 0.01351206307396,
      c3: 97.934002537921,
      min_um: 0.21,
      max_um: 3.71,
    },
    {
      name: "CAF2",
      manufacturer: "MALITSON-1963",
      b1: 0.5675888,
      b2: 0.4710914,
      b3: 3.8484723,
      c1: 0.0025264299876,
      c2: 0.010078332803,
      c3: 1200.5559729216,
      min_um: 0.23,
      max_um: 9.70,
    },
    {
      name: "ZNSE",
      manufacturer: "TATIAN-1984",
      b1: 4.45813734,
      b2: 0.467216334,
      b3: 2.89566290,
      c1: 0.04034468055,
      c2: 0.1531711548,
      c3: 2221.8223686,
      min_um: 0.54,
      max_um: 18.2,
    },
    {
      name: "PMMA",
      manufacturer: "OPTICAL-POLYMER",
      b1: 1.1819,
      b2: 0.0,
      b3: 0.0,
      c1: 0.011313,
      c2: 0.0,
      c3: 0.0,
      min_um: 0.40,
      max_um: 1.60,
    },
    {
      name: "WATER",
      manufacturer: "DAIMON-MASUMURA-2007",
      b1: 0.5684027565,
      b2: 0.1726177391,
      b3: 0.02086189578,
      c1: 0.005101829712,
      c2: 0.01821153936,
      c3: 0.02620722293,
      min_um: 0.20,
      max_um: 1.13,
    },
    {
      name: "N-BAK4",
      manufacturer: "SCHOTT",
      b1: 1.28834642,
      b2: 0.132817724,
      b3: 0.945395373,
      c1: 0.00779980626,
      c2: 0.0315631177,
      c3: 105.965875,
      min_um: 0.33,
      max_um: 2.50,
    },
    {
      name: "N-SF57",
      manufacturer: "SCHOTT",
      b1: 1.81651371,
      b2: 0.428893641,
      b3: 1.07186278,
      c1: 0.0143704198,
      c2: 0.0592801172,
      c3: 121.419942,
      min_um: 0.40,
      max_um: 2.50,
    },
    {
      name: "N-LASF9",
      manufacturer: "SCHOTT",
      b1: 2.00029547,
      b2: 0.298926886,
      b3: 1.80691843,
      c1: 0.0121426017,
      c2: 0.0538736236,
      c3: 156.530829,
      min_um: 0.38,
      max_um: 2.50,
    },
    {
      name: "SAPPHIRE",
      manufacturer: "MALITSON-1962",
      b1: 1.4313493,
      b2: 0.65054713,
      b3: 5.3414021,
      c1: 0.0052799261,
      c2: 0.0142382647,
      c3: 325.017834,
      min_um: 0.26,
      max_um: 5.50,
    },
    {
      name: "MGF2",
      manufacturer: "DODGE-1984",
      b1: 0.48755108,
      b2: 0.39875031,
      b3: 2.3120353,
      c1: 0.0018821784,
      c2: 0.0089518885,
      c3: 566.135591,
      min_um: 0.20,
      max_um: 7.04,
    },
    {
      name: "GERMANIUM",
      manufacturer: "BARNES-PILTCH-1979",
      b1: 8.28156,
      b2: 6.72880,
      b3: 0.21307,
      c1: 0.0,
      c2: 0.44105,
      c3: 3870.1,
      min_um: 2.0,
      max_um: 14.0,
    },
    {
      name: "SILICON",
      manufacturer: "SALZBERG-VILLA-1957",
      b1: 10.6684293,
      b2: 0.0030434748,
      b3: 1.54133408,
      c1: 0.0909121927,
      c2: 1.28766018,
      c3: 1218816.0,
      min_um: 1.2,
      max_um: 14.0,
    },
  ]
}

///|
/// Look up a glass by canonical name or common Zemax/Schott alias
/// (e.g., `BK7` -> `N-BK7`, `F2` -> `N-F2`, `SK16` -> `N-SK16`, `SILICA` -> `FUSED-SILICA`).
pub fn lookup_glass(name : String) -> GlassCatalogEntry? {
  let key = normalize_glass_key(name)
  let canonical = match key {
    "BK7" | "NBK7" | "N-BK7HT" | "BK7G18" => "N-BK7"
    "K5" | "NK5" => "N-K5"
    "SK2" | "NSK2" => "N-SK2"
    "SK16" | "NSK16" => "N-SK16"
    "LAK9" | "NLAK9" => "N-LAK9"
    "LAF2" | "NLAF2" => "N-LAF2"
    "BAF10" | "NBAF10" => "N-BAF10"
    "FK51" | "FK51A" | "NFK51A" => "N-FK51A"
    "F2" | "NF2" => "N-F2"
    "SF2" | "NSF2" => "N-SF2"
    "SF5" | "NSF5" => "N-SF5"
    "SF6" | "NSF6" => "N-SF6"
    "SF11" | "NSF11" => "N-SF11"
    "SILICA"
    | "SILICA-UV"
    | "FS"
    | "UVFS"
    | "FUSEDSILICA"
    | "SIO2"
    | "QUARTZ"
    | "CORNING-7980"
    | "SUPRASIL" => "FUSED-SILICA"
    "FLUORITE" | "CA-F2" | "CALCIUM-FLUORIDE" => "CAF2"
    "MG-F2" | "MAGNESIUM-FLUORIDE" => "MGF2"
    "ZN-SE" | "ZINC-SELENIDE" => "ZNSE"
    "H2O" => "WATER"
    "BAK4" | "NBAK4" => "N-BAK4"
    "SF57" | "NSF57" => "N-SF57"
    "LASF9" | "NLASF9" => "N-LASF9"
    "AL2O3" | "SAPPHIRE-O" => "SAPPHIRE"
    "GE" => "GERMANIUM"
    "SI" => "SILICON"
    _ => key
  }
  for entry in catalog_glasses() {
    if entry.name == canonical {
      return Some(entry)
    }
  }
  None
}

///|
fn eval_sellmeier_n2(
  b1 : Double,
  b2 : Double,
  b3 : Double,
  c1 : Double,
  c2 : Double,
  c3 : Double,
  wavelength_um : Double,
) -> Result[Double, OpticsError] {
  let l2 = wavelength_um * wavelength_um
  let mut n2 = 1.0
  if b1 != 0.0 {
    let d1 = l2 - c1
    if d1.abs() < 1.0e-12 {
      return Err(
        NumericalError("sellmeier", "wavelength hits resonance pole C1"),
      )
    }
    n2 += b1 * l2 / d1
  }
  if b2 != 0.0 {
    let d2 = l2 - c2
    if d2.abs() < 1.0e-12 {
      return Err(
        NumericalError("sellmeier", "wavelength hits resonance pole C2"),
      )
    }
    n2 += b2 * l2 / d2
  }
  if b3 != 0.0 {
    let d3 = l2 - c3
    if d3.abs() < 1.0e-12 {
      return Err(
        NumericalError("sellmeier", "wavelength hits resonance pole C3"),
      )
    }
    n2 += b3 * l2 / d3
  }
  if n2 <= 0.0 || !n2.is_finite() {
    return Err(
      NumericalError(
        "sellmeier",
        "non-positive n^2 at wavelength " + wavelength_um.to_string(),
      ),
    )
  }
  Ok(n2)
}

///|
/// Compute the positive refractive index `n(lambda)` for a `GlassModel` at `wavelength_um` (um).
/// Returns `1.0` for `Air` and `Mirror` (sign inversion on reflection is handled by the optical tracer).
pub fn refractive_index(
  glass : GlassModel,
  wavelength_um : Double,
) -> Result[Double, OpticsError] {
  if wavelength_um <= 0.0 || !wavelength_um.is_finite() {
    return Err(
      ValidationError(
        0,
        "wavelength must be positive finite micrometers: " +
        wavelength_um.to_string(),
      ),
    )
  }
  match glass {
    Air | Mirror => Ok(1.0)
    Catalog(name) =>
      match lookup_glass(name) {
        None => Err(UnknownGlass(name))
        Some(g) =>
          match
            eval_sellmeier_n2(g.b1, g.b2, g.b3, g.c1, g.c2, g.c3, wavelength_um) {
            Ok(n2) => Ok(n2.sqrt())
            Err(e) => Err(e)
          }
      }
    Sellmeier(_, b1, b2, b3, c1, c2, c3) =>
      match eval_sellmeier_n2(b1, b2, b3, c1, c2, c3, wavelength_um) {
        Ok(n2) => Ok(n2.sqrt())
        Err(e) => Err(e)
      }
    ModelGlass(_, nd, vd) =>
      // Exact 2-term Cauchy dispersion calibrated to hit nd at lambda_d and (nd-1)/vd = nF - nC:
      // n(lambda) = A + B / lambda^2
      // nF - nC = B * (1/lF^2 - 1/lC^2) = (nd - 1) / vd
      if vd.abs() < 1.0e-9 {
        Ok(nd)
      } else {
        let inv_f2 = 1.0 / (lambda_f_um * lambda_f_um)
        let inv_c2 = 1.0 / (lambda_c_um * lambda_c_um)
        let inv_d2 = 1.0 / (lambda_d_um * lambda_d_um)
        let b_coeff = (nd - 1.0) / (vd * (inv_f2 - inv_c2))
        let a_coeff = nd - b_coeff * inv_d2
        let n = a_coeff + b_coeff / (wavelength_um * wavelength_um)
        if n <= 0.5 || !n.is_finite() {
          Err(NumericalError("model_glass", "non-physical refractive index"))
        } else {
          Ok(n)
        }
      }
  }
}

///|
/// Compute the chromatic dispersion derivative `dn / dlambda` (um^-1) analytically for Sellmeier
/// and Cauchy model glasses.
pub fn dispersion_dn_dlambda(
  glass : GlassModel,
  wavelength_um : Double,
) -> Result[Double, OpticsError] {
  match glass {
    Air | Mirror => Ok(0.0)
    Catalog(name) =>
      match lookup_glass(name) {
        None => Err(UnknownGlass(name))
        Some(g) =>
          dispersion_dn_dlambda(
            Sellmeier(g.name, g.b1, g.b2, g.b3, g.c1, g.c2, g.c3),
            wavelength_um,
          )
      }
    Sellmeier(_, b1, b2, b3, c1, c2, c3) =>
      match eval_sellmeier_n2(b1, b2, b3, c1, c2, c3, wavelength_um) {
        Err(e) => Err(e)
        Ok(n2) => {
          let n = n2.sqrt()
          let l = wavelength_um
          let l2 = l * l
          // d/dl [ B * l^2 / (l^2 - C) ] = -2 * B * C * l / (l^2 - C)^2
          let mut dn2_dl = 0.0
          if b1 != 0.0 {
            let d1 = l2 - c1
            dn2_dl += -2.0 * b1 * c1 * l / (d1 * d1)
          }
          if b2 != 0.0 {
            let d2 = l2 - c2
            dn2_dl += -2.0 * b2 * c2 * l / (d2 * d2)
          }
          if b3 != 0.0 {
            let d3 = l2 - c3
            dn2_dl += -2.0 * b3 * c3 * l / (d3 * d3)
          }
          Ok(dn2_dl / (2.0 * n))
        }
      }
    ModelGlass(_, nd, vd) =>
      if vd.abs() < 1.0e-9 {
        Ok(0.0)
      } else {
        let inv_f2 = 1.0 / (lambda_f_um * lambda_f_um)
        let inv_c2 = 1.0 / (lambda_c_um * lambda_c_um)
        let b_coeff = (nd - 1.0) / (vd * (inv_f2 - inv_c2))
        let l3 = wavelength_um * wavelength_um * wavelength_um
        Ok(-2.0 * b_coeff / l3)
      }
  }
}

///|
/// Group refractive index `n_g(lambda) = n(lambda) - lambda * (dn / dlambda)`.
pub fn group_index(
  glass : GlassModel,
  wavelength_um : Double,
) -> Result[Double, OpticsError] {
  match refractive_index(glass, wavelength_um) {
    Err(e) => Err(e)
    Ok(n) =>
      match dispersion_dn_dlambda(glass, wavelength_um) {
        Err(e) => Err(e)
        Ok(dn) => Ok(n - wavelength_um * dn)
      }
  }
}

///|
/// Abbe number `V_d = (n_d - 1) / (n_F - n_C)` characterizing primary glass dispersion.
pub fn abbe_number_vd(glass : GlassModel) -> Result[Double, OpticsError] {
  match glass {
    Air | Mirror => Ok(0.0)
    _ => {
      let nd = match refractive_index(glass, lambda_d_um) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      let nf = match refractive_index(glass, lambda_f_um) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      let nc = match refractive_index(glass, lambda_c_um) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      let diff = nf - nc
      if diff.abs() < 1.0e-12 {
        Ok(0.0)
      } else {
        Ok((nd - 1.0) / diff)
      }
    }
  }
}

///|
/// Relative partial dispersion `P_{g,F} = (n_g - n_F) / (n_F - n_C)` used in apochromatic design.
pub fn partial_dispersion_pgf(
  glass : GlassModel,
) -> Result[Double, OpticsError] {
  match glass {
    Air | Mirror => Ok(0.0)
    _ => {
      let ng = match refractive_index(glass, lambda_g_um) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      let nf = match refractive_index(glass, lambda_f_um) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      let nc = match refractive_index(glass, lambda_c_um) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      let diff = nf - nc
      if diff.abs() < 1.0e-12 {
        Ok(0.0)
      } else {
        Ok((ng - nf) / diff)
      }
    }
  }
}

///|
/// Human-readable canonical name for a glass medium.
pub fn glass_label(glass : GlassModel) -> String {
  match glass {
    Air => "AIR"
    Mirror => "MIRROR"
    Catalog(name) =>
      match lookup_glass(name) {
        Some(g) => g.name
        None => name
      }
    Sellmeier(name, _, _, _, _, _, _) => name
    ModelGlass(name, _, _) => name
  }
}
