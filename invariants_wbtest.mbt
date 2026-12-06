///|
/// White-box algebraic, physical, and numerical invariant tests for moonbit-optics.
/// Directly verifies internal conservation laws across ABCD matrices, 3D Snell/reflection,
/// Sellmeier analytical derivatives, Abeles 2x2 thin-film transfer matrices, 2D FFT Parseval,
/// Noll Zernike orthonormality, PA=LU iterative refinement, and SplitMix64 determinism.

///|
fn wb_assert_near(
  actual : Double,
  expected : Double,
  tol : Double,
) -> Unit raise {
  let diff = (actual - expected).abs()
  if diff > tol || !actual.is_finite() {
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
test "wb invariant: reduced-coordinate ABCD transfer matrix is unimodular (det == 1) across all 7 benchmarks" {
  for name in benchmark_names() {
    let sys = load_benchmark(name).unwrap()
    let lam = sys.primary_wavelength_um()
    let idx = signed_indices(sys, lam).unwrap()
    let last_opt = sys.surfaces.length() - 2
    let m_all = system_abcd_range(sys, idx, 1, last_opt, false)
    let det_all = m_all.a * m_all.d - m_all.b * m_all.c
    wb_assert_near(det_all, 1.0, 1.0e-12)

    let stop_i = sys.stop_index()
    if stop_i > 1 {
      let m_front = system_abcd_range(sys, idx, 1, stop_i - 1, true)
      wb_assert_near(
        m_front.a * m_front.d - m_front.b * m_front.c,
        1.0,
        1.0e-12,
      )
    }
    let m_rear = system_abcd_range(sys, idx, stop_i, last_opt, false)
    wb_assert_near(m_rear.a * m_rear.d - m_rear.b * m_rear.c, 1.0, 1.0e-12)
  }
}

///|
test "wb invariant: abcd_mul associativity and identity element" {
  let m1 = abcd_refract(0.025, 1.0, 1.5168)
  let m2 = abcd_transfer(5.0, 1.5168)
  let m3 = abcd_refract(-0.018, 1.5168, 1.0)
  let lhs = abcd_mul(abcd_mul(m3, m2), m1)
  let rhs = abcd_mul(m3, abcd_mul(m2, m1))
  wb_assert_near(lhs.a, rhs.a, 1.0e-15)
  wb_assert_near(lhs.b, rhs.b, 1.0e-15)
  wb_assert_near(lhs.c, rhs.c, 1.0e-15)
  wb_assert_near(lhs.d, rhs.d, 1.0e-15)
  wb_assert_near(lhs.a * lhs.d - lhs.b * lhs.c, 1.0, 1.0e-14)

  let id = abcd_identity()
  let prod = abcd_mul(id, lhs)
  wb_assert_near(prod.a, lhs.a, 1.0e-15)
  wb_assert_near(prod.b, lhs.b, 1.0e-15)
  wb_assert_near(prod.c, lhs.c, 1.0e-15)
  wb_assert_near(prod.d, lhs.d, 1.0e-15)
}

///|
test "wb invariant: analytical dispersion dn/dlambda matches central finite difference across all 25 catalog glasses" {
  let h = 1.0e-6
  for entry in catalog_glasses() {
    let g = Catalog(entry.name)
    let lam = 0.5 * (entry.min_um + entry.max_um)
    let lam_eval = if lam > 2.0 { 4.0 } else { 0.5875618 }
    let dn_ana = dispersion_dn_dlambda(g, lam_eval).unwrap()
    let n_plus = refractive_index(g, lam_eval + h).unwrap()
    let n_minus = refractive_index(g, lam_eval - h).unwrap()
    let dn_fd = (n_plus - n_minus) / (2.0 * h)
    wb_assert_near(dn_ana, dn_fd, 1.0e-8)
    // Normal dispersion inside transparency window implies dn/dlambda < 0 and group index > phase index
    assert_true(dn_ana < 0.0)
    let ng = group_index(g, lam_eval).unwrap()
    let n0 = refractive_index(g, lam_eval).unwrap()
    assert_true(ng > n0)
  }
}

///|
test "wb invariant: model glass Cauchy formula matches exact nd and Abbe number Vd" {
  let mg = ModelGlass("TEST-GLASS", 1.62041, 60.32)
  let nd = refractive_index(mg, lambda_d_um).unwrap()
  let vd = abbe_number_vd(mg).unwrap()
  wb_assert_near(nd, 1.62041, 1.0e-14)
  wb_assert_near(vd, 60.32, 1.0e-11)
  // Analytical dn/dlambda matches finite difference
  let h = 1.0e-6
  let dn_ana = dispersion_dn_dlambda(mg, lambda_d_um).unwrap()
  let dn_fd = (
      refractive_index(mg, lambda_d_um + h).unwrap() -
      refractive_index(mg, lambda_d_um - h).unwrap()
    ) /
    (2.0 * h)
  wb_assert_near(dn_ana, dn_fd, 1.0e-8)
}

///|
test "wb invariant: 3D vector Snell refraction preserves unit norm, coplanarity, and critical-angle TIR" {
  let normal = Vec3::new(0.15, -0.22, 0.9638983349).normalize()
  let dir = Vec3::new(0.25, 0.18, 0.9513674369).normalize()
  let n1 = 1.0
  let n2 = 1.67
  let (d_out, res, tir) = refract_or_reflect_3d(dir, normal, n1, n2, false)
  assert_true(!tir)
  wb_assert_near(d_out.norm(), 1.0, 1.0e-15)
  assert_true(res < 1.0e-15)
  // Coplanarity: d_out lies in plane spanned by dir and normal -> (dir x normal) . d_out == 0
  wb_assert_near(dir.cross(normal).dot(d_out), 0.0, 1.0e-15)
  // Reverse refraction recovers exact original ray direction (Helmholtz reciprocity)
  let (d_back, res_b, tir_b) = refract_or_reflect_3d(
    d_out.scale(-1.0),
    normal,
    n2,
    n1,
    false,
  )
  assert_true(!tir_b)
  assert_true(res_b < 1.0e-15)
  wb_assert_near(d_back.add(dir).norm(), 0.0, 1.0e-14)

  // Critical angle TIR test: n1=1.5 -> n2=1.0, theta_c = asin(1/1.5) = 41.8103 deg
  let n_z = Vec3::new(0.0, 0.0, 1.0)
  let below_c = Vec3::new(0.66, 0.0, (1.0 - 0.66 * 0.66).sqrt())
  let above_c = Vec3::new(0.67, 0.0, (1.0 - 0.67 * 0.67).sqrt())
  let (_, _, tir_below) = refract_or_reflect_3d(below_c, n_z, 1.5, 1.0, false)
  let (_, _, tir_above) = refract_or_reflect_3d(above_c, n_z, 1.5, 1.0, false)
  assert_true(!tir_below)
  assert_true(tir_above)
}

///|
test "wb invariant: Fresnel Brewster angle zeroes Rp and Abeles multilayer obeys Helmholtz forward/reverse reciprocity" {
  let n_air = 1.0
  let n_glass = 1.5168
  let theta_b = @math.atan(n_glass / n_air)
  let (rs_b, rp_b) = fresnel_interface_reflectance(
    @math.cos(theta_b),
    n_air,
    n_glass,
    Uncoated,
    lambda_d_um,
  )
  wb_assert_near(rp_b, 0.0, 1.0e-14)
  assert_true(rs_b > 0.14 && rs_b < 0.16)

  // Normal incidence: Rs == Rp for Uncoated, SingleLayerMgF2, V-Coat, and 3-layer BBAR
  let vcoat = CoatingModel::v_coat_2layer(lambda_d_um, n_glass)
  let bbar = CoatingModel::broadband_ar_3layer(lambda_d_um)
  for coat in [Uncoated, SingleLayerMgF2(lambda_d_um), vcoat, bbar] {
    let (rs0, rp0) = fresnel_interface_reflectance(
      1.0, n_air, n_glass, coat, lambda_d_um,
    )
    wb_assert_near(rs0, rp0, 1.0e-14)
    assert_true(rs0 >= 0.0 && rs0 <= 1.0)
    // Helmholtz reciprocity across dielectric multilayer stack at oblique angle:
    // R(n1->n2, theta1) == R(n2->n1, theta2) where n1*sin(theta1) == n2*sin(theta2)
    let sin1 = 0.45
    let cos1 = (1.0 - sin1 * sin1).sqrt()
    let sin2 = n_air / n_glass * sin1
    let cos2 = (1.0 - sin2 * sin2).sqrt()
    let (rs_fwd, rp_fwd) = fresnel_interface_reflectance(
      cos1, n_air, n_glass, coat, lambda_d_um,
    )
    let (rs_rev, rp_rev) = fresnel_interface_reflectance(
      cos2, n_glass, n_air, coat, lambda_d_um,
    )
    wb_assert_near(rs_fwd, rs_rev, 1.0e-13)
    wb_assert_near(rp_fwd, rp_rev, 1.0e-13)
  }
}

///|
test "wb invariant: tilt_matrix is exact proper orthogonal rotation (R^T R = I, det R = +1)" {
  let m = tilt_matrix(17.5, -23.25)
  let ex = Vec3::new(1.0, 0.0, 0.0)
  let ey = Vec3::new(0.0, 1.0, 0.0)
  let ez = Vec3::new(0.0, 0.0, 1.0)
  let c0 = mat_mul_vec(m, ex)
  let c1 = mat_mul_vec(m, ey)
  let c2 = mat_mul_vec(m, ez)
  wb_assert_near(c0.norm(), 1.0, 1.0e-15)
  wb_assert_near(c1.norm(), 1.0, 1.0e-15)
  wb_assert_near(c2.norm(), 1.0, 1.0e-15)
  wb_assert_near(c0.dot(c1), 0.0, 1.0e-15)
  wb_assert_near(c1.dot(c2), 0.0, 1.0e-15)
  wb_assert_near(c2.dot(c0), 0.0, 1.0e-15)
  // Proper rotation determinant = c0 . (c1 x c2) == +1
  wb_assert_near(c0.dot(c1.cross(c2)), 1.0, 1.0e-15)
  // Round-trip R^T * (R * v) == v
  let v = Vec3::new(3.1, -4.2, 5.3)
  let rt = mat_transpose_mul_vec(m, mat_mul_vec(m, v))
  wb_assert_near(rt.sub(v).norm(), 0.0, 1.0e-14)
}

///|
test "wb invariant: surface_sag_slope_over_r matches central finite difference for conic and even asphere" {
  let surf : Surface = {
    index: 1,
    comment: "Asphere",
    curvature: 0.04,
    thickness: 5.0,
    glass: Catalog("FUSED-SILICA"),
    semi_diameter: 10.0,
    conic: -0.65,
    surface_type: EvenAsphere(-3.2e-5, 1.4e-7, -4.5e-10, 8.0e-13),
    is_stop: true,
    decenter_x: 0.0,
    decenter_y: 0.0,
    tilt_x_deg: 0.0,
    tilt_y_deg: 0.0,
  }
  let h = 1.0e-6
  for r in [0.5, 2.0, 5.0, 8.5] {
    let slope_over_r = surface_sag_slope_over_r(surf, r * r).unwrap()
    let ds_ana = r * slope_over_r
    let ds_fd = (
        surface_sag(surf, r + h).unwrap() - surface_sag(surf, r - h).unwrap()
      ) /
      (2.0 * h)
    wb_assert_near(ds_ana, ds_fd, 1.0e-8)
  }
  // At r = 0, slope_over_r smoothly evaluates to curvature c (no 0/0 singularity)
  wb_assert_near(surface_sag_slope_over_r(surf, 0.0).unwrap(), 0.04, 1.0e-15)
}

///|
test "wb invariant: 1D and 2D Radix-2 FFT obey exact round-trip inversion and Parseval energy conservation" {
  let n = 16
  let n2 = n * n
  let re = Array::make(n2, 0.0)
  let im = Array::make(n2, 0.0)
  let re0 = Array::make(n2, 0.0)
  let im0 = Array::make(n2, 0.0)
  let mut e_space = 0.0
  for y in 0..<n {
    for x in 0..<n {
      let idx = y * n + x
      let r = @math.sin(0.37 * x.to_double() + 0.21 * y.to_double()) +
        0.4 * @math.cos(0.73 * y.to_double())
      let g = 0.5 * @math.cos(0.51 * x.to_double() - 0.19 * y.to_double())
      re[idx] = r
      im[idx] = g
      re0[idx] = r
      im0[idx] = g
      e_space += r * r + g * g
    }
  }
  fft_2d_inplace(n, re, im, false)
  let mut e_freq = 0.0
  for k in 0..<n2 {
    e_freq += re[k] * re[k] + im[k] * im[k]
  }
  wb_assert_near(e_freq / n2.to_double(), e_space, 1.0e-12)

  fft_2d_inplace(n, re, im, true)
  let mut max_err = 0.0
  for k in 0..<n2 {
    let e = (re[k] - re0[k]).abs() + (im[k] - im0[k]).abs()
    if e > max_err {
      max_err = e
    }
  }
  assert_true(max_err < 1.0e-13)
}

///|
test "wb invariant: Noll Zernike polynomials Z1..Z15 are orthonormal on unit disk and recover exact synthetic wavefronts" {
  // Polar Gauss-like midpoint quadrature on r in [0,1], theta in [0, 2*pi)
  let nr = 120
  let nt = 144
  let dr = 1.0 / nr.to_double()
  let dt = 2.0 * @math.PI / nt.to_double()
  let gram = Array::make(15 * 15, 0.0)
  for ir in 0..<nr {
    let r = (ir.to_double() + 0.5) * dr
    let w = r * dr * dt / @math.PI
    for it in 0..<nt {
      let th = it.to_double() * dt
      let z = eval_noll_zernike_15(r * @math.cos(th), r * @math.sin(th))
      for i in 0..<15 {
        for j in 0..<15 {
          gram[i * 15 + j] += w * z[i] * z[j]
        }
      }
    }
  }
  for i in 0..<15 {
    for j in 0..<15 {
      let target = if i == j { 1.0 } else { 0.0 }
      wb_assert_near(gram[i * 15 + j], target, 2.0e-3)
    }
  }

  // QR least-squares recovers exact 15-term synthetic Zernike coefficients to machine precision
  let true_c : Array[Double] = [
    0.15, -0.08, 0.12, 0.25, -0.07, 0.11, -0.14, 0.06, 0.03, -0.02, 0.19, -0.04,
    0.05, -0.01, 0.02,
  ]
  let pts = hexapolar_pupil_grid(6)
  let m = pts.length()
  let a_mat = Array::make(m * 15, 0.0)
  let b_vec = Array::make(m, 0.0)
  for row in 0..<m {
    let (px, py) = pts[row]
    let z = eval_noll_zernike_15(px, py)
    let mut val = 0.0
    for col in 0..<15 {
      a_mat[row * 15 + col] = z[col]
      val += z[col] * true_c[col]
    }
    b_vec[row] = val
  }
  let fit = solve_least_squares_qr(m, 15, a_mat, b_vec, "zernike_fit").unwrap()
  for col in 0..<15 {
    wb_assert_near(fit[col], true_c[col], 1.0e-12)
  }
}

///|
test "wb invariant: PA=LU solver with iterative refinement solves ill-conditioned 6x6 Hilbert system accurately" {
  let n = 6
  let a = Array::make(n * n, 0.0)
  let x_true : Array[Double] = [1.0, -2.0, 3.0, -4.0, 5.0, -6.0]
  let b = Array::make(n, 0.0)
  for i in 0..<n {
    let mut sum = 0.0
    for j in 0..<n {
      let hij = 1.0 / (i + j + 1).to_double()
      a[i * n + j] = hij
      sum += hij * x_true[j]
    }
    b[i] = sum
  }
  let x = solve_linear_system(n, a, b, "hilbert_6x6").unwrap()
  for i in 0..<n {
    wb_assert_near(x[i], x_true[i], 1.0e-7)
  }
}

///|
test "wb invariant: SplitMix64 PRNG is strictly deterministic and bounded in [-1.25, 1.25]" {
  let rng1 : SplitMix64 = { state: 0x123456789ABCDEF0UL, }
  let rng2 : SplitMix64 = { state: 0x123456789ABCDEF0UL, }
  for _ in 0..<200 {
    let u1 = rng1.next_u64()
    let u2 = rng2.next_u64()
    assert_eq(u1, u2)
  }
  let rng3 : SplitMix64 = { state: 0xC0FFEE123456789AUL, }
  for _ in 0..<200 {
    let f = rng3.next_tol_factor()
    assert_true(f >= -1.25 && f <= 1.25 && f.is_finite())
  }
}

///|
test "wb invariant: functional focus and optimization APIs never mutate the caller LensSystem" {
  let orig = load_benchmark("aberrated_doublet").unwrap()
  let orig_zmx = orig.to_zmx()
  let orig_c1 = orig.surfaces[1].curvature
  let orig_t3 = orig.surfaces[3].thickness

  let _ = orig.solve_paraxial_focus().unwrap()
  let _ = orig.solve_best_focus(rings=3).unwrap()
  let cfg : OptimizationConfig = {
    ..OptimizationConfig::default([Curvature(1), Thickness(3)]),
    max_iterations: 5,
  }
  let _ = orig.optimize_dls(cfg).unwrap()

  assert_eq(orig.surfaces[1].curvature, orig_c1)
  assert_eq(orig.surfaces[3].thickness, orig_t3)
  assert_eq(orig.to_zmx(), orig_zmx)
}

///|
test "wb invariant: TraceContext matches uncached LensSystem::trace_ray to machine precision across all benchmarks" {
  for name in benchmark_names() {
    let sys = load_benchmark(name).unwrap()
    let ctx = sys.prepare_trace_context().unwrap()
    for p in [(0.0, 0.0), (0.0, 0.7), (0.4, -0.5)] {
      let (px, py) = p
      let r1 = sys.trace_ray(0, px, py).unwrap()
      let r2 = ctx.trace_ray(0, px, py).unwrap()
      wb_assert_near(r1.image_x, r2.image_x, 1.0e-14)
      wb_assert_near(r1.image_y, r2.image_y, 1.0e-14)
      wb_assert_near(r1.total_opl, r2.total_opl, 1.0e-14)
      assert_eq(r1.vignetted, r2.vignetted)
    }
  }
}

///|
test "wb invariant: zmx_normalize_float_token handles Fortran D exponents, leading/trailing dots, and preserves invalid tokens" {
  assert_eq(zmx_normalize_float_token(".5"), "0.5")
  assert_eq(zmx_normalize_float_token("-.25"), "-0.25")
  assert_eq(zmx_normalize_float_token("+.75"), "0.75")
  assert_eq(zmx_normalize_float_token("100."), "100.0")
  assert_eq(zmx_normalize_float_token("-7.45D-02"), "-7.45E-02")
  assert_eq(zmx_normalize_float_token("1.5d+3"), "1.5E+3")
  assert_eq(zmx_normalize_float_token("."), ".")
  assert_eq(zmx_normalize_float_token("abc"), "abc")
}

///|
test "wb invariant: hexapolar_pupil_grid has exact formula count 1 + 3*r*(r+1) and lies within unit disk" {
  for r in [1, 3, 5, 8] {
    let pts = hexapolar_pupil_grid(r)
    assert_eq(pts.length(), 1 + 3 * r * (r + 1))
    wb_assert_near(pts[0].0, 0.0, 1.0e-15)
    wb_assert_near(pts[0].1, 0.0, 1.0e-15)
    for pt in pts {
      let rho2 = pt.0 * pt.0 + pt.1 * pt.1
      assert_true(rho2 <= 1.0 + 1.0e-14)
    }
  }
}
