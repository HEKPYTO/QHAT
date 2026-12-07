import gleam/list
import qhat/calibration
import qhat/score

pub type Decision {
  Accept(Int)
  Abstain(List(Int))
  Refused(calibration.Refusal)
}

pub fn decide(cal: calibration.Calibration, probs: List(Float)) -> Decision {
  case check(cal, probs) {
    Error(r) -> Refused(r)
    Ok(_) -> {
      let cutoff = 1.0 -. cal.threshold
      let set = collect(probs, 0, [], fn(p) { p >=. cutoff })
      finish(set)
    }
  }
}

pub fn decide_aps(
  cal: calibration.Calibration,
  probs: List(Float),
) -> Decision {
  case check(cal, probs) {
    Error(r) -> Refused(r)
    Ok(_) -> {
      let set = collect_aps(probs, probs, 0, [], cal.threshold)
      finish(set)
    }
  }
}

fn check(
  cal: calibration.Calibration,
  probs: List(Float),
) -> Result(Nil, calibration.Refusal) {
  case valid_calibration(cal) {
    False -> Error(calibration.BadCalibration)
    True ->
      case score.valid_unit_interval(probs) {
        False -> Error(calibration.BadProbs)
        True ->
          case cal.n_labels > 0 && list.length(probs) != cal.n_labels {
            True ->
              Error(calibration.LabelCountMismatch(
                expected: cal.n_labels,
                actual: list.length(probs),
              ))
            False ->
              case cal.mass <. 1.0 -. cal.alpha {
                True -> Error(calibration.InsufficientMass)
                False -> Ok(Nil)
              }
          }
      }
  }
}

fn valid_calibration(cal: calibration.Calibration) -> Bool {
  score.is_finite(cal.alpha)
  && cal.alpha >. 0.0
  && cal.alpha <. 1.0
  && score.is_finite(cal.threshold)
  && cal.threshold >=. 0.0
  && cal.threshold <=. 1.0
  && score.is_finite(cal.mass)
  && cal.mass >=. 0.0
  && cal.mass <=. 1.0
  && cal.n_labels >= 0
}

fn collect(
  probs: List(Float),
  idx: Int,
  acc: List(Int),
  keep: fn(Float) -> Bool,
) -> List(Int) {
  case probs {
    [] -> list.reverse(acc)
    [p, ..rest] ->
      case keep(p) {
        True -> collect(rest, idx + 1, [idx, ..acc], keep)
        False -> collect(rest, idx + 1, acc, keep)
      }
  }
}

fn collect_aps(
  all: List(Float),
  rest: List(Float),
  idx: Int,
  acc: List(Int),
  threshold: Float,
) -> List(Int) {
  case rest {
    [] -> list.reverse(acc)
    [_, ..tail] ->
      case score.aps(all, idx) <=. threshold {
        True -> collect_aps(all, tail, idx + 1, [idx, ..acc], threshold)
        False -> collect_aps(all, tail, idx + 1, acc, threshold)
      }
  }
}

fn finish(set: List(Int)) -> Decision {
  case set {
    [only] -> Accept(only)
    _ -> Abstain(set)
  }
}
