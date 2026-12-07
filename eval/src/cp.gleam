// THROWAWAY EVAL SCAFFOLDING for the Phase 0 spike. Not shipped product code.
import gleam/dict
import gleam/float
import gleam/list

pub type CalPoint {
  CalPoint(score: Float, subject: String, answer: Int)
}

pub type Counts {
  Counts(map: dict.Dict(String, Int), total: Int)
}

pub fn softmax(logits: List(Float)) -> List(Float) {
  case logits {
    [] -> []
    [first, ..rest] -> {
      let peak = list.fold(rest, first, fn(a, b) { float_max(a, b) })
      let exps = list.map(logits, fn(x) { float.exponential(x -. peak) })
      let total = list.fold(exps, 0.0, fn(a, b) { a +. b })
      case total == 0.0 {
        True -> list.map(exps, fn(_) { 0.0 })
        False -> list.map(exps, fn(x) { x /. total })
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

pub fn lac(probs: List(Float), label: Int) -> Float {
  case nth(probs, label) {
    Ok(p) -> 1.0 -. p
    Error(_) -> 1.0
  }
}

pub fn nth(items: List(a), idx: Int) -> Result(a, Nil) {
  case items {
    [] -> Error(Nil)
    [first, ..rest] -> {
      case idx {
        0 -> Ok(first)
        _ -> nth(rest, idx - 1)
      }
    }
  }
}

pub fn weighted_quantile(
  pairs: List(#(Float, Float)),
  alpha: Float,
) -> Result(Float, Nil) {
  let total = list.fold(pairs, 0.0, fn(a, p) { a +. p.1 })
  let peak = list.fold(pairs, 0.0, fn(a, p) { float_max(a, p.1) })
  case total <=. 0.0 {
    True -> Error(Nil)
    False -> {
      case total /. { total +. peak } <. 1.0 -. alpha {
        True -> Error(Nil)
        False -> {
          let sorted = list.sort(pairs, fn(a, b) { float.compare(a.0, b.0) })
          walk(sorted, total +. peak, 1.0 -. alpha, 0.0)
        }
      }
    }
  }
}

pub fn weight_stats(weights: List(Float)) -> #(Float, Float, Float) {
  let total = list.fold(weights, 0.0, fn(a, w) { a +. w })
  let peak = list.fold(weights, 0.0, fn(a, w) { float_max(a, w) })
  let sq_total = list.fold(weights, 0.0, fn(a, w) { a +. w *. w })
  case total <=. 0.0 || sq_total <=. 0.0 {
    True -> #(0.0, 0.0, 0.0)
    False -> #(total *. total /. sq_total, peak, total /. { total +. peak })
  }
}

fn walk(
  pairs: List(#(Float, Float)),
  denom: Float,
  level: Float,
  cum_weight: Float,
) -> Result(Float, Nil) {
  case pairs {
    [] -> Error(Nil)
    [#(score, w), ..rest] -> {
      let cum = cum_weight +. w
      case cum /. denom >=. level {
        True -> Ok(score)
        False -> walk(rest, denom, level, cum)
      }
    }
  }
}

pub fn evaluate(
  cal: List(CalPoint),
  weights: List(Float),
  test_probs: List(List(Float)),
  test_labels: List(Int),
  alpha: Float,
  n_labels: Int,
) -> #(Float, Float) {
  let pairs = zip_weights(cal, weights)
  case weighted_quantile(pairs, alpha) {
    Error(_) -> #(1.0, int_to_float(n_labels))
    Ok(q) -> eval_at_q(test_probs, test_labels, q)
  }
}

fn eval_at_q(
  test_probs: List(List(Float)),
  test_labels: List(Int),
  q: Float,
) -> #(Float, Float) {
  let rows = zip_probs(test_probs, test_labels)
  let n = int_to_float(list.length(rows))
  case n == 0.0 {
    True -> #(0.0, 0.0)
    False -> {
      let covered =
        list.fold(rows, 0.0, fn(a, row) {
          case lac(row.0, row.1) <=. q {
            True -> a +. 1.0
            False -> a
          }
        })
      let size_sum =
        list.fold(rows, 0.0, fn(a, row) {
          a +. int_to_float(set_size(row.0, q))
        })
      #(covered /. n, size_sum /. n)
    }
  }
}

fn set_size(probs: List(Float), q: Float) -> Int {
  let threshold = 1.0 -. q
  list.fold(probs, 0, fn(a, p) {
    case p >=. threshold {
      True -> a + 1
      False -> a
    }
  })
}

fn zip_weights(
  cal: List(CalPoint),
  weights: List(Float),
) -> List(#(Float, Float)) {
  zip_weights_go(cal, weights, [])
}

fn zip_weights_go(
  cal: List(CalPoint),
  weights: List(Float),
  acc: List(#(Float, Float)),
) -> List(#(Float, Float)) {
  case cal {
    [] -> list.reverse(acc)
    [point, ..rest] -> {
      case weights {
        [] -> list.reverse(acc)
        [w, ..wrest] -> zip_weights_go(rest, wrest, [#(point.score, w), ..acc])
      }
    }
  }
}

fn zip_probs(
  probs: List(List(Float)),
  labels: List(Int),
) -> List(#(List(Float), Int)) {
  zip_probs_go(probs, labels, [])
}

fn zip_probs_go(
  probs: List(List(Float)),
  labels: List(Int),
  acc: List(#(List(Float), Int)),
) -> List(#(List(Float), Int)) {
  case probs {
    [] -> list.reverse(acc)
    [p, ..prest] -> {
      case labels {
        [] -> list.reverse(acc)
        [label, ..lrest] -> zip_probs_go(prest, lrest, [#(p, label), ..acc])
      }
    }
  }
}

pub fn uniform_weights(n: Int) -> List(Float) {
  uniform_go(n, [])
}

fn uniform_go(n: Int, acc: List(Float)) -> List(Float) {
  case n {
    0 -> acc
    _ -> uniform_go(n - 1, [1.0, ..acc])
  }
}

pub fn count_subjects(subjects: List(String)) -> Counts {
  let map =
    list.fold(subjects, dict.new(), fn(d, s) {
      case dict.get(d, s) {
        Ok(c) -> dict.insert(d, s, c + 1)
        Error(_) -> dict.insert(d, s, 1)
      }
    })
  Counts(map: map, total: list.length(subjects))
}

pub fn subject_oracle_weights(
  cal_subjects: List(String),
  cal_counts: Counts,
  test_counts: Counts,
) -> List(Float) {
  list.map(cal_subjects, fn(s) {
    let test_n = count_or_zero(test_counts.map, s)
    let cal_n = count_or_zero(cal_counts.map, s)
    case cal_n == 0 || test_n == 0 {
      True -> 0.0
      False ->
        { int_to_float(test_n) /. int_to_float(test_counts.total) }
        /. { int_to_float(cal_n) /. int_to_float(cal_counts.total) }
    }
  })
}

pub fn answer_oracle_weights(
  cal_answers: List(Int),
  cal_counts: Counts,
  test_counts: Counts,
) -> List(Float) {
  list.map(cal_answers, fn(a) {
    let key = int_key(a)
    let test_n = count_or_zero(test_counts.map, key)
    let cal_n = count_or_zero(cal_counts.map, key)
    case cal_n == 0 || test_n == 0 {
      True -> 0.0
      False ->
        { int_to_float(test_n) /. int_to_float(test_counts.total) }
        /. { int_to_float(cal_n) /. int_to_float(cal_counts.total) }
    }
  })
}

pub fn count_answers(answers: List(Int)) -> Counts {
  count_subjects(list.map(answers, int_key))
}

fn int_key(n: Int) -> String {
  case n {
    0 -> "0"
    1 -> "1"
    2 -> "2"
    3 -> "3"
    _ -> "other"
  }
}

fn count_or_zero(map: dict.Dict(String, Int), key: String) -> Int {
  case dict.get(map, key) {
    Ok(c) -> c
    Error(_) -> 0
  }
}

pub fn score_bin_weights(
  cal_scores: List(Float),
  test_scores: List(Float),
) -> List(Float) {
  let thresholds = decile_thresholds(cal_scores)
  let cal_bins = list.map(cal_scores, fn(s) { bin_of(s, thresholds) })
  let test_bins = list.map(test_scores, fn(s) { bin_of(s, thresholds) })
  let cal_counts = count_bins(cal_bins, list.length(thresholds) + 1)
  let test_counts = count_bins(test_bins, list.length(thresholds) + 1)
  list.map(cal_bins, fn(b) {
    let cal_n = nth_or_zero(cal_counts, b)
    let test_n = nth_or_zero(test_counts, b)
    case cal_n == 0 || test_n == 0 {
      True -> 0.0
      False ->
        { int_to_float(test_n) /. int_to_float(list.length(test_scores)) }
        /. { int_to_float(cal_n) /. int_to_float(list.length(cal_scores)) }
    }
  })
}

fn decile_thresholds(scores: List(Float)) -> List(Float) {
  let sorted = list.sort(scores, fn(a, b) { float.compare(a, b) })
  let n = list.length(sorted)
  threshold_go(sorted, n, 1, [])
}

fn threshold_go(
  sorted: List(Float),
  n: Int,
  k: Int,
  acc: List(Float),
) -> List(Float) {
  case k {
    10 -> list.reverse(acc)
    _ -> {
      let idx = case n - 1 < k * n / 10 {
        True -> n - 1
        False -> k * n / 10
      }
      case nth(sorted, idx) {
        Ok(v) -> threshold_go(sorted, n, k + 1, [v, ..acc])
        Error(_) -> threshold_go(sorted, n, k + 1, acc)
      }
    }
  }
}

fn bin_of(score: Float, thresholds: List(Float)) -> Int {
  list.fold(thresholds, 0, fn(a, t) {
    case score >=. t {
      True -> a + 1
      False -> a
    }
  })
}

fn count_bins(bins: List(Int), n_bins: Int) -> List(Int) {
  count_bins_go(bins, zeros(n_bins), n_bins)
}

fn count_bins_go(bins: List(Int), acc: List(Int), n_bins: Int) -> List(Int) {
  case bins {
    [] -> acc
    [b, ..rest] -> count_bins_go(rest, inc_at(acc, b, n_bins), n_bins)
  }
}

fn zeros(n: Int) -> List(Int) {
  zeros_go(n, [])
}

fn zeros_go(n: Int, acc: List(Int)) -> List(Int) {
  case n {
    0 -> acc
    _ -> zeros_go(n - 1, [0, ..acc])
  }
}

fn inc_at(items: List(Int), idx: Int, _n: Int) -> List(Int) {
  inc_at_go(items, idx, 0, [])
}

fn inc_at_go(
  items: List(Int),
  idx: Int,
  pos: Int,
  acc: List(Int),
) -> List(Int) {
  case items {
    [] -> list.reverse(acc)
    [first, ..rest] -> {
      case pos == idx {
        True -> append_all(list.reverse(acc), [first + 1, ..rest])
        False -> inc_at_go(rest, idx, pos + 1, [first, ..acc])
      }
    }
  }
}

fn append_all(a: List(Int), b: List(Int)) -> List(Int) {
  case a {
    [] -> b
    [first, ..rest] -> [first, ..append_all(rest, b)]
  }
}

fn nth_or_zero(items: List(Int), idx: Int) -> Int {
  case nth(items, idx) {
    Ok(v) -> v
    Error(_) -> 0
  }
}

fn int_to_float(n: Int) -> Float {
  int_to_float_go(n, 0.0, 1.0)
}

fn int_to_float_go(n: Int, acc: Float, step: Float) -> Float {
  case n <= 0 {
    True -> acc
    False -> int_to_float_go(n - 1, acc +. step, step)
  }
}
