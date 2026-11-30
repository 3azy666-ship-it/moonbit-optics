///|
/// Render the complete offline HTML optical engineering report for the Cooke Triplet to stdout.
fn main {
  let sys = @optics.load_benchmark("cooke_triplet").unwrap()
  let html = @optics.render_report_html(sys).unwrap()
  println(html)
}
