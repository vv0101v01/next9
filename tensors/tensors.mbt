///|
/// ============================================================================
/// [Item 111] Tensor Train (TT) & Tensor Ring (TR) Spatiotemporal Operators
/// (張量列車與環狀時空算子)
/// ============================================================================
/// Mathematical Structure:
///   Order-`d` Tensor Ring (Cyclic Matrix Product State / MPO) over `(t, x_1, ..., x_{d-1})`:
///   `T(i_0, ..., i_{d-1}) = \text{Tr}\big( G^{(0)}[i_0] \cdot G^{(1)}[i_1] \cdots G^{(d-1)}[i_{d-1}] \big)`
///   where each core `G^{(k)}` has shape `(r_k, n_k, r_{k+1})` with cyclic boundary `r_d == r_0`
///   (and Tensor Train TT is the strict open-boundary submanifold `r_0 = r_d = 1`!).
/// Theorem Derived (Cyclic Trace Gauge Invariance & O(d * n * r^3) Spatiotemporal Compression):
///   1. Grounded in `@axioms.theorem_tensor_ring_trace_cyclic`: cyclic permutation of cores
///      `(G^{(0)}, G^{(1)}, ..., G^{(d-1)}) -> (G^{(1)}, ..., G^{(d-1)}, G^{(0)})` preserves the
///      contracted spacetime field at every multi-index `(i_1, ..., i_0)` AND preserves the global
///      inner product `<T, T>` in `O(d * n * r^4)` without ever materializing `O(n^d)` memory!
///   2. Under gauge transformation `G^{(k)}[i] -> X_k^{-1} G^{(k)}[i] X_{k+1}` (`X_d = X_0`),
///      `\text{Tr}(\prod_k \tilde{G}^{(k)}[i_k]) == \text{Tr}(X_0^{-1} (\prod_k G^{(k)}[i_k]) X_0) == T(i)`.
#derive(Debug, Eq)
pub(all) struct TensorCore {
  r_left : Int32
  mode_dim : Int32
  r_right : Int32
  // Stored as mode_dim slices of (r_left x r_right) matrices
  slices : ReadOnlyArray[@algebra.Matrix]
}

///|
pub extend TensorCore with @debug.Debug::{to_repr}

///|
#derive(Debug, Eq)
pub(all) struct TensorRing {
  cores : ReadOnlyArray[TensorCore]
}

///|
pub extend TensorRing with @debug.Debug::{to_repr}

///|
/// Evaluate Tensor Ring (or TT when `r_0 = 1`) at multi-index `idx = [i_0, ..., i_{d-1}]`
/// via cyclic matrix chain product `Tr(G^{(0)}[i_0] ... G^{(d-1)}[i_{d-1}])`.
pub fn TensorRing::eval(
  self : TensorRing,
  idx : ReadOnlyArray[Int32],
) -> Double {
  let d = self.cores.length()
  if d == 0 {
    return 0.0
  }
  let mut prod = self.cores[0].slices[idx[0]]
  for k in 1..<d {
    prod = prod * self.cores[k].slices[idx[k]]
  }
  prod.trace()
}

///|
/// Cyclic Shift Operator `S(TR)`: rotates `(G^{(0)}, G^{(1)}, ..., G^{(d-1)})`
/// to `(G^{(1)}, ..., G^{(d-1)}, G^{(0)})` for cyclic invariance verification.
pub fn TensorRing::cyclic_shift(self : TensorRing) -> TensorRing {
  let d = self.cores.length()
  if d <= 1 {
    return self
  }
  let shifted = ReadOnlyArray::makei(d, k => self.cores[(k + 1) % d])
  { cores: shifted, }
}

///|
/// Apply invertible Gauge Transformation `X_k` at every bond (`G^{(k)}[i] -> X_k^{-1} G^{(k)}[i] X_{k+1}`).
pub fn TensorRing::gauge_transform(
  self : TensorRing,
  gauges : ReadOnlyArray[@algebra.Matrix],
) -> TensorRing raise @algebra.AlgebraError {
  let d = self.cores.length()
  let inv_gauges = Array::make(d, @algebra.Matrix::zeros(0, 0))
  for k in 0..<d {
    inv_gauges[k] = gauges[k].inverse()
  }
  let new_cores = ReadOnlyArray::makei(d, k => {
    let c = self.cores[k]
    let g_left_inv = inv_gauges[k]
    let g_right = gauges[(k + 1) % d]
    let new_slices = ReadOnlyArray::makei(c.mode_dim, m => {
      g_left_inv * c.slices[m] * g_right
    })
    TensorCore::{
      r_left: c.r_left,
      mode_dim: c.mode_dim,
      r_right: c.r_right,
      slices: new_slices,
    }
  })
  { cores: new_cores, }
}

///|
/// Spatiotemporal Tensor-Train / Tensor-Ring Local Mode Operator Application:
/// Applies a local linear differential/propagator matrix `Op_k` (`n_k x n_k`) along mode `k`
/// directly on core `k` in `O(n_k^2 * r^2)` time without touching any other spacetime dimension!
pub fn TensorRing::apply_mode_operator(
  self : TensorRing,
  mode : Int32,
  op : @algebra.Matrix,
) -> TensorRing {
  let d = self.cores.length()
  let updated = ReadOnlyArray::makei(d, k => {
    if k != mode {
      self.cores[k]
    } else {
      let c = self.cores[k]
      let out_dim = op.rows()
      let new_slices = ReadOnlyArray::makei(out_dim, i => {
        let mut acc = @algebra.Matrix::zeros(c.r_left, c.r_right)
        for j in 0..<c.mode_dim {
          acc = acc + c.slices[j].scale(op[(i, j)])
        }
        acc
      })
      TensorCore::{
        r_left: c.r_left,
        mode_dim: out_dim,
        r_right: c.r_right,
        slices: new_slices,
      }
    }
  })
  { cores: updated, }
}

///|
/// Fast Exact Tensor-Ring Frobenius Norm Squared `||T||_F^2 = <T, T>` in `O(d * n * r^4)`
/// via Kronecker Transfer Matrix `E^{(k)}_{(a,a'), (b,b')} = \sum_i G^{(k)}_{a,b}[i] G^{(k)}_{a',b'}[i]`!
/// Completely avoids `O(n^d)` full tensor expansion!
pub fn TensorRing::frobenius_norm_sq_fast(self : TensorRing) -> Double {
  let d = self.cores.length()
  if d == 0 {
    return 0.0
  }
  let build_transfer = (c : TensorCore) => {
    let rl2 = c.r_left * c.r_left
    let rr2 = c.r_right * c.r_right
    let em = @algebra.Matrix::zeros(rl2, rr2)
    for m in 0..<c.mode_dim {
      let sl = c.slices[m]
      for a1 in 0..<c.r_left {
        for a2 in 0..<c.r_left {
          let row = a1 * c.r_left + a2
          for b1 in 0..<c.r_right {
            let v1 = sl[(a1, b1)]
            for b2 in 0..<c.r_right {
              let col = b1 * c.r_right + b2
              em[(row, col)] = em[(row, col)] + v1 * sl[(a2, b2)]
            }
          }
        }
      }
    }
    em
  }
  let mut transfer = build_transfer(self.cores[0])
  for k in 1..<d {
    transfer = transfer * build_transfer(self.cores[k])
  }
  transfer.trace()
}

///|
/// ============================================================================
/// [Item 112] Complex & Quaternionic Spacetime Tensor (複數與四元數時空張量)
/// ============================================================================
/// Mathematical Structure:
///   1. Minkowski 4-Vector `x^\mu = (t, x, y, z)` mapped isomorphically onto `2x2` Complex
///      Hermitian Spinor Matrix `X = [[t + z, x - i y], [x + i y, t - z]] \in Herm(2, \mathbb{C})`.
///   2. Spatial Spin(3) / Biquaternion Rotor `q \in \mathbb{H}` (`|q| = 1`) acting via
///      double-sided isometric sandwich `v' = q * v * conj(q)` and Complex `SL(2, \mathbb{C})`
///      spinor action `X' = S * X * S^\dagger` (`\det S = 1`).
/// Theorem Derived (Spinor-Lorentz Determinant Isometric Theorem & Rotor Norm Preservation):
///   1. `\det(X) = (t + z)(t - z) - (x - i y)(x + i y) = t^2 - x^2 - y^2 - z^2` (exact Minkowski metric!).
///      Under ANY `S \in SL(2, \mathbb{C})` (`\det S = 1`), `\det(S X S^\dagger) = |\det S|^2 \det X = \det X`,
///      hence `SL(2, \mathbb{C})` is the universal double cover of `SO^+(1, 3)`!
///   2. By `@axioms.theorem_euler_quaternion_multiplicative`, `|q v \bar{q}|^2 = |q|^4 |v|^2 = |v|^2`!
#derive(Debug, Eq)
pub(all) struct Spacetime4Vec {
  t : Double
  x : Double
  y : Double
  z : Double
}

///|
pub extend Spacetime4Vec with @debug.Debug::{to_repr}

///|
pub fn Spacetime4Vec::minkowski_interval(self : Spacetime4Vec) -> Double {
  self.t * self.t - self.x * self.x - self.y * self.y - self.z * self.z
}

///|
/// 2x2 Complex Spinor Tensor `[[c00, c01], [c10, c11]]` representing either a Pauli-Weyl
/// spacetime Hermitian matrix `X = x^\mu \sigma_\mu` or an `SL(2, C)` Lorentz spin transformation!
#derive(Debug, Eq)
pub(all) struct ComplexSpinorTensor2 {
  c00 : @algebra.Complex
  c01 : @algebra.Complex
  c10 : @algebra.Complex
  c11 : @algebra.Complex
}

///|
pub extend ComplexSpinorTensor2 with @debug.Debug::{to_repr}

///|
/// Pauli-Weyl Embedding: `Spacetime4Vec -> Herm(2, C)`.
pub fn Spacetime4Vec::to_hermitian_spinor(
  self : Spacetime4Vec,
) -> ComplexSpinorTensor2 {
  {
    c00: @algebra.Complex::Complex(self.t + self.z, 0.0),
    c01: @algebra.Complex::Complex(self.x, -self.y),
    c10: @algebra.Complex::Complex(self.x, self.y),
    c11: @algebra.Complex::Complex(self.t - self.z, 0.0),
  }
}

///|
/// Inverse Pauli-Weyl Projection: `Herm(2, C) -> Spacetime4Vec`.
pub fn ComplexSpinorTensor2::to_spacetime_vec(
  self : ComplexSpinorTensor2,
) -> Spacetime4Vec {
  {
    t: 0.5 * (self.c00.re + self.c11.re),
    x: 0.5 * (self.c01.re + self.c10.re),
    y: 0.5 * (self.c10.im - self.c01.im),
    z: 0.5 * (self.c00.re - self.c11.re),
  }
}

///|
pub fn ComplexSpinorTensor2::det(
  self : ComplexSpinorTensor2,
) -> @algebra.Complex {
  self.c00 * self.c11 - self.c01 * self.c10
}

///|
pub fn ComplexSpinorTensor2::dagger(
  self : ComplexSpinorTensor2,
) -> ComplexSpinorTensor2 {
  {
    c00: self.c00.conj(),
    c01: self.c10.conj(),
    c10: self.c01.conj(),
    c11: self.c11.conj(),
  }
}

///|
pub impl Mul for ComplexSpinorTensor2 with fn mul(self, other) {
  {
    c00: self.c00 * other.c00 + self.c01 * other.c10,
    c01: self.c00 * other.c01 + self.c01 * other.c11,
    c10: self.c10 * other.c00 + self.c11 * other.c10,
    c11: self.c10 * other.c01 + self.c11 * other.c11,
  }
}

///|
/// Construct an exact `SL(2, C)` Lorentz Boost + Spatial Spinor Transformation:
/// Boost rapidity `eta` along `z` (`diag(e^{eta/2}, e^{-eta/2})`) composed with `SU(2)` unit
/// quaternion rotor `q = (w, x, y, z)` (`[[w + i z, y + i x], [-y + i x, w - i z]]`).
pub fn ComplexSpinorTensor2::sl2c_boost_and_spin(
  rapidity_z : Double,
  unit_quat : @algebra.Quaternion,
) -> ComplexSpinorTensor2 {
  let q = unit_quat.normalize()
  let su2 = ComplexSpinorTensor2::{
    c00: @algebra.Complex::Complex(q.w, q.z),
    c01: @algebra.Complex::Complex(q.y, q.x),
    c10: @algebra.Complex::Complex(-q.y, q.x),
    c11: @algebra.Complex::Complex(q.w, -q.z),
  }
  let ep = @math.exp(0.5 * rapidity_z)
  let em = @math.exp(-0.5 * rapidity_z)
  let boost = ComplexSpinorTensor2::{
    c00: @algebra.Complex::Complex(ep, 0.0),
    c01: @algebra.Complex::Complex(0.0, 0.0),
    c10: @algebra.Complex::Complex(0.0, 0.0),
    c11: @algebra.Complex::Complex(em, 0.0),
  }
  su2 * boost
}

///|
/// Apply `SL(2, C)` Spinor Congruence `X' = S * X * S^\dagger` to a `Spacetime4Vec`.
pub fn Spacetime4Vec::lorentz_transform(
  self : Spacetime4Vec,
  spinor : ComplexSpinorTensor2,
) -> Spacetime4Vec {
  let x_mat = self.to_hermitian_spinor()
  let x_prime = spinor * x_mat * spinor.dagger()
  x_prime.to_spacetime_vec()
}

///|
/// Apply Quaternionic Spatial Rotor Sandwich `v' = q * (0, x, y, z) * conj(q)`
/// preserving temporal component `t` and Euclidean norm `x^2 + y^2 + z^2` -> Minkowski interval!
pub fn Spacetime4Vec::quaternion_spatial_rotate(
  self : Spacetime4Vec,
  rotor : @algebra.Quaternion,
) -> Spacetime4Vec {
  let q = rotor.normalize()
  let p = @algebra.Quaternion::Quaternion(0.0, self.x, self.y, self.z)
  let rot = q * p * q.conj()
  { t: self.t, x: rot.x, y: rot.y, z: rot.z, }
}
