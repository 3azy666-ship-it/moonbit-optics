///|
fn assert_near(actual : Double, expected : Double, tol : Double) -> Unit raise {
  let diff = (actual - expected).abs()
  if !diff.is_finite() || diff > tol {
    fail(
      "expected " +
      expected.to_string() +
      " (+/- " +
      tol.to_string() +
      "), got " +
      actual.to_string() +
      " (diff=" +
      diff.to_string() +
      ")",
    )
  }
}

///|
test "schott and malitson catalog refractive indices match published datasheets" {
  let nbk7 = @optics.Catalog("N-BK7")
  assert_near(
    @optics.refractive_index(nbk7, @optics.lambda_d_um).unwrap(),
    1.516800,
    1.0e-5,
  )
  assert_near(@optics.abbe_number_vd(nbk7).unwrap(), 64.17, 0.05)

  let nf2 = @optics.Catalog("N-F2")
  assert_near(
    @optics.refractive_index(nf2, @optics.lambda_d_um).unwrap(),
    1.62005,
    1.0e-4,
  )
  assert_near(@optics.abbe_number_vd(nf2).unwrap(), 36.43, 0.1)

  let nsk16 = @optics.Catalog("N-SK16")
  assert_near(
    @optics.refractive_index(nsk16, @optics.lambda_d_um).unwrap(),
    1.62041,
    1.0e-5,
  )
  assert_near(@optics.abbe_number_vd(nsk16).unwrap(), 60.32, 0.05)

  let nsf6 = @optics.Catalog("N-SF6")
  assert_near(
    @optics.refractive_index(nsf6, @optics.lambda_d_um).unwrap(),
    1.80518,
    1.0e-5,
  )
  assert_near(@optics.abbe_number_vd(nsf6).unwrap(), 25.36, 0.05)

  let nfk51a = @optics.Catalog("N-FK51A")
  assert_near(
    @optics.refractive_index(nfk51a, @optics.lambda_d_um).unwrap(),
    1.48656,
    1.0e-5,
  )
  assert_near(@optics.abbe_number_vd(nfk51a).unwrap(), 84.47, 0.1)

  let fs = @optics.Catalog("FUSED-SILICA")
  assert_near(
    @optics.refractive_index(fs, @optics.lambda_d_um).unwrap(),
    1.458464,
    1.0e-5,
  )
  assert_near(@optics.abbe_number_vd(fs).unwrap(), 67.82, 0.1)

  let caf2 = @optics.Catalog("CAF2")
  assert_near(
    @optics.refractive_index(caf2, @optics.lambda_d_um).unwrap(),
    1.433849,
    1.0e-5,
  )
  assert_near(@optics.abbe_number_vd(caf2).unwrap(), 95.0, 0.3)
}

///|
test "glass aliases normalize case and resolve identically to canonical names" {
  let pairs : Array[(String, String)] = [
    ("bk7", "N-BK7"),
    ("BK7", "N-BK7"),
    ("f2", "N-F2"),
    ("sk16", "N-SK16"),
    ("silica", "FUSED-SILICA"),
    ("fused_silica", "FUSED-SILICA"),
    ("fluorite", "CAF2"),
    ("h2o", "WATER"),
  ]
  for pair in pairs {
    let (alias_name, canon) = pair
    let n1 = @optics.refractive_index(@optics.Catalog(alias_name), 0.5875618).unwrap()
    let n2 = @optics.refractive_index(@optics.Catalog(canon), 0.5875618).unwrap()
    assert_near(n1, n2, 1.0e-15)
  }
}

///|
test "analytical sellmeier dispersion derivative and group index match central differences" {
  let glasses : Array[@optics.GlassModel] = [
    @optics.Catalog("N-BK7"),
    @optics.Catalog("N-SF11"),
    @optics.Catalog("FUSED-SILICA"),
    @optics.ModelGlass("CUSTOM", 1.55, 50.0),
  ]
  let lam = 0.5875618
  let h = 1.0e-6
  for g in glasses {
    let dn_analytic = @optics.dispersion_dn_dlambda(g, lam).unwrap()
    let np = @optics.refractive_index(g, lam + h).unwrap()
    let nm = @optics.refractive_index(g, lam - h).unwrap()
    let dn_num = (np - nm) / (2.0 * h)
    assert_near(dn_analytic, dn_num, 1.0e-7)
    // Normal dispersion in visible band: dn/dlambda < 0 so group index > phase index
    assert_true(dn_analytic < 0.0)
    let ng = @optics.group_index(g, lam).unwrap()
    let n0 = @optics.refractive_index(g, lam).unwrap()
    assert_true(ng > n0)
    assert_near(ng, n0 - lam * dn_analytic, 1.0e-14)
  }
}

///|
test "model glass hits specified nd and abbe number vd exactly" {
  let mg = @optics.ModelGlass("TEST-GLASS", 1.625, 42.5)
  assert_near(
    @optics.refractive_index(mg, @optics.lambda_d_um).unwrap(),
    1.625,
    1.0e-14,
  )
  assert_near(@optics.abbe_number_vd(mg).unwrap(), 42.5, 1.0e-11)
  let pgf = @optics.partial_dispersion_pgf(@optics.Catalog("N-BK7")).unwrap()
  assert_true(pgf > 0.50 && pgf < 0.56)
}

///|
test "unknown glass and invalid wavelengths return structured errors" {
  match @optics.refractive_index(@optics.Catalog("UNOBTAINIUM-99"), 0.587) {
    Err(@optics.UnknownGlass(name)) => assert_eq(name, "UNOBTAINIUM-99")
    _ => fail("expected UnknownGlass error")
  }
  match @optics.refractive_index(@optics.Catalog("N-BK7"), -0.5) {
    Err(@optics.ValidationError(_, _)) => ()
    _ => fail("expected ValidationError for negative wavelength")
  }
  assert_near(
    @optics.refractive_index(@optics.Air, 0.55).unwrap(),
    1.0,
    1.0e-15,
  )
  assert_near(
    @optics.refractive_index(@optics.Mirror, 0.55).unwrap(),
    1.0,
    1.0e-15,
  )
}
