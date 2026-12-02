///|
/// 3D Cartesian vector (millimeters for positions, dimensionless unit vectors for ray directions).
#derive(Debug, Eq, ToJson)
pub(all) struct Vec3 {
  x : Double
  y : Double
  z : Double
}

///|
/// Construct a 3D vector.
pub fn Vec3::new(x : Double, y : Double, z : Double) -> Vec3 {
  { x, y, z, }
}

///|
/// Dot product of two 3D vectors.
pub fn Vec3::dot(self : Vec3, other : Vec3) -> Double {
  self.x * other.x + self.y * other.y + self.z * other.z
}

///|
/// Cross product of two 3D vectors.
pub fn Vec3::cross(self : Vec3, other : Vec3) -> Vec3 {
  {
    x: self.y * other.z - self.z * other.y,
    y: self.z * other.x - self.x * other.z,
    z: self.x * other.y - self.y * other.x,
  }
}

///|
/// Euclidean norm (length) of a 3D vector.
pub fn Vec3::norm(self : Vec3) -> Double {
  (self.x * self.x + self.y * self.y + self.z * self.z).sqrt()
}

///|
/// Unit-normalized 3D vector (returns zero vector if norm is tiny).
pub fn Vec3::normalize(self : Vec3) -> Vec3 {
  let n = self.norm()
  if n < 1.0e-30 {
    { x: 0.0, y: 0.0, z: 0.0, }
  } else {
    { x: self.x / n, y: self.y / n, z: self.z / n, }
  }
}

///|
/// Vector addition.
pub fn Vec3::add(self : Vec3, other : Vec3) -> Vec3 {
  { x: self.x + other.x, y: self.y + other.y, z: self.z + other.z, }
}

///|
/// Vector subtraction.
pub fn Vec3::sub(self : Vec3, other : Vec3) -> Vec3 {
  { x: self.x - other.x, y: self.y - other.y, z: self.z - other.z, }
}

///|
/// Scalar multiplication.
pub fn Vec3::scale(self : Vec3, s : Double) -> Vec3 {
  { x: self.x * s, y: self.y * s, z: self.z * s, }
}

///|
/// Optical medium following a surface.
#derive(Debug, Eq, ToJson)
pub(all) enum GlassModel {
  /// Vacuum / standard air (n = 1.0).
  Air
  /// Reflective mirror surface (reverses propagation sign convention).
  Mirror
  /// Named glass looked up in the built-in Schott/Malitson dispersion catalog.
  Catalog(String)
  /// Explicit 3-term Sellmeier dispersion formula:
  /// n^2(lambda) = 1 + B1*L^2/(L^2 - C1) + B2*L^2/(L^2 - C2) + B3*L^2/(L^2 - C3), lambda in um.
  Sellmeier(String, Double, Double, Double, Double, Double, Double)
  /// Model glass defined by refractive index nd (at 0.5875618 um) and Abbe number Vd
  /// using a Cauchy-style dispersion interpolation between F (0.4861327 um) and C (0.6562725 um).
  ModelGlass(String, Double, Double)
}

///|
/// Optical surface sag profile model.
#derive(Debug, Eq, ToJson)
pub(all) enum SurfaceType {
  /// Standard flat, spherical, or conic surface: z(r) = c*r^2 / (1 + sqrt(1 - (1+k)*c^2*r^2)).
  Standard
  /// Even polynomial asphere superimposed on base conic:
  /// z(r) = conic_sag(r) + a4*r^4 + a6*r^6 + a8*r^8 + a10*r^10.
  EvenAsphere(Double, Double, Double, Double)
}

///|
/// A single sequential optical surface in local vertex coordinates.
/// Surface 0 is the object surface; the last surface is the image plane.
#derive(Debug, Eq, ToJson)
pub(all) struct Surface {
  index : Int32
  comment : String
  /// Surface curvature c = 1 / R in mm^-1 (0.0 represents a flat surface).
  curvature : Double
  /// Axial distance along optical axis to the next surface in mm.
  /// For an infinite object (surface 0), thickness is conventionally 1.0e10 or ignored.
  thickness : Double
  /// Medium immediately following this surface.
  glass : GlassModel
  /// Clear semi-diameter aperture in mm (used for vignetting checks and layout rendering).
  semi_diameter : Double
  /// Conic constant k (0 = sphere, -1 = paraboloid, k < -1 = hyperboloid, -1 < k < 0 = prolate ellipsoid).
  conic : Double
  surface_type : SurfaceType
  is_stop : Bool
  /// Optional manufacturing decenter / tilt perturbations (mm and degrees).
  decenter_x : Double
  decenter_y : Double
  tilt_x_deg : Double
  tilt_y_deg : Double
}

///|
/// System aperture definition.
#derive(Debug, Eq, ToJson)
pub(all) enum ApertureSpec {
  /// Entrance pupil diameter (EPD) in mm.
  EntrancePupilDiameter(Double)
  /// Image-space working paraxial F-number (F/# = EFL / EPD for infinite conjugate).
  ImageSpaceFNumber(Double)
}

///|
/// Field definition for object rays.
#derive(Debug, Eq, ToJson)
pub(all) enum FieldSpec {
  /// Field angle in degrees (hx_deg, hy_deg) for object at infinity.
  AngleDeg(Double, Double)
  /// Object height in mm (ox_mm, oy_mm) for finite conjugate systems.
  ObjectHeightMm(Double, Double)
}

///|
/// Spectral wavelength channel (micrometers) and polychromatic weight.
#derive(Debug, Eq, ToJson)
pub(all) struct WavelengthSpec {
  wavelength_um : Double
  weight : Double
}

///|
/// Complete sequential optical system prescription.
#derive(Debug, Eq, ToJson)
pub(all) struct LensSystem {
  title : String
  notes : String
  aperture : ApertureSpec
  wavelengths : Array[WavelengthSpec]
  primary_wavelength_idx : Int32
  fields : Array[FieldSpec]
  surfaces : Array[Surface]
}

///|
/// Structured error type for parsing, glass lookup, validation, ray tracing, and numerical solving.
#derive(Debug, Eq, ToJson)
pub(all) enum OpticsError {
  ParseError(Int32, String, String)
  UnknownGlass(String)
  ValidationError(Int32, String)
  NumericalError(String, String)
  RayTraceFailure(Int32, String)
}

///|
/// Exact paraxial Gaussian optical properties derived from ABCD ray transfer and marginal/chief rays.
#derive(Debug, Eq, ToJson)
pub(all) struct ParaxialSummary {
  wavelength_um : Double
  efl : Double
  bfl : Double
  ffl : Double
  total_track : Double
  enp_z : Double
  enp_diameter : Double
  exp_z : Double
  exp_diameter : Double
  working_f_number : Double
  image_na : Double
  magnification : Double
  petzval_sum : Double
  petzval_radius : Double
  lagrange_invariant : Double
  max_lagrange_drift : Double
  paraxial_image_height : Double
  paraxial_focus_shift : Double
  abcd_a : Double
  abcd_b : Double
  abcd_c : Double
  abcd_d : Double
  stop_surface : Int32
  is_infinite_conjugate : Bool
}

///|
/// Surface-by-surface 3rd-order Seidel and chromatic aberration contributions (in mm).
#derive(Debug, Eq, ToJson)
pub(all) struct SurfaceSeidel {
  surface_index : Int32
  comment : String
  s1_spherical : Double
  s2_coma : Double
  s3_astigmatism : Double
  s4_petzval : Double
  s5_distortion : Double
  cl_axial_color : Double
  ct_lateral_color : Double
  marginal_y : Double
  marginal_u_after : Double
  chief_y : Double
  chief_u_after : Double
}

///|
/// Complete Seidel 3rd-order aberration breakdown and wavefront conversion.
#derive(Debug, Eq, ToJson)
pub(all) struct SeidelReport {
  wavelength_um : Double
  surfaces : Array[SurfaceSeidel]
  sum_s1 : Double
  sum_s2 : Double
  sum_s3 : Double
  sum_s4 : Double
  sum_s5 : Double
  sum_cl : Double
  sum_ct : Double
  /// Wavefront aberration coefficients in waves at the primary wavelength.
  w040_spherical_waves : Double
  w131_coma_waves : Double
  w222_astigmatism_waves : Double
  w220_field_curvature_waves : Double
  w311_distortion_waves : Double
  /// Paraxial transverse spherical aberration blur radius at image plane (mm).
  transverse_spherical_mm : Double
  /// Longitudinal axial color (F - C focus shift in mm).
  longitudinal_color_mm : Double
}

///|
/// Single surface intersection state along a traced 3D skew ray.
#derive(Debug, Eq, ToJson)
pub(all) struct SurfaceHit {
  surface_index : Int32
  /// Global coordinates (mm) with surface 1 vertex at z = 0.
  global_pos : Vec3
  /// Local coordinates relative to surface vertex (mm).
  local_pos : Vec3
  /// Unit surface normal in global coordinates.
  normal : Vec3
  /// Unit ray direction immediately after refraction/reflection at this surface.
  dir_after : Vec3
  /// Refractive index before and after this surface (signed for mirrors).
  n_before : Double
  n_after : Double
  /// Vector Snell/reflection law residual |k' x n - (n/n') (k x n)|.
  snell_residual : Double
  /// Cumulative optical path length from surface 1 entrance reference plane (mm).
  cumulative_opl : Double
  /// Whether the ray exceeded this surface's clear semi-diameter.
  vignetted : Bool
}

///|
/// Complete 3D skew ray trace history across an optical system.
#derive(Debug, Eq, ToJson)
pub(all) struct RayTraceResult {
  wavelength_um : Double
  field_idx : Int32
  px : Double
  py : Double
  hits : Array[SurfaceHit]
  image_x : Double
  image_y : Double
  image_dir : Vec3
  total_opl : Double
  max_snell_residual : Double
  vignetted : Bool
  tir : Bool
  failed_surface : Int32
}

///|
/// A single ray landing point in a spot diagram.
#derive(Debug, Eq, ToJson)
pub(all) struct SpotRayPoint {
  wavelength_idx : Int32
  px : Double
  py : Double
  x_mm : Double
  y_mm : Double
}

///|
/// Polychromatic spot diagram statistics for a single field point.
#derive(Debug, Eq, ToJson)
pub(all) struct SpotFieldResult {
  field_idx : Int32
  field_label : String
  chief_x_mm : Double
  chief_y_mm : Double
  centroid_x_mm : Double
  centroid_y_mm : Double
  rms_radius_mm : Double
  geo_radius_mm : Double
  airy_radius_mm : Double
  diffraction_limited : Bool
  distortion_pct : Double
  traced_rays : Int32
  vignetted_rays : Int32
  points : Array[SpotRayPoint]
}

///|
/// Multi-field polychromatic spot diagram report.
#derive(Debug, Eq, ToJson)
pub(all) struct SpotReport {
  fields : Array[SpotFieldResult]
  max_rms_radius_mm : Double
  mean_rms_radius_mm : Double
  best_focus_shift_mm : Double
  best_focus_rms_mm : Double
}

///|
/// Single point on a transverse ray aberration fan curve.
#derive(Debug, Eq, ToJson)
pub(all) struct RayFanSample {
  pupil_coord : Double
  aberration_mm : Double
  valid : Bool
}

///|
/// Tangential and sagittal transverse ray fan for one field and wavelength.
#derive(Debug, Eq, ToJson)
pub(all) struct RayFanResult {
  field_idx : Int32
  wavelength_idx : Int32
  wavelength_um : Double
  tangential : Array[RayFanSample]
  sagittal : Array[RayFanSample]
  max_abs_aberration_mm : Double
}

///|
/// Noll-ordered orthonormal Zernike wavefront decomposition (Z1..Z15, in waves).
#derive(Debug, Eq, ToJson)
pub(all) struct ZernikeCoefficients {
  z1_piston : Double
  z2_tilt_x : Double
  z3_tilt_y : Double
  z4_defocus : Double
  z5_astig_oblique : Double
  z6_astig_vertical : Double
  z7_coma_y : Double
  z8_coma_x : Double
  z9_trefoil_y : Double
  z10_trefoil_x : Double
  z11_spherical : Double
  z12_sec_astig_v : Double
  z13_sec_astig_o : Double
  z14_quadrafoil_x : Double
  z15_quadrafoil_y : Double
  fit_residual_rms_waves : Double
}

///|
/// Exit-pupil Optical Path Difference (OPD) wavefront analysis and Strehl ratio.
#derive(Debug, Eq, ToJson)
pub(all) struct WavefrontReport {
  field_idx : Int32
  wavelength_um : Double
  grid_size : Int32
  valid_samples : Int32
  opd_pv_waves : Double
  opd_rms_waves : Double
  strehl_marechal : Double
  strehl_exact : Double
  diffraction_limited : Bool
  zernike : ZernikeCoefficients
}

///|
/// Single frequency point of Tangential, Sagittal, and Diffraction-Limited MTF.
#derive(Debug, Eq, ToJson)
pub(all) struct MtfPoint {
  freq_lpmm : Double
  mtf_tangential : Double
  mtf_sagittal : Double
  mtf_diffraction_limit : Double
}

///|
/// Diffraction PSF/MTF report computed via pure MoonBit 2D Radix-2 FFT.
#derive(Debug, Eq, ToJson)
pub(all) struct MtfResult {
  field_idx : Int32
  wavelength_um : Double
  fft_size : Int32
  cutoff_freq_lpmm : Double
  strehl_psf : Double
  parseval_rel_err : Double
  mtf_at_30_lpmm_t : Double
  mtf_at_30_lpmm_s : Double
  mtf_at_50_lpmm_t : Double
  mtf_at_50_lpmm_s : Double
  curve : Array[MtfPoint]
}

///|
/// Design parameter selectable as a variable in Damped Least Squares optimization.
#derive(Debug, Eq, ToJson)
pub(all) enum OptimizationVariable {
  Curvature(Int32)
  Thickness(Int32)
  Conic(Int32)
  AsphereA4(Int32)
  AsphereA6(Int32)
  AsphereA8(Int32)
  AsphereA10(Int32)
}

///|
/// Configuration for Damped Least Squares (Levenberg-Marquardt) optical optimization.
#derive(Debug, Eq, ToJson)
pub(all) struct OptimizationConfig {
  variables : Array[OptimizationVariable]
  target_efl_mm : Double?
  efl_weight : Double
  axial_color_weight : Double
  min_glass_thickness_mm : Double
  min_air_thickness_mm : Double
  max_iterations : Int32
  initial_damping : Double
  convergence_tol : Double
}

///|
/// Single iteration telemetry record from the DLS optimizer.
#derive(Debug, Eq, ToJson)
pub(all) struct OptimizationIteration {
  iteration : Int32
  merit : Double
  mean_rms_spot_mm : Double
  efl_mm : Double
  damping : Double
  accepted : Bool
}

///|
/// Result of automatic Damped Least Squares lens optimization.
#derive(Debug, Eq, ToJson)
pub(all) struct OptimizationResult {
  initial_merit : Double
  final_merit : Double
  initial_mean_rms_mm : Double
  final_mean_rms_mm : Double
  improvement_factor : Double
  iterations : Int32
  converged : Bool
  history : Array[OptimizationIteration]
  optimized_system : LensSystem
}

///|
/// Manufacturing tolerance bounds applied during sensitivity / RSS tolerancing.
#derive(Debug, Eq, ToJson)
pub(all) struct ToleranceSpec {
  radius_pct : Double
  thickness_mm : Double
  index_delta : Double
  decenter_mm : Double
  tilt_deg : Double
  use_back_focus_compensator : Bool
}

///|
/// Per-surface manufacturing perturbation sensitivity entry.
#derive(Debug, Eq, ToJson)
pub(all) struct ToleranceSensitivity {
  surface_index : Int32
  parameter : String
  delta_value : Double
  rms_change_plus_mm : Double
  rms_change_minus_mm : Double
  max_rms_degradation_mm : Double
  efl_change_mm : Double
}

///|
/// Complete manufacturing tolerance budget report (RSS & worst-case).
#derive(Debug, Eq, ToJson)
pub(all) struct ToleranceReport {
  nominal_mean_rms_mm : Double
  rss_degradation_mm : Double
  as_built_rss_rms_mm : Double
  worst_case_rms_mm : Double
  sensitivities : Array[ToleranceSensitivity]
}

///|
/// Independent physical conservation audit certificate for an optical system.
#derive(Debug, Eq, ToJson)
pub(all) struct OpticsAuditCertificate {
  valid_prescription : Bool
  max_snell_residual : Double
  max_reversibility_pos_mm : Double
  max_reversibility_dir : Double
  max_lagrange_drift : Double
  paraxial_limit_efl_rel_err : Double
  parseval_rel_err : Double
  rays_audited : Int32
  certified : Bool
  notes : String
}

///|
/// Full evaluated engineering snapshot of an optical system (for JSON export and CI regression diff).
#derive(Debug, Eq, ToJson)
pub(all) struct SystemSnapshot {
  title : String
  paraxial : ParaxialSummary
  seidel : SeidelReport
  spot : SpotReport
  wavefront_on_axis : WavefrontReport
  mtf_on_axis : MtfResult
  audit : OpticsAuditCertificate
}

///|
/// Structured regression diff between a baseline and candidate optical system snapshot.
#derive(Debug, Eq, ToJson)
pub(all) struct SnapshotDiff {
  efl_delta_mm : Double
  bfl_delta_mm : Double
  mean_rms_delta_mm : Double
  max_rms_delta_mm : Double
  strehl_delta : Double
  mtf30_delta : Double
  passed : Bool
  regressions : Array[String]
}

///|
/// Single pupil-zone sample on a Longitudinal Spherical Aberration (LSA) curve.
#derive(Debug, Eq, ToJson)
pub(all) struct LsaSample {
  pupil_zone : Double
  axial_shift_mm : Double
  valid : Bool
}

///|
/// Longitudinal spherical aberration curve for a single wavelength channel.
#derive(Debug, Eq, ToJson)
pub(all) struct LsaWavelengthCurve {
  wavelength_idx : Int32
  wavelength_um : Double
  paraxial_focus_shift_mm : Double
  marginal_focus_shift_mm : Double
  samples : Array[LsaSample]
}

///|
/// Complete Longitudinal Spherical & Chromatic Focal Shift report across all wavelengths.
#derive(Debug, Eq, ToJson)
pub(all) struct LsaReport {
  curves : Array[LsaWavelengthCurve]
  max_abs_lsa_mm : Double
  chromatic_focal_shift_mm : Double
}

///|
/// Finite-ray astigmatic field curvature (T/S focus shifts) and distortion at one field point.
#derive(Debug, Eq, ToJson)
pub(all) struct FieldCurveSample {
  field_fraction : Double
  field_value : Double
  tangential_shift_mm : Double
  sagittal_shift_mm : Double
  astigmatism_mm : Double
  distortion_pct : Double
  valid : Bool
}

///|
/// Field curvature (T/S) and optical distortion curves across the full field of view.
#derive(Debug, Eq, ToJson)
pub(all) struct FieldCurvatureReport {
  is_angular_field : Bool
  max_field_value : Double
  max_astigmatism_mm : Double
  max_abs_distortion_pct : Double
  samples : Array[FieldCurveSample]
}

///|
/// Optical surface coating model for Fresnel polarization reflectance/transmittance.
#derive(Debug, Eq, ToJson)
pub(all) enum CoatingModel {
  /// Bare uncoated dielectric interface (exact Fresnel s/p reflectance).
  Uncoated
  /// Quarter-wave MgF2 (n ~ 1.38) single-layer anti-reflection coating centered at `ref_wavelength_um`.
  SingleLayerMgF2(Double)
  /// Exact Abeles 2x2 transfer-matrix dielectric multilayer stack specified from air side toward
  /// substrate as `(refractive_index, physical_thickness_um)` pairs (auto-reversed on glass-to-air exit).
  MultiLayer(Array[(Double, Double)])
  /// Idealized constant surface reflectance (e.g. 0.98 for protected aluminum mirror or 0.005 broadband AR).
  FixedReflectance(Double)
}

///|
/// Per-surface Fresnel polarization reflectance and transmittance along a ray.
#derive(Debug, Eq, ToJson)
pub(all) struct FresnelSurfaceMetrics {
  surface_index : Int32
  incidence_deg : Double
  rs : Double
  rp : Double
  r_unpolarized : Double
  t_unpolarized : Double
}

///|
/// Total Fresnel throughput along a traced ray.
#derive(Debug, Eq, ToJson)
pub(all) struct RayTransmissionResult {
  wavelength_um : Double
  total_transmittance : Double
  total_reflectance_loss : Double
  surfaces : Array[FresnelSurfaceMetrics]
}

///|
/// Relative illumination sample across the field of view.
#derive(Debug, Eq, ToJson)
pub(all) struct RelativeIlluminationPoint {
  field_fraction : Double
  field_value : Double
  relative_illumination : Double
  unvignetted_fraction : Double
  mean_fresnel_transmittance : Double
}

///|
/// Full-field Relative Illumination report combining cos^4, physical vignetting, and Fresnel loss.
#derive(Debug, Eq, ToJson)
pub(all) struct RelativeIlluminationReport {
  on_axis_transmittance : Double
  min_relative_illumination : Double
  samples : Array[RelativeIlluminationPoint]
}

///|
/// Single radial point on a diffraction Encircled Energy curve.
#derive(Debug, Eq, ToJson)
pub(all) struct EncircledEnergyPoint {
  radius_um : Double
  enclosed_fraction : Double
}

///|
/// 2D FFT PSF diffraction Encircled Energy report (`EE50`, `EE80`, `EE90`).
#derive(Debug, Eq, ToJson)
pub(all) struct EncircledEnergyReport {
  field_idx : Int32
  wavelength_um : Double
  airy_radius_um : Double
  ee50_radius_um : Double
  ee80_radius_um : Double
  ee90_radius_um : Double
  curve : Array[EncircledEnergyPoint]
}

///|
/// Single defocus sample in a Through-Focus MTF sweep.
#derive(Debug, Eq, ToJson)
pub(all) struct ThroughFocusMtfSample {
  defocus_mm : Double
  mtf_tangential : Double
  mtf_sagittal : Double
  strehl_psf : Double
}

///|
/// Through-Focus Diffraction MTF sweep report and Depth of Focus (DOF).
#derive(Debug, Eq, ToJson)
pub(all) struct ThroughFocusMtfReport {
  field_idx : Int32
  wavelength_um : Double
  target_freq_lpmm : Double
  threshold_mtf : Double
  best_focus_defocus_mm : Double
  peak_mtf_avg : Double
  depth_of_focus_mm : Double
  samples : Array[ThroughFocusMtfSample]
}

///|
/// Deterministic seeded Monte Carlo manufacturing tolerance yield report.
#derive(Debug, Eq, ToJson)
pub(all) struct MonteCarloToleranceReport {
  trials : Int32
  seed : UInt64
  nominal_rms_mm : Double
  mean_rms_mm : Double
  median_rms_mm : Double
  p90_rms_mm : Double
  p98_rms_mm : Double
  max_rms_mm : Double
  spec_limit_rms_mm : Double
  pass_yield_pct : Double
}

///|
/// Input laser Gaussian beam specification for paraxial ABCD complex `q`-parameter propagation.
/// `waist_z_mm` is the input waist location relative to surface 1 vertex (`z = 0`, negative = before lens).
#derive(Debug, Eq, ToJson)
pub(all) struct GaussianBeamInput {
  waist_radius_mm : Double
  waist_z_mm : Double
  wavelength_um : Double
  m2 : Double
}

///|
/// Per-surface Gaussian laser beam metrics computed via unimodular ABCD complex `q` propagation.
#derive(Debug, Eq, ToJson)
pub(all) struct GaussianBeamSurface {
  surface_index : Int32
  z_mm : Double
  beam_radius_mm : Double
  wavefront_radius_mm : Double
  gouy_phase_rad : Double
  aperture_clip_ratio : Double
}

///|
/// Complete Gaussian laser beam propagation report with beam parameter product conservation check.
#derive(Debug, Eq, ToJson)
pub(all) struct GaussianBeamReport {
  wavelength_um : Double
  m2 : Double
  input_waist_mm : Double
  input_rayleigh_mm : Double
  output_waist_mm : Double
  output_waist_z_from_image_mm : Double
  output_rayleigh_mm : Double
  output_divergence_mrad : Double
  image_plane_radius_mm : Double
  min_clip_ratio : Double
  bpp_conservation_rel_err : Double
  surfaces : Array[GaussianBeamSurface]
}
