import gleam/float
import gleam/int
import gleam/list
import gleeunit
import qcheck
import qhat/calibration
import qhat/gate
import qhat/quantile
import qhat/score
import qhat/weights

pub fn main() {
  gleeunit.main()
}

pub fn uniform_quantile_order_statistic_test() {
  let gen = {
    use n <- qcheck.bind(qcheck.bounded_int(1, 24))
    use scores <- qcheck.bind(qcheck.fixed_length_list_from(unit_float(), n))
    use alpha <- qcheck.bind(qcheck.bounded_float(0.0, 1.0))
    qcheck.return(#(scores, alpha))
  }
  use #(scores, alpha) <- qcheck.run(prop_config(), gen)
  let pairs = list.zip(scores, with: list.repeat(1.0, list.length(scores)))
  assert quantile.weighted_quantile(pairs, alpha)
    == uniform_oracle(scores, alpha)
}

pub fn weighted_quantile_scale_invariance_test() {
  let gen = {
    use n <- qcheck.bind(qcheck.bounded_int(1, 16))
    use scores <- qcheck.bind(qcheck.fixed_length_list_from(unit_float(), n))
    use ws <- qcheck.bind(qcheck.fixed_length_list_from(
      qcheck.bounded_float(0.0, 4.0),
      n,
    ))
    use alpha <- qcheck.bind(qcheck.bounded_float(0.0, 1.0))
    use scale <- qcheck.bind(scale_factor())
    qcheck.return(#(scores, ws, alpha, scale))
  }
  use #(scores, ws, alpha, scale) <- qcheck.run(prop_config(), gen)
  let scaled = list.map(ws, fn(w) { w *. scale })
  assert quantile.weighted_quantile(list.zip(scores, with: ws), alpha)
    == quantile.weighted_quantile(list.zip(scores, with: scaled), alpha)
  assert weights.mass(scaled) == weights.mass(ws)
  assert weights.n_eff(scaled) == weights.n_eff(ws)
}

pub fn weighted_quantile_translation_invariance_test() {
  let gen = {
    use n <- qcheck.bind(qcheck.bounded_int(1, 16))
    use scores <- qcheck.bind(qcheck.fixed_length_list_from(unit_float(), n))
    use ws <- qcheck.bind(qcheck.fixed_length_list_from(
      qcheck.bounded_float(0.0, 4.0),
      n,
    ))
    use alpha <- qcheck.bind(qcheck.bounded_float(0.0, 1.0))
    use shift <- qcheck.bind(qcheck.bounded_float(-4.0, 4.0))
    qcheck.return(#(scores, ws, alpha, shift))
  }
  use #(scores, ws, alpha, shift) <- qcheck.run(prop_config(), gen)
  let shifted = list.map(scores, fn(s) { s +. shift })
  let base = quantile.weighted_quantile(list.zip(scores, with: ws), alpha)
  let moved = quantile.weighted_quantile(list.zip(shifted, with: ws), alpha)
  case base {
    quantile.Finite(q) -> {
      assert moved == quantile.Finite(q +. shift)
      Nil
    }
    quantile.Unbounded -> {
      assert moved == quantile.Unbounded
      Nil
    }
  }
}

pub fn weighted_quantile_alpha_monotonicity_test() {
  let gen = {
    use n <- qcheck.bind(qcheck.bounded_int(1, 16))
    use scores <- qcheck.bind(qcheck.fixed_length_list_from(unit_float(), n))
    use ws <- qcheck.bind(qcheck.fixed_length_list_from(
      qcheck.bounded_float(0.0, 4.0),
      n,
    ))
    use a <- qcheck.bind(qcheck.bounded_float(0.0, 1.0))
    use b <- qcheck.bind(qcheck.bounded_float(0.0, 1.0))
    qcheck.return(#(scores, ws, a, b))
  }
  use #(scores, ws, a, b) <- qcheck.run(prop_config(), gen)
  let pairs = list.zip(scores, with: ws)
  let at_lo = quantile.weighted_quantile(pairs, float.min(a, b))
  let at_hi = quantile.weighted_quantile(pairs, float.max(a, b))
  assert quantile_leq(at_hi, at_lo)
}

pub fn lac_gate_matches_direct_comparison_test() {
  let gen = {
    use n <- qcheck.bind(qcheck.bounded_int(10, 20))
    use scores <- qcheck.bind(qcheck.fixed_length_list_from(discrete_unit(), n))
    use alpha <- qcheck.bind(qcheck.bounded_float(0.2, 0.9))
    use m <- qcheck.bind(qcheck.bounded_int(0, 6))
    use probs <- qcheck.bind(qcheck.fixed_length_list_from(discrete_unit(), m))
    qcheck.return(#(scores, alpha, probs))
  }
  use #(scores, alpha, probs) <- qcheck.run(prop_config(), gen)
  let assert Ok(cal) =
    calibration.fit_with_config(
      loose_config(alpha, 0),
      scores,
      weights.uniform(list.length(scores)),
    )
  let expected =
    list.reverse(
      list.index_fold(probs, [], fn(acc, p, idx) {
        case p >=. 1.0 -. calibration.threshold(cal) {
          True -> [idx, ..acc]
          False -> acc
        }
      }),
    )
  assert_decision(gate.decide(cal, probs), expected)
}

pub fn aps_gate_matches_direct_comparison_test() {
  let gen = {
    use n <- qcheck.bind(qcheck.bounded_int(10, 20))
    use scores <- qcheck.bind(qcheck.fixed_length_list_from(discrete_unit(), n))
    use alpha <- qcheck.bind(qcheck.bounded_float(0.2, 0.9))
    use m <- qcheck.bind(qcheck.bounded_int(0, 6))
    use probs <- qcheck.bind(qcheck.fixed_length_list_from(discrete_unit(), m))
    qcheck.return(#(scores, alpha, probs))
  }
  use #(scores, alpha, probs) <- qcheck.run(prop_config(), gen)
  let assert Ok(cal) =
    calibration.fit_with_config(
      loose_config(alpha, 0),
      scores,
      weights.uniform(list.length(scores)),
    )
  let expected =
    list.reverse(
      list.index_fold(probs, [], fn(acc, _, idx) {
        case score.aps(probs, idx) <=. calibration.threshold(cal) {
          True -> [idx, ..acc]
          False -> acc
        }
      }),
    )
  assert_decision(gate.decide_aps(cal, probs), expected)
}

pub fn valid_inputs_accepted_test() {
  let gen = {
    use n <- qcheck.bind(qcheck.bounded_int(20, 30))
    use scores <- qcheck.bind(qcheck.fixed_length_list_from(unit_float(), n))
    use alpha <- qcheck.bind(qcheck.bounded_float(0.2, 0.9))
    use m <- qcheck.bind(qcheck.bounded_int(1, 6))
    use probs <- qcheck.bind(qcheck.fixed_length_list_from(unit_float(), m))
    qcheck.return(#(scores, alpha, probs))
  }
  use #(scores, alpha, probs) <- qcheck.run(prop_config(), gen)
  let assert Ok(cal) =
    calibration.fit_with_config(
      loose_config(alpha, list.length(probs)),
      scores,
      weights.uniform(list.length(scores)),
    )
  assert is_refused(gate.decide(cal, probs)) == False
  assert is_refused(gate.decide_aps(cal, probs)) == False
}

pub fn invalid_alpha_refused_test() {
  let gen = {
    use alpha <- qcheck.bind(bad_alpha())
    use n <- qcheck.bind(qcheck.bounded_int(1, 12))
    use scores <- qcheck.bind(qcheck.fixed_length_list_from(unit_float(), n))
    qcheck.return(#(alpha, scores))
  }
  use #(alpha, scores) <- qcheck.run(prop_config(), gen)
  assert calibration.fit_with_config(
      loose_config(alpha, 0),
      scores,
      weights.uniform(list.length(scores)),
    )
    == Error(calibration.BadConfig)
}

pub fn invalid_config_fields_refused_test() {
  let gen = {
    use n_min <- qcheck.bind(qcheck.bounded_int(-5, -1))
    use n_eff_min <- qcheck.bind(
      qcheck.map(qcheck.bounded_float(0.0, 3.0), fn(x) { 0.0 -. x -. 0.5 }),
    )
    use n_labels <- qcheck.bind(qcheck.bounded_int(-3, -1))
    use alpha <- qcheck.bind(qcheck.bounded_float(0.2, 0.9))
    use scores <- qcheck.bind(qcheck.fixed_length_list_from(unit_float(), 9))
    qcheck.return(#(n_min, n_eff_min, n_labels, alpha, scores))
  }
  use #(n_min, n_eff_min, n_labels, alpha, scores) <- qcheck.run(
    prop_config(),
    gen,
  )
  let config =
    calibration.Config(
      alpha: alpha,
      n_min: n_min,
      n_eff_min: n_eff_min,
      n_labels: n_labels,
    )
  assert calibration.fit_with_config(config, scores, weights.uniform(9))
    == Error(calibration.BadConfig)
}

pub fn negative_weights_refused_test() {
  let negative =
    qcheck.map(qcheck.bounded_float(0.0, 2.0), fn(x) { 0.0 -. x -. 0.5 })
  let gen = {
    use n <- qcheck.bind(qcheck.bounded_int(5, 15))
    use scores <- qcheck.bind(qcheck.fixed_length_list_from(unit_float(), n))
    use ws <- qcheck.bind(qcheck.fixed_length_list_from(negative, n))
    use alpha <- qcheck.bind(qcheck.bounded_float(0.2, 0.9))
    qcheck.return(#(scores, ws, alpha))
  }
  use #(scores, ws, alpha) <- qcheck.run(prop_config(), gen)
  assert calibration.fit_with_config(
      loose_config(alpha, 0),
      scores,
      weights.explicit(ws),
    )
    == Error(calibration.BadWeights(weights.NegativeWeight))
}

pub fn weight_length_mismatch_refused_test() {
  let gen = {
    use n <- qcheck.bind(qcheck.bounded_int(5, 15))
    use delta <- qcheck.bind(qcheck.bounded_int(1, 3))
    use scores <- qcheck.bind(qcheck.fixed_length_list_from(unit_float(), n))
    use ws <- qcheck.bind(qcheck.fixed_length_list_from(
      qcheck.bounded_float(0.0, 4.0),
      n + delta,
    ))
    use alpha <- qcheck.bind(qcheck.bounded_float(0.2, 0.9))
    qcheck.return(#(n, delta, scores, ws, alpha))
  }
  use #(n, delta, scores, ws, alpha) <- qcheck.run(prop_config(), gen)
  assert calibration.fit_with_config(
      loose_config(alpha, 0),
      scores,
      weights.explicit(ws),
    )
    == Error(calibration.BadWeights(weights.LengthMismatch(n, n + delta)))
}

pub fn invalid_scores_refused_test() {
  let too_big = qcheck.map(qcheck.bounded_float(0.0, 2.0), fn(x) { 1.5 +. x })
  let gen = {
    use n <- qcheck.bind(qcheck.bounded_int(5, 15))
    use scores <- qcheck.bind(qcheck.fixed_length_list_from(too_big, n))
    use alpha <- qcheck.bind(qcheck.bounded_float(0.2, 0.9))
    qcheck.return(#(scores, alpha))
  }
  use #(scores, alpha) <- qcheck.run(prop_config(), gen)
  assert calibration.fit_with_config(
      loose_config(alpha, 0),
      scores,
      weights.uniform(list.length(scores)),
    )
    == Error(calibration.BadScores)
}

pub fn invalid_probs_refused_test() {
  let gen = {
    use n <- qcheck.bind(qcheck.bounded_int(10, 20))
    use scores <- qcheck.bind(qcheck.fixed_length_list_from(discrete_unit(), n))
    use alpha <- qcheck.bind(qcheck.bounded_float(0.2, 0.9))
    use m <- qcheck.bind(qcheck.bounded_int(1, 6))
    use probs <- qcheck.bind(qcheck.fixed_length_list_from(discrete_unit(), m))
    use idx <- qcheck.bind(qcheck.bounded_int(0, m - 1))
    use frac <- qcheck.bind(qcheck.bounded_float(0.0, 1.0))
    qcheck.return(#(scores, alpha, probs, idx, frac))
  }
  use #(scores, alpha, probs, idx, frac) <- qcheck.run(prop_config(), gen)
  let assert Ok(cal) =
    calibration.fit_with_config(
      loose_config(alpha, 0),
      scores,
      weights.uniform(list.length(scores)),
    )
  let bad =
    list.index_map(probs, fn(p, i) {
      case i == idx {
        True -> 1.5 +. frac
        False -> p
      }
    })
  assert gate.decide(cal, bad) == gate.Refused(calibration.BadProbs)
  assert gate.decide_aps(cal, bad) == gate.Refused(calibration.BadProbs)
}

pub fn label_count_mismatch_refused_test() {
  let gen = {
    use labels <- qcheck.bind(qcheck.bounded_int(1, 6))
    use extra <- qcheck.bind(qcheck.bounded_int(1, 3))
    use n <- qcheck.bind(qcheck.bounded_int(10, 20))
    use scores <- qcheck.bind(qcheck.fixed_length_list_from(discrete_unit(), n))
    use alpha <- qcheck.bind(qcheck.bounded_float(0.2, 0.9))
    use probs <- qcheck.bind(qcheck.fixed_length_list_from(
      discrete_unit(),
      labels + extra,
    ))
    qcheck.return(#(labels, extra, scores, alpha, probs))
  }
  use #(labels, extra, scores, alpha, probs) <- qcheck.run(prop_config(), gen)
  let assert Ok(cal) =
    calibration.fit_with_config(
      loose_config(alpha, labels),
      scores,
      weights.uniform(list.length(scores)),
    )
  let refusal = calibration.LabelCountMismatch(labels, labels + extra)
  assert gate.decide(cal, probs) == gate.Refused(refusal)
  assert gate.decide_aps(cal, probs) == gate.Refused(refusal)
}

pub fn zero_weights_refused_test() {
  let gen = {
    use n <- qcheck.bind(qcheck.bounded_int(5, 15))
    use scores <- qcheck.bind(qcheck.fixed_length_list_from(unit_float(), n))
    use alpha <- qcheck.bind(qcheck.bounded_float(0.2, 0.9))
    qcheck.return(#(n, scores, alpha))
  }
  use #(n, scores, alpha) <- qcheck.run(prop_config(), gen)
  assert calibration.fit_with_config(
      loose_config(alpha, 0),
      scores,
      weights.explicit(list.repeat(0.0, n)),
    )
    == Error(calibration.InsufficientMass)
}

pub fn huge_weights_match_uniform_test() {
  let gen = {
    use n <- qcheck.bind(qcheck.bounded_int(20, 30))
    use scores <- qcheck.bind(qcheck.fixed_length_list_from(unit_float(), n))
    use alpha <- qcheck.bind(qcheck.bounded_float(0.2, 0.9))
    qcheck.return(#(n, scores, alpha))
  }
  use #(n, scores, alpha) <- qcheck.run(prop_config(), gen)
  let config = loose_config(alpha, 0)
  let assert Ok(cal) =
    calibration.fit_with_config(
      config,
      scores,
      weights.explicit(list.repeat(1.0e308, n)),
    )
  let assert Ok(uniform_cal) =
    calibration.fit_with_config(config, scores, weights.uniform(n))
  assert calibration.threshold(cal) == calibration.threshold(uniform_cal)
  assert calibration.mass(cal) == calibration.mass(uniform_cal)
  assert calibration.n_eff(cal) == calibration.n_eff(uniform_cal)
}

pub fn tiny_alpha_boundaries_test() {
  assert calibration.default_n_eff_min(1.0e-150) >. 1.0e299
  assert calibration.default_n_eff_min(1.0e-150) <. 1.0e301
  let scores = list.repeat(0.5, 200)
  assert calibration.fit(scores, weights.uniform(200), 1.0e-150)
    == Error(calibration.InsufficientMass)
  assert calibration.fit(scores, weights.uniform(200), 1.0e-300)
    == Error(calibration.InsufficientMass)
  let pairs = list.zip(nine_scores(), with: list.repeat(1.0, 9))
  assert quantile.weighted_quantile(pairs, 1.0e-150) == quantile.Unbounded
  assert quantile.weighted_quantile(pairs, 1.0e-300) == quantile.Unbounded
}

pub fn mass_boundary_test() {
  let pairs = list.zip([0.1, 0.2, 0.3, 0.4], with: list.repeat(1.0, 4))
  assert quantile.weighted_quantile(pairs, 0.2) == quantile.Finite(0.4)
  assert quantile.weighted_quantile(pairs, 0.19) == quantile.Unbounded
  let assert Ok(cal) =
    calibration.fit_with_config(
      loose_config(0.1, 3),
      nine_scores(),
      weights.uniform(9),
    )
  assert gate.decide(cal, [0.9, 0.05, 0.05]) == gate.Accept(0)
  assert calibration.fit_with_config(
      loose_config(0.09, 3),
      nine_scores(),
      weights.uniform(9),
    )
    == Error(calibration.InsufficientMass)
}

pub fn n_eff_floor_boundary_test() {
  let config =
    calibration.Config(alpha: 0.1, n_min: 0, n_eff_min: 81.0, n_labels: 0)
  let assert Ok(cal) =
    calibration.fit_with_config(
      config,
      list.repeat(0.5, 81),
      weights.uniform(81),
    )
  assert calibration.n_eff(cal) == 81.0
  assert calibration.threshold(cal) == 0.5
  assert calibration.fit_with_config(
      config,
      list.repeat(0.5, 80),
      weights.uniform(80),
    )
    == Error(calibration.LowNEff)
}

pub fn zero_and_empty_boundary_test() {
  assert weights.validate(weights.explicit([0.0, 1.0]), 2) == Ok([0.0, 1.0])
  assert weights.validate(weights.explicit([]), 0) == Ok([])
  assert calibration.fit_with_config(
      loose_config(0.1, 0),
      nine_scores(),
      weights.explicit(list.repeat(0.0, 9)),
    )
    == Error(calibration.InsufficientMass)
  assert calibration.fit_with_config(
      loose_config(0.1, 0),
      [],
      weights.explicit([]),
    )
    == Error(calibration.InsufficientMass)
  let pairs = [#(0.1, 0.0), #(0.9, 1.0), #(0.5, 0.0)]
  assert quantile.weighted_quantile(pairs, 0.5) == quantile.Finite(0.9)
}

pub fn huge_weight_boundary_test() {
  let assert Ok(cal) =
    calibration.fit_with_config(
      loose_config(0.5, 0),
      [0.2, 0.8],
      weights.explicit([1.0e308, 1.0e308]),
    )
  assert calibration.threshold(cal) == 0.8
  assert calibration.n_eff(cal) == 2.0
  assert calibration.mass(cal) == 2.0 /. 3.0
}

pub fn gate_tie_boundaries_test() {
  let assert Ok(cal) =
    calibration.fit_with_config(
      loose_config(0.1, 3),
      list.repeat(0.5, 9),
      weights.uniform(9),
    )
  assert calibration.threshold(cal) == 0.5
  assert gate.decide(cal, [0.5, 0.49, 0.5]) == gate.Abstain([0, 2])
  assert gate.decide(cal, [0.5, 0.4, 0.4]) == gate.Accept(0)
  assert gate.decide(cal, [1.0, 1.0, 1.0]) == gate.Abstain([0, 1, 2])
  assert gate.decide_aps(cal, [0.25, 0.5, 0.25]) == gate.Accept(1)
  assert gate.decide_aps(cal, [0.25, 0.25, 0.25]) == gate.Abstain([])
  let assert Ok(full) =
    calibration.fit_with_config(
      loose_config(0.1, 3),
      list.repeat(1.0, 9),
      weights.uniform(9),
    )
  assert calibration.threshold(full) == 1.0
  assert gate.decide_aps(full, [0.5, 0.5, 0.0]) == gate.Abstain([0, 1, 2])
  let assert Ok(no_labels) =
    calibration.fit_with_config(
      loose_config(0.1, 0),
      list.repeat(0.5, 9),
      weights.uniform(9),
    )
  assert gate.decide(no_labels, []) == gate.Abstain([])
  assert gate.decide_aps(no_labels, []) == gate.Abstain([])
  assert gate.decide(cal, [])
    == gate.Refused(calibration.LabelCountMismatch(3, 0))
}

pub fn invalid_probability_vectors_test() {
  let assert Ok(cal) =
    calibration.fit_with_config(
      loose_config(0.1, 3),
      nine_scores(),
      weights.uniform(9),
    )
  assert gate.decide(cal, [-0.25, 0.5, 0.5])
    == gate.Refused(calibration.BadProbs)
  assert gate.decide_aps(cal, [0.5, 1.5, 0.0])
    == gate.Refused(calibration.BadProbs)
  case float.parse("1.0e999") {
    Ok(inf) -> {
      assert gate.decide(cal, [inf, 0.0, 0.0])
        == gate.Refused(calibration.BadProbs)
    }
    Error(_) -> {
      assert float.parse("1.0e999") == Error(Nil)
    }
  }
}

fn prop_config() -> qcheck.Config {
  qcheck.config(test_count: 100, max_retries: 1, seed: qcheck.seed(20_261_207))
}

fn unit_float() -> qcheck.Generator(Float) {
  qcheck.bounded_float(0.0, 1.0)
}

fn discrete_unit() -> qcheck.Generator(Float) {
  qcheck.from_generators(qcheck.constant(0.0), [
    qcheck.constant(0.25),
    qcheck.constant(0.5),
    qcheck.constant(0.75),
    qcheck.constant(1.0),
  ])
}

fn scale_factor() -> qcheck.Generator(Float) {
  qcheck.from_generators(qcheck.constant(2.0), [
    qcheck.constant(4.0),
    qcheck.constant(0.5),
    qcheck.constant(16.0),
    qcheck.constant(0.25),
  ])
}

fn bad_alpha() -> qcheck.Generator(Float) {
  qcheck.from_generators(qcheck.constant(0.0), [
    qcheck.constant(1.0),
    qcheck.constant(-1.0),
    qcheck.constant(1.5),
    qcheck.map(qcheck.bounded_float(0.0, 2.0), fn(x) { 1.0 +. x }),
    qcheck.map(qcheck.bounded_float(0.0, 2.0), fn(x) { 0.0 -. x }),
  ])
}

fn uniform_oracle(scores: List(Float), alpha: Float) -> quantile.Quantile {
  let sorted = list.sort(scores, fn(a, b) { float.compare(a, b) })
  pick_uniform(sorted, 1, int.to_float(list.length(sorted) + 1), 1.0 -. alpha)
}

fn pick_uniform(
  sorted: List(Float),
  k: Int,
  denom: Float,
  level: Float,
) -> quantile.Quantile {
  case sorted {
    [] -> quantile.Unbounded
    [s, ..rest] ->
      case int.to_float(k) /. denom >=. level {
        True -> quantile.Finite(s)
        False -> pick_uniform(rest, k + 1, denom, level)
      }
  }
}

fn quantile_leq(a: quantile.Quantile, b: quantile.Quantile) -> Bool {
  case a, b {
    quantile.Finite(x), quantile.Finite(y) -> x <. y || x == y
    quantile.Finite(_), quantile.Unbounded -> True
    quantile.Unbounded, quantile.Unbounded -> True
    quantile.Unbounded, quantile.Finite(_) -> False
  }
}

fn assert_decision(decision: gate.Decision, expected: List(Int)) -> Nil {
  case expected {
    [only] -> {
      assert decision == gate.Accept(only)
      Nil
    }
    _ -> {
      assert decision == gate.Abstain(expected)
      Nil
    }
  }
}

fn is_refused(decision: gate.Decision) -> Bool {
  case decision {
    gate.Refused(_) -> True
    _ -> False
  }
}

fn loose_config(alpha: Float, n_labels: Int) -> calibration.Config {
  calibration.Config(alpha: alpha, n_min: 0, n_eff_min: 0.0, n_labels: n_labels)
}

fn nine_scores() -> List(Float) {
  [0.1, 0.2, 0.3, 0.4, 0.5, 0.6, 0.7, 0.8, 0.9]
}
