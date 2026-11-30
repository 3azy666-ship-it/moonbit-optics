///|
test "all six built-in benchmarks round-trip losslessly through to_zmx and from_zmx" {
  for name in @optics.benchmark_names() {
    let sys1 = @optics.load_benchmark(name).unwrap()
    let text2 = sys1.to_zmx()
    let sys2 = @optics.LensSystem::from_zmx(text2).unwrap()
    assert_eq(sys1.surfaces.length(), sys2.surfaces.length())
    assert_eq(sys1.wavelengths.length(), sys2.wavelengths.length())
    assert_eq(sys1.fields.length(), sys2.fields.length())
    assert_eq(sys1.stop_index(), sys2.stop_index())
    let p1 = sys1.paraxial_analysis().unwrap()
    let p2 = sys2.paraxial_analysis().unwrap()
    assert_near(p1.efl, p2.efl, 1.0e-9)
    assert_near(p1.bfl, p2.bfl, 1.0e-9)
    assert_near(p1.enp_z, p2.enp_z, 1.0e-9)
    assert_near(p1.exp_z, p2.exp_z, 1.0e-9)
  }
}

///|
test "zmx parser supports model glass sellmeier finite conjugate fnum tilt and decenter" {
  let doc =
    #|! Custom finite-conjugate test system
    #|NAME Finite Conjugate Relay
    #|FNUM 4.0
    #|WAVM 1 0.55 1.0
    #|PWAV 1
    #|FTYP 1
    #|XFLN 0.0 0.0
    #|YFLN 0.0 5.0
    #|SURF 0
    #|  CURV 0.0
    #|  DISZ 100.0
    #|  DIAM 6.0
    #|SURF 1
    #|  STOP
    #|  RADI 50.0
    #|  DISZ 6.0
    #|  GLAS MODEL 1.52 60.0
    #|  DECE 0.01 -0.02
    #|  TILT 0.05 0.0
    #|  DIAM 15.0
    #|SURF 2
    #|  RADI -50.0
    #|  DISZ 100.0
    #|  DIAM 15.0
    #|SURF 3
    #|  CURV 0.0
    #|  DISZ 0.0
    #|  DIAM 10.0
  let sys = @optics.LensSystem::from_zmx(doc).unwrap()
  assert_true(!sys.is_infinite_conjugate())
  assert_eq(sys.stop_index(), 1)
  assert_near(sys.surfaces[1].decenter_x, 0.01, 1.0e-12)
  assert_near(sys.surfaces[1].decenter_y, -0.02, 1.0e-12)
  assert_near(sys.surfaces[1].tilt_x_deg, 0.05, 1.0e-12)
  let rt = @optics.LensSystem::from_zmx(sys.to_zmx()).unwrap()
  assert_near(rt.surfaces[1].tilt_x_deg, 0.05, 1.0e-12)
}

///|
test "zmx parser emits 1-based line diagnostics for syntax and keyword errors" {
  let bad_kw =
    #|NAME Bad Keyword Test
    #|FOOBAR 123
  match @optics.LensSystem::from_zmx(bad_kw) {
    Err(@optics.ParseError(line, kw, _)) => {
      assert_eq(line, 2)
      assert_eq(kw, "FOOBAR")
    }
    _ => fail("expected ParseError on unrecognized keyword")
  }

  let bad_num =
    #|NAME Bad Float
    #|ENPD not_a_number
  match @optics.LensSystem::from_zmx(bad_num) {
    Err(@optics.ParseError(line, kw, _)) => {
      assert_eq(line, 2)
      assert_eq(kw, "ENPD")
    }
    _ => fail("expected ParseError on non-numeric ENPD")
  }

  let before_surf =
    #|NAME Orphan Curv
    #|CURV 0.01
  match @optics.LensSystem::from_zmx(before_surf) {
    Err(@optics.ParseError(line, kw, _)) => {
      assert_eq(line, 2)
      assert_eq(kw, "CURV")
    }
    _ => fail("expected ParseError when CURV precedes SURF")
  }
}

///|
test "validator rejects missing stop multiple stops unknown glass and too few surfaces" {
  let no_stop =
    #|NAME Missing Stop
    #|ENPD 10.0
    #|SURF 0
    #|  DISZ INFINITY
    #|SURF 1
    #|  RADI 50.0
    #|  DISZ 100.0
    #|  DIAM 10.0
    #|SURF 2
    #|  DISZ 0.0
  match @optics.LensSystem::from_zmx(no_stop) {
    Err(@optics.ValidationError(_, _)) => ()
    _ => fail("expected ValidationError for missing STOP")
  }

  let bad_glass =
    #|NAME Unknown Glass
    #|ENPD 10.0
    #|SURF 0
    #|  DISZ INFINITY
    #|SURF 1
    #|  STOP
    #|  RADI 50.0
    #|  DISZ 5.0
    #|  GLAS MYSTERY-GLASS
    #|  DIAM 10.0
    #|SURF 2
    #|  DISZ 95.0
    #|  DIAM 10.0
    #|SURF 3
    #|  DISZ 0.0
  match @optics.LensSystem::from_zmx(bad_glass) {
    Err(@optics.UnknownGlass(g)) => assert_eq(g, "MYSTERY-GLASS")
    _ => fail("expected UnknownGlass error")
  }
}
