///|
/// Serialize a `LensSystem` (canonically in mm) into an equivalent Zemax `.zmx` document
/// expressed in `unit_token` (`MM`, `CM`, `IN`, `METER`) with length scale `mm_per_unit`.
fn serialize_zmx_in_unit(
  sys : @optics.LensSystem,
  unit_token : String,
  mm_per_unit : Double,
) -> String {
  let s = mm_per_unit
  let s2 = s * s
  let s3 = s2 * s
  let s5 = s3 * s2
  let s7 = s5 * s2
  let s9 = s7 * s2
  let sb = StringBuilder()
  sb.write_string("VERS 261206\nMODE SEQ\nNAME ")
  sb.write_string(sys.title)
  sb.write_string("\nUNIT ")
  sb.write_string(unit_token)
  sb.write_string(" X W X CM MR CPMM\n")
  match sys.aperture {
    @optics.EntrancePupilDiameter(d) => {
      sb.write_string("ENPD ")
      sb.write_string((d / s).to_string())
      sb.write_char('\n')
    }
    @optics.ImageSpaceFNumber(fno) => {
      sb.write_string("FNUM ")
      sb.write_string(fno.to_string())
      sb.write_char('\n')
    }
  }
  for i in 0..<sys.wavelengths.length() {
    let w = sys.wavelengths[i]
    sb.write_string("WAVM ")
    sb.write_string((i + 1).to_string())
    sb.write_char(' ')
    sb.write_string(w.wavelength_um.to_string())
    sb.write_char(' ')
    sb.write_string(w.weight.to_string())
    sb.write_char('\n')
  }
  sb.write_string("PWAV ")
  sb.write_string((sys.primary_wavelength_idx + 1).to_string())
  sb.write_char('\n')
  let is_obj_height = match sys.fields[0] {
    @optics.ObjectHeightMm(_, _) => true
    @optics.AngleDeg(_, _) => false
  }
  sb.write_string("FTYP ")
  sb.write_string(if is_obj_height { "1" } else { "0" })
  sb.write_string(" 0 ")
  sb.write_string(sys.fields.length().to_string())
  sb.write_char(' ')
  sb.write_string(sys.wavelengths.length().to_string())
  sb.write_string(" 0 0 0\nXFLN")
  for f in sys.fields {
    let x = match f {
      @optics.AngleDeg(fx, _) => fx
      @optics.ObjectHeightMm(ox, _) => ox / s
    }
    sb.write_char(' ')
    sb.write_string(x.to_string())
  }
  sb.write_string("\nYFLN")
  for f in sys.fields {
    let y = match f {
      @optics.AngleDeg(_, fy) => fy
      @optics.ObjectHeightMm(_, oy) => oy / s
    }
    sb.write_char(' ')
    sb.write_string(y.to_string())
  }
  sb.write_char('\n')
  for i in 0..<sys.surfaces.length() {
    let sf = sys.surfaces[i]
    sb.write_string("SURF ")
    sb.write_string(i.to_string())
    sb.write_char('\n')
    match sf.surface_type {
      @optics.Standard => sb.write_string("  TYPE STANDARD\n")
      @optics.EvenAsphere(_, _, _, _) => sb.write_string("  TYPE EVENASPH\n")
    }
    if sf.is_stop {
      sb.write_string("  STOP\n")
    }
    sb.write_string("  CURV ")
    sb.write_string((sf.curvature * s).to_string())
    sb.write_string(" 0 0 0 0 \"\"\n")
    sb.write_string("  DISZ ")
    if i == 0 && sf.thickness >= 1.0e9 {
      sb.write_string("INFINITY\n")
    } else {
      sb.write_string((sf.thickness / s).to_string())
      sb.write_char('\n')
    }
    match sf.glass {
      @optics.Air => ()
      @optics.Mirror => sb.write_string("  GLAS MIRROR\n")
      @optics.Catalog(name) => {
        sb.write_string("  GLAS ")
        sb.write_string(name)
        sb.write_char('\n')
      }
      @optics.ModelGlass(_, nd, vd) => {
        sb.write_string("  GLAS MODEL ")
        sb.write_string(nd.to_string())
        sb.write_char(' ')
        sb.write_string(vd.to_string())
        sb.write_char('\n')
      }
      @optics.Sellmeier(name, b1, b2, b3, c1, c2, c3) => {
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
    sb.write_string((sf.semi_diameter / s).to_string())
    sb.write_char('\n')
    if sf.conic != 0.0 {
      sb.write_string("  CONI ")
      sb.write_string(sf.conic.to_string())
      sb.write_char('\n')
    }
    match sf.surface_type {
      @optics.Standard => ()
      @optics.EvenAsphere(a4, a6, a8, a10) => {
        if a4 != 0.0 {
          sb.write_string("  PARM 2 ")
          sb.write_string((a4 * s3).to_string())
          sb.write_char('\n')
        }
        if a6 != 0.0 {
          sb.write_string("  PARM 3 ")
          sb.write_string((a6 * s5).to_string())
          sb.write_char('\n')
        }
        if a8 != 0.0 {
          sb.write_string("  PARM 4 ")
          sb.write_string((a8 * s7).to_string())
          sb.write_char('\n')
        }
        if a10 != 0.0 {
          sb.write_string("  PARM 5 ")
          sb.write_string((a10 * s9).to_string())
          sb.write_char('\n')
        }
      }
    }
    if sf.decenter_x != 0.0 || sf.decenter_y != 0.0 {
      sb.write_string("  DECE ")
      sb.write_string((sf.decenter_x / s).to_string())
      sb.write_char(' ')
      sb.write_string((sf.decenter_y / s).to_string())
      sb.write_char('\n')
    }
    if sf.tilt_x_deg != 0.0 || sf.tilt_y_deg != 0.0 {
      sb.write_string("  TILT ")
      sb.write_string(sf.tilt_x_deg.to_string())
      sb.write_char(' ')
      sb.write_string(sf.tilt_y_deg.to_string())
      sb.write_char('\n')
    }
  }
  sb.to_string()
}

///|
test "equivalent CM, IN, and METER Zemax prescriptions yield identical EFL, Seidel, spot, and wavefront across all 7 benchmarks" {
  let units : Array[(String, Double)] = [
    ("CM", 10.0),
    ("IN", 25.4),
    ("METER", 1000.0),
  ]
  for name in @optics.benchmark_names() {
    let sys_mm = @optics.load_benchmark(name).unwrap()
    let p_mm = sys_mm.paraxial_analysis().unwrap()
    let s_mm = sys_mm.compute_seidel().unwrap()
    let sp_mm = sys_mm.compute_spot_diagram(rings=3).unwrap()
    let wf_mm = sys_mm.compute_wavefront(0, grid_size=15).unwrap()
    for u in units {
      let (utok, scale) = u
      let zmx_u = serialize_zmx_in_unit(sys_mm, utok, scale)
      let sys_u = @optics.LensSystem::from_zmx(zmx_u).unwrap()
      let p_u = sys_u.paraxial_analysis().unwrap()
      let s_u = sys_u.compute_seidel().unwrap()
      let sp_u = sys_u.compute_spot_diagram(rings=3).unwrap()
      let wf_u = sys_u.compute_wavefront(0, grid_size=15).unwrap()
      let cert_u = sys_u.audit_system().unwrap()
      assert_true(cert_u.certified)
      assert_true((p_mm.efl - p_u.efl).abs() < 1.0e-9)
      assert_true((p_mm.bfl - p_u.bfl).abs() < 1.0e-9)
      assert_true((p_mm.enp_diameter - p_u.enp_diameter).abs() < 1.0e-9)
      assert_true((p_mm.enp_z - p_u.enp_z).abs() < 1.0e-9)
      assert_true((p_mm.exp_z - p_u.exp_z).abs() < 1.0e-9)
      assert_true((p_mm.working_f_number - p_u.working_f_number).abs() < 1.0e-9)
      assert_true((s_mm.sum_s1 - s_u.sum_s1).abs() < 1.0e-9)
      assert_true((s_mm.sum_s2 - s_u.sum_s2).abs() < 1.0e-9)
      assert_true((s_mm.sum_s3 - s_u.sum_s3).abs() < 1.0e-9)
      assert_true((s_mm.sum_s4 - s_u.sum_s4).abs() < 1.0e-9)
      assert_true((s_mm.sum_cl - s_u.sum_cl).abs() < 1.0e-9)
      assert_true(
        (sp_mm.mean_rms_radius_mm - sp_u.mean_rms_radius_mm).abs() < 1.0e-9,
      )
      assert_true((wf_mm.strehl_exact - wf_u.strehl_exact).abs() < 1.0e-9)
    }
  }
}

///|
test "real OpticStudio ZMX export with BOM, CM units, zero-weight WAVM slots, metadata, Ohara/model glass, DIAM 0, and FLOA imports reliably" {
  let opticstudio_zmx = "\u{FEFF}" +
    "VERS 190513 80 36214 L108700\n" +
    "MODE SEQ\n" +
    "NAME OpticStudio CM Doublet Export\n" +
    "PFIL 0 0 0\n" +
    "NOTE 0\n" +
    "NOTE 4 Exported in centimeter lens units\n" +
    "FLOA\n" +
    "ENPD 0\n" +
    "ENVD 2.0E+001 1.0E+000 0\n" +
    "GFAC 0 0\n" +
    "GCAT SCHOTT OHARA\n" +
    "RAIM 0 0 1 1 0 0 0 0\n" +
    "SDMA 0 1 0\n" +
    "FTYP 0 0 3 3 0 0 0\n" +
    "ROPD 2\n" +
    "PICB 1\n" +
    "XFLN 0 0 0 0 0 0 0 0 0 0 0 0\n" +
    "YFLN 0 1 2 0 0 0 0 0 0 0 0 0\n" +
    "FWGN 1 1 1 1 1 1 1 1 1 1 1 1\n" +
    "VDXN 0 0 0 0 0 0 0 0 0 0 0 0\n" +
    "VDYN 0 0 0 0 0 0 0 0 0 0 0 0\n" +
    "VCXN 0 0 0 0 0 0 0 0 0 0 0 0\n" +
    "VCYN 0 0 0 0 0 0 0 0 0 0 0 0\n" +
    "VANN 0 0 0 0 0 0 0 0 0 0 0 0\n" +
    "WAVM 1 0.4861327 1\n" +
    "WAVM 2 0.5875618 1\n" +
    "WAVM 3 0.6562725 1\n" +
    "WAVM 4 0.55 0\n" +
    "WAVM 5 0.55 0\n" +
    "PWAV 2\n" +
    "MNUM 1 1\n" +
    "AFOC 0\n" +
    "TELE 0\n" +
    "APOD 0 0\n" +
    "UNIT CM X W X CM MR CPMM\n" +
    "SURF 0\n" +
    "  TYPE STANDARD\n" +
    "  CURV 0.0 0 0 0 0 \"\"\n" +
    "  HIDE 0 0 0 0 0 0 0 0 0 0\n" +
    "  MIRR 2 0\n" +
    "  SLAB 1\n" +
    "  DISZ INFINITY\n" +
    "  DIAM 0 1 0 0 1 \"\"\n" +
    "  POPS 0 0 0 0 0 0 0 0 1 1 1 1 0 0 0 0\n" +
    "SURF 1\n" +
    "  STOP\n" +
    "  TYPE STANDARD\n" +
    "  COMM Front Crown\n" +
    "  RADI +6.15\n" +
    "  HIDE 0 0 0 0 0 0 0 0 0 0\n" +
    "  MIRR 2 0\n" +
    "  SLAB 2\n" +
    "  DISZ .6\n" +
    "  GLAS S-BSL7 0 0 1.51633 64.14 0 0 0 0 0 0\n" +
    "  DIAM 1.0 1 0 0 1 \"\"\n" +
    "  CLAP 0 1.0\n" +
    "  MEMA 1.2 0 0 0 1 \"\"\n" +
    "  COAT I.99\n" +
    "  PARM 1 0\n" +
    "  TCE 7.1\n" +
    "SURF 2\n" +
    "  TYPE STANDARD\n" +
    "  RADI -4.45\n" +
    "  DISZ .3\n" +
    "  GLAS ___BLANK 1 0 1.62004 36.37 0 0 0 0 0 0\n" +
    "  DIAM 0\n" +
    "  SLAB 3\n" +
    "SURF 3\n" +
    "  TYPE STANDARD\n" +
    "  CURV -7.45D-02 0 0 0 0 \"\"\n" +
    "  DISZ 9.65\n" +
    "  DIAM 0\n" +
    "  SLAB 4\n" +
    "SURF 4\n" +
    "  TYPE STANDARD\n" +
    "  CURV 0.\n" +
    "  DISZ 0.\n" +
    "  DIAM 0\n" +
    "  SLAB 5\n"

  let sys = @optics.LensSystem::from_zmx(opticstudio_zmx).unwrap()
  assert_eq(sys.wavelengths.length(), 3)
  assert_eq(sys.primary_wavelength_idx, 1)
  assert_eq(sys.fields.length(), 3)
  assert_eq(sys.surfaces.length(), 5)
  // FLOA with STOP DIAM 1.0 cm => ENPD = 20.0 mm
  let p = sys.paraxial_analysis().unwrap()
  assert_true((p.enp_diameter - 20.0).abs() < 1.0e-11)
  // Doublet in CM (~10 cm focal length) must convert cleanly to ~100 mm EFL (NOT ~10 mm!)
  assert_true(p.efl > 90.0 && p.efl < 115.0)
  let snap = sys.analyze(spot_rings=3, mtf_fft_size=32).unwrap()
  assert_true(snap.audit.certified)
  // Layout SVG handles DIAM 0 auto-aperture surfaces without collapsing
  let svg = @optics.render_layout_svg(sys)
  assert_true(svg.has_prefix("<svg "))
}

///|
test "FLOA, OBNA, and FTYP 2 (Paraxial Image Height) produce exact paraxial apertures and image heights" {
  // 1. FLOA on internal-stop Cooke triplet in CM units recovers exact ENPD = 12.5 mm
  let cooke = @optics.load_benchmark("cooke_triplet").unwrap()
  let cooke_p = cooke.paraxial_analysis().unwrap()
  let stop_r_mm = cooke
    .paraxial_stop_radius(cooke.primary_wavelength_um())
    .unwrap()
  let surfs = cooke.surfaces.copy()
  let stop_i = cooke.stop_index()
  surfs[stop_i] = { ..surfs[stop_i], semi_diameter: stop_r_mm, }
  let cooke_exact_stop : @optics.LensSystem = { ..cooke, surfaces: surfs, }
  let zmx_cm = serialize_zmx_in_unit(cooke_exact_stop, "CM", 10.0)
  let zmx_floa = zmx_cm.replace(old="ENPD ", new="FLOA\n! orig ENPD ")
  let sys_floa = @optics.LensSystem::from_zmx(zmx_floa).unwrap()
  let p_floa = sys_floa.paraxial_analysis().unwrap()
  assert_true((p_floa.enp_diameter - cooke_p.enp_diameter).abs() < 1.0e-9)
  assert_true((p_floa.efl - cooke_p.efl).abs() < 1.0e-9)

  // 2. FLOA on finite-conjugate relay (internal stop at surf 5) in CM units
  let relay = @optics.load_benchmark("finite_relay").unwrap()
  let relay_p = relay.paraxial_analysis().unwrap()
  let r_stop_mm = relay
    .paraxial_stop_radius(relay.primary_wavelength_um())
    .unwrap()
  let r_surfs = relay.surfaces.copy()
  let r_si = relay.stop_index()
  r_surfs[r_si] = { ..r_surfs[r_si], semi_diameter: r_stop_mm, }
  let relay_exact : @optics.LensSystem = { ..relay, surfaces: r_surfs, }
  let relay_cm = serialize_zmx_in_unit(relay_exact, "CM", 10.0)
  let relay_floa = relay_cm.replace(old="ENPD ", new="FLOA\n! orig ENPD ")
  let sys_r_floa = @optics.LensSystem::from_zmx(relay_floa).unwrap()
  let pr_floa = sys_r_floa.paraxial_analysis().unwrap()
  assert_true((pr_floa.enp_diameter - relay_p.enp_diameter).abs() < 1.0e-9)
  assert_true((pr_floa.magnification - relay_p.magnification).abs() < 1.0e-9)

  // 3. OBNA on finite-conjugate relay matches exact object NA
  let na_target = 0.08
  let relay_obna = relay_cm.replace(
    old="ENPD ",
    new="OBNA " + na_target.to_string() + "\n! orig ENPD ",
  )
  let sys_obna = @optics.LensSystem::from_zmx(relay_obna).unwrap()
  let p_obna = sys_obna.paraxial_analysis().unwrap()
  // For 1:1 symmetric relay (|m| = 1), paraxial image NA == tan(asin(na)) ~ na / sqrt(1 - na^2)
  let expected_tan = na_target / (1.0 - na_target * na_target).sqrt()
  assert_true((p_obna.image_na - expected_tan).abs() < 1.0e-9)

  // 4. FTYP 2 (Paraxial Image Height = 1.0 cm = 10.0 mm) on paraxially focused Fraunhofer doublet in CM units
  let doub = @optics.load_benchmark("fraunhofer_doublet")
    .unwrap()
    .solve_paraxial_focus()
    .unwrap()
  let doub_cm = serialize_zmx_in_unit(doub, "CM", 10.0)
  let doub_ftyp2 = doub_cm
    .replace(old="FTYP 0 0 3 3 0 0 0", new="FTYP 2 0 2 3 0 0 0")
    .replace(old="YFLN 0 1.5 3", new="YFLN 0 1.0")
    .replace(old="XFLN 0 0 0", new="XFLN 0 0")
  let sys_f2 = @optics.LensSystem::from_zmx(doub_ftyp2).unwrap()
  let p_f2 = sys_f2.paraxial_analysis().unwrap()
  assert_true((p_f2.paraxial_image_height.abs() - 10.0).abs() < 1.0e-9)
}

///|
test "zmx parser strictly rejects unsupported units, modes, field types, obscurations, and non-zero unsupported PARMs" {
  let base_zmx = @optics.benchmark_zmx("fraunhofer_doublet").unwrap()

  // Unsupported UNIT
  let bad_unit = "UNIT FURLONG X W X CM MR CPMM\n" + base_zmx
  match @optics.LensSystem::from_zmx(bad_unit) {
    Err(@optics.ParseError(_, kw, _)) => assert_eq(kw, "UNIT")
    _ => fail("expected ParseError on unsupported UNIT")
  }

  // Non-sequential MODE NSC
  let bad_mode = base_zmx.replace(old="MODE SEQ", new="MODE NSC")
  match @optics.LensSystem::from_zmx(bad_mode) {
    Err(@optics.ParseError(_, kw, _)) => assert_eq(kw, "MODE")
    _ => fail("expected ParseError on MODE NSC")
  }

  // Afocal mode AFOC 1
  match @optics.LensSystem::from_zmx("AFOC 1\n" + base_zmx) {
    Err(@optics.ParseError(_, kw, _)) => assert_eq(kw, "AFOC")
    _ => fail("expected ParseError on AFOC 1")
  }

  // Telecentric mode TELE 1
  match @optics.LensSystem::from_zmx("TELE 1\n" + base_zmx) {
    Err(@optics.ParseError(_, kw, _)) => assert_eq(kw, "TELE")
    _ => fail("expected ParseError on TELE 1")
  }

  // Multi-configuration MNUM 3 1
  match @optics.LensSystem::from_zmx("MNUM 3 1\n" + base_zmx) {
    Err(@optics.ParseError(_, kw, _)) => assert_eq(kw, "MNUM")
    _ => fail("expected ParseError on MNUM > 1")
  }

  // Unsupported FTYP 3 (Real Image Height)
  let bad_ftyp = base_zmx.replace(old="FTYP 0", new="FTYP 3")
  match @optics.LensSystem::from_zmx(bad_ftyp) {
    Err(@optics.ParseError(_, kw, _)) => assert_eq(kw, "FTYP")
    _ => fail("expected ParseError on FTYP 3")
  }

  // Annular CLAP inner obscuration (min > 0)
  let bad_clap = base_zmx.replace(old="STOP", new="STOP\n  CLAP 3.0 12.0")
  match @optics.LensSystem::from_zmx(bad_clap) {
    Err(@optics.ParseError(_, kw, _)) => assert_eq(kw, "CLAP")
    _ => fail("expected ParseError on annular CLAP")
  }

  // Central obscuration OBSC
  let bad_obsc = base_zmx.replace(old="STOP", new="STOP\n  OBSC 0 4.0")
  match @optics.LensSystem::from_zmx(bad_obsc) {
    Err(@optics.ParseError(_, kw, _)) => assert_eq(kw, "OBSC")
    _ => fail("expected ParseError on OBSC")
  }

  // Non-circular aperture SQAP
  let bad_sqap = base_zmx.replace(old="STOP", new="STOP\n  SQAP 10 10")
  match @optics.LensSystem::from_zmx(bad_sqap) {
    Err(@optics.ParseError(_, kw, _)) => assert_eq(kw, "SQAP")
    _ => fail("expected ParseError on SQAP")
  }

  // Non-zero unsupported EVENASPH PARM 1 (A2) and PARM 6 (A12)
  let bad_p1 = base_zmx.replace(old="STOP", new="STOP\n  PARM 1 1e-4")
  match @optics.LensSystem::from_zmx(bad_p1) {
    Err(@optics.ParseError(_, kw, _)) => assert_eq(kw, "PARM")
    _ => fail("expected ParseError on non-zero PARM 1")
  }
  let bad_p6 = base_zmx.replace(old="STOP", new="STOP\n  PARM 6 1e-12")
  match @optics.LensSystem::from_zmx(bad_p6) {
    Err(@optics.ParseError(_, kw, _)) => assert_eq(kw, "PARM")
    _ => fail("expected ParseError on non-zero PARM 6")
  }

  // All-zero-weight WAVM
  let zero_wav =
    #|NAME Zero Weight Wave
    #|ENPD 10.0
    #|WAVM 1 0.55 0
    #|SURF 0
    #|  DISZ INFINITY
    #|SURF 1
    #|  STOP
    #|  RADI 50.0
    #|  DISZ 50.0
    #|SURF 2
    #|  DISZ 0.0
  match @optics.LensSystem::from_zmx(zero_wav) {
    Err(@optics.ParseError(_, kw, _)) => assert_eq(kw, "WAVM")
    _ => fail("expected ParseError when all WAVM weights are zero")
  }

  // Lone dot float must not silently become 0.0
  let bad_dot = base_zmx.replace(old="CURV 0.0096963307", new="CURV .")
  match @optics.LensSystem::from_zmx(bad_dot) {
    Err(@optics.ParseError(_, kw, _)) => assert_eq(kw, "CURV")
    _ => fail("expected ParseError on lone dot float")
  }
}
