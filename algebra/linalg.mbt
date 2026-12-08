///|
/// Domain-specific Suberror for Singular Linear Systems & Non-PSD Projections.
/// Uses MoonBit 1.0 RC `#non_exhaustive` enum-style `suberror` syntax.
#non_exhaustive
pub(all) suberror AlgebraError {
  DimensionMismatch(expected~ : Int32, actual~ : Int32)
  SingularMatrix(pivot_index~ : Int32, pivot_abs~ : Double)
  NotPositiveDefinite(diagonal_index~ : Int32, value~ : Double)
}

///|
/// Dense 2D Matrix with `#alias("_[_]")` and `#alias("_[_]=_")` indexing operators.
/// Shared across Riccati H_inf, Cholesky PSD projection, SDE flow Jacobians,
/// Tensor-Ring contractions, and Joint System Identification.
#derive(Debug, Eq)
pub struct Matrix {
  rows : Int32
  cols : Int32
  data : FixedArray[Double]
}

///|
pub extend Matrix with @debug.Debug::{to_repr}

///|
pub fn Matrix::zeros(rows : Int32, cols : Int32) -> Matrix {
  { rows, cols, data: FixedArray::make(rows * cols, 0.0), }
}

///|
pub fn Matrix::eye(n : Int32) -> Matrix {
  let m = Matrix::zeros(n, n)
  for i in 0..<n {
    m[(i, i)] = 1.0
  }
  m
}

///|
pub fn Matrix::from_rows(
  rows_data : ReadOnlyArray[ReadOnlyArray[Double]],
) -> Matrix {
  let r = rows_data.length()
  if r == 0 {
    return Matrix::zeros(0, 0)
  }
  let c = rows_data[0].length()
  let m = Matrix::zeros(r, c)
  for i in 0..<r {
    for j in 0..<c {
      m[(i, j)] = rows_data[i][j]
    }
  }
  m
}

///|
pub fn Matrix::rows(self : Matrix) -> Int32 {
  self.rows
}

///|
pub fn Matrix::cols(self : Matrix) -> Int32 {
  self.cols
}

///|
#alias("_[_]")
pub fn Matrix::get(self : Matrix, idx : (Int32, Int32)) -> Double {
  let (r, c) = idx
  self.data[r * self.cols + c]
}

///|
#alias("_[_]=_")
pub fn Matrix::set(self : Matrix, idx : (Int32, Int32), val : Double) -> Unit {
  let (r, c) = idx
  self.data[r * self.cols + c] = val
}

///|
pub fn Matrix::clone(self : Matrix) -> Matrix {
  let n = self.data.length()
  let copy = FixedArray::make(n, 0.0)
  for k in 0..<n {
    copy[k] = self.data[k]
  }
  { rows: self.rows, cols: self.cols, data: copy, }
}

///|
pub fn Matrix::transpose(self : Matrix) -> Matrix {
  let out = Matrix::zeros(self.cols, self.rows)
  for i in 0..<self.rows {
    for j in 0..<self.cols {
      out[(j, i)] = self[(i, j)]
    }
  }
  out
}

///|
pub fn Matrix::trace(self : Matrix) -> Double {
  let n = if self.rows < self.cols { self.rows } else { self.cols }
  let mut tr = 0.0
  for i in 0..<n {
    tr = tr + self[(i, i)]
  }
  tr
}

///|
pub fn Matrix::frobenius_norm_sq(self : Matrix) -> Double {
  let mut acc = 0.0
  for k in 0..<self.data.length() {
    let v = self.data[k]
    acc = acc + v * v
  }
  acc
}

///|
pub fn Matrix::frobenius_norm(self : Matrix) -> Double {
  self.frobenius_norm_sq().sqrt()
}

///|
pub fn Matrix::scale(self : Matrix, s : Double) -> Matrix {
  let n = self.data.length()
  let out = FixedArray::make(n, 0.0)
  for k in 0..<n {
    out[k] = self.data[k] * s
  }
  { rows: self.rows, cols: self.cols, data: out, }
}

///|
pub impl Add for Matrix with fn add(self, other) {
  let n = self.data.length()
  let out = FixedArray::make(n, 0.0)
  for k in 0..<n {
    out[k] = self.data[k] + other.data[k]
  }
  { rows: self.rows, cols: self.cols, data: out, }
}

///|
pub impl Sub for Matrix with fn sub(self, other) {
  let n = self.data.length()
  let out = FixedArray::make(n, 0.0)
  for k in 0..<n {
    out[k] = self.data[k] - other.data[k]
  }
  { rows: self.rows, cols: self.cols, data: out, }
}

///|
pub impl Mul for Matrix with fn mul(self, other) {
  let out = Matrix::zeros(self.rows, other.cols)
  for i in 0..<self.rows {
    for k in 0..<self.cols {
      let aik = self[(i, k)]
      for j in 0..<other.cols {
        out[(i, j)] = out[(i, j)] + aik * other[(k, j)]
      }
    }
  }
  out
}

///|
pub fn Matrix::matvec(
  self : Matrix,
  x : ReadOnlyArray[Double],
) -> Array[Double] {
  let out = Array::make(self.rows, 0.0)
  for i in 0..<self.rows {
    let mut sum = 0.0
    for j in 0..<self.cols {
      sum = sum + self[(i, j)] * x[j]
    }
    out[i] = sum
  }
  out
}

///|
/// Gaussian Elimination with Partial Pivoting: solves `A * x = b` and returns `(x, det(A))`.
pub fn Matrix::solve_with_det(
  self : Matrix,
  rhs : ReadOnlyArray[Double],
) -> (Array[Double], Double) raise AlgebraError {
  let n = self.rows
  if self.cols != n || rhs.length() != n {
    raise AlgebraError::DimensionMismatch(expected=n, actual=rhs.length())
  }
  let a = self.clone()
  let b = Array::makei(n, i => rhs[i])
  let mut det_sign = 1.0
  for k in 0..<n {
    let mut max_row = k
    let mut max_val = a[(k, k)].abs()
    for i in (k + 1)..<n {
      let cand = a[(i, k)].abs()
      if cand > max_val {
        max_val = cand
        max_row = i
      }
    }
    if max_val <= 1.0e-14 {
      raise AlgebraError::SingularMatrix(pivot_index=k, pivot_abs=max_val)
    }
    if max_row != k {
      for j in k..<n {
        let tmp = a[(k, j)]
        a[(k, j)] = a[(max_row, j)]
        a[(max_row, j)] = tmp
      }
      let tmp_b = b[k]
      b[k] = b[max_row]
      b[max_row] = tmp_b
      det_sign = -det_sign
    }
    let pivot = a[(k, k)]
    for i in (k + 1)..<n {
      let factor = a[(i, k)] / pivot
      a[(i, k)] = 0.0
      for j in (k + 1)..<n {
        a[(i, j)] = a[(i, j)] - factor * a[(k, j)]
      }
      b[i] = b[i] - factor * b[k]
    }
  }
  let mut det = det_sign
  for i in 0..<n {
    det = det * a[(i, i)]
  }
  let x = Array::make(n, 0.0)
  for idx in 0..<n {
    let i = n - 1 - idx
    let mut sum = b[i]
    for j in (i + 1)..<n {
      sum = sum - a[(i, j)] * x[j]
    }
    x[i] = sum / a[(i, i)]
  }
  (x, det)
}

///|
pub fn Matrix::solve(
  self : Matrix,
  rhs : ReadOnlyArray[Double],
) -> Array[Double] raise AlgebraError {
  let (x, _) = self.solve_with_det(rhs)
  x
}

///|
pub fn Matrix::det(self : Matrix) -> Double {
  let n = self.rows
  if n == 0 {
    return 1.0
  }
  let dummy = ReadOnlyArray::makei(n, _ => 0.0)
  let res : Result[(Array[Double], Double), Error] = Ok(
    self.solve_with_det(dummy),
  ) catch {
    AlgebraError::_ => Err(Failure::Failure("singular"))
  }
  match res {
    Ok((_, d)) => d
    Err(_) => 0.0
  }
}

///|
pub fn Matrix::inverse(self : Matrix) -> Matrix raise AlgebraError {
  let n = self.rows
  let inv = Matrix::zeros(n, n)
  for col in 0..<n {
    let e = ReadOnlyArray::makei(n, r => if r == col { 1.0 } else { 0.0 })
    let x = self.solve(e)
    for r in 0..<n {
      inv[(r, col)] = x[r]
    }
  }
  inv
}

///|
/// Lower-triangular Cholesky Factorization `A = L * L^T` for SPD matrices.
pub fn Matrix::cholesky(self : Matrix) -> Matrix raise AlgebraError {
  let n = self.rows
  if self.cols != n {
    raise AlgebraError::DimensionMismatch(expected=n, actual=self.cols)
  }
  let l = Matrix::zeros(n, n)
  for i in 0..<n {
    for j in 0..<=i {
      let mut sum = self[(i, j)]
      for k in 0..<j {
        sum = sum - l[(i, k)] * l[(j, k)]
      }
      if i == j {
        if sum <= 1.0e-14 {
          raise AlgebraError::NotPositiveDefinite(diagonal_index=i, value=sum)
        }
        l[(i, j)] = sum.sqrt()
      } else {
        l[(i, j)] = sum / l[(j, j)]
      }
    }
  }
  l
}

///|
/// Symmetric Jacobi Eigen-Decomposition `A = V * diag(eigs) * V^T`.
/// Used for Differentiable PSD Cone Projection `[A]_+ = V * max(Lambda, eps) * V^T` (Item 392)
/// and Hankel/Toeplitz spectral analysis.
pub fn Matrix::sym_eigen(
  self : Matrix,
  max_sweeps~ : Int32 = 40,
) -> (Array[Double], Matrix) {
  let n = self.rows
  let a = Matrix::zeros(n, n)
  for i in 0..<n {
    for j in 0..<n {
      a[(i, j)] = 0.5 * (self[(i, j)] + self[(j, i)])
    }
  }
  let v = Matrix::eye(n)
  for _ in 0..<max_sweeps {
    let mut max_off = 0.0
    let mut p = 0
    let mut q = 1
    for i in 0..<n {
      for j in (i + 1)..<n {
        let off = a[(i, j)].abs()
        if off > max_off {
          max_off = off
          p = i
          q = j
        }
      }
    }
    if n < 2 || max_off <= 1.0e-13 {
      break
    }
    let app = a[(p, p)]
    let aqq = a[(q, q)]
    let apq = a[(p, q)]
    let tau = (aqq - app) / (2.0 * apq)
    let t = if tau >= 0.0 {
      1.0 / (tau + (1.0 + tau * tau).sqrt())
    } else {
      -1.0 / (-tau + (1.0 + tau * tau).sqrt())
    }
    let c = 1.0 / (1.0 + t * t).sqrt()
    let s = t * c
    a[(p, p)] = app - t * apq
    a[(q, q)] = aqq + t * apq
    a[(p, q)] = 0.0
    a[(q, p)] = 0.0
    for r in 0..<n {
      if r != p && r != q {
        let arp = a[(r, p)]
        let arq = a[(r, q)]
        a[(r, p)] = c * arp - s * arq
        a[(p, r)] = a[(r, p)]
        a[(r, q)] = s * arp + c * arq
        a[(q, r)] = a[(r, q)]
      }
      let vrp = v[(r, p)]
      let vrq = v[(r, q)]
      v[(r, p)] = c * vrp - s * vrq
      v[(r, q)] = s * vrp + c * vrq
    }
  }
  let eigs = Array::makei(n, i => a[(i, i)])
  (eigs, v)
}

///|
/// High-order Gauss-Legendre 5-point nodes & weights on `[-1, 1]`, mapped to `[a, b]`.
/// Exact for polynomials up to degree 9 (`2*5 - 1 = 9`).
/// Eliminates quadrature duplication across Sobolev norms, Energy functionals,
/// Volterra memory integrals, and Proper-time continuous attention (Items 10, 17, 77, 397).
pub fn gauss_legendre_5(
  a : Double,
  b : Double,
  integrand : (Double) -> Double,
) -> Double {
  if b <= a {
    return 0.0
  }
  let mid = 0.5 * (a + b)
  let half = 0.5 * (b - a)
  let x1 = 0.5384693101056831
  let x2 = 0.9061798459386640
  let w0 = 0.5688888888888889
  let w1 = 0.4786286704993665
  let w2 = 0.2369268850561891
  let sum = w0 * integrand(mid) +
    w1 * (integrand(mid - half * x1) + integrand(mid + half * x1)) +
    w2 * (integrand(mid - half * x2) + integrand(mid + half * x2))
  half * sum
}

///|
/// Differentiable Gauss-Legendre 5-point quadrature over `Dual` limits `[a, b]`!
/// Automatically computes exact Leibniz boundary derivatives `f(b)*db - f(a)*da`
/// PLUS interior parameter derivatives `int_a^b df/dtheta dt` in one unified pass!
pub fn gauss_legendre_5_dual(
  a : Dual,
  b : Dual,
  integrand : (Dual) -> Dual,
) -> Dual {
  if b.val <= a.val {
    return Dual::constant(0.0)
  }
  let half = (b - a) * Dual::constant(0.5)
  let mid = (a + b) * Dual::constant(0.5)
  let x1 = Dual::constant(0.5384693101056831)
  let x2 = Dual::constant(0.9061798459386640)
  let w0 = Dual::constant(0.5688888888888889)
  let w1 = Dual::constant(0.4786286704993665)
  let w2 = Dual::constant(0.2369268850561891)
  let sum = w0 * integrand(mid) +
    w1 * (integrand(mid - half * x1) + integrand(mid + half * x1)) +
    w2 * (integrand(mid - half * x2) + integrand(mid + half * x2))
  half * sum
}
