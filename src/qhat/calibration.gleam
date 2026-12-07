import gleam/list
import qhat/quantile
import qhat/weights

pub type Refusal {
  TooFewPoints
  LowNEff
  InsufficientMass
  BadWeights(weights.WeightError)
  LabelCountMismatch(expected: Int, actual: Int)
  BadConfig
  BadScores
  BadProbs
  BadCalibration
}

pub type Config {
  Config(alpha: Float, n_min: Int, n_eff_min: Float, n_labels: Int)
}

pub type Calibration {
  Calibration(
    scores: List(Float),
    weights: List(Float),
    n: Int,
    n_eff: Float,
    lambda: Float,
    mass: Float,
    alpha: Float,
    threshold: Float,
    n_labels: Int,
  )
}

pub fn default_config(alpha: Float) -> Config {
  Config(
    alpha: alpha,
    n_min: 200,
    n_eff_min: default_n_eff_min(alpha),
    n_labels: 0,
  )
}

pub fn default_n_eff_min(alpha: Float) -> Float {
  case alpha <=. 0.0 {
    True -> 1.0e308
    False -> {
      let ratio = { 1.0 -. alpha } /. alpha
      ratio *. ratio
    }
  }
}

pub fn fit(
  scores: List(Float),
  ws: weights.Weights,
  alpha: Float,
) -> Result(Calibration, Refusal) {
  fit_with_config(default_config(alpha), scores, ws)
}

pub fn fit_with_config(
  config: Config,
  scores: List(Float),
  ws: weights.Weights,
) -> Result(Calibration, Refusal) {
  case valid_config(config) {
    False -> Error(BadConfig)
    True ->
      case weights.validate(ws, list.length(scores)) {
        Error(e) -> Error(BadWeights(e))
        Ok(vals) ->
          case valid_scores(scores) {
            False -> Error(BadScores)
            True -> fit_checked(config, scores, vals)
          }
      }
  }
}

fn valid_config(config: Config) -> Bool {
  is_finite(config.alpha)
  && config.alpha >. 0.0
  && config.alpha <. 1.0
  && is_finite(config.n_eff_min)
  && config.n_eff_min >=. 0.0
  && config.n_min >= 0
  && config.n_labels >= 0
}

fn valid_scores(scores: List(Float)) -> Bool {
  case scores {
    [] -> True
    [s, ..rest] ->
      case is_finite(s) && s >=. 0.0 && s <=. 1.0 {
        True -> valid_scores(rest)
        False -> False
      }
  }
}

fn is_finite(x: Float) -> Bool {
  case is_nan(x) || is_infinite(x) {
    True -> False
    False -> True
  }
}

fn is_infinite(x: Float) -> Bool {
  case is_nan(x) || x == 0.0 {
    True -> False
    False -> is_nan(x /. x)
  }
}

fn is_nan(x: Float) -> Bool {
  case x <. 0.0 || x >. 0.0 || x == 0.0 {
    True -> False
    False -> True
  }
}

fn fit_checked(
  config: Config,
  scores: List(Float),
  vals: List(Float),
) -> Result(Calibration, Refusal) {
  let n = list.length(scores)
  case n < config.n_min {
    True -> Error(TooFewPoints)
    False -> {
      let mass = weights.mass(vals)
      case mass <. 1.0 -. config.alpha {
        True -> Error(InsufficientMass)
        False -> {
          let n_eff = weights.n_eff(vals)
          case n_eff <. config.n_eff_min {
            True -> Error(LowNEff)
            False ->
              case
                quantile.weighted_quantile(
                  zip_scores(scores, vals),
                  config.alpha,
                )
              {
                quantile.Finite(q) ->
                  Ok(Calibration(
                    scores: scores,
                    weights: vals,
                    n: n,
                    n_eff: n_eff,
                    lambda: weights.lambda(vals),
                    mass: mass,
                    alpha: config.alpha,
                    threshold: q,
                    n_labels: config.n_labels,
                  ))
                quantile.Unbounded -> Error(InsufficientMass)
              }
          }
        }
      }
    }
  }
}

fn zip_scores(scores: List(Float), vals: List(Float)) -> List(#(Float, Float)) {
  zip_go(scores, vals, [])
}

fn zip_go(
  scores: List(Float),
  vals: List(Float),
  acc: List(#(Float, Float)),
) -> List(#(Float, Float)) {
  case scores {
    [] -> list.reverse(acc)
    [s, ..srest] ->
      case vals {
        [] -> list.reverse(acc)
        [v, ..vrest] -> zip_go(srest, vrest, [#(s, v), ..acc])
      }
  }
}
