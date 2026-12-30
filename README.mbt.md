# MoonBit Optics Executable Public API Guide (`README.mbt.md`)

- **Package**: [mooncakes.io/docs/3azy666-ship-it/optics](https://mooncakes.io/docs/3azy666-ship-it/optics) (`moon add 3azy666-ship-it/optics@0.3.3`, `moonc >= 1.0.0-rc3`)
- All code examples below are executable MoonBit documentation tests (`mbt check`) compiled and run automatically by `moon test` (debug and `--release`) across JavaScript (`js`), WebAssembly GC (`wasm-gc`), and Native (`native`).

## 1. Zemax `.zmx` Import (with `UNIT CM` Equivalence), Conservation Audit & Round-Trip Diff

```mbt check
///|
test "readme zmx import, cm unit equivalence, conservation audit, and round-trip diff" {
  let doublet = @optics.load_benchmark("fraunhofer_doublet").unwrap()
  let snap = doublet.analyze(spot_rings=4, mtf_fft_size=64).unwrap()
  assert_true(snap.audit.certified)
  assert_true(snap.audit.max_snell_residual < 1.0e-12)
  assert_true(snap.audit.max_lagrange_drift < 1.0e-12)
  assert_true(snap.audit.parseval_rel_err < 1.0e-11)

  // Equivalent centimeter-unit Zemax prescription scales automatically to canonical mm
  let cm_zmx =
    #|MODE SEQ
    #|NAME Centimeter Singlet
    #|UNIT CM X W X CM MR CPMM
    #|ENPD 1.0
    #|WAVM 1 0.5875618 1.0
    #|PWAV 1
    #|SURF 0
    #|  DISZ INFINITY
    #|SURF 1
    #|  STOP
    #|  RADI 10.0
    #|  DISZ 0.4
    #|  GLAS N-BK7
    #|  DIAM 0.8
    #|SURF 2
    #|  RADI -10.0
    #|  DISZ 9.5
    #|  DIAM 0.8
    #|SURF 3
    #|  DISZ 0.0
    #|  DIAM 0.5
  let cm_sys = @optics.LensSystem::from_zmx(cm_zmx).unwrap()
  let cm_p = cm_sys.paraxial_analysis().unwrap()
  // R = +/-100 mm in N-BK7 (n ~ 1.5168) => EFL ~ 97.4 mm (NOT 9.74 mm)
  assert_true(cm_p.efl > 95.0 && cm_p.efl < 100.0)
  assert_true(cm_sys.audit_system().unwrap().certified)

  // Lossless .zmx round-trip and CI regression snapshot diff
  let rt = @optics.LensSystem::from_zmx(doublet.to_zmx()).unwrap()
  let snap_rt = rt.analyze(spot_rings=4, mtf_fft_size=64).unwrap()
  let diff = @optics.compare_snapshots(snap, snap_rt)
  assert_true(diff.passed)
  assert_true(diff.efl_delta_mm.abs() < 1.0e-10)
}
```

## 2. Polychromatic Diffraction MTF, Abeles Multilayer AR Coating & Gaussian Laser Beam

```mbt check
///|
test "readme polychromatic mtf, abeles bbar coating, and gaussian beam propagation" {
  let cooke = @optics.load_benchmark("cooke_triplet").unwrap()
  let pmtf = cooke.compute_polychromatic_mtf(0, fft_size=64).unwrap()
  assert_true(pmtf.mtf_at_30_lpmm_t > 0.70)

  // 3-layer Q-H-Q broadband AR stack via exact Abeles 2x2 transfer matrix
  let bbar = @optics.CoatingModel::broadband_ar_3layer(
    cooke.primary_wavelength_um(),
  )
  let ri = cooke.compute_relative_illumination(coating=bbar).unwrap()
  assert_true(ri.on_axis_transmittance > 0.97)

  // Paraxial ABCD complex q-parameter Gaussian laser beam propagation
  let beam = @optics.GaussianBeamInput::new(
    2.0,
    cooke.primary_wavelength_um(),
    waist_z_mm=0.0,
    m2=1.0,
  )
  let prop = cooke.propagate_gaussian_beam(beam).unwrap()
  assert_true(prop.output_waist_mm > 0.0 && prop.output_waist_mm < 0.02)
  assert_true(prop.bpp_conservation_rel_err < 1.0e-12)
}
```

## 3. Automatic Damped Least Squares (DLS) Lens Optimization & Tolerancing

```mbt check
///|
test "readme dls optimization and manufacturing tolerancing" {
  let start = @optics.load_benchmark("aberrated_doublet").unwrap()
  let cfg = @optics.OptimizationConfig::default(
    [
      @optics.Curvature(1),
      @optics.Curvature(2),
      @optics.Curvature(3),
      @optics.Thickness(3),
    ],
    target_efl_mm=100.0,
  )
  let opt = start.optimize_dls(cfg).unwrap()
  assert_true(opt.improvement_factor > 5.0)
  assert_true(opt.optimized_system.audit_system().unwrap().certified)

  let tol = opt.optimized_system
    .run_tolerance_analysis(@optics.ToleranceSpec::precision())
    .unwrap()
  assert_true(tol.as_built_rss_rms_mm >= tol.nominal_mean_rms_mm)
}
```

## 4. Offline SVG Layout/Spot/Ray-Fan, HTML Dashboard & Plain-Text `.rpt` Report

```mbt check
///|
test "readme offline svg, html, and plain-text rpt reports" {
  let rc = @optics.load_benchmark("ritchey_chretien").unwrap()
  let snap = rc.analyze(spot_rings=3, mtf_fft_size=32).unwrap()
  let layout = @optics.render_layout_svg(rc)
  let spot_svg = @optics.render_spot_svg(rc, snap.spot)
  let fan = rc.compute_ray_fan(0).unwrap()
  let fan_svg = @optics.render_ray_fan_svg(rc, fan)
  let html = @optics.render_report_html(rc).unwrap()
  let rpt = @optics.format_prescription_report_text(rc, snap)

  assert_true(layout.has_prefix("<svg "))
  assert_true(spot_svg.has_prefix("<svg "))
  assert_true(fan_svg.has_prefix("<svg "))
  assert_true(html.has_prefix("<!DOCTYPE html>"))
  assert_true(rpt.contains("Audit Certificate            : CERTIFIED"))
}
```
