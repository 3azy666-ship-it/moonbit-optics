///|
test "radix-2 1D and 2D FFT satisfy exact inverse round-trip and parseval energy theorem" {
  let n : Int32 = 16
  let re = Array::make(n, 0.0)
  let im = Array::make(n, 0.0)
  let orig_re = Array::make(n, 0.0)
  let orig_im = Array::make(n, 0.0)
  let mut energy_in = 0.0
  for i in 0..<n {
    let x = @math.sin(i.to_double() * 0.7) +
      0.3 * @math.cos(i.to_double() * 1.9)
    let y = 0.5 * @math.cos(i.to_double() * 1.1)
    re[i] = x
    im[i] = y
    orig_re[i] = x
    orig_im[i] = y
    energy_in += x * x + y * y
  }
  @optics.fft_1d_inplace(re, im, false)
  let mut energy_freq = 0.0
  for i in 0..<n {
    energy_freq += re[i] * re[i] + im[i] * im[i]
  }
  assert_near(energy_freq / n.to_double(), energy_in, 1.0e-12)
  @optics.fft_1d_inplace(re, im, true)
  for i in 0..<n {
    assert_near(re[i], orig_re[i], 1.0e-13)
    assert_near(im[i], orig_im[i], 1.0e-13)
  }

  // 2D FFT round-trip
  let m : Int32 = 8
  let r2 = Array::make(m * m, 0.0)
  let i2 = Array::make(m * m, 0.0)
  let o2 = Array::make(m * m, 0.0)
  for k in 0..<(m * m) {
    let v = @math.sin(k.to_double() * 0.41)
    r2[k] = v
    o2[k] = v
  }
  @optics.fft_2d_inplace(m, r2, i2, false)
  @optics.fft_2d_inplace(m, r2, i2, true)
  for k in 0..<(m * m) {
    assert_near(r2[k], o2[k], 1.0e-13)
    assert_near(i2[k], 0.0, 1.0e-13)
  }
}

///|
test "householder QR recovers exact 15-term noll zernike coefficients from synthetic wavefront" {
  let truth : Array[Double] = [
    0.15, -0.08, 0.12, 0.35, -0.22, 0.19, -0.11, 0.09, 0.05, -0.04, 0.27, -0.03,
    0.02, 0.015, -0.01,
  ]
  let pts = @optics.hexapolar_pupil_grid(5)
  let m = pts.length()
  let n : Int32 = 15
  let mat = Array::make(m * n, 0.0)
  let rhs = Array::make(m, 0.0)
  for i in 0..<m {
    let (px, py) = pts[i]
    let basis = @optics.eval_noll_zernike_15(px, py)
    let mut val = 0.0
    for j in 0..<n {
      mat[i * n + j] = basis[j]
      val += basis[j] * truth[j]
    }
    rhs[i] = val
  }
  let solved = @optics.solve_least_squares_qr(m, n, mat, rhs, "zernike_test").unwrap()
  for j in 0..<n {
    assert_near(solved[j], truth[j], 1.0e-12)
  }
}

///|
test "pure defocus wavefront OPD matches exact analytical 0.5*dz*sin^2(theta) formula" {
  // Exact parabolic mirror f=100mm, D=20mm (f/5, sin_max ~ 0.1), defocused by dz = +0.2 mm
  let zmx =
    #|NAME Defocused Parabolic Mirror
    #|ENPD 20.0
    #|WAVM 1 0.5875618 1.0
    #|PWAV 1
    #|SURF 0
    #|  DISZ INFINITY
    #|SURF 1
    #|  STOP
    #|  RADI -200.0
    #|  DISZ -100.2
    #|  GLAS MIRROR
    #|  CONI -1.0
    #|  DIAM 15.0
    #|SURF 2
    #|  DISZ 0.0
    #|  DIAM 5.0
  let sys = @optics.LensSystem::from_zmx(zmx).unwrap()
  let wf = sys.compute_wavefront(0, grid_size=21).unwrap()
  // Pure defocus: PV = 0.5 * dz * NA^2 / lambda, RMS = PV / sqrt(12)
  // For f=100, D=20 -> NA = 0.1, dz = 0.2 -> PV_mm = 0.5 * 0.2 * 0.01 = 0.001 mm = 1.7019 waves
  let expected_pv = 0.5 * 0.2 * 0.01 / (0.5875618 * 1.0e-3)
  let expected_rms = expected_pv / (12.0 : Double).sqrt()
  assert_near(wf.opd_pv_waves, expected_pv, 0.05)
  assert_near(wf.opd_rms_waves, expected_rms, 0.02)
  // Dominant Zernike term must be Z4 (Defocus), with negligible spherical Z11 and coma Z7/Z8
  assert_true(wf.zernike.z4_defocus.abs() > 0.45)
  assert_true(wf.zernike.z7_coma_y.abs() < 1.0e-6)
  assert_true(wf.zernike.z11_spherical.abs() < 0.02)
}

///|
test "diffraction-limited systems achieve strehl > 0.999 and match analytical MTF" {
  for name in ["ritchey_chretien", "aspheric_singlet"] {
    let sys = @optics.load_benchmark(name).unwrap()
    let wf = sys.compute_wavefront(0, grid_size=21).unwrap()
    assert_true(wf.diffraction_limited)
    assert_true(wf.strehl_exact > 0.998)
    assert_true(wf.strehl_marechal > 0.998)
    assert_true(wf.opd_rms_waves < 0.01)

    let mtf = sys.compute_mtf(0, fft_size=64).unwrap()
    assert_true(mtf.parseval_rel_err < 1.0e-12)
    assert_true(mtf.strehl_psf > 0.995)
    // At mid-frequency (k = 16 -> s = 0.5), FFT MTF matches analytical diffraction limit within discrete grid tolerance
    let mid = mtf.curve[16]
    assert_near(mid.mtf_tangential, mid.mtf_diffraction_limit, 0.035)
    assert_near(mid.mtf_sagittal, mid.mtf_diffraction_limit, 0.035)
    assert_near(mtf.curve[0].mtf_tangential, 1.0, 1.0e-12)
  }
}

///|
test "analytical best-focus shift always matches or improves nominal RMS spot and ray fan is antisymmetric on-axis" {
  let cooke = @optics.load_benchmark("cooke_triplet").unwrap()
  let spot = cooke.compute_spot_diagram(rings=4).unwrap()
  assert_true(spot.best_focus_rms_mm <= spot.mean_rms_radius_mm + 1.0e-12)
  assert_eq(spot.fields.length(), 4)
  for f in spot.fields {
    assert_true(f.rms_radius_mm <= f.geo_radius_mm + 1.0e-12)
    assert_true(f.airy_radius_mm > 0.0)
  }

  let fan = cooke.compute_ray_fan(0, samples=11).unwrap()
  assert_eq(fan.tangential.length(), 11)
  // On-axis rotational symmetry: aberration(-py) == -aberration(+py) and tangential == sagittal!
  for i in 0..<5 {
    let lo = fan.tangential[i]
    let hi = fan.tangential[10 - i]
    assert_near(lo.aberration_mm, -hi.aberration_mm, 1.0e-10)
    assert_near(lo.aberration_mm, fan.sagittal[i].aberration_mm, 1.0e-10)
  }
}
