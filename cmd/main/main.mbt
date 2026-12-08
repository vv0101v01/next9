///|
fn main {
  let all_certs = Array()
  for expr in @edsl.canonical_suite {
    let res : Result[Array[@edsl.TheoremCertificate], Error] = Ok(
      @edsl.evaluate_edsl(expr),
    ) catch {
      @edsl.AlgebraError::_ as err => Err(err)
    }
    match res {
      Ok(certs) =>
        for c in certs {
          all_certs.push(c)
        }
      Err(_) => println("Error during theorem evaluation")
    }
  }
  println(
    @edsl.render_verification_report(ReadOnlyArray::from_array(all_certs)),
  )
}
