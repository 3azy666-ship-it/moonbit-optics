///|
/// Render the 2D optical cross-section SVG diagram of the Classic Cooke Triplet to stdout.
fn main {
  match @optics.load_benchmark("cooke_triplet") {
    Ok(sys) => println(@optics.render_layout_svg(sys))
    Err(e) => println("ERROR: " + ToJson::to_json(e).stringify())
  }
}
