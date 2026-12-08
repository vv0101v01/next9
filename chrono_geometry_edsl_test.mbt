///|
test "global_axioms_and_formal_primitives" {
  // Verify Why3/Z3-proved axiom functions at runtime
  assert_eq(@chrono_geometry_edsl.causal_heaviside(0), 1)
  assert_eq(@chrono_geometry_edsl.causal_heaviside(5), 1)
  assert_eq(@chrono_geometry_edsl.causal_heaviside(-3), 0)
  assert_eq(@chrono_geometry_edsl.project_causal_cone(-12), 0)
  assert_eq(@chrono_geometry_edsl.project_causal_cone(9), 9)
  assert_eq(@chrono_geometry_edsl.exterior_wedge_sign(2, 2), 0)
  assert_eq(
    @chrono_geometry_edsl.exterior_wedge_sign(1, 3),
    -@chrono_geometry_edsl.exterior_wedge_sign(3, 1),
  )
  assert_eq(@chrono_geometry_edsl.checkpoint_tree_capacity(4, 2), 15)
  assert_eq(@chrono_geometry_edsl.multitime_jet_dimension(2, 2), 3)
  assert_eq(@chrono_geometry_edsl.ito_stratonovich_roundtrip_int(14, 3, 5), 14)
  assert_eq(@chrono_geometry_edsl.hinf_dissipation_margin_int(3, 2, 5), 11)
  assert_eq(
    @chrono_geometry_edsl.verified_weighted_energy_int([2, 4, 1], [-3, 2, -5]),
    2 * 9 + 4 * 4 + 1 * 25,
  )
}

///|
test "bytes_regex_lexmatch_frame_parser" {
  assert_eq(
    @chrono_geometry_edsl.parse_chrono_frame_id(b"CHRONO:386"),
    Some(386),
  )
  assert_eq(
    @chrono_geometry_edsl.parse_chrono_frame_id(b"CHRONO:400"),
    Some(400),
  )
  assert_eq(@chrono_geometry_edsl.parse_chrono_frame_id(b"INVALID:10"), None)
}

///|
test "scalar_field_polymorphism_and_quaternion_euler_theorem" {
  let c1 = @chrono_geometry_edsl.Complex::Complex(1.5, -2.0)
  let c2 = @chrono_geometry_edsl.Complex::Complex(-0.5, 1.25)
  let prod_c = c1 * c2
  assert_true((prod_c.norm_sq() - c1.norm_sq() * c2.norm_sq()).abs() < 1.0e-14)
  let c_div = prod_c / c2
  assert_true((c_div.re - c1.re).abs() + (c_div.im - c1.im).abs() < 1.0e-14)

  let q1 = @chrono_geometry_edsl.Quaternion::Quaternion(0.7, -1.2, 0.5, 0.9)
  let q2 = @chrono_geometry_edsl.Quaternion::Quaternion(-0.4, 0.8, 1.1, -0.3)
  let qp = q1 * q2
  assert_true((qp.norm_sq() - q1.norm_sq() * q2.norm_sq()).abs() < 1.0e-13)
  let q_unit = @chrono_geometry_edsl.Quaternion::Quaternion(0.0, 0.3, -0.4, 0.5).exp()
  assert_true((q_unit.norm() - 1.0).abs() < 1.0e-14)
  let q_id = q1 * q1.inv()
  assert_true(
    (q_id.w - 1.0).abs() + q_id.x.abs() + q_id.y.abs() + q_id.z.abs() < 1.0e-14,
  )

  // Test polymorphic ScalarField Hilbert inner product & AXPY across all 4 scalar rings!
  let d_ip = @chrono_geometry_edsl.hilbert_inner_product([1.0, 2.0], [3.0, 4.0])
  assert_true((d_ip - 11.0).abs() < 1.0e-15)
  let _ = @chrono_geometry_edsl.hilbert_axpy(2.0, [1.0, 2.0], [0.5, -1.0])
  let _ = @chrono_geometry_edsl.hilbert_norm_sq([1.0, 2.0])

  let du1 = @chrono_geometry_edsl.Dual::variable(2.0)
  let du2 = @chrono_geometry_edsl.Dual::constant(3.0)
  let du_ip = @chrono_geometry_edsl.hilbert_inner_product([du1], [du2])
  assert_true((du_ip.val - 6.0).abs() + (du_ip.tangent - 3.0).abs() < 1.0e-15)
  let _ = @chrono_geometry_edsl.hilbert_axpy(1.5, [du1.ln()], [du2])
  let _ = @chrono_geometry_edsl.hilbert_norm_sq([du1])

  let c_polar = @chrono_geometry_edsl.Complex::polar(2.0, 0.5)
  let c_exp = (-c1).exp()
  assert_true((c_polar.abs() - 2.0).abs() < 1.0e-14 && c_exp.abs() > 0.0)
  let _ = @chrono_geometry_edsl.hilbert_inner_product([c1], [c2])
  let _ = @chrono_geometry_edsl.hilbert_axpy(0.5, [c1], [c2])
  let _ = @chrono_geometry_edsl.hilbert_norm_sq([c1])

  let _ = @chrono_geometry_edsl.hilbert_inner_product([q1], [q2])
  let _ = @chrono_geometry_edsl.hilbert_axpy(0.5, [q1 + q2], [q1 - q2])
  let _ = @chrono_geometry_edsl.hilbert_norm_sq([q1])
}

///|
test "all_19_canonical_theorems_and_tagless_final_edsl" {
  // Compose the entire 19-structure suite into a single higher-order eDSL AST tree
  let suite = @chrono_geometry_edsl.canonical_suite
  let mut composed = suite[0]
  for i in 1..<suite.length() {
    composed = Compose(composed, suite[i])
  }
  // Evaluate through Tagless-Final ChronoSymantics trait!
  let certs : Array[@chrono_geometry_edsl.TheoremCertificate] = @chrono_geometry_edsl.ChronoSymantics::eval_node(
    composed,
  )
  assert_eq(certs.length(), 19)
  for cert in certs {
    assert_true(cert.verified)
  }
  let report = @chrono_geometry_edsl.render_verification_report(
    ReadOnlyArray::from_array(certs),
  )
  assert_true(report.contains("19 / 19"))
}

///|
test "suberror_narrowing_on_singular_and_non_psd_matrix" {
  let sing = @chrono_geometry_edsl.Matrix::from_rows([[1.0, 2.0], [2.0, 4.0]])
  let caught_singular = try {
    let _ = sing.solve([1.0, 2.0])
    false
  } catch {
    @chrono_geometry_edsl.AlgebraError::SingularMatrix(..) => true
    @chrono_geometry_edsl.AlgebraError::DimensionMismatch(..) => false
    @chrono_geometry_edsl.AlgebraError::NotPositiveDefinite(..) => false
    @chrono_geometry_edsl.AlgebraError::.. => false
  }
  assert_true(caught_singular)

  let non_psd = @chrono_geometry_edsl.Matrix::from_rows([
    [1.0, 2.0],
    [2.0, -1.0],
  ])
  let caught_non_psd = try {
    let _ = non_psd.cholesky()
    false
  } catch {
    @chrono_geometry_edsl.AlgebraError::NotPositiveDefinite(..) => true
    @chrono_geometry_edsl.AlgebraError::DimensionMismatch(..) => false
    @chrono_geometry_edsl.AlgebraError::SingularMatrix(..) => false
    @chrono_geometry_edsl.AlgebraError::.. => false
  }
  assert_true(caught_non_psd)
}
