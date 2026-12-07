import gleam/float
import gleam/list
import gleeunit
import qhat/calibration
import qhat/gate
import qhat/weights

pub fn main() {
  gleeunit.main()
}

pub fn bad_config_alpha_test() {
  assert calibration.fit_with_config(
      loose_config(1.5),
      nine_scores(),
      weights.uniform(9),
    )
    == Error(calibration.BadConfig)
  assert calibration.fit_with_config(
      loose_config(0.0),
      nine_scores(),
      weights.uniform(9),
    )
    == Error(calibration.BadConfig)
  assert calibration.fit(nine_scores(), weights.uniform(9), 1.5)
    == Error(calibration.BadConfig)
}

pub fn bad_config_nan_alpha_test() {
  case float.parse("NaN") {
    Ok(nan) -> {
      assert calibration.fit_with_config(
          loose_config(nan),
          nine_scores(),
          weights.uniform(9),
        )
        == Error(calibration.BadConfig)
    }
    Error(_) -> {
      assert float.parse("NaN") == Error(Nil)
    }
  }
}

pub fn bad_config_nan_n_eff_min_test() {
  case float.parse("NaN") {
    Ok(nan) -> {
      assert calibration.fit_with_config(
          calibration.Config(alpha: 0.1, n_min: 9, n_eff_min: nan, n_labels: 3),
          nine_scores(),
          weights.uniform(9),
        )
        == Error(calibration.BadConfig)
    }
    Error(_) -> {
      assert float.parse("NaN") == Error(Nil)
    }
  }
}

pub fn bad_scores_out_of_range_test() {
  assert calibration.fit_with_config(
      loose_config(0.1),
      list.repeat(1.5, 9),
      weights.uniform(9),
    )
    == Error(calibration.BadScores)
}

pub fn bad_scores_nan_test() {
  case float.parse("NaN") {
    Ok(nan) -> {
      assert calibration.fit_with_config(
          loose_config(0.1),
          [nan, 0.2, 0.3, 0.4, 0.5, 0.6, 0.7, 0.8, 0.9],
          weights.uniform(9),
        )
        == Error(calibration.BadScores)
    }
    Error(_) -> {
      assert float.parse("NaN") == Error(Nil)
    }
  }
}

pub fn infinite_weights_refused_test() {
  case float.parse("1.0e999") {
    Ok(inf) -> {
      let bad = [inf, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0]
      assert weights.validate(weights.explicit(bad), 9)
        == Error(weights.InfiniteWeight)
      assert calibration.fit_with_config(
          loose_config(0.1),
          nine_scores(),
          weights.explicit(bad),
        )
        == Error(calibration.BadWeights(weights.InfiniteWeight))
    }
    Error(_) -> {
      assert float.parse("1.0e999") == Error(Nil)
    }
  }
}

pub fn bad_calibration_threshold_nan_test() {
  case float.parse("NaN") {
    Ok(nan) -> {
      let cal =
        calibration.Calibration(
          scores: nine_scores(),
          weights: list.repeat(1.0, 9),
          n: 9,
          n_eff: 9.0,
          lambda: 1.0,
          mass: 0.9,
          alpha: 0.1,
          threshold: nan,
          n_labels: 3,
        )
      assert gate.decide(cal, [0.9, 0.05, 0.05])
        == gate.Refused(calibration.BadCalibration)
    }
    Error(_) -> {
      assert float.parse("NaN") == Error(Nil)
    }
  }
}

pub fn bad_probs_nan_test() {
  case float.parse("NaN") {
    Ok(nan) -> {
      let assert Ok(cal) =
        calibration.fit_with_config(
          loose_config(0.1),
          nine_scores(),
          weights.uniform(9),
        )
      assert gate.decide_aps(cal, [nan, 0.5, 0.5])
        == gate.Refused(calibration.BadProbs)
    }
    Error(_) -> {
      assert float.parse("NaN") == Error(Nil)
    }
  }
}

pub fn negative_n_labels_config_test() {
  assert calibration.fit_with_config(
      calibration.Config(alpha: 0.1, n_min: 9, n_eff_min: 0.0, n_labels: -1),
      nine_scores(),
      weights.uniform(9),
    )
    == Error(calibration.BadConfig)
}

pub fn negative_n_labels_calibration_test() {
  let cal =
    calibration.Calibration(
      scores: nine_scores(),
      weights: list.repeat(1.0, 9),
      n: 9,
      n_eff: 9.0,
      lambda: 1.0,
      mass: 0.9,
      alpha: 0.1,
      threshold: 0.9,
      n_labels: -1,
    )
  assert gate.decide(cal, [0.9, 0.05, 0.05])
    == gate.Refused(calibration.BadCalibration)
}

pub fn negative_n_min_test() {
  assert calibration.fit_with_config(
      calibration.Config(alpha: 0.1, n_min: -1, n_eff_min: 0.0, n_labels: 3),
      nine_scores(),
      weights.uniform(9),
    )
    == Error(calibration.BadConfig)
}

pub fn negative_n_eff_min_test() {
  assert calibration.fit_with_config(
      calibration.Config(alpha: 0.1, n_min: 9, n_eff_min: -1.0, n_labels: 3),
      nine_scores(),
      weights.uniform(9),
    )
    == Error(calibration.BadConfig)
}

pub fn uniform_length_mismatch_test() {
  assert weights.validate(weights.uniform(3), 2)
    == Error(weights.LengthMismatch(2, 3))
}

pub fn alpha_one_config_test() {
  assert calibration.fit_with_config(
      loose_config(1.0),
      nine_scores(),
      weights.uniform(9),
    )
    == Error(calibration.BadConfig)
}

pub fn negative_score_test() {
  assert calibration.fit_with_config(
      loose_config(0.1),
      [-0.5, ..list.repeat(0.5, 199)],
      weights.uniform(200),
    )
    == Error(calibration.BadScores)
}

pub fn prob_above_one_test() {
  let assert Ok(cal) =
    calibration.fit_with_config(
      loose_config(0.1),
      nine_scores(),
      weights.uniform(9),
    )
  assert gate.decide(cal, [1.5, 0.0]) == gate.Refused(calibration.BadProbs)
}

pub fn bad_calibration_alpha_test() {
  let cal =
    calibration.Calibration(
      scores: nine_scores(),
      weights: list.repeat(1.0, 9),
      n: 9,
      n_eff: 9.0,
      lambda: 1.0,
      mass: 0.9,
      alpha: 1.5,
      threshold: 0.9,
      n_labels: 3,
    )
  assert gate.decide(cal, [0.9, 0.05, 0.05])
    == gate.Refused(calibration.BadCalibration)
}

pub fn valid_fit_still_ok_test() {
  let assert Ok(cal) =
    calibration.fit_with_config(
      loose_config(0.1),
      nine_scores(),
      weights.uniform(9),
    )
  assert cal.threshold == 0.9
}

fn nine_scores() -> List(Float) {
  [0.1, 0.2, 0.3, 0.4, 0.5, 0.6, 0.7, 0.8, 0.9]
}

fn loose_config(alpha: Float) -> calibration.Config {
  calibration.Config(alpha: alpha, n_min: 9, n_eff_min: 0.0, n_labels: 3)
}
