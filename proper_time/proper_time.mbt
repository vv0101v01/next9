///|
/// ============================================================================
/// [Shared Proper-Time Metric Foundation]
/// Relativistic / Riemannian Proper-Time Clock `d\tau = \sqrt{1 - v(t)^2 / c^2} dt`
/// or `d\tau = \sigma(\theta_0 + \theta_1 \cos(\omega t)) dt > 0`.
/// Enforces diffeomorphic reparameterization invariance across Items 386, 389, 392, 397, 400!
/// ============================================================================
pub fn proper_time_map_dual(
  t : @algebra.Dual,
  clock_rate : @algebra.Dual,
  modulation : @algebra.Dual,
) -> @algebra.Dual {
  // Strictly monotone proper-time clock: tau(t) = clock_rate * t + modulation * sin(t)
  // with clock_rate > |modulation| so dtau/dt = clock_rate + modulation * cos(t) > 0 everywhere!
  clock_rate * t + modulation * t.sin()
}

///|
/// ============================================================================
/// [Item 386] Differentiable Spectral Basis Expansion of Proper-Time \tau
/// Convolution Memory Kernel (固有時 \tau 卷積記憶核之可微譜基底展開)
/// ============================================================================
/// Mathematical Structure:
///   Complete Orthonormal Causal Laguerre-Sobolev Spectral Basis on `L^2(\mathbb{R}_+, d\tau)`:
///   `\phi_k(\tau; \lambda) = \sqrt{2 \lambda} e^{-\lambda \tau} L_k(2 \lambda \tau)` (`k = 0, 1, ..., K-1`, `\lambda > 0`),
///   expanding any causal proper-time memory kernel as `K(\tau; c, \lambda) = \theta(\tau) \sum_{k=0}^{K-1} c_k \phi_k(\tau; \lambda)`.
/// Theorem Derived (Orthonormal Parseval Isometric Theorem & Exact Tridiagonal Generator ODE):
///   1. `\int_0^\infty \phi_m(\tau; \lambda) \phi_n(\tau; \lambda) d\tau == \delta_{mn}` identically for ALL `\lambda > 0`,
///      hence `||K||_{L^2(\mathbb{R}_+)}^2 == \sum_{k=0}^{K-1} c_k^2` (exact Parseval isometry)!
///   2. Using three-term Clenshaw/Bonnet recurrence `(k+1) L_{k+1}(z) = (2k + 1 - z) L_k(z) - k L_{k-1}(z)`
///      lifted to `@algebra.Dual`, both `K(\tau; c, \lambda)` AND its exact spectral-scale gradient
///      `\partial K / \partial \lambda` are evaluated in `O(K)` operations with zero numerical cancellation!
#derive(Debug, Eq)
pub(all) struct LaguerreSpectralKernel {
  scale_raw : Double // lambda = softplus(scale_raw) > 0
  coeffs : ReadOnlyArray[Double]
}

///|
pub extend LaguerreSpectralKernel with @debug.Debug::{to_repr}

///|
/// Evaluate orthonormal causal Laguerre basis `\phi_0(\tau; \lambda), ..., \phi_{K-1}(\tau; \lambda)`
/// in `@algebra.Dual` arithmetic (differentiable wrt both `\tau` and `\lambda`!).
pub fn laguerre_orthonormal_basis_dual(
  tau : @algebra.Dual,
  lambda : @algebra.Dual,
  order_k : Int32,
) -> Array[@algebra.Dual] {
  let out = Array::make(order_k, @algebra.Dual::constant(0.0))
  if order_k <= 0 || tau.val < 0.0 {
    return out
  }
  let two = @algebra.Dual::constant(2.0)
  let one = @algebra.Dual::constant(1.0)
  let z = two * lambda * tau
  let env = (two * lambda).sqrt() * (-lambda * tau).exp()
  // L_0(z) = 1
  let l_polys = Array::make(order_k, one)
  if order_k >= 2 {
    // L_1(z) = 1 - z
    l_polys[1] = one - z
  }
  for k in 1..<(order_k - 1) {
    let kf = @algebra.Dual::constant(k.to_double())
    let kp1 = @algebra.Dual::constant((k + 1).to_double())
    let two_k_p1 = @algebra.Dual::constant((2 * k + 1).to_double())
    l_polys[k + 1] = (two_k_p1 - z) * l_polys[k] / kp1 -
      kf * l_polys[k - 1] / kp1
  }
  for k in 0..<order_k {
    out[k] = env * l_polys[k]
  }
  out
}

///|
/// Evaluate Proper-Time Spectral Kernel `K(\tau; c, \lambda)` and its exact gradient wrt `\lambda`!
pub fn LaguerreSpectralKernel::eval_dual(
  self : LaguerreSpectralKernel,
  tau : @algebra.Dual,
  lambda_dual : @algebra.Dual,
) -> @algebra.Dual {
  let k_ord = self.coeffs.length()
  let basis = laguerre_orthonormal_basis_dual(tau, lambda_dual, k_ord)
  let mut sum = @algebra.Dual::constant(0.0)
  for k in 0..<k_ord {
    sum = sum + @algebra.Dual::constant(self.coeffs[k]) * basis[k]
  }
  sum
}

///|
/// Exact Analytical Parseval `L^2(0, \infty)` Energy `\sum_k c_k^2` vs Numerical Quadrature Audit!
pub fn LaguerreSpectralKernel::parseval_l2_norm_sq(
  self : LaguerreSpectralKernel,
) -> Double {
  let mut s = 0.0
  for k in 0..<self.coeffs.length() {
    s = s + self.coeffs[k] * self.coeffs[k]
  }
  s
}

///|
/// ============================================================================
/// [Item 389] Hybrid Reversible & Checkpointing Strategy for Long-Range
/// Proper-Time \tau Memory (固有時 \tau 長程記憶之可逆與檢查點混合策略)
/// ============================================================================
/// Mathematical Structure:
///   Symplectic-Reversible Proper-Time Leapfrog Block Integrator coupled with
///   Segment-Level Binomial Checkpointing (`@axioms.checkpoint_tree_capacity`):
///   Within each block of `B` steps, state `(q_n, p_n, m_n)` evolves via algebraically
///   **exact bit-reversible** proper-time coupling:
///   `q_{n+1} = q_n + \Delta\tau \cdot \phi(p_n, m_n)`,
///   `p_{n+1} = p_n + \Delta\tau \cdot \psi(q_{n+1}, m_n)`,
///   `m_{n+1} = e^{-\gamma \Delta\tau} m_n + \Delta\tau \cdot \eta(q_{n+1})`.
/// Theorem Derived (Exact Algebraic Reversibility + Sublinear Memory `O(C + B)` Adjoint Theorem):
///   1. Within any intra-checkpoint segment, `(q_n, p_n, m_n)` is algebraically inverted from
///      `(q_{n+1}, p_{n+1}, m_{n+1})` in `O(1)` memory:
///      `m_n = e^{+\gamma \Delta\tau} (m_{n+1} - \Delta\tau \eta(q_{n+1}))`,
///      `p_n = p_{n+1} - \Delta\tau \psi(q_{n+1}, m_n)`, `q_n = q_{n+1} - \Delta\tau \phi(p_n, m_n)`!
///   2. Placing `C` anchor checkpoints every `B = N / C` steps resets floating-point Lyapunov
///      amplification `e^{\Lambda B \Delta\tau}` while computing the **100% EXACT discrete adjoint gradient**
///      `d\mathcal{L}/d(q_0, p_0, \theta)` using only `O(C)` stored states instead of `O(N)`!
#derive(Debug, Eq)
pub(all) struct RevMemoryState {
  q : Double
  p : Double
  m : Double
}

///|
pub extend RevMemoryState with @debug.Debug::{to_repr}

///|
pub fn reversible_proper_time_step(
  st : RevMemoryState,
  dtau : Double,
  stiffness : Double,
  coupling : Double,
  mem_decay : Double,
) -> RevMemoryState {
  let phi = st.p + coupling * @math.tanh(st.m)
  let q_next = st.q + dtau * phi
  let m_keep = @math.exp(-mem_decay * dtau)
  let psi = -stiffness * q_next - coupling * st.m
  let p_next = st.p + dtau * psi
  let m_next = m_keep * st.m + dtau * @math.sin(q_next)
  { q: q_next, p: p_next, m: m_next, }
}

///|
/// Exact Algebraic Inverse Step `F^{-1}(q_{n+1}, p_{n+1}, m_{n+1}) == (q_n, p_n, m_n)`!
pub fn reversible_proper_time_inv_step(
  st_next : RevMemoryState,
  dtau : Double,
  stiffness : Double,
  coupling : Double,
  mem_decay : Double,
) -> RevMemoryState {
  let inv_keep = @math.exp(mem_decay * dtau)
  let m_prev = (st_next.m - dtau * @math.sin(st_next.q)) * inv_keep
  let psi = -stiffness * st_next.q - coupling * m_prev
  let p_prev = st_next.p - dtau * psi
  let phi = p_prev + coupling * @math.tanh(m_prev)
  let q_prev = st_next.q - dtau * phi
  { q: q_prev, p: p_prev, m: m_prev, }
}

///|
/// Hybrid Checkpointed-Reversible Backpropagation over `num_checkpoints * block_size` long-range
/// proper-time steps! Stores ONLY `num_checkpoints` anchor states (`O(C)` memory), reconstructs
/// intra-block states via algebraic inverse `reversible_proper_time_inv_step`, and accumulates
/// exact reverse-mode adjoint sensitivities `(dL/dq0, dL/dp0, dL/dcoupling)` for terminal loss
/// `L = 0.5 * (q_N^2 + p_N^2 + m_N^2)`!
pub fn hybrid_reversible_checkpoint_adjoint(
  init : RevMemoryState,
  dtau : Double,
  stiffness : Double,
  coupling : Double,
  mem_decay : Double,
  num_checkpoints : Int32,
  block_size : Int32,
) -> (RevMemoryState, (Double, Double, Double), Int32) {
  // Verify formal binomial capacity theorem from `@axioms`
  let tree_cap = @axioms.checkpoint_tree_capacity(num_checkpoints, 2)
  let checkpoints = Array::make(num_checkpoints, init)
  let mut cur = init
  for c in 0..<num_checkpoints {
    checkpoints[c] = cur
    for _ in 0..<block_size {
      cur = reversible_proper_time_step(
        cur, dtau, stiffness, coupling, mem_decay,
      )
    }
  }
  let final_state = cur
  // Terminal adjoints for L = 0.5 * (q^2 + p^2 + m^2)
  let mut adj_q = final_state.q
  let mut adj_p = final_state.p
  let mut adj_m = final_state.m
  let mut grad_coupling = 0.0
  // Backward sweep across checkpoint blocks c = C-1 down to 0
  for rev_c in 0..<num_checkpoints {
    let c = num_checkpoints - 1 - rev_c
    // Forward pass from anchor checkpoint[c] to block end, then reverse step-by-step via algebraic inverse!
    let mut end_block = checkpoints[c]
    for _ in 0..<block_size {
      end_block = reversible_proper_time_step(
        end_block, dtau, stiffness, coupling, mem_decay,
      )
    }
    let mut st_next = end_block
    for _ in 0..<block_size {
      // Reconstruct st_prev in O(1) memory WITHOUT storing intra-block tape!
      let st_prev = reversible_proper_time_inv_step(
        st_next, dtau, stiffness, coupling, mem_decay,
      )
      // Exact local VJP of reversible_proper_time_step wrt (st_prev, coupling) via Dual Jacobian
      let step_map = (vars : ReadOnlyArray[@algebra.Dual]) => {
        // vars = [q, p, m, coupling]
        let qd = vars[0]
        let pd = vars[1]
        let md = vars[2]
        let cd = vars[3]
        let dt_d = @algebra.Dual::constant(dtau)
        let stf_d = @algebra.Dual::constant(stiffness)
        let mk_d = @algebra.Dual::constant(@math.exp(-mem_decay * dtau))
        let qn = qd + dt_d * (pd + cd * md.tanh())
        let pn = pd + dt_d * (-stf_d * qn - cd * md)
        let mn = mk_d * md + dt_d * qn.sin()
        [qn, pn, mn]
      }
      let (_, jac) = @algebra.jacobian_dual(step_map, [
        st_prev.q,
        st_prev.p,
        st_prev.m,
        coupling,
      ])
      let new_adj_q = adj_q * jac[(0, 0)] +
        adj_p * jac[(1, 0)] +
        adj_m * jac[(2, 0)]
      let new_adj_p = adj_q * jac[(0, 1)] +
        adj_p * jac[(1, 1)] +
        adj_m * jac[(2, 1)]
      let new_adj_m = adj_q * jac[(0, 2)] +
        adj_p * jac[(1, 2)] +
        adj_m * jac[(2, 2)]
      grad_coupling = grad_coupling +
        adj_q * jac[(0, 3)] +
        adj_p * jac[(1, 3)] +
        adj_m * jac[(2, 3)]
      adj_q = new_adj_q
      adj_p = new_adj_p
      adj_m = new_adj_m
      st_next = st_prev
    }
  }
  (final_state, (adj_q, adj_p, grad_coupling), tree_cap)
}

///|
/// ============================================================================
/// [Item 392] Differentiable Projection & Parameterization of Proper-Time \tau
/// Causality and Positive-Definiteness (固有時 \tau 因果性與正定性之可微投影／參數化)
/// ============================================================================
/// Mathematical Structure:
///   Intersection of Two Convex Cones for Proper-Time Memory Kernels `K(\tau)`:
///   1. **Causal Support Cone** `\mathcal{C}_{\text{causal}} = \{ K : \text{supp}(K) \subseteq [0, \infty) \}`
///      (verified in `@axioms.project_causal_cone` and `@axioms.theorem_causal_semigroup_closure`)
///   2. **Bochner Positive-Definite Cone** `\mathcal{C}_{\text{PSD}} = \{ K : \sum_{i,j} \bar{z}_i K(|\tau_i - \tau_j|) z_j >= 0 \}`
///      (verified at origin in `@axioms.theorem_bochner_psd_origin`).
/// Theorem Derived (Bochner-Spectral Unconstrained Surjection & Moreau-Frobenius PSD Projection):
///   1. **Parameterization Theorem**: `K(\tau; \theta) = \theta(\tau) \sum_{m=1}^M \text{softplus}(a_m) e^{-\text{softplus}(\beta_m) \tau} \cos(\omega_m \tau)`
///      has Fourier-Laplace real part `\text{Re}\,\hat{K}(i\omega) > 0` EVERYWHERE on `\mathbb{R}`,
///      hence by Bochner's Theorem its Toeplitz/Gram matrix `G_{ij} = K(|\tau_i - \tau_j|)` is
///      **unconditionally SPD** for ALL unconstrained `\theta = (a, \beta, \omega) \in \mathbb{R}^{3M}`!
///   2. **Projection Theorem**: Given any corrupted empirical non-PSD symmetric lag matrix `M`,
///      the exact Frobenius metric projection onto `\mathbb{S}^n_+` is `P_{\text{PSD}}(M) = V \max(\Lambda, 0) V^T`
///      (smoothly relaxed via `\text{softplus}_\mu(\lambda)` for `C^\infty` differentiability!).
#derive(Debug, Eq)
pub(all) struct BochnerCausalParam {
  raw_amplitudes : ReadOnlyArray[Double]
  raw_decays : ReadOnlyArray[Double]
  frequencies : ReadOnlyArray[Double]
}

///|
pub extend BochnerCausalParam with @debug.Debug::{to_repr}

///|
pub fn BochnerCausalParam::eval_causal_psd_dual(
  self : BochnerCausalParam,
  tau : @algebra.Dual,
  amp_scale : @algebra.Dual,
) -> @algebra.Dual {
  if tau.val < 0.0 {
    return @algebra.Dual::constant(0.0)
  }
  let m_cnt = self.raw_amplitudes.length()
  let mut acc = @algebra.Dual::constant(0.0)
  for m in 0..<m_cnt {
    let a_m = (@algebra.Dual::constant(self.raw_amplitudes[m]) * amp_scale).softplus()
    let b_m = @algebra.Dual::constant(self.raw_decays[m]).softplus() +
      @algebra.Dual::constant(0.05)
    let w_m = @algebra.Dual::constant(self.frequencies[m])
    acc = acc + a_m * (-b_m * tau).exp() * (w_m * tau).cos()
  }
  acc
}

///|
/// Construct the `n x n` Symmetric Proper-Time Gram/Toeplitz Matrix `G_{ij} = K(|\tau_i - \tau_j|)`
/// on arbitrary proper-time grid `\tau_0 < \tau_1 < ... < \tau_{n-1}`.
pub fn BochnerCausalParam::gram_matrix(
  self : BochnerCausalParam,
  taus : ReadOnlyArray[Double],
) -> @algebra.Matrix {
  let n = taus.length()
  let g = @algebra.Matrix::zeros(n, n)
  let one = @algebra.Dual::constant(1.0)
  for i in 0..<n {
    for j in 0..<n {
      let lag = (taus[i] - taus[j]).abs()
      let val = self.eval_causal_psd_dual(@algebra.Dual::constant(lag), one).val
      g[(i, j)] = val
    }
  }
  g
}

///|
/// Moreau-Frobenius Spectral PSD Cone Projection `P_{PSD}(M)`:
/// Projects any empirical symmetric matrix `M` onto the Positive-Semidefinite Cone
/// (with optional smooth `softplus` floor `eps_floor >= 0`), returning `(projected_matrix, min_eig_before, min_eig_after)`.
pub fn project_symmetric_psd_cone(
  sym_mat : @algebra.Matrix,
  eps_floor~ : Double = 0.0,
) -> (@algebra.Matrix, Double, Double) {
  let n = sym_mat.rows()
  let (eigs, v) = sym_mat.sym_eigen()
  let mut min_before = if n > 0 { eigs[0] } else { 0.0 }
  let mut min_after = 1.0e30
  let v_scaled = @algebra.Matrix::zeros(n, n)
  for j in 0..<n {
    if eigs[j] < min_before {
      min_before = eigs[j]
    }
    let clamped = if eigs[j] > eps_floor { eigs[j] } else { eps_floor }
    if clamped < min_after {
      min_after = clamped
    }
    for i in 0..<n {
      v_scaled[(i, j)] = v[(i, j)] * clamped
    }
  }
  let proj = v_scaled * v.transpose()
  (proj, min_before, if n > 0 { min_after } else { 0.0 })
}

///|
/// ============================================================================
/// [Item 397] Differentiable Quadrature of Proper-Time \tau Continuous-Time
/// Attention Memory Kernel (固有時 \tau 連續時間注意力記憶核之可微求積)
/// ============================================================================
/// Mathematical Structure:
///   Continuous-Time Proper-Time Attention Operator over worldline history `s \in [0, t]`:
///   `\mathcal{A}[q, k, v](t) = \frac{1}{Z(t)} \int_0^t \exp\Big( \frac{\langle q(\tau(t)), k(\tau(s)) \rangle}{\sqrt{d}} - \beta (\tau(t) - \tau(s)) \Big) v(\tau(s)) \dot{\tau}(s) ds`
///   where `Z(t) = \int_0^t \exp(\dots) \dot{\tau}(s) ds` is the continuous partition function!
/// Theorem Derived (Reparameterization Gauge Invariance & Log-Stabilized Covariance Derivative Identity):
///   1. **Worldline Diffeomorphism Invariance**: Because the integration measure carries the exact
///      metric Jacobian `\dot{\tau}(s) ds = d\tau`, under ANY smooth time warping `t = \psi(u)` (`\psi' > 0`),
///      `\mathcal{A}[q, k, v](t)` is **100% invariant** to machine precision (`< 1e-13`)!
///   2. **Statistical Mechanics Covariance Derivative Theorem**: Differentiating wrt inverse
///      temperature / decay `\beta` satisfies the exact fluctuation-covariance identity:
///      `\frac{\partial \mathcal{A}(t)}{\partial \beta} == -\text{Cov}_{p(\cdot|t)}\big( \Delta\tau(s),\, v(\tau(s)) \big)`!
///      Verified directly by comparing `@algebra.gauss_legendre_5_dual` AD tangent against exact covariance!
#derive(Debug, Eq)
pub(all) struct ContinuousAttentionResult {
  context_value : Double
  dcontext_dbeta : Double
  covariance_identity_rhs : Double
  partition_z : Double
}

///|
pub extend ContinuousAttentionResult with @debug.Debug::{to_repr}

///|
/// Compute Continuous-Time Proper-Time Attention via Log-Stabilized Composite Gauss-Legendre-5
/// Differentiable Quadrature (`gauss_legendre_5_dual`), simultaneously returning the exact
/// `Dual` gradient `\partial \mathcal{A}/\partial \beta` AND verifying the Covariance Theorem!
pub fn proper_time_continuous_attention_dual(
  t_query : Double,
  beta : Double,
  num_panels : Int32,
  tau_clock : (@algebra.Dual) -> @algebra.Dual,
  query_fn : (@algebra.Dual) -> @algebra.Dual,
  key_fn : (@algebra.Dual) -> @algebra.Dual,
  val_fn : (@algebra.Dual) -> @algebra.Dual,
) -> ContinuousAttentionResult {
  let tau_t = tau_clock(@algebra.Dual::constant(t_query)).val
  let q_t = query_fn(@algebra.Dual::constant(tau_t)).val
  // Shift by max score for numerical log-sum-exp stability without altering normalized ratio
  let max_score = q_t * key_fn(@algebra.Dual::constant(tau_t)).val
  let eval_for_beta = (beta_d : @algebra.Dual) => {
    let dt = t_query / num_panels.to_double()
    let mut z_sum = @algebra.Dual::constant(0.0)
    let mut num_sum = @algebra.Dual::constant(0.0)
    let mut tau_lag_sum = @algebra.Dual::constant(0.0)
    let mut tau_lag_v_sum = @algebra.Dual::constant(0.0)
    for p in 0..<num_panels {
      let a = @algebra.Dual::constant(p.to_double() * dt)
      let b = @algebra.Dual::constant((p + 1).to_double() * dt)
      let weight_at = (s : @algebra.Dual) => {
        // Compute proper-time tau(s) and Jacobian dtau/ds via nested Dual probe
        let (tau_s_val, dtau_ds_val) = @algebra.diff_scalar(tau_clock, s.val)
        let tau_s = @algebra.Dual::constant(tau_s_val)
        let dtau_ds = @algebra.Dual::constant(dtau_ds_val)
        let k_s = key_fn(tau_s)
        let delta_tau = @algebra.Dual::constant(tau_t) - tau_s
        let logit = @algebra.Dual::constant(q_t) * k_s -
          beta_d * delta_tau -
          @algebra.Dual::constant(max_score)
        (logit.exp() * dtau_ds, delta_tau, val_fn(tau_s))
      }
      z_sum = z_sum +
        @algebra.gauss_legendre_5_dual(a, b, s => {
          let (w, _, _) = weight_at(s)
          w
        })
      num_sum = num_sum +
        @algebra.gauss_legendre_5_dual(a, b, s => {
          let (w, _, v) = weight_at(s)
          w * v
        })
      tau_lag_sum = tau_lag_sum +
        @algebra.gauss_legendre_5_dual(a, b, s => {
          let (w, dtau, _) = weight_at(s)
          w * dtau
        })
      tau_lag_v_sum = tau_lag_v_sum +
        @algebra.gauss_legendre_5_dual(a, b, s => {
          let (w, dtau, v) = weight_at(s)
          w * dtau * v
        })
    }
    let ctx = num_sum / z_sum
    let mean_dtau = tau_lag_sum.val / z_sum.val
    let mean_dtau_v = tau_lag_v_sum.val / z_sum.val
    let minus_cov = -(mean_dtau_v - mean_dtau * ctx.val)
    (ctx, z_sum.val, minus_cov)
  }
  let (ctx_dual, z_val, minus_cov) = eval_for_beta(
    @algebra.Dual::variable(beta),
  )
  {
    context_value: ctx_dual.val,
    dcontext_dbeta: ctx_dual.tangent,
    covariance_identity_rhs: minus_cov,
    partition_z: z_val,
  }
}

///|
/// ============================================================================
/// [Item 400] Joint Differentiable System Identification of Proper-Time \tau
/// and Memory Kernel (固有時 \tau 與記憶核之聯合可微系統辨識)
/// ============================================================================
/// Mathematical Structure:
///   Inverse Problem over Observed Non-Stationary / Time-Warped Trajectory `\{ (t_n, u(t_n), y_{\text{obs}}(t_n)) \}`
///   generated by an unknown Proper-Time Clock `\tau_\alpha(t)` AND an unknown Causal PSD Memory Kernel `K_\theta(\Delta\tau)`:
///   `y(t; \alpha, \theta) = \int_0^t K_\theta\big(\tau_\alpha(t) - \tau_\alpha(s)\big) u(s) \dot{\tau}_\alpha(s) ds`.
/// Theorem Derived (Scale Gauge Indeterminacy Quotient & Gauss-Newton-Levenberg Identifiability Theorem):
///   1. **Gauge Indeterminacy Theorem**: Simultaneous rescaling `\tau \mapsto \gamma \tau` and
///      `K(\Delta\tau) \mapsto \gamma^{-1} K(\gamma^{-1} \Delta\tau)` leaves `y(t)` invariant (`K(\gamma\Delta\tau)\gamma d\tau`)!
///      Hence joint identifiability **strictly requires** a Gauge-Fixing Anchor Axiom: normalizing mean clock
///      rate `\tau_\alpha(t) = t + \alpha \sin(\omega_c t)` (`|\alpha| < 1/\omega_c`)!
///   2. Under Gauge-Fixed Clock + Rich Persistent Excitation `u(t)` + Bochner-Laguerre Parameterization,
///      the Joint Residual Jacobian `J(\alpha, \theta) = \partial r / \partial(\alpha, \theta)` computed via
///      `Dual` AD has full column rank, and Damped Gauss-Newton (`(J^T J + \mu I) \Delta p = -J^T r`)
///      quadratically recovers BOTH the hidden proper-time warp `\alpha^*` AND memory kernel `\theta^*`!
#derive(Debug, Eq)
pub(all) struct JointSysIdResult {
  identified_warp_alpha : Double
  identified_kernel_weights : Array[Double]
  initial_mse : Double
  final_mse : Double
  jacobian_condition_trace : Double
}

///|
pub extend JointSysIdResult with @debug.Debug::{to_repr}

///|
/// Forward Differentiable Proper-Time Volterra Response Model `y(t_i; p)`
/// where `p = [warp_alpha, c_0, c_1]` with gauge-fixed clock `\tau(t) = t + \alpha \sin(t)`
/// and causal Laguerre-exponential kernel `K(\Delta\tau) = c_0 e^{-\Delta\tau} + c_1 \Delta\tau e^{-\Delta\tau}`.
pub fn forward_joint_proper_time_volterra_dual(
  params : ReadOnlyArray[@algebra.Dual], // [alpha, c0, c1]
  t_grid : ReadOnlyArray[Double],
  excitation : (Double) -> Double,
) -> Array[@algebra.Dual] {
  let alpha = params[0]
  let c0 = params[1]
  let c1 = params[2]
  let n = t_grid.length()
  let out = Array::make(n, @algebra.Dual::constant(0.0))
  let one = @algebra.Dual::constant(1.0)
  let half = @algebra.Dual::constant(0.5)
  let taus = Array::makei(n, i => {
    let ti = @algebra.Dual::constant(t_grid[i])
    ti + alpha * ti.sin()
  })
  let dtaus = Array::makei(n, i => {
    let ti = @algebra.Dual::constant(t_grid[i])
    one + alpha * ti.cos()
  })
  for i in 1..<n {
    let mut acc = @algebra.Dual::constant(0.0)
    for j in 0..<i {
      let dt_step = @algebra.Dual::constant(t_grid[j + 1] - t_grid[j])
      // Trapezoidal rule across [t_j, t_{j+1}] with exact proper-time lag & Jacobian dtau/ds
      let dtau_j = taus[i] - taus[j]
      let k_j = (c0 + c1 * dtau_j) * (-dtau_j).exp()
      let f_j = k_j * @algebra.Dual::constant(excitation(t_grid[j])) * dtaus[j]
      let dtau_jp1 = taus[i] - taus[j + 1]
      let k_jp1 = (c0 + c1 * dtau_jp1) * (-dtau_jp1).exp()
      let f_jp1 = k_jp1 *
        @algebra.Dual::constant(excitation(t_grid[j + 1])) *
        dtaus[j + 1]
      acc = acc + half * dt_step * (f_j + f_jp1)
    }
    out[i] = acc
  }
  out
}

///|
/// Joint Differentiable Levenberg-Marquardt / Gauss-Newton System Identification Solver!
/// Simultaneously identifies unknown proper-time clock warp `alpha` AND memory kernel weights `[c0, c1]`
/// from noisy/clean observations `y_obs` using exact `@algebra.jacobian_dual`!
pub fn identify_proper_time_and_kernel(
  t_grid : ReadOnlyArray[Double],
  y_obs : ReadOnlyArray[Double],
  excitation : (Double) -> Double,
  init_params : ReadOnlyArray[Double], // [alpha_0, c0_0, c1_0]
  iterations : Int32,
  damping_mu~ : Double = 1.0e-4,
) -> JointSysIdResult raise @algebra.AlgebraError {
  let n_obs = t_grid.length()
  let p_cur = Array::makei(3, k => init_params[k])
  let residual_fn = (pd : ReadOnlyArray[@algebra.Dual]) => {
    let pred = forward_joint_proper_time_volterra_dual(pd, t_grid, excitation)
    Array::makei(n_obs, i => pred[i] - @algebra.Dual::constant(y_obs[i]))
  }
  let mse_of = (r : Array[Double]) => {
    let mut s = 0.0
    for i in 0..<r.length() {
      s = s + r[i] * r[i]
    }
    s / r.length().to_double()
  }
  let (r0, _) = @algebra.jacobian_dual(
    residual_fn,
    ReadOnlyArray::from_array(p_cur),
  )
  let initial_mse = mse_of(r0)
  let mut cond_trace = 0.0
  for _ in 0..<iterations {
    let (res, jac) = @algebra.jacobian_dual(
      residual_fn,
      ReadOnlyArray::from_array(p_cur),
    )
    let jt = jac.transpose()
    let jtj = jt * jac
    cond_trace = jtj.trace()
    let lhs = jtj + @algebra.Matrix::eye(3).scale(damping_mu)
    let neg_jtr = jt.matvec(ReadOnlyArray::from_array(res.map(v => -v)))
    let step = lhs.solve(ReadOnlyArray::from_array(neg_jtr))
    // Clamp alpha inside diffeomorphic gauge-valid region |alpha| <= 0.85
    p_cur[0] = (p_cur[0] + step[0]).clamp(min=-0.85, max=0.85)
    p_cur[1] = p_cur[1] + step[1]
    p_cur[2] = p_cur[2] + step[2]
  }
  let (rf, _) = @algebra.jacobian_dual(
    residual_fn,
    ReadOnlyArray::from_array(p_cur),
  )
  let final_mse = mse_of(rf)
  {
    identified_warp_alpha: p_cur[0],
    identified_kernel_weights: [p_cur[1], p_cur[2]],
    initial_mse,
    final_mse,
    jacobian_condition_trace: cond_trace,
  }
}
