///|
/// Render the complete offline HTML optical engineering report for the Cooke Triplet to stdout.
fn run() -> Result[Unit, @optics.OpticsError] {
  let sys = match @optics.load_benchmark("cooke_triplet") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let html = match @optics.render_report_html(sys) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  println(html)
  Ok(())
}

///|
fn main {
  if run() is Err(e) {
    println("ERROR: " + ToJson::to_json(e).stringify())
  }
}
