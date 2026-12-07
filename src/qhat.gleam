import qhat/calibration
import qhat/gate
import qhat/score
import qhat/weights

pub type Calibration =
  calibration.Calibration

pub type Config =
  calibration.Config

pub type Refusal =
  calibration.Refusal

pub type Decision =
  gate.Decision

pub type Weights =
  weights.Weights

pub type WeightError =
  weights.WeightError

pub fn fit(
  scores: List(Float),
  ws: weights.Weights,
  alpha: Float,
) -> Result(calibration.Calibration, calibration.Refusal) {
  calibration.fit(scores, ws, alpha)
}

pub fn fit_with_config(
  config: calibration.Config,
  scores: List(Float),
  ws: weights.Weights,
) -> Result(calibration.Calibration, calibration.Refusal) {
  calibration.fit_with_config(config, scores, ws)
}

pub fn default_config(alpha: Float) -> calibration.Config {
  calibration.default_config(alpha)
}

pub fn default_n_eff_min(alpha: Float) -> Float {
  calibration.default_n_eff_min(alpha)
}

pub fn scores(cal: calibration.Calibration) -> List(Float) {
  calibration.scores(cal)
}

pub fn weights(cal: calibration.Calibration) -> List(Float) {
  calibration.weights(cal)
}

pub fn n(cal: calibration.Calibration) -> Int {
  calibration.n(cal)
}

pub fn n_eff(cal: calibration.Calibration) -> Float {
  calibration.n_eff(cal)
}

pub fn lambda(cal: calibration.Calibration) -> Float {
  calibration.lambda(cal)
}

pub fn mass(cal: calibration.Calibration) -> Float {
  calibration.mass(cal)
}

pub fn alpha(cal: calibration.Calibration) -> Float {
  calibration.alpha(cal)
}

pub fn threshold(cal: calibration.Calibration) -> Float {
  calibration.threshold(cal)
}

pub fn n_labels(cal: calibration.Calibration) -> Int {
  calibration.n_labels(cal)
}

pub fn decide(
  cal: calibration.Calibration,
  probs: List(Float),
) -> gate.Decision {
  gate.decide(cal, probs)
}

pub fn decide_aps(
  cal: calibration.Calibration,
  probs: List(Float),
) -> gate.Decision {
  gate.decide_aps(cal, probs)
}

pub fn lac(probs: List(Float), label: Int) -> Float {
  score.lac(probs, label)
}

pub fn aps(probs: List(Float), label: Int) -> Float {
  score.aps(probs, label)
}

pub fn uniform(count: Int) -> weights.Weights {
  weights.uniform(count)
}

pub fn explicit(values: List(Float)) -> weights.Weights {
  weights.explicit(values)
}

pub fn values(ws: weights.Weights) -> List(Float) {
  weights.values(ws)
}
