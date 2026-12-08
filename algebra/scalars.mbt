///|
/// Universal Scalar Ring & Hilbert Normed Field Trait (`ScalarField`).
/// Uses MoonBit 1.0 RC syntax: `#must_implement_one`, `fn` inside `trait`/`impl`,
/// and explicit `extend Type with Trait::{...}`.
#must_implement_one(zero, one, add, sub, mul, scale, norm_sq)
pub(open) trait ScalarField {
  fn zero() -> Self
  fn one() -> Self
  fn add(Self, Self) -> Self
  fn sub(Self, Self) -> Self
  fn mul(Self, Self) -> Self
  fn conj(Self) -> Self = _
  fn scale(Self, Double) -> Self
  fn norm_sq(Self) -> Double
}

///|
impl ScalarField with fn conj(self) {
  self
}

///|
/// Universal Hilbert Inner-Product over any `ScalarField` `F`:
/// `<u, v>_F = \sum_k conj(u_k) * v_k`, and squared norm `||u||_F^2 = \sum_k norm_sq(u_k)`.
/// Demonstrates polymorphic higher-order algebra across `Double`, `Dual`, `Complex`, `Quaternion`!
pub fn[F : ScalarField] hilbert_inner_product(
  u : ReadOnlyArray[F],
  v : ReadOnlyArray[F],
) -> F {
  let mut acc = F::zero()
  let n = if u.length() < v.length() { u.length() } else { v.length() }
  for i in 0..<n {
    acc = F::add(acc, F::mul(F::conj(u[i]), v[i]))
  }
  acc
}

///|
pub fn[F : ScalarField] hilbert_norm_sq(u : ReadOnlyArray[F]) -> Double {
  let mut acc = 0.0
  for i in 0..<u.length() {
    acc = acc + F::norm_sq(u[i])
  }
  acc
}

///|
pub fn[F : ScalarField] hilbert_axpy(
  alpha : Double,
  x : ReadOnlyArray[F],
  y : ReadOnlyArray[F],
) -> Array[F] {
  let n = if x.length() < y.length() { x.length() } else { y.length() }
  Array::makei(n, i => {
    F::add(F::scale(x[i], alpha), F::sub(y[i], F::mul(F::zero(), F::one())))
  })
}

///|
/// Forward-Mode Dual Number `a + b * eps` (`eps^2 = 0`) for exact universal
/// Fréchet / Jacobian / Sensitivity differentiation across all 20 modules.
#derive(Debug, Eq)
pub(all) struct Dual {
  val : Double
  tangent : Double
}

///|
pub extend Dual with @debug.Debug::{to_repr}

///|
pub fn Dual::Dual(val : Double, tangent~ : Double = 0.0) -> Dual {
  { val, tangent, }
}

///|
pub fn Dual::variable(val : Double) -> Dual {
  { val, tangent: 1.0, }
}

///|
pub fn Dual::constant(val : Double) -> Dual {
  { val, tangent: 0.0, }
}

///|
pub impl Add for Dual with fn add(self, other) {
  { val: self.val + other.val, tangent: self.tangent + other.tangent, }
}

///|
pub impl Sub for Dual with fn sub(self, other) {
  { val: self.val - other.val, tangent: self.tangent - other.tangent, }
}

///|
pub impl Mul for Dual with fn mul(self, other) {
  {
    val: self.val * other.val,
    tangent: self.tangent * other.val + self.val * other.tangent,
  }
}

///|
pub impl Div for Dual with fn div(self, other) {
  let inv = 1.0 / other.val
  {
    val: self.val * inv,
    tangent: (self.tangent * other.val - self.val * other.tangent) * inv * inv,
  }
}

///|
pub impl Neg for Dual with fn neg(self) {
  { val: -self.val, tangent: -self.tangent, }
}

///|
pub fn Dual::exp(self : Dual) -> Dual {
  let e = @math.exp(self.val)
  { val: e, tangent: e * self.tangent, }
}

///|
pub fn Dual::ln(self : Dual) -> Dual {
  { val: @math.ln(self.val), tangent: self.tangent / self.val, }
}

///|
pub fn Dual::sin(self : Dual) -> Dual {
  { val: @math.sin(self.val), tangent: @math.cos(self.val) * self.tangent, }
}

///|
pub fn Dual::cos(self : Dual) -> Dual {
  { val: @math.cos(self.val), tangent: -@math.sin(self.val) * self.tangent, }
}

///|
pub fn Dual::tanh(self : Dual) -> Dual {
  let t = @math.tanh(self.val)
  { val: t, tangent: (1.0 - t * t) * self.tangent, }
}

///|
pub fn Dual::sqrt(self : Dual) -> Dual {
  let s = self.val.sqrt()
  { val: s, tangent: self.tangent / (2.0 * s), }
}

///|
pub fn Dual::softplus(self : Dual) -> Dual {
  // Numerically stable log(1 + exp(x)) with exact sigmoid derivative
  if self.val > 20.0 {
    let e_neg = @math.exp(-self.val)
    let sig = 1.0 / (1.0 + e_neg)
    { val: self.val + @math.ln_1p(e_neg), tangent: sig * self.tangent, }
  } else {
    let ex = @math.exp(self.val)
    let sig = ex / (1.0 + ex)
    { val: @math.ln_1p(ex), tangent: sig * self.tangent, }
  }
}

///|
/// Differentiate a univariate function `f : (Dual) -> Dual` at `x`.
pub fn diff_scalar(f : (Dual) -> Dual, x : Double) -> (Double, Double) {
  let res = f(Dual::variable(x))
  (res.val, res.tangent)
}

///|
/// Exact Dense Jacobian `J_{ij} = d f_i / d x_j` via Forward-Mode Dual seeding.
/// Zero finite-difference truncation error!
pub fn jacobian_dual(
  f : (ReadOnlyArray[Dual]) -> Array[Dual],
  x : ReadOnlyArray[Double],
) -> (Array[Double], Matrix) {
  let n = x.length()
  if n == 0 {
    return ([], Matrix::zeros(0, 0))
  }
  let seed0 = Array::makei(n, j => {
    Dual::Dual(x[j], tangent=if j == 0 { 1.0 } else { 0.0 })
  })
  let out0 = f(ReadOnlyArray::from_array(seed0))
  let m = out0.length()
  let vals = Array::makei(m, i => out0[i].val)
  let jac = Matrix::zeros(m, n)
  for i in 0..<m {
    jac[(i, 0)] = out0[i].tangent
  }
  for j in 1..<n {
    let seed = Array::makei(n, k => {
      Dual::Dual(x[k], tangent=if k == j { 1.0 } else { 0.0 })
    })
    let out = f(ReadOnlyArray::from_array(seed))
    for i in 0..<m {
      jac[(i, j)] = out[i].tangent
    }
  }
  (vals, jac)
}

///|
/// Gradient `grad f(x)` of a scalar objective `f : (ReadOnlyArray[Dual]) -> Dual`.
pub fn gradient_dual(
  f : (ReadOnlyArray[Dual]) -> Dual,
  x : ReadOnlyArray[Double],
) -> (Double, Array[Double]) {
  let n = x.length()
  let grad = Array::make(n, 0.0)
  let mut val = 0.0
  for j in 0..<n {
    let seed = Array::makei(n, k => {
      Dual::Dual(x[k], tangent=if k == j { 1.0 } else { 0.0 })
    })
    let res = f(ReadOnlyArray::from_array(seed))
    if j == 0 {
      val = res.val
    }
    grad[j] = res.tangent
  }
  (val, grad)
}

///|
pub impl ScalarField for Double with fn zero() {
  0.0
}

///|
pub impl ScalarField for Double with fn one() {
  1.0
}

///|
pub impl ScalarField for Double with fn add(a, b) {
  a + b
}

///|
pub impl ScalarField for Double with fn sub(a, b) {
  a - b
}

///|
pub impl ScalarField for Double with fn mul(a, b) {
  a * b
}

///|
pub impl ScalarField for Double with fn scale(a, s) {
  a * s
}

///|
pub impl ScalarField for Double with fn norm_sq(a) {
  a * a
}

///|
pub impl ScalarField for Dual with fn zero() {
  Dual::constant(0.0)
}

///|
pub impl ScalarField for Dual with fn one() {
  Dual::constant(1.0)
}

///|
pub impl ScalarField for Dual with fn add(a, b) {
  a + b
}

///|
pub impl ScalarField for Dual with fn sub(a, b) {
  a - b
}

///|
pub impl ScalarField for Dual with fn mul(a, b) {
  a * b
}

///|
pub impl ScalarField for Dual with fn scale(a, s) {
  { val: a.val * s, tangent: a.tangent * s, }
}

///|
pub impl ScalarField for Dual with fn norm_sq(a) {
  a.val * a.val
}

///|
/// Complex Number `re + i * im` (used in Items 112, 130, 386).
#derive(Debug, Eq)
pub(all) struct Complex {
  re : Double
  im : Double
}

///|
pub extend Complex with @debug.Debug::{to_repr}

///|
pub fn Complex::Complex(re : Double, im : Double) -> Complex {
  { re, im, }
}

///|
pub fn Complex::polar(r : Double, theta : Double) -> Complex {
  { re: r * @math.cos(theta), im: r * @math.sin(theta), }
}

///|
pub fn Complex::exp(self : Complex) -> Complex {
  let er = @math.exp(self.re)
  { re: er * @math.cos(self.im), im: er * @math.sin(self.im), }
}

///|
pub fn Complex::conj(self : Complex) -> Complex {
  { re: self.re, im: -self.im, }
}

///|
pub fn Complex::norm_sq(self : Complex) -> Double {
  self.re * self.re + self.im * self.im
}

///|
pub fn Complex::abs(self : Complex) -> Double {
  @math.hypot(self.re, self.im)
}

///|
pub impl Add for Complex with fn add(self, other) {
  { re: self.re + other.re, im: self.im + other.im, }
}

///|
pub impl Sub for Complex with fn sub(self, other) {
  { re: self.re - other.re, im: self.im - other.im, }
}

///|
pub impl Mul for Complex with fn mul(self, other) {
  {
    re: self.re * other.re - self.im * other.im,
    im: self.re * other.im + self.im * other.re,
  }
}

///|
pub impl Div for Complex with fn div(self, other) {
  let d = other.norm_sq()
  {
    re: (self.re * other.re + self.im * other.im) / d,
    im: (self.im * other.re - self.re * other.im) / d,
  }
}

///|
pub impl Neg for Complex with fn neg(self) {
  { re: -self.re, im: -self.im, }
}

///|
pub impl ScalarField for Complex with fn zero() {
  { re: 0.0, im: 0.0, }
}

///|
pub impl ScalarField for Complex with fn one() {
  { re: 1.0, im: 0.0, }
}

///|
pub impl ScalarField for Complex with fn add(a, b) {
  a + b
}

///|
pub impl ScalarField for Complex with fn sub(a, b) {
  a - b
}

///|
pub impl ScalarField for Complex with fn mul(a, b) {
  a * b
}

///|
pub impl ScalarField for Complex with fn conj(a) {
  a.conj()
}

///|
pub impl ScalarField for Complex with fn scale(a, s) {
  { re: a.re * s, im: a.im * s, }
}

///|
pub impl ScalarField for Complex with fn norm_sq(a) {
  a.norm_sq()
}

///|
/// Hamilton / Spacetime Quaternion `w + x*i + y*j + z*k` (Item 112).
/// Obeys formally verified `theorem_euler_quaternion_multiplicative` and
/// `theorem_quaternion_conjugate_involution`.
#derive(Debug, Eq)
pub(all) struct Quaternion {
  w : Double
  x : Double
  y : Double
  z : Double
}

///|
pub extend Quaternion with @debug.Debug::{to_repr}

///|
pub fn Quaternion::Quaternion(
  w : Double,
  x : Double,
  y : Double,
  z : Double,
) -> Quaternion {
  { w, x, y, z, }
}

///|
pub fn Quaternion::conj(self : Quaternion) -> Quaternion {
  { w: self.w, x: -self.x, y: -self.y, z: -self.z, }
}

///|
pub fn Quaternion::norm_sq(self : Quaternion) -> Double {
  self.w * self.w + self.x * self.x + self.y * self.y + self.z * self.z
}

///|
pub fn Quaternion::norm(self : Quaternion) -> Double {
  self.norm_sq().sqrt()
}

///|
pub fn Quaternion::normalize(self : Quaternion) -> Quaternion {
  let n = self.norm()
  if n <= 1.0e-15 {
    { w: 1.0, x: 0.0, y: 0.0, z: 0.0, }
  } else {
    { w: self.w / n, x: self.x / n, y: self.y / n, z: self.z / n, }
  }
}

///|
pub fn Quaternion::inv(self : Quaternion) -> Quaternion {
  let d = self.norm_sq()
  let c = self.conj()
  { w: c.w / d, x: c.x / d, y: c.y / d, z: c.z / d, }
}

///|
/// Exponential map `exp(q)` on Hamilton algebra `H`: maps pure-imaginary Lie algebra
/// `so(3)` / spin generators directly onto `Spin(3)` unit sphere without norm drift.
pub fn Quaternion::exp(self : Quaternion) -> Quaternion {
  let v_norm = (self.x * self.x + self.y * self.y + self.z * self.z).sqrt()
  let ew = @math.exp(self.w)
  if v_norm <= 1.0e-12 {
    { w: ew, x: ew * self.x, y: ew * self.y, z: ew * self.z, }
  } else {
    let s = ew * @math.sin(v_norm) / v_norm
    { w: ew * @math.cos(v_norm), x: s * self.x, y: s * self.y, z: s * self.z, }
  }
}

///|
pub impl Add for Quaternion with fn add(self, other) {
  {
    w: self.w + other.w,
    x: self.x + other.x,
    y: self.y + other.y,
    z: self.z + other.z,
  }
}

///|
pub impl Sub for Quaternion with fn sub(self, other) {
  {
    w: self.w - other.w,
    x: self.x - other.x,
    y: self.y - other.y,
    z: self.z - other.z,
  }
}

///|
pub impl Mul for Quaternion with fn mul(self, other) {
  {
    w: self.w * other.w - self.x * other.x - self.y * other.y - self.z * other.z,
    x: self.w * other.x + self.x * other.w + self.y * other.z - self.z * other.y,
    y: self.w * other.y - self.x * other.z + self.y * other.w + self.z * other.x,
    z: self.w * other.z + self.x * other.y - self.y * other.x + self.z * other.w,
  }
}

///|
pub impl ScalarField for Quaternion with fn zero() {
  { w: 0.0, x: 0.0, y: 0.0, z: 0.0, }
}

///|
pub impl ScalarField for Quaternion with fn one() {
  { w: 1.0, x: 0.0, y: 0.0, z: 0.0, }
}

///|
pub impl ScalarField for Quaternion with fn add(a, b) {
  a + b
}

///|
pub impl ScalarField for Quaternion with fn sub(a, b) {
  a - b
}

///|
pub impl ScalarField for Quaternion with fn mul(a, b) {
  a * b
}

///|
pub impl ScalarField for Quaternion with fn conj(a) {
  a.conj()
}

///|
pub impl ScalarField for Quaternion with fn scale(a, s) {
  { w: a.w * s, x: a.x * s, y: a.y * s, z: a.z * s, }
}

///|
pub impl ScalarField for Quaternion with fn norm_sq(a) {
  a.norm_sq()
}
