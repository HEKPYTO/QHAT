import gleam/list
import qhat/quantile
import qhat/score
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
}

pub type Config {
  Config(alpha: Float, n_min: Int, n_eff_min: Float, n_labels: Int)
}

pub opaque type Calibration {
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

pub fn scores(cal: Calibration) -> List(Float) {
  case cal {
    Calibration(scores: scores, ..) -> scores
  }
}

pub fn weights(cal: Calibration) -> List(Float) {
  case cal {
    Calibration(weights: weights, ..) -> weights
  }
}

pub fn n(cal: Calibration) -> Int {
  case cal {
    Calibration(n: n, ..) -> n
  }
}

pub fn n_eff(cal: Calibration) -> Float {
  case cal {
    Calibration(n_eff: n_eff, ..) -> n_eff
  }
}

pub fn lambda(cal: Calibration) -> Float {
  case cal {
    Calibration(lambda: lambda, ..) -> lambda
  }
}

pub fn mass(cal: Calibration) -> Float {
  case cal {
    Calibration(mass: mass, ..) -> mass
  }
}

pub fn alpha(cal: Calibration) -> Float {
  case cal {
    Calibration(alpha: alpha, ..) -> alpha
  }
}

pub fn threshold(cal: Calibration) -> Float {
  case cal {
    Calibration(threshold: threshold, ..) -> threshold
  }
}

pub fn n_labels(cal: Calibration) -> Int {
  case cal {
    Calibration(n_labels: n_labels, ..) -> n_labels
  }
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
    False ->
      case alpha <. 1.0e-150 {
        True -> 1.0e308
        False -> {
          let ratio = { 1.0 -. alpha } /. alpha
          ratio *. ratio
        }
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
          case score.valid_unit_interval(scores) {
            False -> Error(BadScores)
            True -> fit_checked(config, scores, vals)
          }
      }
  }
}

fn valid_config(config: Config) -> Bool {
  score.is_finite(config.alpha)
  && config.alpha >. 0.0
  && config.alpha <. 1.0
  && score.is_finite(config.n_eff_min)
  && config.n_eff_min >=. 0.0
  && config.n_min >= 0
  && config.n_labels >= 0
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
                  list.zip(scores, with: vals),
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
