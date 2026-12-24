///|
/// Return the Zemax `.zmx` prescription text for one of the 7 built-in optical benchmarks:
/// - `fraunhofer_doublet`: 100mm f/5 Fraunhofer Achromatic Doublet (N-BK7 + N-F2)
/// - `cooke_triplet`: 50mm f/4 Cooke Triplet (N-SK16 / N-F2 / N-SK16, 20 deg half-field)
/// - `double_gauss`: 50mm f/2 6-element Double Gauss (N-LAK9 / N-F2 / N-SF5, 14 deg half-field)
/// - `ritchey_chretien`: 1000mm f/8 Ritchey-Chretien hyperbolic 2-mirror telescope (S1=0, S2=0)
/// - `aspheric_singlet`: 25mm f/2 Fused Silica Even-Asphere laser collimator (Strehl > 0.999)
/// - `aberrated_doublet`: Poorly-bent 100mm f/4 starting doublet for DLS optimization demos
/// - `finite_relay`: Symmetrical 1:1 finite-conjugate achromatic relay (m=-1.0, S2=S5=CT=0)
pub fn benchmark_zmx(name : String) -> Result[String, OpticsError] {
  match name {
    "fraunhofer_doublet" => {
      let zmx =
        #|VERS 261130
        #|MODE SEQ
        #|NAME Fraunhofer Achromatic Doublet 100mm f/5 (N-BK7 + N-F2)
        #|NOTE 0 Exact zero axial color and zero 3rd-order spherical aberration achromat
        #|UNIT MM X W X CM MR CPMM
        #|ENPD 20.0
        #|WAVM 1 0.4861327 1.0
        #|WAVM 2 0.5875618 2.0
        #|WAVM 3 0.6562725 1.0
        #|PWAV 2
        #|FTYP 0
        #|XFLN 0.0 0.0 0.0
        #|YFLN 0.0 1.5 3.0
        #|SURF 0
        #|  TYPE STANDARD
        #|  COMM Object at Infinity
        #|  CURV 0.0
        #|  DISZ INFINITY
        #|  DIAM 0.0
        #|SURF 1
        #|  TYPE STANDARD
        #|  COMM Crown Front (Stop)
        #|  STOP
        #|  CURV 0.0096963307
        #|  DISZ 4.5
        #|  GLAS N-BK7
        #|  DIAM 11.5
        #|SURF 2
        #|  TYPE STANDARD
        #|  COMM Cemented Interface
        #|  CURV -0.0356444732
        #|  DISZ 2.5
        #|  GLAS N-F2
        #|  DIAM 11.5
        #|SURF 3
        #|  TYPE STANDARD
        #|  COMM Flint Rear
        #|  CURV -0.0141336996
        #|  DISZ 98.299546
        #|  DIAM 11.5
        #|SURF 4
        #|  TYPE STANDARD
        #|  COMM Image Plane
        #|  CURV 0.0
        #|  DISZ 0.0
        #|  DIAM 8.0
      Ok(zmx)
    }
    "cooke_triplet" => {
      let zmx =
        #|VERS 261130
        #|MODE SEQ
        #|NAME Classic Cooke Triplet 50mm f/4 (20 deg half-field)
        #|NOTE 0 H. Dennis Taylor 3-element anastigmat (N-SK16 / N-F2 / N-SK16)
        #|UNIT MM X W X CM MR CPMM
        #|ENPD 12.5
        #|WAVM 1 0.4861327 1.0
        #|WAVM 2 0.5875618 2.0
        #|WAVM 3 0.6562725 1.0
        #|PWAV 2
        #|FTYP 0
        #|XFLN 0.0 0.0 0.0 0.0
        #|YFLN 0.0 10.0 14.0 20.0
        #|SURF 0
        #|  TYPE STANDARD
        #|  COMM Object at Infinity
        #|  CURV 0.0
        #|  DISZ INFINITY
        #|  DIAM 0.0
        #|SURF 1
        #|  TYPE STANDARD
        #|  COMM Front Crown Front
        #|  RADI 22.01359
        #|  DISZ 3.25896
        #|  GLAS N-SK16
        #|  DIAM 10.5
        #|SURF 2
        #|  TYPE STANDARD
        #|  COMM Front Crown Rear
        #|  RADI -435.76044
        #|  DISZ 6.00755
        #|  DIAM 10.5
        #|SURF 3
        #|  TYPE STANDARD
        #|  COMM Center Flint Front
        #|  RADI -22.21328
        #|  DISZ 0.99997
        #|  GLAS N-F2
        #|  DIAM 6.8
        #|SURF 4
        #|  TYPE STANDARD
        #|  COMM Center Flint Rear (Stop)
        #|  STOP
        #|  RADI 20.29192
        #|  DISZ 4.75041
        #|  DIAM 6.5
        #|SURF 5
        #|  TYPE STANDARD
        #|  COMM Rear Crown Front
        #|  RADI 79.68360
        #|  DISZ 2.95208
        #|  GLAS N-SK16
        #|  DIAM 8.5
        #|SURF 6
        #|  TYPE STANDARD
        #|  COMM Rear Crown Rear
        #|  RADI -18.39533
        #|  DISZ 42.20778
        #|  DIAM 8.5
        #|SURF 7
        #|  TYPE STANDARD
        #|  COMM Image Plane
        #|  CURV 0.0
        #|  DISZ 0.0
        #|  DIAM 19.0
      Ok(zmx)
    }
    "double_gauss" => {
      let zmx =
        #|VERS 261130
        #|MODE SEQ
        #|NAME Classic 6-Element Double Gauss 50mm f/2 (14 deg half-field)
        #|NOTE 0 Biotar/Mandler symmetric double-Gauss objective (50mm f/2, F/d/C)
        #|UNIT MM X W X CM MR CPMM
        #|ENPD 25.0
        #|WAVM 1 0.4861327 1.0
        #|WAVM 2 0.5875618 2.0
        #|WAVM 3 0.6562725 1.0
        #|PWAV 2
        #|FTYP 0
        #|XFLN 0.0 0.0 0.0
        #|YFLN 0.0 7.0 14.0
        #|SURF 0
        #|  TYPE STANDARD
        #|  COMM Object at Infinity
        #|  CURV 0.0
        #|  DISZ INFINITY
        #|  DIAM 0.0
        #|SURF 1
        #|  TYPE STANDARD
        #|  COMM L1 Front
        #|  CURV 0.0266234494
        #|  DISZ 5.02375
        #|  GLAS N-LAK9
        #|  DIAM 17.0
        #|SURF 2
        #|  TYPE STANDARD
        #|  COMM L1 Rear
        #|  CURV 0.0121988355
        #|  DISZ 0.28717
        #|  DIAM 17.0
        #|SURF 3
        #|  TYPE STANDARD
        #|  COMM L2 Front
        #|  CURV 0.0463150822
        #|  DISZ 8.04076
        #|  GLAS N-LAK9
        #|  DIAM 14.5
        #|SURF 4
        #|  TYPE STANDARD
        #|  COMM L2/L3 Cemented
        #|  CURV 0.0
        #|  DISZ 2.16928
        #|  GLAS N-F2
        #|  DIAM 14.5
        #|SURF 5
        #|  TYPE STANDARD
        #|  COMM L3 Rear Concave
        #|  CURV 0.0732035844
        #|  DISZ 8.18607
        #|  DIAM 11.0
        #|SURF 6
        #|  TYPE STANDARD
        #|  COMM Aperture Stop
        #|  STOP
        #|  CURV 0.0
        #|  DISZ 7.13790
        #|  DIAM 10.0
        #|SURF 7
        #|  TYPE STANDARD
        #|  COMM L4 Front Concave
        #|  CURV -0.0689816163
        #|  DISZ 2.16928
        #|  GLAS N-SF5
        #|  DIAM 11.5
        #|SURF 8
        #|  TYPE STANDARD
        #|  COMM L4/L5 Cemented
        #|  CURV 0.0
        #|  DISZ 6.22240
        #|  GLAS N-LAK9
        #|  DIAM 14.0
        #|SURF 9
        #|  TYPE STANDARD
        #|  COMM L5 Rear
        #|  CURV -0.0512377123
        #|  DISZ 0.28717
        #|  DIAM 14.0
        #|SURF 10
        #|  TYPE STANDARD
        #|  COMM L6 Front
        #|  CURV 0.0156219881
        #|  DISZ 3.93882
        #|  GLAS N-LAK9
        #|  DIAM 15.0
        #|SURF 11
        #|  TYPE STANDARD
        #|  COMM L6 Rear
        #|  CURV -0.0170367585
        #|  DISZ 30.059037
        #|  DIAM 15.0
        #|SURF 12
        #|  TYPE STANDARD
        #|  COMM Image Plane
        #|  CURV 0.0
        #|  DISZ 0.0
        #|  DIAM 14.0
      Ok(zmx)
    }
    "ritchey_chretien" => {
      let zmx =
        #|VERS 261130
        #|MODE SEQ
        #|NAME Ritchey-Chretien 1000mm f/8 Hyperbolic Cassegrain Telescope
        #|NOTE 0 Exact aplanatic two-mirror telescope (S1=0 and S2=0)
        #|UNIT MM X W X CM MR CPMM
        #|ENPD 125.0
        #|WAVM 1 0.5875618 1.0
        #|PWAV 1
        #|FTYP 0
        #|XFLN 0.0 0.0 0.0
        #|YFLN 0.0 0.25 0.5
        #|SURF 0
        #|  TYPE STANDARD
        #|  COMM Star Field at Infinity
        #|  CURV 0.0
        #|  DISZ INFINITY
        #|  DIAM 0.0
        #|SURF 1
        #|  TYPE STANDARD
        #|  COMM Primary Hyperbolic Mirror (Stop)
        #|  STOP
        #|  CURV -0.0015625000
        #|  DISZ -223.0303030303
        #|  GLAS MIRROR
        #|  CONI -1.08904347826087
        #|  DIAM 65.0
        #|SURF 2
        #|  TYPE STANDARD
        #|  COMM Secondary Hyperbolic Mirror
        #|  CURV -0.0035062500
        #|  DISZ 303.0303030303
        #|  GLAS MIRROR
        #|  CONI -4.70268763440860
        #|  DIAM 26.0
        #|SURF 3
        #|  TYPE STANDARD
        #|  COMM Cassegrain Focal Plane
        #|  CURV 0.0
        #|  DISZ 0.0
        #|  DIAM 12.0
      Ok(zmx)
    }
    "aspheric_singlet" => {
      let zmx =
        #|VERS 261130
        #|MODE SEQ
        #|NAME Even-Asphere Laser Collimator 25mm f/2 (Fused Silica, 632.8nm)
        #|NOTE 0 Diffraction-limited HeNe singlet using A4/A6/A8 even polynomial asphere
        #|UNIT MM X W X CM MR CPMM
        #|ENPD 12.5
        #|WAVM 1 0.6328 1.0
        #|PWAV 1
        #|FTYP 0
        #|XFLN 0.0 0.0
        #|YFLN 0.0 0.5
        #|SURF 0
        #|  TYPE STANDARD
        #|  COMM Collimated Laser Input
        #|  CURV 0.0
        #|  DISZ INFINITY
        #|  DIAM 0.0
        #|SURF 1
        #|  TYPE EVENASPH
        #|  COMM Front Even-Asphere (Stop)
        #|  STOP
        #|  CURV 0.0875239184
        #|  DISZ 4.0
        #|  GLAS FUSED-SILICA
        #|  PARM 2 -4.826868483269e-05
        #|  PARM 3 -2.245673701941e-07
        #|  PARM 4 -2.737224921503e-09
        #|  DIAM 7.0
        #|SURF 2
        #|  TYPE STANDARD
        #|  COMM Plano Rear Surface
        #|  CURV 0.0
        #|  DISZ 22.254667
        #|  DIAM 7.0
        #|SURF 3
        #|  TYPE STANDARD
        #|  COMM Focal Plane
        #|  CURV 0.0
        #|  DISZ 0.0
        #|  DIAM 2.0
      Ok(zmx)
    }
    "aberrated_doublet" => {
      let zmx =
        #|VERS 261130
        #|MODE SEQ
        #|NAME Aberrated Starting Doublet 100mm f/4 (DLS Optimization Demo)
        #|NOTE 0 Deliberately unoptimized starting doublet for Levenberg-Marquardt DLS demo
        #|UNIT MM X W X CM MR CPMM
        #|ENPD 25.0
        #|WAVM 1 0.4861327 1.0
        #|WAVM 2 0.5875618 2.0
        #|WAVM 3 0.6562725 1.0
        #|PWAV 2
        #|FTYP 0
        #|XFLN 0.0 0.0
        #|YFLN 0.0 1.5
        #|SURF 0
        #|  TYPE STANDARD
        #|  COMM Object at Infinity
        #|  CURV 0.0
        #|  DISZ INFINITY
        #|  DIAM 0.0
        #|SURF 1
        #|  TYPE STANDARD
        #|  COMM Crown Front (Stop)
        #|  STOP
        #|  CURV 0.015
        #|  DISZ 5.0
        #|  GLAS N-BK7
        #|  DIAM 14.0
        #|SURF 2
        #|  TYPE STANDARD
        #|  COMM Cemented Interface
        #|  CURV -0.025
        #|  DISZ 2.8
        #|  GLAS N-F2
        #|  DIAM 14.0
        #|SURF 3
        #|  TYPE STANDARD
        #|  COMM Flint Rear
        #|  CURV -0.005
        #|  DISZ 95.0
        #|  DIAM 14.0
        #|SURF 4
        #|  TYPE STANDARD
        #|  COMM Image Plane
        #|  CURV 0.0
        #|  DISZ 0.0
        #|  DIAM 8.0
      Ok(zmx)
    }
    "finite_relay" => {
      let zmx =
        #|VERS 261130
        #|MODE SEQ
        #|NAME Symmetrical 1:1 Finite-Conjugate Achromatic Relay (m=-1.0)
        #|NOTE 0 Back-to-back symmetrical Fraunhofer doublets around central stop (S2=0, S5=0, CT=0)
        #|UNIT MM X W X CM MR CPMM
        #|ENPD 16.0
        #|WAVM 1 0.4861327 1.0
        #|WAVM 2 0.5875618 2.0
        #|WAVM 3 0.6562725 1.0
        #|PWAV 2
        #|FTYP 1
        #|XFLN 0.0 0.0 0.0
        #|YFLN 0.0 2.5 5.0
        #|SURF 0
        #|  TYPE STANDARD
        #|  COMM Finite Object Plane
        #|  CURV 0.0
        #|  DISZ 98.299546
        #|  DIAM 6.0
        #|SURF 1
        #|  TYPE STANDARD
        #|  COMM Front Flint Front
        #|  CURV 0.0141336996
        #|  DISZ 2.5
        #|  GLAS N-F2
        #|  DIAM 12.0
        #|SURF 2
        #|  TYPE STANDARD
        #|  COMM Front Cemented Interface
        #|  CURV 0.0356444732
        #|  DISZ 4.5
        #|  GLAS N-BK7
        #|  DIAM 12.0
        #|SURF 3
        #|  TYPE STANDARD
        #|  COMM Front Crown Rear
        #|  CURV -0.0096963307
        #|  DISZ 5.0
        #|  DIAM 12.0
        #|SURF 4
        #|  TYPE STANDARD
        #|  COMM Central Aperture Stop
        #|  STOP
        #|  CURV 0.0
        #|  DISZ 5.0
        #|  DIAM 9.0
        #|SURF 5
        #|  TYPE STANDARD
        #|  COMM Rear Crown Front
        #|  CURV 0.0096963307
        #|  DISZ 4.5
        #|  GLAS N-BK7
        #|  DIAM 12.0
        #|SURF 6
        #|  TYPE STANDARD
        #|  COMM Rear Cemented Interface
        #|  CURV -0.0356444732
        #|  DISZ 2.5
        #|  GLAS N-F2
        #|  DIAM 12.0
        #|SURF 7
        #|  TYPE STANDARD
        #|  COMM Rear Flint Rear
        #|  CURV -0.0141336996
        #|  DISZ 98.299546
        #|  DIAM 12.0
        #|SURF 8
        #|  TYPE STANDARD
        #|  COMM 1:1 Image Plane
        #|  CURV 0.0
        #|  DISZ 0.0
        #|  DIAM 6.0
      Ok(zmx)
    }
    _ =>
      Err(
        ValidationError(
          0,
          "unknown benchmark '" +
          name +
          "' (available: fraunhofer_doublet, cooke_triplet, double_gauss, ritchey_chretien, aspheric_singlet, aberrated_doublet, finite_relay)",
        ),
      )
  }
}

///|
/// List all built-in optical benchmark names.
pub fn benchmark_names() -> Array[String] {
  [
    "fraunhofer_doublet", "cooke_triplet", "double_gauss", "ritchey_chretien", "aspheric_singlet",
    "aberrated_doublet", "finite_relay",
  ]
}

///|
/// Load and parse a built-in optical benchmark by name.
pub fn load_benchmark(name : String) -> Result[LensSystem, OpticsError] {
  match benchmark_zmx(name) {
    Ok(text) => LensSystem::from_zmx(text)
    Err(e) => Err(e)
  }
}
