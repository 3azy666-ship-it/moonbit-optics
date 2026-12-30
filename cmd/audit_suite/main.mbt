///|
/// Emit comprehensive deterministic numerical audit JSON across all 7 benchmarks
/// for cross-backend (JS / Wasm-GC / Native) parity and independent Python+NumPy oracle validation.
fn run() -> Result[Unit, @optics.OpticsError] {
  let names : Array[String] = match @env.get_env_var("OPTICS_BENCHMARK") {
    Some(single) =>
      if single.is_empty() || single == "all" {
        @optics.benchmark_names()
      } else {
        [single]
      }
    None => @optics.benchmark_names()
  }
  let records : Array[Json] = []
  for name in names {
    let sys = match @optics.load_benchmark(name) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    let snap = match sys.analyze(spot_rings=4, mtf_fft_size=64) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    // Deterministic probe rays (on-axis marginal, skew ray, off-axis chief & upper marginal)
    let r_marg = match sys.trace_ray(0, 0.0, 0.8) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    let r_skew = match sys.trace_ray(0, 0.5, 0.5) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    let off_f = if sys.fields.length() > 1 {
      sys.fields.length() - 1
    } else {
      0
    }
    let r_chief_off = match sys.trace_ray(off_f, 0.0, 0.0) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    let r_upper_off = match sys.trace_ray(off_f, 0.0, 0.6) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    let rec : Json = {
      "name": ToJson::to_json(name),
      "paraxial": ToJson::to_json(snap.paraxial),
      "seidel": {
        "sum_s1": ToJson::to_json(snap.seidel.sum_s1),
        "sum_s2": ToJson::to_json(snap.seidel.sum_s2),
        "sum_s3": ToJson::to_json(snap.seidel.sum_s3),
        "sum_s4": ToJson::to_json(snap.seidel.sum_s4),
        "sum_s5": ToJson::to_json(snap.seidel.sum_s5),
        "sum_cl": ToJson::to_json(snap.seidel.sum_cl),
        "sum_ct": ToJson::to_json(snap.seidel.sum_ct),
      },
      "probes": {
        "on_axis_marginal_y": ToJson::to_json(r_marg.image_y),
        "on_axis_marginal_opl": ToJson::to_json(r_marg.total_opl),
        "on_axis_skew_x": ToJson::to_json(r_skew.image_x),
        "on_axis_skew_y": ToJson::to_json(r_skew.image_y),
        "off_axis_chief_y": ToJson::to_json(r_chief_off.image_y),
        "off_axis_upper_y": ToJson::to_json(r_upper_off.image_y),
      },
      "spot_mean_rms_mm": ToJson::to_json(snap.spot.mean_rms_radius_mm),
      "wavefront_rms_waves": ToJson::to_json(
        snap.wavefront_on_axis.opd_rms_waves,
      ),
      "strehl_exact": ToJson::to_json(snap.wavefront_on_axis.strehl_exact),
      "mtf_30_t": ToJson::to_json(snap.mtf_on_axis.mtf_at_30_lpmm_t),
      "mtf_50_t": ToJson::to_json(snap.mtf_on_axis.mtf_at_50_lpmm_t),
      "audit": ToJson::to_json(snap.audit),
    }
    records.push(rec)
  }
  let out : Json = { "benchmarks": Json::array(records) }
  println(out.stringify())
  Ok(())
}

///|
fn main {
  if run() is Err(e) {
    let err_out : Json = { "error": ToJson::to_json(e) }
    println(err_out.stringify())
  }
}
