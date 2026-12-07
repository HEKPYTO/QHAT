import gleam/float
import gleam/list

pub type Quantile {
  Finite(Float)
  Unbounded
}

pub fn weighted_quantile(
  pairs: List(#(Float, Float)),
  alpha: Float,
) -> Quantile {
  let total = list.fold(pairs, 0.0, fn(a, p) { a +. p.1 })
  let peak = list.fold(pairs, 0.0, fn(a, p) { float_max(a, p.1) })
  case total <=. 0.0 {
    True -> Unbounded
    False ->
      case total /. { total +. peak } <. 1.0 -. alpha {
        True -> Unbounded
        False -> {
          let sorted = list.sort(pairs, fn(a, b) { float.compare(a.0, b.0) })
          walk(sorted, total +. peak, 1.0 -. alpha, 0.0)
        }
      }
  }
}

fn walk(
  pairs: List(#(Float, Float)),
  denom: Float,
  level: Float,
  cum_weight: Float,
) -> Quantile {
  case pairs {
    [] -> Unbounded
    [#(score, w), ..rest] -> {
      let cum = cum_weight +. w
      case cum /. denom >=. level {
        True -> Finite(score)
        False -> walk(rest, denom, level, cum)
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
