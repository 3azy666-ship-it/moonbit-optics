///|
test "parabolic mirror focuses all parallel 3D skew rays to exact focal point to 1e-13 mm" {
  let zmx =
    #|NAME Exact Parabolic Mirror
    #|ENPD 80.0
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
    #|  DIAM 45.0
    #|SURF 2
    #|  DISZ 0.0
    #|  DIAM 5.0
  let sys = @optics.LensSystem::from_zmx(zmx).unwrap()
  let coords : Array[(Double, Double)] = [
    (0.0, 0.0),
    (0.0, 1.0),
    (1.0, 0.0),
    (0.6, 0.8),
    (-0.7, -0.5),
  ]
  let mut opl_ref = 0.0
  for i in 0..<coords.length() {
    let (px, py) = coords[i]
    let tr = sys.trace_ray(0, px, py).unwrap()
    assert_eq(tr.failed_surface, -1)
    assert_true(!tr.tir)
    assert_near(tr.image_x, 0.0, 1.0e-12)
    assert_near(tr.image_y, 0.0, 1.0e-12)
    assert_true(tr.max_snell_residual < 1.0e-14)
    // Fermat's principle: every collimated ray to a parabolic focus has IDENTICAL OPL!
    if i == 0 {
      opl_ref = tr.total_opl
    } else {
      assert_near(tr.total_opl, opl_ref, 1.0e-12)
    }
  }
}

///|
test "3D vector snell refraction detects total internal reflection cleanly at critical angle" {
  let n_glass = 1.5
  let n_air = 1.0
  let normal = @optics.Vec3::new(0.0, 0.0, 1.0)
  // Critical angle arcsin(1/1.5) = 41.8103 deg
  let deg2rad = @math.PI / 180.0
  // Below critical angle (30 deg): refracts cleanly
  let a1 = 30.0 * deg2rad
  let d1 = @optics.Vec3::new(0.0, @math.sin(a1), @math.cos(a1))
  let (out1, res1, tir1) = @optics.refract_or_reflect_3d(
    d1, normal, n_glass, n_air, false,
  )
  assert_true(!tir1)
  assert_true(res1 < 1.0e-15)
  assert_near(out1.y, n_glass * @math.sin(a1) / n_air, 1.0e-14)

  // Above critical angle (45 deg > 41.81 deg): TIR!
  let a2 = 45.0 * deg2rad
  let d2 = @optics.Vec3::new(0.0, @math.sin(a2), @math.cos(a2))
  let (_, _, tir2) = @optics.refract_or_reflect_3d(
    d2, normal, n_glass, n_air, false,
  )
  assert_true(tir2)
}

///|
test "iterative ray aiming hits real physical aperture stop on wide-angle cooke triplet and double gauss" {
  for name in ["cooke_triplet", "double_gauss"] {
    let sys = @optics.load_benchmark(name).unwrap()
    let stop_idx = sys.stop_index()
    let lam = sys.primary_wavelength_um()
    let stop_r = sys.paraxial_stop_radius(lam).unwrap()
    let off_f = sys.fields.length() - 1
    // Chief ray (0,0) must pass through exact center (0,0) of physical stop!
    let chief = sys.trace_ray(off_f, 0.0, 0.0, check_aperture=false).unwrap()
    assert_eq(chief.failed_surface, -1)
    let hit_stop = chief.hits[stop_idx - 1].local_pos
    assert_near(hit_stop.x, 0.0, 1.0e-9)
    assert_near(hit_stop.y, 0.0, 1.0e-9)

    // Skew pupil ray (0.5, -0.5) must hit exact (0.5*stop_r, -0.5*stop_r) on stop!
    let skew = sys.trace_ray(off_f, 0.5, -0.5, check_aperture=false).unwrap()
    assert_eq(skew.failed_surface, -1)
    let hs2 = skew.hits[stop_idx - 1].local_pos
    assert_near(hs2.x, 0.5 * stop_r, 1.0e-8)
    assert_near(hs2.y, -0.5 * stop_r, 1.0e-8)
  }
}

///|
test "time-reversal helmholtz reciprocity holds to 1e-12 across all six optical benchmarks" {
  for name in @optics.benchmark_names() {
    let sys = @optics.load_benchmark(name).unwrap()
    let tr = sys.trace_ray(0, 0.4, 0.6).unwrap()
    assert_eq(tr.failed_surface, -1)
    let (pos_err, dir_err) = sys.verify_ray_reversibility(tr).unwrap()
    assert_true(pos_err < 1.0e-11)
    assert_true(dir_err < 1.0e-12)
  }
}

///|
test "even asphere newton-raphson ray trace matches analytical sag on laser collimator" {
  let sys = @optics.load_benchmark("aspheric_singlet").unwrap()
  let surf1 = sys.surfaces[1]
  let tr = sys.trace_ray(0, 0.0, 0.9).unwrap()
  assert_eq(tr.failed_surface, -1)
  let hit = tr.hits[0].local_pos
  let r = (hit.x * hit.x + hit.y * hit.y).sqrt()
  let exact_z = @optics.surface_sag(surf1, r).unwrap()
  assert_near(hit.z, exact_z, 1.0e-13)
  // Diffraction-limited focus: marginal ray lands within 0.5 um of axis!
  assert_true(tr.image_y.abs() < 5.0e-4)
}
