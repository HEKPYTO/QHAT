import gleam/float
import gleam/int
import gleam/list
import gleeunit
import qhat/calibration
import qhat/gate
import qhat/quantile
import qhat/score
import qhat/weights

pub fn main() {
  gleeunit.main()
}

pub fn lac_exact_test() {
  assert score.lac([0.75, 0.25], 0) == 0.25
  assert score.lac([0.75, 0.25], 1) == 0.75
  assert score.lac([0.75, 0.25], 5) == 1.0
}

pub fn aps_no_ties_test() {
  let probs = [0.5, 0.25, 0.125, 0.125]
  assert score.aps(probs, 0) == 0.5
  assert score.aps(probs, 1) == 0.75
  assert score.aps(probs, 2) == 1.0
  assert score.aps(probs, 3) == 1.0
}

pub fn aps_all_ties_included_test() {
  // label 0: mass above 0.25 is 0.5, tied mass is 0.25 + 0.25, total 1.0
  let probs = [0.25, 0.5, 0.25]
  assert score.aps(probs, 0) == 1.0
  assert score.aps(probs, 1) == 0.5
  assert score.aps(probs, 2) == 1.0
  assert score.aps(probs, 9) == 1.0
}

pub fn uniform_coherence_exact_test() {
  let scores = hundredths()
  let pairs = zip_scores(scores, list.repeat(1.0, 99))
  assert quantile.weighted_quantile(pairs, 0.01) == quantile.Finite(0.99)
  assert quantile.weighted_quantile(pairs, 0.05) == quantile.Finite(0.95)
  assert quantile.weighted_quantile(pairs, 0.1) == quantile.Finite(0.9)
  assert quantile.weighted_quantile(pairs, 0.2) == quantile.Finite(0.8)
  assert quantile.weighted_quantile(pairs, 0.5) == quantile.Finite(0.5)
  assert nth(scores, 98) == 0.99
  assert nth(scores, 94) == 0.95
  assert nth(scores, 89) == 0.9
  assert nth(scores, 79) == 0.8
  assert nth(scores, 49) == 0.5
}

pub fn unbounded_mass_quantile_test() {
  let pairs = zip_scores([0.1, 0.2, 0.3, 0.4], list.repeat(1.0, 4))
  assert quantile.weighted_quantile(pairs, 0.1) == quantile.Unbounded
}

pub fn scale_invariance_test() {
  let scores = [0.1, 0.2, 0.3, 0.4, 0.5, 0.6, 0.7, 0.8, 0.9]
  let base = [1.0, 2.0, 1.0, 2.0, 1.0, 2.0, 1.0, 2.0, 3.0]
  let scaled = list.map(base, fn(w) { w *. 3.0 })
  let a = quantile.weighted_quantile(zip_scores(scores, base), 0.25)
  let b = quantile.weighted_quantile(zip_scores(scores, scaled), 0.25)
  assert a == b
  assert weights.n_eff(scaled) == weights.n_eff(base)
  assert weights.mass(scaled) == weights.mass(base)
  assert weights.n_eff(list.repeat(1.0, 9)) == 9.0
}

pub fn alpha_zero_unbounded_test() {
  let pairs = zip_scores(nine_scores(), list.repeat(1.0, 9))
  assert quantile.weighted_quantile(pairs, 0.0) == quantile.Unbounded
  let config = loose_config(0.0)
  assert calibration.fit_with_config(config, nine_scores(), weights.uniform(9))
    == Error(calibration.InsufficientMass)
}

pub fn too_few_points_test() {
  assert calibration.fit(nine_scores(), weights.uniform(9), 0.1)
    == Error(calibration.TooFewPoints)
}

pub fn low_n_eff_test() {
  // mass 10.91/11.91 passes at alpha 0.1, n_eff about 13.2 is below 81
  let skewed = list.append(list.repeat(1.0, 9), list.repeat(0.01, 191))
  let scores = list.repeat(0.5, 200)
  assert calibration.fit(scores, weights.explicit(skewed), 0.1)
    == Error(calibration.LowNEff)
}

pub fn insufficient_mass_fit_test() {
  let config =
    calibration.Config(alpha: 0.1, n_min: 1, n_eff_min: 0.0, n_labels: 0)
  assert calibration.fit_with_config(
      config,
      [0.1, 0.2, 0.3, 0.4],
      weights.uniform(4),
    )
    == Error(calibration.InsufficientMass)
}

pub fn negative_weights_test() {
  let config = loose_config(0.1)
  let bad = [1.0, 1.0, -0.5, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0]
  assert calibration.fit_with_config(
      config,
      nine_scores(),
      weights.explicit(bad),
    )
    == Error(calibration.BadWeights(weights.NegativeWeight))
}

pub fn nan_weights_refused_test() {
  case float.parse("NaN") {
    Ok(nan) -> {
      let config = loose_config(0.1)
      let bad = [nan, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0]
      assert calibration.fit_with_config(
          config,
          nine_scores(),
          weights.explicit(bad),
        )
        == Error(calibration.BadWeights(weights.NanWeight))
    }
    Error(_) -> {
      assert float.parse("NaN") == Error(Nil)
    }
  }
}

pub fn length_mismatch_test() {
  let config = loose_config(0.1)
  assert calibration.fit_with_config(
      config,
      nine_scores(),
      weights.explicit(list.repeat(1.0, 8)),
    )
    == Error(calibration.BadWeights(weights.LengthMismatch(9, 8)))
}

pub fn fit_records_stats_test() {
  let config = loose_config(0.1)
  let assert Ok(cal) =
    calibration.fit_with_config(config, nine_scores(), weights.uniform(9))
  assert cal.n == 9
  assert cal.n_eff == 9.0
  assert cal.lambda == 1.0
  assert cal.mass == 0.9
  assert cal.alpha == 0.1
  assert cal.threshold == 0.9
  assert cal.n_labels == 3
  assert cal.weights == list.repeat(1.0, 9)
  assert cal.scores == nine_scores()
}

pub fn default_n_eff_min_test() {
  let bound = calibration.default_n_eff_min(0.1)
  assert bound >. 80.99 && bound <. 81.01
}

pub fn accept_singleton_test() {
  let assert Ok(cal) = fitted_alpha_01()
  assert gate.decide(cal, [0.9, 0.05, 0.05]) == gate.Accept(0)
}

pub fn abstain_multiple_and_empty_test() {
  let assert Ok(cal) = fitted_alpha_01()
  assert gate.decide(cal, [0.8, 0.15, 0.05]) == gate.Abstain([0, 1])
  assert gate.decide(cal, [0.05, 0.04, 0.01]) == gate.Abstain([])
}

pub fn candidate_count_mismatch_test() {
  let assert Ok(cal) = fitted_alpha_01()
  assert gate.decide(cal, [0.5, 0.5])
    == gate.Refused(calibration.LabelCountMismatch(3, 2))
}

pub fn predict_time_insufficient_mass_test() {
  let cal =
    calibration.Calibration(
      scores: nine_scores(),
      weights: list.repeat(1.0, 9),
      n: 9,
      n_eff: 9.0,
      lambda: 1.0,
      mass: 0.5,
      alpha: 0.1,
      threshold: 0.9,
      n_labels: 3,
    )
  assert gate.decide(cal, [0.9, 0.05, 0.05])
    == gate.Refused(calibration.InsufficientMass)
}

pub fn monotonicity_quantile_test() {
  let pairs = zip_scores(hundredths(), list.repeat(1.0, 99))
  assert quantile.weighted_quantile(pairs, 0.01) == quantile.Finite(0.99)
  assert quantile.weighted_quantile(pairs, 0.05) == quantile.Finite(0.95)
  assert quantile.weighted_quantile(pairs, 0.1) == quantile.Finite(0.9)
  assert quantile.weighted_quantile(pairs, 0.2) == quantile.Finite(0.8)
  assert quantile.weighted_quantile(pairs, 0.5) == quantile.Finite(0.5)
}

pub fn prediction_sets_nested_test() {
  let assert Ok(at_half) =
    calibration.fit_with_config(
      loose_config(0.5),
      nine_scores(),
      weights.uniform(9),
    )
  let assert Ok(at_fifth) =
    calibration.fit_with_config(
      loose_config(0.2),
      nine_scores(),
      weights.uniform(9),
    )
  let assert Ok(at_tenth) = fitted_alpha_01()
  let probs = [0.6, 0.3, 0.1]
  assert gate.decide(at_half, probs) == gate.Accept(0)
  assert gate.decide(at_fifth, probs) == gate.Abstain([0, 1])
  assert gate.decide(at_tenth, probs) == gate.Abstain([0, 1, 2])
}

pub fn aps_gate_test() {
  let assert Ok(cal) =
    calibration.fit_with_config(
      loose_config(0.2),
      nine_scores(),
      weights.uniform(9),
    )
  assert cal.threshold == 0.8
  let probs = [0.5, 0.25, 0.25]
  assert gate.decide_aps(cal, probs) == gate.Accept(0)
  assert gate.decide(cal, probs) == gate.Abstain([0, 1, 2])
}

pub fn uniform_weights_expansion_test() {
  assert weights.values(weights.uniform(4)) == [1.0, 1.0, 1.0, 1.0]
  assert weights.values(weights.explicit([2.0])) == [2.0]
}

pub fn weight_stats_test() {
  assert weights.n_eff(list.repeat(1.0, 9)) == 9.0
  assert weights.lambda([0.5, 2.0, 1.0]) == 2.0
  assert weights.lambda([]) == 0.0
  assert weights.mass(list.repeat(1.0, 9)) == 0.9
  assert weights.n_eff([0.0, 0.0]) == 0.0
  assert weights.mass([0.0, 0.0]) == 0.0
}

fn nine_scores() -> List(Float) {
  [0.1, 0.2, 0.3, 0.4, 0.5, 0.6, 0.7, 0.8, 0.9]
}

fn loose_config(alpha: Float) -> calibration.Config {
  calibration.Config(alpha: alpha, n_min: 9, n_eff_min: 0.0, n_labels: 3)
}

fn fitted_alpha_01() -> Result(calibration.Calibration, calibration.Refusal) {
  calibration.fit_with_config(
    loose_config(0.1),
    nine_scores(),
    weights.uniform(9),
  )
}

fn hundredths() -> List(Float) {
  hundredths_go(1, [])
}

fn hundredths_go(n: Int, acc: List(Float)) -> List(Float) {
  case n > 99 {
    True -> list.reverse(acc)
    False -> hundredths_go(n + 1, [int.to_float(n) /. 100.0, ..acc])
  }
}

fn nth(items: List(a), idx: Int) -> a {
  case items {
    [] -> panic as "index out of range"
    [first, ..rest] ->
      case idx {
        0 -> first
        _ -> nth(rest, idx - 1)
      }
  }
}

fn zip_scores(scores: List(Float), ws: List(Float)) -> List(#(Float, Float)) {
  zip_go(scores, ws, [])
}

fn zip_go(
  scores: List(Float),
  ws: List(Float),
  acc: List(#(Float, Float)),
) -> List(#(Float, Float)) {
  case scores {
    [] -> list.reverse(acc)
    [s, ..srest] ->
      case ws {
        [] -> list.reverse(acc)
        [w, ..wrest] -> zip_go(srest, wrest, [#(s, w), ..acc])
      }
  }
}
