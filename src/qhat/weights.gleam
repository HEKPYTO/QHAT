import gleam/list
import qhat/score

pub type Weights {
  UniformWeights(count: Int)
  ExplicitWeights(values: List(Float))
}

pub type WeightError {
  NegativeWeight
  NanWeight
  InfiniteWeight
  LengthMismatch(expected: Int, actual: Int)
}

pub fn uniform(count: Int) -> Weights {
  UniformWeights(count: count)
}

pub fn explicit(values: List(Float)) -> Weights {
  ExplicitWeights(values: values)
}

pub fn values(weights: Weights) -> List(Float) {
  case weights {
    UniformWeights(count: count) -> repeat_ones(count, [])
    ExplicitWeights(values: vals) -> vals
  }
}

fn repeat_ones(n: Int, acc: List(Float)) -> List(Float) {
  case n <= 0 {
    True -> list.reverse(acc)
    False -> repeat_ones(n - 1, [1.0, ..acc])
  }
}

pub fn validate(
  weights: Weights,
  expected: Int,
) -> Result(List(Float), WeightError) {
  case weights {
    UniformWeights(count) ->
      case count == expected {
        True -> Ok(repeat_ones(count, []))
        False ->
          case count < 0 {
            True -> validate_values([], expected)
            False -> Error(LengthMismatch(expected: expected, actual: count))
          }
      }
    ExplicitWeights(vals) -> validate_values(vals, expected)
  }
}

fn validate_values(
  vals: List(Float),
  expected: Int,
) -> Result(List(Float), WeightError) {
  let actual = list.length(vals)
  case actual == expected {
    False -> Error(LengthMismatch(expected: expected, actual: actual))
    True ->
      case check_all(vals) {
        Error(e) -> Error(e)
        Ok(_) -> Ok(vals)
      }
  }
}

fn check_all(vals: List(Float)) -> Result(Nil, WeightError) {
  case vals {
    [] -> Ok(Nil)
    [w, ..rest] ->
      case score.is_nan(w) {
        True -> Error(NanWeight)
        False ->
          case score.is_infinite(w) {
            True -> Error(InfiniteWeight)
            False ->
              case w <. 0.0 {
                True -> Error(NegativeWeight)
                False -> check_all(rest)
              }
          }
      }
  }
}

pub fn lambda(vals: List(Float)) -> Float {
  list.fold(vals, 0.0, fn(a, w) { float_max(a, w) })
}

pub fn n_eff(vals: List(Float)) -> Float {
  let peak = lambda(vals)
  case peak <=. 0.0 {
    True -> 0.0
    False -> {
      let scaled = list.map(vals, fn(w) { w /. peak })
      let total = list.fold(scaled, 0.0, fn(a, w) { a +. w })
      let sq_total = list.fold(scaled, 0.0, fn(a, w) { a +. w *. w })
      case total <=. 0.0 || sq_total <=. 0.0 {
        True -> 0.0
        False -> total *. total /. sq_total
      }
    }
  }
}

pub fn mass(vals: List(Float)) -> Float {
  let peak = lambda(vals)
  case peak <=. 0.0 {
    True -> 0.0
    False -> {
      let total = list.fold(vals, 0.0, fn(a, w) { a +. w /. peak })
      case total <=. 0.0 {
        True -> 0.0
        False -> total /. { total +. 1.0 }
      }
    }
  }
}

fn float_max(a: Float, b: Float) -> Float {
  case a >=. b {
    True -> a
    False -> b
  }
}
