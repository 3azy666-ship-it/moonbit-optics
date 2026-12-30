///|
/// Run all 7 classic optical benchmarks and emit audited engineering JSON summaries.
fn run() -> Result[Unit, @optics.OpticsError] {
  for name in @optics.benchmark_names() {
    let sys = match @optics.load_benchmark(name) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    let snap = match sys.analyze(spot_rings=4, mtf_fft_size=64) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    let summary : Json = {
      "benchmark": ToJson::to_json(name),
      "title": ToJson::to_json(snap.title),
      "efl_mm": ToJson::to_json(snap.paraxial.efl),
      "bfl_mm": ToJson::to_json(snap.paraxial.bfl),
      "f_number": ToJson::to_json(snap.paraxial.working_f_number),
      "mean_rms_spot_um": ToJson::to_json(snap.spot.mean_rms_radius_mm * 1000.0),
      "on_axis_strehl": ToJson::to_json(snap.wavefront_on_axis.strehl_exact),
      "on_axis_wfe_rms_waves": ToJson::to_json(
        snap.wavefront_on_axis.opd_rms_waves,
      ),
      "mtf_30_t": ToJson::to_json(snap.mtf_on_axis.mtf_at_30_lpmm_t),
      "audit": ToJson::to_json(snap.audit),
    }
    println(summary.stringify())
  }
  Ok(())
}

///|
fn main {
  if run() is Err(e) {
    let err_out : Json = { "error": ToJson::to_json(e) }
    println(err_out.stringify())
  }
}
