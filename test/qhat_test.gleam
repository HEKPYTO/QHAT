import gleam/float
import gleam/int
import gleam/list
import gleeunit
import qhat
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
  let probs = [0.25, 0.5, 0.25]
  assert score.aps(probs, 0) == 1.0
  assert score.aps(probs, 1) == 0.5
  assert score.aps(probs, 2) == 1.0
  assert score.aps(probs, 9) == 1.0
}

pub fn uniform_coherence_exact_test() {
  let scores = hundredths()
  let pairs = list.zip(scores, list.repeat(1.0, 99))
  assert quantile.weighted_quantile(pairs, 0.01) == quantile.Finite(0.99)
  assert quantile.weighted_quantile(pairs, 0.05) == quantile.Finite(0.95)
  assert quantile.weighted_quantile(pairs, 0.1) == quantile.Finite(0.9)
  assert quantile.weighted_quantile(pairs, 0.2) == quantile.Finite(0.8)
  assert quantile.weighted_quantile(pairs, 0.5) == quantile.Finite(0.5)
}

pub fn unbounded_mass_quantile_test() {
  let pairs = list.zip([0.1, 0.2, 0.3, 0.4], list.repeat(1.0, 4))
  assert quantile.weighted_quantile(pairs, 0.1) == quantile.Unbounded
}

pub fn scale_invariance_test() {
  let scores = [0.1, 0.2, 0.3, 0.4, 0.5, 0.6, 0.7, 0.8, 0.9]
  let base = [1.0, 2.0, 1.0, 2.0, 1.0, 2.0, 1.0, 2.0, 3.0]
  let scaled = list.map(base, fn(w) { w *. 3.0 })
  let a = quantile.weighted_quantile(list.zip(scores, base), 0.25)
  let b = quantile.weighted_quantile(list.zip(scores, scaled), 0.25)
  assert a == b
  assert weights.n_eff(scaled) == weights.n_eff(base)
  assert weights.mass(scaled) == weights.mass(base)
}

pub fn alpha_zero_bad_config_test() {
  let pairs = list.zip(nine_scores(), list.repeat(1.0, 9))
  assert quantile.weighted_quantile(pairs, 0.0) == quantile.Unbounded
  let config = loose_config(0.0)
  assert calibration.fit_with_config(config, nine_scores(), weights.uniform(9))
    == Error(calibration.BadConfig)
}

pub fn too_few_points_test() {
  assert calibration.fit(nine_scores(), weights.uniform(9), 0.1)
    == Error(calibration.TooFewPoints)
}

pub fn low_n_eff_test() {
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
  assert calibration.n(cal) == 9
  assert calibration.n_eff(cal) == 9.0
  assert calibration.lambda(cal) == 1.0
  assert calibration.mass(cal) == 0.9
  assert calibration.alpha(cal) == 0.1
  assert calibration.threshold(cal) == 0.9
  assert calibration.n_labels(cal) == 3
  assert calibration.weights(cal) == list.repeat(1.0, 9)
  assert calibration.scores(cal) == nine_scores()
}

pub fn calibration_accessors_test() {
  let assert Ok(cal) =
    calibration.fit_with_config(
      loose_config(0.1),
      nine_scores(),
      weights.uniform(9),
    )
  assert calibration.scores(cal) == nine_scores()
  assert calibration.weights(cal) == list.repeat(1.0, 9)
  assert calibration.n(cal) == 9
  assert calibration.n_eff(cal) == 9.0
  assert calibration.lambda(cal) == 1.0
  assert calibration.mass(cal) == 0.9
  assert calibration.alpha(cal) == 0.1
  assert calibration.threshold(cal) == 0.9
  assert calibration.n_labels(cal) == 3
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
  assert calibration.threshold(cal) == 0.8
  let probs = [0.5, 0.25, 0.25]
  assert gate.decide_aps(cal, probs) == gate.Accept(0)
  assert gate.decide(cal, probs) == gate.Abstain([0, 1, 2])
}

pub fn aps_tie_heavy_decide_test() {
  let assert Ok(cal) =
    calibration.fit_with_config(
      loose_config(0.2),
      nine_scores(),
      weights.uniform(9),
    )
  assert calibration.threshold(cal) == 0.8
  assert gate.decide_aps(cal, [0.375, 0.375, 0.25]) == gate.Abstain([0, 1])
  assert gate.decide_aps(cal, [0.25, 0.25, 0.25]) == gate.Abstain([0, 1, 2])
  assert gate.decide_aps(cal, [0.5, 0.5, 0.5]) == gate.Abstain([])
  assert gate.decide_aps(cal, [0.25, 0.5, 0.25]) == gate.Accept(1)
  let assert Ok(full) =
    calibration.fit_with_config(
      loose_config(0.1),
      list.repeat(1.0, 9),
      weights.uniform(9),
    )
  assert gate.decide_aps(full, [0.375, 0.375, 0.25]) == gate.Abstain([0, 1, 2])
  assert gate.decide_aps(full, [0.25, 0.25, 0.25]) == gate.Abstain([0, 1, 2])
}

pub fn aps_decide_matches_reference_test() {
  let assert Ok(cal) =
    calibration.fit_with_config(
      loose_config(0.2),
      nine_scores(),
      weights.uniform(9),
    )
  let vectors = [
    [0.5, 0.25, 0.25],
    [0.375, 0.375, 0.25],
    [0.125, 0.625, 0.25],
    [0.25, 0.25, 0.25],
    [1.0, 0.0, 0.0],
    [0.0, 0.0, 0.0],
    [0.75, 0.125, 0.125],
  ]
  list.each(vectors, fn(probs) {
    let expected =
      list.reverse(
        list.index_fold(probs, [], fn(acc, _, idx) {
          case score.aps(probs, idx) <=. calibration.threshold(cal) {
            True -> [idx, ..acc]
            False -> acc
          }
        }),
      )
    let decision = gate.decide_aps(cal, probs)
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
  })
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

pub fn facade_default_config_test() {
  let config: qhat.Config = qhat.default_config(0.1)
  assert config.alpha == 0.1
  assert config.n_min == 200
  assert config.n_labels == 0
  assert config.n_eff_min == 81.0
  assert qhat.default_n_eff_min(0.0) == 1.0e308
  assert qhat.default_n_eff_min(-1.0) == 1.0e308
}

pub fn facade_fit_200_uniform_test() {
  let assert Ok(cal) = qhat.fit(list.repeat(0.5, 200), qhat.uniform(200), 0.1)
  let typed: qhat.Calibration = cal
  assert qhat.n(typed) == 200
  assert qhat.n_eff(typed) == 200.0
  assert qhat.lambda(typed) == 1.0
  assert qhat.mass(typed) == 200.0 /. 201.0
  assert qhat.alpha(typed) == 0.1
  assert qhat.threshold(typed) == 0.5
  assert qhat.n_labels(typed) == 0
  assert qhat.weights(typed) == list.repeat(1.0, 200)
  assert qhat.scores(typed) == list.repeat(0.5, 200)
}

pub fn facade_weights_test() {
  assert qhat.values(qhat.uniform(4)) == [1.0, 1.0, 1.0, 1.0]
  assert qhat.values(qhat.explicit([2.0, 0.5])) == [2.0, 0.5]
  assert qhat.values(qhat.uniform(0)) == []
  assert qhat.values(qhat.uniform(-1)) == []
  let ws: qhat.Weights = qhat.explicit([0.5, 2.0])
  assert qhat.values(ws) == [0.5, 2.0]
  let err: qhat.WeightError = weights.NegativeWeight
  let refusal: qhat.Refusal = calibration.BadWeights(err)
  let config: qhat.Config =
    calibration.Config(alpha: 0.1, n_min: 9, n_eff_min: 0.0, n_labels: 3)
  assert qhat.fit_with_config(
      config,
      nine_scores(),
      qhat.explicit([-1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0]),
    )
    == Error(refusal)
}

pub fn facade_scores_test() {
  assert qhat.lac([0.75, 0.25], 0) == 0.25
  assert qhat.lac([0.75, 0.25], 1) == 0.75
  assert qhat.aps([0.5, 0.25, 0.125, 0.125], 0) == 0.5
  assert qhat.aps([0.5, 0.25, 0.125, 0.125], 1) == 0.75
}

pub fn facade_fit_and_decide_test() {
  let config: qhat.Config =
    calibration.Config(alpha: 0.1, n_min: 9, n_eff_min: 0.0, n_labels: 3)
  let ws: qhat.Weights = qhat.uniform(9)
  let assert Ok(cal) = qhat.fit_with_config(config, nine_scores(), ws)
  let typed: qhat.Calibration = cal
  assert calibration.threshold(typed) == 0.9
  let decision: qhat.Decision = qhat.decide(typed, [0.9, 0.05, 0.05])
  assert decision == gate.Accept(0)
  assert qhat.decide_aps(typed, [0.4, 0.4, 0.2]) == gate.Abstain([0, 1])
}

pub fn weighted_quantile_reversed_weights_test() {
  let pairs = [#(0.9, 6.0), #(0.5, 1.0), #(0.3, 2.0), #(0.1, 1.0)]
  assert quantile.weighted_quantile(pairs, 0.5) == quantile.Finite(0.9)
}

pub fn decide_aps_refusals_test() {
  let config: qhat.Config =
    calibration.Config(alpha: 0.2, n_min: 9, n_eff_min: 0.0, n_labels: 3)
  let assert Ok(cal) =
    qhat.fit_with_config(config, nine_scores(), qhat.uniform(9))
  let mismatch: qhat.Refusal = calibration.LabelCountMismatch(3, 2)
  assert qhat.decide_aps(cal, [0.5, 0.5]) == gate.Refused(mismatch)
}

pub fn decide_aps_abstain_test() {
  let assert Ok(at_tenth) =
    qhat.fit_with_config(
      calibration.Config(alpha: 0.1, n_min: 9, n_eff_min: 0.0, n_labels: 3),
      nine_scores(),
      qhat.uniform(9),
    )
  assert qhat.decide_aps(at_tenth, [0.4, 0.4, 0.2]) == gate.Abstain([0, 1])
  let assert Ok(at_fifth) =
    qhat.fit_with_config(
      calibration.Config(alpha: 0.2, n_min: 9, n_eff_min: 0.0, n_labels: 3),
      nine_scores(),
      qhat.uniform(9),
    )
  assert qhat.decide_aps(at_fifth, [0.9, 0.05, 0.05]) == gate.Abstain([])
}

pub fn decide_aps_boundary_test() {
  let assert Ok(cal) =
    qhat.fit_with_config(
      calibration.Config(alpha: 0.2, n_min: 9, n_eff_min: 0.0, n_labels: 3),
      nine_scores(),
      qhat.uniform(9),
    )
  assert calibration.threshold(cal) == 0.8
  assert qhat.decide_aps(cal, [0.8, 0.1, 0.1]) == gate.Accept(0)
}

pub fn lac_e2e_test() {
  let scores =
    list.map(list.repeat([0.75, 0.125, 0.125], 9), fn(probs) {
      qhat.lac(probs, 0)
    })
  let config: qhat.Config =
    calibration.Config(alpha: 0.1, n_min: 9, n_eff_min: 0.0, n_labels: 3)
  let assert Ok(cal) = qhat.fit_with_config(config, scores, qhat.uniform(9))
  assert calibration.threshold(cal) == 0.25
  let decision: qhat.Decision = qhat.decide(cal, [0.75, 0.125, 0.125])
  assert decision == gate.Accept(0)
}

pub fn aps_e2e_test() {
  let scores =
    list.map(list.repeat([0.5, 0.25, 0.25], 200), fn(probs) {
      qhat.aps(probs, 0)
    })
  let assert Ok(cal) = qhat.fit(scores, qhat.uniform(200), 0.2)
  assert calibration.threshold(cal) == 0.5
  let decision: qhat.Decision = qhat.decide_aps(cal, [0.5, 0.25, 0.25])
  assert decision == gate.Accept(0)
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
