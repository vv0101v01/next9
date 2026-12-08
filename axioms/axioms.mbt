///|
/// Pure orientation sign for basis 1-form wedge dx^i ^ dx^j (Item 59).
/// Shared across both runtime execution and Why3/Z3 formal logic via `#proof_pure`.
#proof_pure
pub fn exterior_wedge_sign(i : Int32, j : Int32) -> Int32 {
  if i == j {
    0
  } else if i < j {
    1
  } else {
    -1
  }
}

///|
/// Verified causal Heaviside indicator theta(tau): 1 if tau >= 0, else 0 (Items 17, 392).
pub fn causal_heaviside(
  tau : Int32,
) -> Int32 where {
  proof_ensure: res => heaviside_post(tau, res),
} {
  if 0 <= tau {
    1
  } else {
    0
  }
}

///|
/// Verified causal projection clamp: projects any signed lag onto the causal cone tau >= 0 (Item 392).
pub fn project_causal_cone(
  tau : Int32,
) -> Int32 where {
  proof_ensure: res => causal_cone_post(tau, res),
} {
  if tau < 0 {
    0
  } else {
    tau
  }
}

///|
/// Verified Griewank Binomial Tree Recompute-Step Horizon Capacity (Item 389).
/// Computes exact maximal trajectory steps Cover(c, r) = C(c + r, c) representable
/// with `c` memory checkpoints and `r` forward recomputation sweeps, proving >= 1
/// for any valid budget (c >= 0, r >= 0).
pub fn checkpoint_tree_capacity(
  checkpoints : Int32,
  recompute_budget : Int32,
) -> Int32 where {
  proof_decrease: pair_measure(checkpoints, recompute_budget),
  proof_require: valid_checkpoint_budget(checkpoints, recompute_budget),
  proof_ensure: res => non_negative(res - 1),
} {
  if checkpoints == 0 || recompute_budget == 0 {
    1
  } else {
    let left = checkpoint_tree_capacity(checkpoints - 1, recompute_budget)
    let right = checkpoint_tree_capacity(checkpoints, recompute_budget - 1)
    proof_assert 1 <= left
    proof_assert 1 <= right
    left + right
  }
}

///|
/// Verified Discrete Weighted Energy Accumulator (Items 10, 77).
/// Proves discrete coercivity / non-negativity: sum_{k=0}^{n-1} w_k * v_k^2 >= 0
/// whenever weights w_k >= 0, using loop invariants and `proof_reasoning`.
pub fn verified_weighted_energy_int(
  weights : FixedArray[Int32],
  velocities : FixedArray[Int32],
) -> Int32 where {
  proof_require: weighted_energy_req(weights, velocities),
  proof_ensure: res => non_negative(res),
} {
  let n = weights.length()
  for k = 0, acc = 0; k < n; {
    let w = weights[k]
    let v = velocities[k]
    let sq = v * v
    proof_assert 0 <= w
    proof_assert 0 <= sq
    let term = w * sq
    proof_assert 0 <= term
    continue k + 1, acc + term
  } nobreak {
    acc
  } where {
    proof_invariant: 0 <= k,
    proof_invariant: k <= n,
    proof_invariant: 0 <= acc,
    proof_yield: out => non_negative(out),
    proof_reasoning: (
      #| Each time-step contributes w_k * (v_k)^2.
      #| By Axiom A3, squares (v_k)^2 >= 0, and hypothesis ensures weight w_k >= 0.
      #| Product of two non-negative integers is non-negative, preserving 0 <= acc.
    ),
  }
}

///|
/// Verified Multi-Time Partial-Derivative Symmetric Multi-Index Dimension (Item 58).
/// Counts exact symmetric jet components for `m` time scales up to total order `order`,
/// proving strictly positive rank >= 1.
pub fn multitime_jet_dimension(
  num_times : Int32,
  order : Int32,
) -> Int32 where {
  proof_decrease: pair_measure(num_times, order),
  proof_require: valid_jet_args(num_times, order),
  proof_ensure: res => non_negative(res - 1),
} {
  if order == 0 || num_times == 1 {
    1
  } else {
    let keep = multitime_jet_dimension(num_times - 1, order)
    let step = multitime_jet_dimension(num_times, order - 1)
    proof_assert 1 <= keep
    proof_assert 1 <= step
    keep + step
  }
}

///|
/// Verified Itô-to-Stratonovich Drift Correction Coefficient (Items 115, 357).
/// In discrete doubled arithmetic, Itô drift `2 * b` shifts to Stratonovich drift
/// `2 * b - sigma * dsigma_dx`, and the inverse Stratonovich-to-Itô operator restores
/// exact involutive identity `(S_inv o S)(2 * b) == 2 * b`.
pub fn ito_stratonovich_roundtrip_int(
  twice_drift : Int32,
  sigma : Int32,
  dsigma_dx : Int32,
) -> Int32 where {
  proof_ensure: res => res == twice_drift,
} {
  let stratonovich_twice = twice_drift - sigma * dsigma_dx
  let recovered_ito_twice = stratonovich_twice + sigma * dsigma_dx
  proof_assert recovered_ito_twice == twice_drift
  recovered_ito_twice
}

///|
/// Verified H_infinity Bounded-Real Dissipation Margin Certificate (Item 130).
/// Given disturbance level gamma > 0 and supply rate `gamma^2 * w^2 - z^2`,
/// proves non-negativity whenever `|z| <= gamma * |w|` via squared dominance.
pub fn hinf_dissipation_margin_int(
  gamma : Int32,
  w : Int32,
  z : Int32,
) -> Int32 where {
  proof_require: hinf_passivity_req(gamma, w, z),
  proof_ensure: res => non_negative(res),
} {
  let supply = gamma * gamma * (w * w) - z * z
  proof_assert 0 <= supply
  supply
}
