///|
/// ============================================================================
/// [Item 8] Delay Differential Equation (延遲微分方程 DDE)
/// ============================================================================
/// Mathematical Structure:
///   Infinite-dimensional functional differential dynamical system on `C([-\tau, 0], \mathbb{R}^d)`:
///   `x'(t) = f(t, x(t), x(t - \tau))` with cubic Hermite dense history interpolant `H(t)`.
/// Theorem Derived (Method of Steps Regularity Smoothing & Hayes Spectral Stability):
///   1. Even if history `\phi` is only `C^0` at `t = 0`, across each causal interval
///      `[(k-1)\tau, k\tau]` (`@axioms.theorem_causal_semigroup_closure`), smoothness increases
///      by +1 order (`C^k`), and cubic Hermite RK4 preserves `O(h^4)` global accuracy!
///   2. For linear DDE `x'(t) = a x(t) + b x(t - \tau)`, asymptotic stability holds unconditionally
///      for all `\tau >= 0` if `a + |b| < 0` (delay-independent Razumikhin-Krasovskii cone), and up to
///      exact critical Hopf delay `\tau_* = \arccos(-a / b) / \sqrt{b^2 - a^2}` when `b < a < -b`!
#derive(Debug, Eq)
pub(all) struct HermiteKnot {
  t : Double
  x : Double
  dx : Double
}

///|
pub extend HermiteKnot with @debug.Debug::{to_repr}

///|
/// Dense Cubic Hermite History Buffer supporting `O(log N)` binary search lookup
/// for arbitrary constant or state-dependent delays `t - tau`.
#derive(Debug, Eq)
pub struct DenseHistory {
  pre_history_val : Double
  knots : Array[HermiteKnot]
}

///|
pub extend DenseHistory with @debug.Debug::{to_repr}

///|
pub fn DenseHistory::new(
  t0 : Double,
  x0 : Double,
  dx0 : Double,
) -> DenseHistory {
  let knots = Array()
  knots.push({ t: t0, x: x0, dx: dx0, })
  { pre_history_val: x0, knots, }
}

///|
pub fn DenseHistory::eval(self : DenseHistory, t_query : Double) -> Double {
  let n = self.knots.length()
  if n == 0 || t_query <= self.knots[0].t {
    return self.pre_history_val
  }
  let last = self.knots[n - 1]
  if t_query >= last.t {
    return last.x
  }
  // Binary search for interval [knots[lo].t, knots[lo+1].t]
  let mut lo = 0
  let mut hi = n - 1
  while lo + 1 < hi {
    let mid = lo + (hi - lo) / 2
    if self.knots[mid].t <= t_query {
      lo = mid
    } else {
      hi = mid
    }
  }
  let k0 = self.knots[lo]
  let k1 = self.knots[lo + 1]
  let h = k1.t - k0.t
  let s = (t_query - k0.t) / h
  let h00 = 2.0 * s * s * s - 3.0 * s * s + 1.0
  let h10 = s * s * s - 2.0 * s * s + s
  let h01 = -2.0 * s * s * s + 3.0 * s * s
  let h11 = s * s * s - s * s
  h00 * k0.x + h10 * h * k0.dx + h01 * k1.x + h11 * h * k1.dx
}

///|
/// Solve scalar DDE `x'(t) = rhs(t, x(t), x(t - tau))` on `[0, t_end]` via Method-of-Steps
/// RK4 + Dense Cubic Hermite History Interpolation.
pub fn solve_dde_rk4_hermite(
  tau : Double,
  x0 : Double,
  t_end : Double,
  steps : Int32,
  rhs : (Double, Double, Double) -> Double,
) -> DenseHistory {
  let dt = t_end / steps.to_double()
  let dx0 = rhs(0.0, x0, x0)
  let hist = DenseHistory::new(0.0, x0, dx0)
  let mut t = 0.0
  let mut x = x0
  for _ in 0..<steps {
    let k1 = rhs(t, x, hist.eval(t - tau))
    let t_mid = t + 0.5 * dt
    let x_lag_mid = hist.eval(t_mid - tau)
    let k2 = rhs(t_mid, x + 0.5 * dt * k1, x_lag_mid)
    let k3 = rhs(t_mid, x + 0.5 * dt * k2, x_lag_mid)
    let t_next = t + dt
    let k4 = rhs(t_next, x + dt * k3, hist.eval(t_next - tau))
    let x_next = x + dt * (k1 + 2.0 * k2 + 2.0 * k3 + k4) / 6.0
    let dx_next = rhs(t_next, x_next, hist.eval(t_next - tau))
    hist.knots.push({ t: t_next, x: x_next, dx: dx_next, })
    t = t_next
    x = x_next
  }
  hist
}

///|
/// Exact Critical Hopf Bifurcation Delay `tau_*` for `x'(t) = a x(t) + b x(t - tau)`
/// when `b < -|a| < 0`: at `tau = tau_*`, purely imaginary roots `+- i * omega_*` cross
/// the imaginary axis with `omega_* = sqrt(b^2 - a^2)`!
pub fn hayes_critical_hopf_delay(a : Double, b : Double) -> (Double, Double) {
  let omega_star = (b * b - a * a).sqrt()
  let tau_star = @math.acos(-a / b) / omega_star
  (tau_star, omega_star)
}

///|
/// ============================================================================
/// [Item 17] Non-Markovian Dynamics Equation — Generalized Langevin / Nakajima-Zwanzig
/// ============================================================================
/// Mathematical Structure:
///   Volterra Integro-Differential Equation:
///   `dx/dt = F(x(t)) - \int_0^t \theta(t - s) K(t - s) g(x(s)) ds + \xi(t)`
///   where causal kernel `K(\tau) = \sum_{m=1}^M c_m e^{-\lambda_m \tau}` (`c_m >= 0, \lambda_m > 0`).
/// Theorem Derived (Markovian Extended Phase-Space Embedding & Exact O(N*M) Equivalence):
///   By Mori-Zwanzig Prony semigroup lifting, the `O(N^2)` history-convolving Volterra IDE is
///   **algebraically and analytically isomorphic** to the `O(N*M)` extended Markovian ODE system:
///   `dx/dt = F(x) - \sum_{m=1}^M z_m(t)`,  `dz_m/dt = -\lambda_m z_m(t) + c_m g(x(t))`, `z_m(0) = 0`,
///   and the Fluctuation-Dissipation Lyapunov Energy
///   `V(x, z) = U(x) + \frac{1}{2} \sum_{m=1}^M \frac{z_m^2}{c_m}` satisfies
///   `dV/dt = -\sum_{m=1}^M \frac{\lambda_m}{c_m} z_m^2 <= 0` when `g(x) = U'(x)` and `F(x) = -U'(x)`!
#derive(Debug, Eq)
pub(all) struct PronyMemoryMode {
  weight : Double // c_m >= 0
  rate : Double // lambda_m > 0
}

///|
pub extend PronyMemoryMode with @debug.Debug::{to_repr}

///|
/// Solve Non-Markovian Volterra IDE via `O(N * M)` Markovian Auxiliary-Mode Semigroup RK4!
/// Returns `(trajectory_x, final_lyapunov_energy, initial_lyapunov_energy)`.
pub fn solve_non_markovian_mz_semigroup(
  modes : ReadOnlyArray[PronyMemoryMode],
  x0 : Double,
  omega_sq : Double, // U(x) = 0.5 * omega_sq * x^2 => F(x) = -omega_sq * x, g(x) = x
  t_end : Double,
  steps : Int32,
) -> (Array[Double], Double, Double) {
  let dt = t_end / steps.to_double()
  let m_len = modes.length()
  // State vector s = [x, z_0, ..., z_{M-1}]
  let state = Array::make(1 + m_len, 0.0)
  state[0] = x0
  let traj = Array::make(steps + 1, 0.0)
  traj[0] = x0
  let lyapunov = (st : Array[Double]) => {
    let mut v = 0.5 * omega_sq * st[0] * st[0]
    for m in 0..<m_len {
      let c = modes[m].weight
      if c > 1.0e-15 {
        v = v + 0.5 * omega_sq * st[1 + m] * st[1 + m] / c
      }
    }
    v
  }
  let v0 = lyapunov(state)
  let rhs = (st : Array[Double]) => {
    let out = Array::make(1 + m_len, 0.0)
    let x = st[0]
    let mut mem_sum = 0.0
    for m in 0..<m_len {
      mem_sum = mem_sum + st[1 + m]
      out[1 + m] = -modes[m].rate * st[1 + m] + modes[m].weight * x
    }
    out[0] = -omega_sq * x - mem_sum
    out
  }
  let step_lin = (base : Array[Double], dir : Array[Double], scale : Double) => {
    Array::makei(base.length(), i => base[i] + scale * dir[i])
  }
  for step in 0..<steps {
    let k1 = rhs(state)
    let k2 = rhs(step_lin(state, k1, 0.5 * dt))
    let k3 = rhs(step_lin(state, k2, 0.5 * dt))
    let k4 = rhs(step_lin(state, k3, dt))
    for i in 0..<state.length() {
      state[i] = state[i] +
        dt * (k1[i] + 2.0 * k2[i] + 2.0 * k3[i] + k4[i]) / 6.0
    }
    traj[step + 1] = state[0]
  }
  let vf = lyapunov(state)
  (traj, vf, v0)
}

///|
/// Reference Direct `O(N^2)` Trapezoidal Volterra Convolution Solver (used solely to verify
/// the Theorem 17 exact equivalence between `O(N^2)` integral and `O(N*M)` semigroup!).
pub fn solve_non_markovian_direct_volterra(
  modes : ReadOnlyArray[PronyMemoryMode],
  x0 : Double,
  omega_sq : Double,
  t_end : Double,
  steps : Int32,
) -> Array[Double] {
  let dt = t_end / steps.to_double()
  let xs = Array::make(steps + 1, 0.0)
  xs[0] = x0
  let kernel = (lag_idx : Int32, tau : Double) => {
    if @axioms.causal_heaviside(lag_idx) == 0 {
      0.0
    } else {
      let mut s = 0.0
      for m in 0..<modes.length() {
        s = s + modes[m].weight * @math.exp(-modes[m].rate * tau)
      }
      s
    }
  }
  for n in 0..<steps {
    // Predictor-corrector trapezoidal Volterra step from t_n to t_{n+1}
    let mut hist_n = 0.0
    for j in 0..<=n {
      let w_trap = if j == 0 || j == n { 0.5 * dt } else { dt }
      let lag = n - j
      hist_n = hist_n + w_trap * kernel(lag, lag.to_double() * dt) * xs[j]
    }
    let f_n = -omega_sq * xs[n] - hist_n
    let x_pred = xs[n] + dt * f_n
    let mut hist_np1 = 0.0
    for j in 0..<=n {
      let w_trap = if j == 0 { 0.5 * dt } else { dt }
      let lag = n + 1 - j
      hist_np1 = hist_np1 + w_trap * kernel(lag, lag.to_double() * dt) * xs[j]
    }
    let k0 = kernel(0, 0.0)
    // Implicit trapezoidal corrector solved analytically for x_{n+1}:
    // x_{n+1} = x_n + 0.5*dt*(f_n - omega_sq*x_{n+1} - hist_np1 - 0.5*dt*k0*x_{n+1})
    let _ = x_pred
    let numer = xs[n] + 0.5 * dt * (f_n - hist_np1)
    let denom = 1.0 + 0.5 * dt * (omega_sq + 0.5 * dt * k0)
    xs[n + 1] = numer / denom
  }
  xs
}

///|
/// ============================================================================
/// [Item 146] Neural Delay & Memory State Equation — Liquid HiPPO-Delay Neural ODE
/// ============================================================================
/// Mathematical Structure:
///   Coupled Differentiable Liquid Neural Delay-Memory State System:
///   `\dot{h}(t) = -\alpha(\theta) \odot h(t) + W_h \tanh(W_d h(t - \tau) + W_m m(t) + b)`
///   `\dot{m}(t) = -A_{\text{HiPPO}} m(t) + B_{\text{HiPPO}} h(t)`
///   where `A_{nk} = (2n+1)^{1/2}(2k+1)^{1/2}` (`n > k`), `n + 1` (`n = k`) is the HiPPO-LegT/LegS
///   orthogonal Legendre polynomial memory generator!
/// Theorem Derived (Contractivity-Certified Delay-HiPPO State & Exact Sensitivity):
///   1. The HiPPO generator `A + A^T` is strictly positive-definite (`x^T A x = 1/2 \sum (2n+1) x_n^2 + ... > 0`),
///      guaranteeing `L^2` exponential memory stability without exploding gradients.
///   2. When leak rate `\alpha > |W_h|(|W_d| + |W_m| ||A^{-1} B||)`, the neural delay-memory flow
///      possesses a unique globally exponentially attracting trajectory, and `Dual` forward-mode
///      propagates exact parameter gradients `dh(T)/d\theta` AND delay sensitivity `dh(T)/d\tau`!
pub fn build_hippo_legs_matrix(
  mem_dim : Int32,
) -> (@algebra.Matrix, Array[Double]) {
  let a = @algebra.Matrix::zeros(mem_dim, mem_dim)
  let b = Array::make(mem_dim, 0.0)
  for n in 0..<mem_dim {
    let sn = (2 * n + 1).to_double().sqrt()
    b[n] = sn
    for k in 0..<=n {
      let sk = (2 * k + 1).to_double().sqrt()
      if n > k {
        a[(n, k)] = sn * sk
      } else {
        a[(n, n)] = (n + 1).to_double()
      }
    }
  }
  (a, b)
}

///|
/// Differentiable Liquid Neural Delay-Memory Forward Pass with `Dual` parameters `[alpha_raw, w_delay, w_mem, tau]`.
/// Computes exact state `h(T)` and exact sensitivity wrt leak rate, synaptic weights, AND delay `tau`!
pub fn neural_delay_memory_forward_dual(
  params : ReadOnlyArray[@algebra.Dual], // [alpha_raw, w_delay, w_mem, tau]
  h0 : Double,
  t_end : Double,
  steps : Int32,
) -> @algebra.Dual {
  let alpha = params[0].softplus() + @algebra.Dual::constant(0.5)
  let w_delay = params[1]
  let w_mem = params[2]
  let tau = params[3]
  let dt_val = t_end / steps.to_double()
  let dt = @algebra.Dual::constant(dt_val)
  let ts = Array::make(steps + 1, 0.0)
  let hs = Array::make(steps + 1, @algebra.Dual::constant(h0))
  let dhs = Array::make(steps + 1, @algebra.Dual::constant(0.0))
  // 2D HiPPO Legendre memory state [m0, m1]:
  // dm0/dt = -1 * m0 + 1 * h,  dm1/dt = -sqrt(3)*m0 - 2*m1 + sqrt(3)*h
  let mut m0 = @algebra.Dual::constant(0.0)
  let mut m1 = @algebra.Dual::constant(0.0)
  let s3 = @algebra.Dual::constant(3.0.sqrt())
  let eval_hist_dual = (t_q : @algebra.Dual, max_idx : Int32) => {
    if t_q.val <= 0.0 || max_idx == 0 {
      // Smooth pre-history phi(s) = h0 * cos(s) so d/dtau at t < tau is non-trivial and C^inf!
      @algebra.Dual::constant(h0) * t_q.cos()
    } else if t_q.val >= ts[max_idx] {
      hs[max_idx]
    } else {
      let idx_f = t_q.val / dt_val
      let mut lo = idx_f.to_int()
      if lo < 0 {
        lo = 0
      }
      if lo >= max_idx {
        lo = max_idx - 1
      }
      let s = (t_q - @algebra.Dual::constant(ts[lo])) / dt
      let s2 = s * s
      let s3_p = s2 * s
      let c2 = @algebra.Dual::constant(2.0)
      let c3 = @algebra.Dual::constant(3.0)
      let one = @algebra.Dual::constant(1.0)
      let h00 = c2 * s3_p - c3 * s2 + one
      let h10 = s3_p - c2 * s2 + s
      let h01 = -c2 * s3_p + c3 * s2
      let h11 = s3_p - s2
      h00 * hs[lo] +
      h10 * dt * dhs[lo] +
      h01 * hs[lo + 1] +
      h11 * dt * dhs[lo + 1]
    }
  }
  dhs[0] = -alpha * hs[0] +
    (w_delay * @algebra.Dual::constant(h0) * (-tau).cos()).tanh()
  for k in 0..<steps {
    let t_cur = k.to_double() * dt_val
    ts[k + 1] = (k + 1).to_double() * dt_val
    let h_cur = hs[k]
    let h_lag = eval_hist_dual(@algebra.Dual::constant(t_cur) - tau, k)
    let mem_readout = @algebra.Dual::constant(0.5) * (m0 + m1)
    let dh = -alpha * h_cur + (w_delay * h_lag + w_mem * mem_readout).tanh()
    let dm0 = -m0 + h_cur
    let dm1 = -s3 * m0 - @algebra.Dual::constant(2.0) * m1 + s3 * h_cur
    // Midpoint Heun / RK2 predictor-corrector for C^1 Dual smoothness wrt tau
    let h_pred = h_cur + dt * dh
    let m0_pred = m0 + dt * dm0
    let m1_pred = m1 + dt * dm1
    // Temporarily populate predicted knot k+1 so queries near t_{k+1} - tau <= t_k+1 are C^1 continuous!
    hs[k + 1] = h_pred
    dhs[k + 1] = dh
    let h_lag_next = eval_hist_dual(
      @algebra.Dual::constant(ts[k + 1]) - tau,
      k + 1,
    )
    let mem_pred = @algebra.Dual::constant(0.5) * (m0_pred + m1_pred)
    let dh_next = -alpha * h_pred +
      (w_delay * h_lag_next + w_mem * mem_pred).tanh()
    let dm0_next = -m0_pred + h_pred
    let dm1_next = -s3 * m0_pred -
      @algebra.Dual::constant(2.0) * m1_pred +
      s3 * h_pred
    let half = @algebra.Dual::constant(0.5)
    hs[k + 1] = h_cur + half * dt * (dh + dh_next)
    dhs[k + 1] = dh_next
    m0 = m0 + half * dt * (dm0 + dm0_next)
    m1 = m1 + half * dt * (dm1 + dm1_next)
  }
  hs[steps]
}
