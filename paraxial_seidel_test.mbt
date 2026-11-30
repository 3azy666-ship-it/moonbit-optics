///|
test "thick biconvex singlet matches exact gullstrand lensmaker equation and det(ABCD)=1" {
  // Biconvex N-BK7 singlet: R1 = +100, R2 = -100, d = 10 mm
  let zmx =
    #|NAME Thick Biconvex Singlet
    #|ENPD 20.0
    #|WAVM 1 0.5875618 1.0
    #|PWAV 1
    #|XFLN 0.0 0.0
    #|YFLN 0.0 2.0
    #|SURF 0
    #|  DISZ INFINITY
    #|SURF 1
    #|  STOP
    #|  RADI 100.0
    #|  DISZ 10.0
    #|  GLAS N-BK7
    #|  DIAM 15.0
    #|SURF 2
    #|  RADI -100.0
    #|  DISZ 95.0
    #|  DIAM 15.0
    #|SURF 3
    #|  DISZ 0.0
  let sys = @optics.LensSystem::from_zmx(zmx).unwrap()
  let p = sys.paraxial_analysis().unwrap()
  let n = @optics.refractive_index(@optics.Catalog("N-BK7"), 0.5875618).unwrap()
  // Exact thick lens power: phi = (n-1)*(1/R1 - 1/R2 + (n-1)*d/(n*R1*R2))
  let r1 = 100.0
  let r2 = -100.0
  let d = 10.0
  let phi_exact = (n - 1.0) *
    (1.0 / r1 - 1.0 / r2 + (n - 1.0) * d / (n * r1 * r2))
  let efl_exact = 1.0 / phi_exact
  let bfl_exact = efl_exact * (1.0 - (n - 1.0) * d / (n * r1))
  assert_near(p.efl, efl_exact, 1.0e-11)
  assert_near(p.bfl, bfl_exact, 1.0e-11)
  // Unimodularity of reduced ABCD matrix: A*D - B*C == 1
  assert_near(p.abcd_a * p.abcd_d - p.abcd_b * p.abcd_c, 1.0, 1.0e-14)
  assert_true(p.max_lagrange_drift < 1.0e-14)
}

///|
test "thin singlet seidel axial chromatic aberration matches exact -f / Vd formula" {
  // Nearly thin N-BK7 plano-convex lens: R1 = 51.68 mm => f ~ 100 mm, d = 0.001 mm
  let zmx =
    #|NAME Thin BK7 Singlet
    #|ENPD 10.0
    #|WAVM 1 0.4861327 1.0
    #|WAVM 2 0.5875618 1.0
    #|WAVM 3 0.6562725 1.0
    #|PWAV 2
    #|SURF 0
    #|  DISZ INFINITY
    #|SURF 1
    #|  STOP
    #|  RADI 51.68
    #|  DISZ 0.001
    #|  GLAS N-BK7
    #|  DIAM 8.0
    #|SURF 2
    #|  CURV 0.0
    #|  DISZ 100.0
    #|  DIAM 8.0
    #|SURF 3
    #|  DISZ 0.0
  let sys = @optics.LensSystem::from_zmx(zmx).unwrap()
  let p = sys.paraxial_analysis().unwrap()
  let seid = sys.compute_seidel().unwrap()
  let vd = @optics.abbe_number_vd(@optics.Catalog("N-BK7")).unwrap()
  let expected_dl = -p.efl / vd
  // Exact 1st-order chromatic formula matches -f / Vd to 1e-4; finite BFL(F)-BFL(C)
  // differs by O(1/Vd) ~ 0.6% due to nonlinear 1/(n-1) curvature
  let pf = sys.paraxial_analysis(wavelength_um=@optics.lambda_f_um).unwrap()
  let pc = sys.paraxial_analysis(wavelength_um=@optics.lambda_c_um).unwrap()
  assert_near(seid.longitudinal_color_mm, expected_dl, 1.0e-3)
  assert_near(seid.longitudinal_color_mm, pf.bfl - pc.bfl, 0.015)
}

///|
test "parabolic mirror has exact zero 3rd-order spherical aberration S1=0" {
  let zmx =
    #|NAME Parabolic Concave Mirror f=100mm
    #|ENPD 40.0
    #|WAVM 1 0.5875618 1.0
    #|PWAV 1
    #|SURF 0
    #|  DISZ INFINITY
    #|SURF 1
    #|  STOP
    #|  RADI -200.0
    #|  DISZ -100.0
    #|  GLAS MIRROR
    #|  CONI -1.0
    #|  DIAM 25.0
    #|SURF 2
    #|  DISZ 0.0
    #|  DIAM 5.0
  let sys = @optics.LensSystem::from_zmx(zmx).unwrap()
  let p = sys.paraxial_analysis().unwrap()
  let seid = sys.compute_seidel().unwrap()
  assert_near(p.efl, 100.0, 1.0e-12)
  assert_near(p.bfl, -100.0, 1.0e-12)
  assert_near(seid.sum_s1, 0.0, 1.0e-13)
  assert_near(seid.sum_cl, 0.0, 1.0e-15)
}

///|
test "ritchey-chretien hyperbolic telescope satisfies exact aplanatic S1=0 and S2=0" {
  let sys = @optics.load_benchmark("ritchey_chretien").unwrap()
  let p = sys.paraxial_analysis().unwrap()
  let seid = sys.compute_seidel().unwrap()
  assert_near(p.efl, 1000.0, 1.0e-6)
  assert_near(p.working_f_number, 8.0, 1.0e-6)
  assert_true(seid.sum_s1.abs() < 1.0e-11)
  assert_true(seid.sum_s2.abs() < 1.0e-11)
  assert_near(seid.sum_cl, 0.0, 1.0e-15)
  assert_near(seid.sum_ct, 0.0, 1.0e-15)
}

///|
test "fraunhofer doublet achieves zero primary axial color and zero S1" {
  let sys = @optics.load_benchmark("fraunhofer_doublet").unwrap()
  let p = sys.paraxial_analysis().unwrap()
  let seid = sys.compute_seidel().unwrap()
  assert_near(p.efl, 100.0, 1.0e-4)
  assert_true(seid.sum_s1.abs() < 1.0e-7)
  assert_true(seid.sum_cl.abs() < 1.0e-4)
  let pf = sys.paraxial_analysis(wavelength_um=@optics.lambda_f_um).unwrap()
  let pc = sys.paraxial_analysis(wavelength_um=@optics.lambda_c_um).unwrap()
  assert_near(pf.bfl, pc.bfl, 1.0e-4)
}

///|
test "finite conjugate 2f-2f relay has exact -1x magnification and unit imaging" {
  // Nearly thin f=50mm lens with object at 100mm -> image at 100mm, mag = -1.0
  let n = @optics.refractive_index(@optics.Catalog("N-BK7"), 0.5875618).unwrap()
  let r = 2.0 * (n - 1.0) * 50.0
  let zmx = "NAME 2f-2f Relay\nENPD 10.0\nWAVM 1 0.5875618 1.0\nPWAV 1\nFTYP 1\nXFLN 0.0 0.0\nYFLN 0.0 3.0\nSURF 0\n  DISZ 100.0\nSURF 1\n  STOP\n  RADI " +
    r.to_string() +
    "\n  DISZ 0.0001\n  GLAS N-BK7\n  DIAM 10.0\nSURF 2\n  RADI " +
    (-r).to_string() +
    "\n  DISZ 100.0\n  DIAM 10.0\nSURF 3\n  DISZ 0.0\n"
  let sys = @optics.LensSystem::from_zmx(zmx).unwrap()
  let p = sys.paraxial_analysis().unwrap()
  assert_near(p.efl, 50.0, 1.0e-3)
  assert_near(p.magnification, -1.0, 1.0e-3)
  assert_near(p.paraxial_image_height, -3.0, 1.0e-3)
}
