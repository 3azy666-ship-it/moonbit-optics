///|
/// Render the 2D optical cross-section SVG diagram of the Classic Cooke Triplet to stdout.
fn main {
  let sys = @optics.load_benchmark("cooke_triplet").unwrap()
  println(@optics.render_layout_svg(sys))
}
