///|
test "whitebox_edsl_combine_and_tensor_mode_operator" {
  let c1 = evaluate_edsl(
    WeightedEnergy(omega0=1.5, damping=0.6, rate=0.3, t=0.5),
  )
  let c2 = evaluate_edsl(ProperTimeSpectral(lambda=1.1, tau=0.4))
  let combined = ChronoSymantics::combine(c1, c2)
  assert_eq(combined.length(), 2)
  assert_true(combined[0].verified && combined[1].verified)

  // Verify TensorRing::apply_mode_operator linearity on mode 0
  let m0 = @algebra.Matrix::from_rows([[1.0, 0.5], [-0.2, 0.8]])
  let m1 = @algebra.Matrix::from_rows([[0.4, -0.3], [0.7, 0.9]])
  let core = @tensors.TensorCore::{
    r_left: 2,
    mode_dim: 2,
    r_right: 2,
    slices: [m0, m1],
  }
  let tr = @tensors.TensorRing::{ cores: [core, core], }
  let scale2 = @algebra.Matrix::eye(2).scale(2.0)
  let tr2 = tr.apply_mode_operator(0, scale2)
  assert_true((tr2.eval([0, 1]) - 2.0 * tr.eval([0, 1])).abs() < 1.0e-14)
}
