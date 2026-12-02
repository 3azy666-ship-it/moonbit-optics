///|
/// Solve dense linear system `A * x = b` of dimension `n x n` using PA = LU
/// factorization with scaled partial pivoting and one step of iterative residual refinement.
/// `a` is row-major length `n * n`; `b` has length `n`. Inputs are not mutated.
pub fn solve_linear_system(
  n : Int32,
  a : Array[Double],
  b : Array[Double],
  stage : String,
) -> Result[Array[Double], OpticsError] {
  if n == 0 {
    return Ok([])
  }
  let mat = Array::make(n * n, 0.0)
  let scale = Array::make(n, 0.0)
  let perm = Array::make(n, 0)
  for i in 0..<n {
    perm[i] = i
    let mut row_max = 0.0
    let base = i * n
    for j in 0..<n {
      let v = a[base + j]
      mat[base + j] = v
      let av = v.abs()
      if av > row_max {
        row_max = av
      }
    }
    if row_max < 1.0e-30 {
      return Err(
        NumericalError(stage, "singular or zero row at index " + i.to_string()),
      )
    }
    scale[i] = row_max
  }

  // Compact in-place Doolittle PA = LU factorization (L multipliers stored below diagonal)
  for k in 0..<n {
    let mut piv = k
    let mut best_ratio = -1.0
    for i in k..<n {
      let ratio = mat[i * n + k].abs() / scale[i]
      if ratio > best_ratio {
        best_ratio = ratio
        piv = i
      }
    }
    if best_ratio < 1.0e-15 || mat[piv * n + k].abs() < 1.0e-30 {
      return Err(
        NumericalError(stage, "singular pivot at column " + k.to_string()),
      )
    }
    if piv != k {
      let bk = k * n
      let bp = piv * n
      for j in 0..<n {
        let tmp = mat[bk + j]
        mat[bk + j] = mat[bp + j]
        mat[bp + j] = tmp
      }
      let tp = perm[k]
      perm[k] = perm[piv]
      perm[piv] = tp
      let ts = scale[k]
      scale[k] = scale[piv]
      scale[piv] = ts
    }
    let pivot_val = mat[k * n + k]
    let bk = k * n
    for i in (k + 1)..<n {
      let bi = i * n
      let factor = mat[bi + k] / pivot_val
      mat[bi + k] = factor
      if factor != 0.0 {
        for j in (k + 1)..<n {
          mat[bi + j] -= factor * mat[bk + j]
        }
      }
    }
  }

  let lu_solve = fn(
    rhs_in : Array[Double],
  ) -> Result[Array[Double], OpticsError] {
    let y = Array::make(n, 0.0)
    for i in 0..<n {
      let mut sum = rhs_in[perm[i]]
      let bi = i * n
      for j in 0..<i {
        sum -= mat[bi + j] * y[j]
      }
      y[i] = sum
    }
    let sol = Array::make(n, 0.0)
    let mut idx = n - 1
    while idx >= 0 {
      let mut sum = y[idx]
      let bi = idx * n
      for j in (idx + 1)..<n {
        sum -= mat[bi + j] * sol[j]
      }
      let val = sum / mat[bi + idx]
      if !val.is_finite() {
        return Err(
          NumericalError(
            stage,
            "non-finite solution entry at " + idx.to_string(),
          ),
        )
      }
      sol[idx] = val
      idx -= 1
    }
    Ok(sol)
  }

  let x = match lu_solve(b) {
    Ok(v) => v
    Err(e) => return Err(e)
  }

  // One step of iterative residual refinement: r = b - A*x, solve A*dx = r, accept if residual decreases
  let res = Array::make(n, 0.0)
  let mut max_res = 0.0
  for i in 0..<n {
    let mut ax = 0.0
    let bi = i * n
    for j in 0..<n {
      ax += a[bi + j] * x[j]
    }
    let ri = b[i] - ax
    res[i] = ri
    if ri.abs() > max_res {
      max_res = ri.abs()
    }
  }
  if max_res > 0.0 {
    match lu_solve(res) {
      Ok(dx) => {
        let x_ref = Array::make(n, 0.0)
        for i in 0..<n {
          x_ref[i] = x[i] + dx[i]
        }
        let mut max_res_ref = 0.0
        for i in 0..<n {
          let mut ax = 0.0
          let bi = i * n
          for j in 0..<n {
            ax += a[bi + j] * x_ref[j]
          }
          let ri = (b[i] - ax).abs()
          if ri > max_res_ref {
            max_res_ref = ri
          }
        }
        if max_res_ref < max_res {
          return Ok(x_ref)
        }
      }
      Err(_) => ()
    }
  }
  Ok(x)
}

///|
/// Solve overdetermined linear least-squares problem `min ||A * x - b||_2`
/// via Householder QR factorization (`m >= n`, `a` is row-major `m x n`).
pub fn solve_least_squares_qr(
  m : Int32,
  n : Int32,
  a : Array[Double],
  b : Array[Double],
  stage : String,
) -> Result[Array[Double], OpticsError] {
  if n == 0 {
    return Ok([])
  }
  if m < n {
    return Err(
      NumericalError(stage, "underdetermined least squares: rows < cols"),
    )
  }
  let r = Array::make(m * n, 0.0)
  let qtb = Array::make(m, 0.0)
  for i in 0..<m {
    qtb[i] = b[i]
    let base = i * n
    for j in 0..<n {
      r[base + j] = a[base + j]
    }
  }

  // Householder reflections
  for k in 0..<n {
    let mut norm_sq = 0.0
    for i in k..<m {
      let v = r[i * n + k]
      norm_sq += v * v
    }
    let norm = norm_sq.sqrt()
    if norm < 1.0e-15 {
      return Err(
        NumericalError(
          stage,
          "rank-deficient design matrix at col " + k.to_string(),
        ),
      )
    }
    let alpha = if r[k * n + k] >= 0.0 { -norm } else { norm }
    let v0 = r[k * n + k] - alpha
    let v_len = m - k
    let v = Array::make(v_len, 0.0)
    v[0] = v0
    let mut v_norm_sq = v0 * v0
    for i in (k + 1)..<m {
      let val = r[i * n + k]
      v[i - k] = val
      v_norm_sq += val * val
    }
    if v_norm_sq < 1.0e-30 {
      continue
    }
    let beta = 2.0 / v_norm_sq
    // Apply reflection to columns k..n of R
    for j in k..<n {
      let mut dot = 0.0
      for i in k..<m {
        dot += v[i - k] * r[i * n + j]
      }
      let scale = beta * dot
      for i in k..<m {
        r[i * n + j] -= scale * v[i - k]
      }
    }
    // Apply reflection to qtb
    let mut dot_b = 0.0
    for i in k..<m {
      dot_b += v[i - k] * qtb[i]
    }
    let scale_b = beta * dot_b
    for i in k..<m {
      qtb[i] -= scale_b * v[i - k]
    }
  }

  // Back-substitution on upper triangular n x n block
  let x = Array::make(n, 0.0)
  let mut i = n - 1
  while i >= 0 {
    let mut sum = qtb[i]
    for j in (i + 1)..<n {
      sum -= r[i * n + j] * x[j]
    }
    let diag = r[i * n + i]
    if diag.abs() < 1.0e-14 {
      return Err(
        NumericalError(stage, "near-zero R diagonal at row " + i.to_string()),
      )
    }
    x[i] = sum / diag
    i -= 1
  }
  Ok(x)
}

///|
/// In-place 1D Radix-2 Cooley-Tukey Fast Fourier Transform (power-of-two length `n`).
/// When `inverse` is `true`, computes the unnormalized conjugate transform and divides by `n`.
pub fn fft_1d_inplace(
  re : Array[Double],
  im : Array[Double],
  inverse : Bool,
) -> Unit {
  let n = re.length()
  if n <= 1 {
    return
  }
  // Bit-reversal permutation
  let mut j = 0
  for i in 1..<n {
    let mut bit = n >> 1
    while (j & bit) != 0 {
      j = j ^ bit
      bit = bit >> 1
    }
    j = j ^ bit
    if i < j {
      let tr = re[i]
      re[i] = re[j]
      re[j] = tr
      let ti = im[i]
      im[i] = im[j]
      im[j] = ti
    }
  }

  let pi = @math.PI
  let sign = if inverse { 1.0 } else { -1.0 }
  let mut len = 2
  while len <= n {
    let half = len >> 1
    let ang = sign * 2.0 * pi / len.to_double()
    let wlen_re = @math.cos(ang)
    let wlen_im = @math.sin(ang)
    let mut i = 0
    while i < n {
      let mut w_re = 1.0
      let mut w_im = 0.0
      for k in 0..<half {
        let u_re = re[i + k]
        let u_im = im[i + k]
        let vr = re[i + k + half]
        let vi = im[i + k + half]
        let v_re = vr * w_re - vi * w_im
        let v_im = vr * w_im + vi * w_re
        re[i + k] = u_re + v_re
        im[i + k] = u_im + v_im
        re[i + k + half] = u_re - v_re
        im[i + k + half] = u_im - v_im
        let next_w_re = w_re * wlen_re - w_im * wlen_im
        let next_w_im = w_re * wlen_im + w_im * wlen_re
        w_re = next_w_re
        w_im = next_w_im
      }
      i += len
    }
    len = len << 1
  }

  if inverse {
    let inv_n = 1.0 / n.to_double()
    for i in 0..<n {
      re[i] *= inv_n
      im[i] *= inv_n
    }
  }
}

///|
/// In-place 2D Radix-2 FFT on an `n x n` row-major complex grid (`n` must be a power of 2).
pub fn fft_2d_inplace(
  n : Int32,
  re : Array[Double],
  im : Array[Double],
  inverse : Bool,
) -> Unit {
  let row_re = Array::make(n, 0.0)
  let row_im = Array::make(n, 0.0)
  // Transform rows
  for r in 0..<n {
    let base = r * n
    for c in 0..<n {
      row_re[c] = re[base + c]
      row_im[c] = im[base + c]
    }
    fft_1d_inplace(row_re, row_im, inverse)
    for c in 0..<n {
      re[base + c] = row_re[c]
      im[base + c] = row_im[c]
    }
  }
  // Transform columns
  for c in 0..<n {
    for r in 0..<n {
      row_re[r] = re[r * n + c]
      row_im[r] = im[r * n + c]
    }
    fft_1d_inplace(row_re, row_im, inverse)
    for r in 0..<n {
      re[r * n + c] = row_re[r]
      im[r * n + c] = row_im[r]
    }
  }
}
