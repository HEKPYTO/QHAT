import gleam/float
import gleam/int
import gleam/list
import gleeunit
import qcheck
import qhat
import qhat/calibration
import qhat/gate

pub fn main() {
  gleeunit.main()
}

pub fn fit_rejects_bad_scores_test() {
  let gen = {
    use n <- qcheck.bind(qcheck.bounded_int(5, 15))
    use scores <- qcheck.bind(qcheck.fixed_length_list_from(unit_float(), n))
    use idx <- qcheck.bind(qcheck.bounded_int(0, n - 1))
    use kind <- qcheck.bind(qcheck.bounded_int(0, 4))
    use frac <- qcheck.bind(qcheck.bounded_float(0.0, 1.0))
    use alpha <- qcheck.bind(qcheck.bounded_float(0.2, 0.9))
    qcheck.return(#(scores, idx, kind, frac, alpha))
  }
  use #(scores, idx, kind, frac, alpha) <- qcheck.run(fuzz_config(), gen)
  case bad_value(kind, frac) {
    Ok(value) -> {
      let bad = replace_at(scores, idx, value)
      assert qhat.fit(bad, qhat.uniform(list.length(bad)), alpha)
        == Error(calibration.BadScores)
      Nil
    }
    Error(_) -> assert_special_unavailable()
  }
}

pub fn fit_rejects_bad_alpha_test() {
  let gen = {
    use n <- qcheck.bind(qcheck.bounded_int(5, 15))
    use scores <- qcheck.bind(qcheck.fixed_length_list_from(unit_float(), n))
    use kind <- qcheck.bind(qcheck.bounded_int(0, 6))
    use frac <- qcheck.bind(qcheck.bounded_float(0.0, 1.0))
    qcheck.return(#(scores, kind, frac))
  }
  use #(scores, kind, frac) <- qcheck.run(fuzz_config(), gen)
  case bad_alpha_value(kind, frac) {
    Ok(bad_alpha) -> {
      assert qhat.fit(scores, qhat.uniform(list.length(scores)), bad_alpha)
        == Error(calibration.BadConfig)
      Nil
    }
    Error(_) -> assert_special_unavailable()
  }
}

pub fn decide_refuses_bad_probs_test() {
  let assert Ok(cal) = fitted_calibration(0.37)
  let gen = {
    use m <- qcheck.bind(qcheck.bounded_int(1, 6))
    use probs <- qcheck.bind(qcheck.fixed_length_list_from(sixteenth(), m))
    use idx <- qcheck.bind(qcheck.bounded_int(0, m - 1))
    use kind <- qcheck.bind(qcheck.bounded_int(0, 4))
    use frac <- qcheck.bind(qcheck.bounded_float(0.0, 1.0))
    qcheck.return(#(probs, idx, kind, frac))
  }
  use #(probs, idx, kind, frac) <- qcheck.run(fuzz_config(), gen)
  case bad_value(kind, frac) {
    Ok(value) -> {
      let bad = replace_at(probs, idx, value)
      assert qhat.decide(cal, bad) == gate.Refused(calibration.BadProbs)
      assert qhat.decide_aps(cal, bad) == gate.Refused(calibration.BadProbs)
      Nil
    }
    Error(_) -> assert_special_unavailable()
  }
}

pub fn decide_aps_agrees_with_direct_aps_test() {
  let assert Ok(cal) = fitted_calibration(0.37)
  assert qhat.threshold(cal) == 0.37
  let gen = {
    use m <- qcheck.bind(qcheck.bounded_int(1, 6))
    use probs <- qcheck.bind(qcheck.fixed_length_list_from(sixteenth(), m))
    qcheck.return(probs)
  }
  use probs <- qcheck.run(fuzz_config(), gen)
  assert qhat.decide_aps(cal, probs) == aps_oracle(probs, qhat.threshold(cal))
}

pub fn decide_aps_agrees_on_tie_heavy_probs_test() {
  let assert Ok(cal) = fitted_calibration(0.62)
  assert qhat.threshold(cal) == 0.62
  let gen = {
    use m <- qcheck.bind(qcheck.bounded_int(1, 8))
    use probs <- qcheck.bind(qcheck.fixed_length_list_from(tie_value(), m))
    qcheck.return(probs)
  }
  use probs <- qcheck.run(fuzz_config(), gen)
  assert qhat.decide_aps(cal, probs) == aps_oracle(probs, qhat.threshold(cal))
}

pub fn valid_inputs_return_decision_test() {
  let gen = {
    use n <- qcheck.bind(qcheck.bounded_int(200, 220))
    use scores <- qcheck.bind(qcheck.fixed_length_list_from(unit_float(), n))
    use alpha <- qcheck.bind(qcheck.bounded_float(0.2, 0.9))
    use m <- qcheck.bind(qcheck.bounded_int(1, 6))
    use probs <- qcheck.bind(qcheck.fixed_length_list_from(unit_float(), m))
    qcheck.return(#(scores, alpha, probs))
  }
  use #(scores, alpha, probs) <- qcheck.run(fuzz_config(), gen)
  let assert Ok(cal) =
    qhat.fit(scores, qhat.uniform(list.length(scores)), alpha)
  assert_valid_decision(qhat.decide(cal, probs), list.length(probs))
  assert_valid_decision(qhat.decide_aps(cal, probs), list.length(probs))
}

fn fuzz_config() -> qcheck.Config {
  qcheck.config(test_count: 600, max_retries: 1, seed: qcheck.seed(20_261_207))
}

fn fitted_calibration(value: Float) -> Result(qhat.Calibration, qhat.Refusal) {
  qhat.fit(list.repeat(value, 210), qhat.uniform(210), 0.1)
}

fn unit_float() -> qcheck.Generator(Float) {
  qcheck.bounded_float(0.0, 1.0)
}

fn sixteenth() -> qcheck.Generator(Float) {
  qcheck.map(qcheck.bounded_int(0, 16), fn(k) { int.to_float(k) /. 16.0 })
}

fn tie_value() -> qcheck.Generator(Float) {
  qcheck.from_generators(qcheck.constant(0.25), [
    qcheck.constant(0.0),
    qcheck.constant(0.5),
    qcheck.constant(0.75),
    qcheck.constant(1.0),
  ])
}

fn bad_value(kind: Int, frac: Float) -> Result(Float, Nil) {
  case kind {
    0 -> nan_value()
    1 -> pos_inf_value()
    2 -> neg_inf_value()
    3 -> Ok(0.0 -. frac -. 0.5)
    _ -> Ok(1.5 +. frac)
  }
}

fn bad_alpha_value(kind: Int, frac: Float) -> Result(Float, Nil) {
  case kind {
    0 -> nan_value()
    1 -> pos_inf_value()
    2 -> neg_inf_value()
    3 -> Ok(0.0)
    4 -> Ok(1.0)
    5 -> Ok(0.0 -. frac -. 0.5)
    _ -> Ok(1.5 +. frac)
  }
}

fn nan_value() -> Result(Float, Nil) {
  case pos_inf_value() {
    Ok(inf) -> Ok(inf -. inf)
    Error(_) -> Error(Nil)
  }
}

fn pos_inf_value() -> Result(Float, Nil) {
  float.parse("1.0e999")
}

fn neg_inf_value() -> Result(Float, Nil) {
  case pos_inf_value() {
    Ok(inf) -> Ok(0.0 -. inf)
    Error(_) -> Error(Nil)
  }
}

fn assert_special_unavailable() -> Nil {
  assert float.parse("1.0e999") == Error(Nil)
  Nil
}

fn replace_at(values: List(Float), idx: Int, value: Float) -> List(Float) {
  list.index_map(values, fn(old, i) {
    case i == idx {
      True -> value
      False -> old
    }
  })
}

fn aps_oracle(probs: List(Float), threshold: Float) -> qhat.Decision {
  let selected =
    list.reverse(
      list.index_fold(probs, [], fn(acc, _, idx) {
        case qhat.aps(probs, idx) <=. threshold {
          True -> [idx, ..acc]
          False -> acc
        }
      }),
    )
  case selected {
    [only] -> gate.Accept(only)
    _ -> gate.Abstain(selected)
  }
}

fn assert_valid_decision(decision: qhat.Decision, count: Int) -> Nil {
  case decision {
    gate.Accept(idx) -> {
      assert idx >= 0 && idx < count
      Nil
    }
    gate.Abstain(_) -> Nil
    gate.Refused(_) -> panic as "valid inputs must not be refused"
  }
}
