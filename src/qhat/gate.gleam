import gleam/float
import gleam/int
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
      let cutoff = 1.0 -. calibration.threshold(cal)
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
    Ok(_) -> finish(aps_set(probs, calibration.threshold(cal)))
  }
}

fn check(
  cal: calibration.Calibration,
  probs: List(Float),
) -> Result(Nil, calibration.Refusal) {
  case score.valid_unit_interval(probs) {
    False -> Error(calibration.BadProbs)
    True ->
      case
        calibration.n_labels(cal) > 0
        && list.length(probs) != calibration.n_labels(cal)
      {
        True ->
          Error(calibration.LabelCountMismatch(
            expected: calibration.n_labels(cal),
            actual: list.length(probs),
          ))
        False -> Ok(Nil)
      }
  }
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

fn aps_set(probs: List(Float), threshold: Float) -> List(Int) {
  let indexed = list.index_map(probs, fn(p, idx) { #(p, idx) })
  let descending =
    list.reverse(list.sort(indexed, fn(a, b) { float.compare(a.0, b.0) }))
  let scored = assign_aps(descending, 0.0, [])
  let by_index = list.sort(scored, fn(a, b) { int.compare(a.0, b.0) })
  list.filter_map(by_index, fn(item) {
    let #(idx, value) = item
    case value <=. threshold {
      True -> Ok(idx)
      False -> Error(Nil)
    }
  })
}

fn assign_aps(
  sorted: List(#(Float, Int)),
  before: Float,
  acc: List(#(Int, Float)),
) -> List(#(Int, Float)) {
  case sorted {
    [] -> acc
    [#(p, idx), ..rest] -> {
      let #(group, rest2, group_sum) = take_ties(rest, p, [#(p, idx)], p)
      let cumulative = before +. group_sum
      let acc2 =
        list.fold(group, acc, fn(a, item) { [#(item.1, cumulative), ..a] })
      assign_aps(rest2, cumulative, acc2)
    }
  }
}

fn take_ties(
  rest: List(#(Float, Int)),
  p: Float,
  group: List(#(Float, Int)),
  sum: Float,
) -> #(List(#(Float, Int)), List(#(Float, Int)), Float) {
  case rest {
    [] -> #(group, [], sum)
    [#(q, idx), ..tail] ->
      case q == p {
        True -> take_ties(tail, p, [#(q, idx), ..group], sum +. q)
        False -> #(group, rest, sum)
      }
  }
}

fn finish(set: List(Int)) -> Decision {
  case set {
    [only] -> Accept(only)
    _ -> Abstain(set)
  }
}
