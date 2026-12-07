import gleam/float
import gleam/int
import gleam/io
import gleam/list
import gleam/string
import qhat
import qhat/calibration
import qhat/gate

const labels = 6

const alpha = 0.1

const pairs = [
  #("STEM", "humanities", 2499, 2499),
  #("STEM", "social sciences", 2499, 2497),
  #("STEM", "other", 2499, 2500),
  #("humanities", "STEM", 2499, 2499),
  #("humanities", "social sciences", 2499, 2497),
  #("humanities", "other", 2499, 2500),
  #("social sciences", "STEM", 2497, 2499),
  #("social sciences", "humanities", 2497, 2499),
  #("social sciences", "other", 2497, 2500),
  #("other", "STEM", 2500, 2499),
  #("other", "humanities", 2500, 2499),
  #("other", "social sciences", 2500, 2497),
]

type Item =
  #(List(Float), Int)

@external(erlang, "bench_ffi", "monotonic_time_ms")
fn monotonic_time_ms() -> Int

@external(erlang, "bench_ffi", "monotonic_time_us")
fn monotonic_time_us() -> Int

pub fn main() {
  run_pairs(pairs, 1, 0, 0)
  run_scale([6, 64, 256, 1024, 4096])
}

fn run_pairs(
  remaining: List(#(String, String, Int, Int)),
  index: Int,
  max_fit_ms: Int,
  max_decide_ms: Int,
) -> Nil {
  case remaining {
    [] ->
      io.println(
        "summary max_fit_ms="
        <> int.to_string(max_fit_ms)
        <> " max_decide_ms="
        <> int.to_string(max_decide_ms),
      )
    [pair, ..rest] -> {
      let #(fit_ms, decide_ms) = run_pair(pair, index)
      run_pairs(
        rest,
        index + 1,
        larger(max_fit_ms, fit_ms),
        larger(max_decide_ms, decide_ms),
      )
    }
  }
}

fn larger(a: Int, b: Int) -> Int {
  case a > b {
    True -> a
    False -> b
  }
}

fn run_pair(pair: #(String, String, Int, Int), index: Int) -> #(Int, Int) {
  let #(cal_name, test_name, pair_n_cal, pair_n_test) = pair
  let generation_start = monotonic_time_ms()
  let seed = 987_654_321 + index * 1_000_003
  let #(cal_items, seed1) = gen_items(pair_n_cal, labels, seed)
  let #(test_items, _) = gen_items(pair_n_test, labels, seed1)
  let cal_scores = list.map(cal_items, fn(i) { qhat.lac(i.0, i.1) })
  let test_probs = list.map(test_items, fn(i) { i.0 })
  let generation_ms = monotonic_time_ms() - generation_start
  let fit_start = monotonic_time_ms()
  case qhat.fit(cal_scores, qhat.uniform(pair_n_cal), alpha) {
    Error(_) -> {
      let fit_ms = monotonic_time_ms() - fit_start
      io.println(
        "pair="
        <> int.to_string(index)
        <> " cal="
        <> cal_name
        <> " test="
        <> test_name
        <> " n_cal="
        <> int.to_string(pair_n_cal)
        <> " n_test="
        <> int.to_string(pair_n_test)
        <> " generation_ms="
        <> int.to_string(generation_ms)
        <> " fit_ms="
        <> int.to_string(fit_ms)
        <> " fit_refused=true decide_ms=0 threshold=none accept=0 abstain=0 refused=0",
      )
      #(fit_ms, 0)
    }
    Ok(cal) -> {
      let fit_ms = monotonic_time_ms() - fit_start
      let decide_start = monotonic_time_ms()
      let #(accept, abstain, refused) =
        list.fold(test_probs, #(0, 0, 0), fn(counts, probs) {
          case qhat.decide(cal, probs) {
            gate.Accept(_) -> #(counts.0 + 1, counts.1, counts.2)
            gate.Abstain(_) -> #(counts.0, counts.1 + 1, counts.2)
            gate.Refused(_) -> #(counts.0, counts.1, counts.2 + 1)
          }
        })
      let decide_ms = monotonic_time_ms() - decide_start
      io.println(
        "pair="
        <> int.to_string(index)
        <> " cal="
        <> cal_name
        <> " test="
        <> test_name
        <> " n_cal="
        <> int.to_string(pair_n_cal)
        <> " n_test="
        <> int.to_string(pair_n_test)
        <> " generation_ms="
        <> int.to_string(generation_ms)
        <> " fit_ms="
        <> int.to_string(fit_ms)
        <> " decide_ms="
        <> int.to_string(decide_ms)
        <> " threshold="
        <> float.to_string(calibration.threshold(cal))
        <> " accept="
        <> int.to_string(accept)
        <> " abstain="
        <> int.to_string(abstain)
        <> " refused="
        <> int.to_string(refused),
      )
      #(fit_ms, decide_ms)
    }
  }
}

fn run_scale(ks: List(Int)) -> Nil {
  case ks {
    [] -> Nil
    [k, ..rest] -> {
      run_scale_k(k)
      run_scale(rest)
    }
  }
}

fn run_scale_k(k: Int) -> Nil {
  let n_cal = 500
  let n_test = 200
  let seed = 987_654_321 + k * 7919
  let #(cal_items, seed1) = gen_items(n_cal, k, seed)
  let #(test_items, _) = gen_items(n_test, k, seed1)
  let cal_scores = list.map(cal_items, fn(i) { qhat.lac(i.0, i.1) })
  let test_probs = list.map(test_items, fn(i) { i.0 })
  let config =
    calibration.Config(
      alpha: alpha,
      n_min: 200,
      n_eff_min: calibration.default_n_eff_min(alpha),
      n_labels: k,
    )
  let fit_start_us = monotonic_time_us()
  case qhat.fit_with_config(config, cal_scores, qhat.uniform(n_cal)) {
    Error(_) -> {
      let fit_ms = int.to_float(monotonic_time_us() - fit_start_us) /. 1000.0
      io.println(scale_line(
        k,
        n_cal,
        n_test,
        fit_ms,
        0.0,
        0.0,
        0.0,
        0.0,
        zero_counts(),
        zero_counts(),
      ))
    }
    Ok(cal) -> {
      let fit_ms = int.to_float(monotonic_time_us() - fit_start_us) /. 1000.0
      let lac_start_us = monotonic_time_us()
      let lac_counts = fold_decide(test_probs, fn(p) { qhat.decide(cal, p) })
      let lac_total_us = monotonic_time_us() - lac_start_us
      let aps_start_us = monotonic_time_us()
      let aps_counts =
        fold_decide(test_probs, fn(p) { qhat.decide_aps(cal, p) })
      let aps_total_us = monotonic_time_us() - aps_start_us
      let lac_us = int.to_float(lac_total_us) /. int.to_float(n_test)
      let aps_us = int.to_float(aps_total_us) /. int.to_float(n_test)
      let lac_dps = decisions_per_sec(n_test, lac_total_us)
      let aps_dps = decisions_per_sec(n_test, aps_total_us)
      io.println(scale_line(
        k,
        n_cal,
        n_test,
        fit_ms,
        lac_us,
        aps_us,
        lac_dps,
        aps_dps,
        lac_counts,
        aps_counts,
      ))
    }
  }
}

fn decisions_per_sec(n: Int, total_us: Int) -> Float {
  case total_us {
    0 -> 0.0
    _ -> int.to_float(n) *. 1_000_000.0 /. int.to_float(total_us)
  }
}

fn zero_counts() -> #(Int, Int, Int, Int) {
  #(0, 0, 0, 0)
}

fn fold_decide(
  probs: List(List(Float)),
  decide: fn(List(Float)) -> gate.Decision,
) -> #(Int, Int, Int, Int) {
  list.fold(probs, #(0, 0, 0, 0), fn(counts, p) {
    case decide(p) {
      gate.Accept(idx) -> #(
        counts.0 + idx + 1,
        counts.1 + 1,
        counts.2,
        counts.3,
      )
      gate.Abstain(set) -> #(
        counts.0 + set_checksum(set),
        counts.1,
        counts.2 + 1,
        counts.3,
      )
      gate.Refused(_) -> #(counts.0, counts.1, counts.2, counts.3 + 1)
    }
  })
}

fn set_checksum(set: List(Int)) -> Int {
  list.fold(set, 0, fn(a, i) { a + i + 1 })
}

fn scale_line(
  k: Int,
  n_cal: Int,
  n_test: Int,
  fit_ms: Float,
  lac_us: Float,
  aps_us: Float,
  lac_dps: Float,
  aps_dps: Float,
  lac_counts: #(Int, Int, Int, Int),
  aps_counts: #(Int, Int, Int, Int),
) -> String {
  string.concat([
    "scale k=",
    int.to_string(k),
    " n_cal=",
    int.to_string(n_cal),
    " n_test=",
    int.to_string(n_test),
    " fit_ms=",
    float.to_string(fit_ms),
    " decide_lac_us=",
    float.to_string(lac_us),
    " decide_aps_us=",
    float.to_string(aps_us),
    " lac_decisions_per_sec=",
    float.to_string(lac_dps),
    " aps_decisions_per_sec=",
    float.to_string(aps_dps),
    " lac_checksum=",
    int.to_string(lac_counts.0),
    " aps_checksum=",
    int.to_string(aps_counts.0),
    " lac_accept=",
    int.to_string(lac_counts.1),
    " lac_abstain=",
    int.to_string(lac_counts.2),
    " lac_refused=",
    int.to_string(lac_counts.3),
    " aps_accept=",
    int.to_string(aps_counts.1),
    " aps_abstain=",
    int.to_string(aps_counts.2),
    " aps_refused=",
    int.to_string(aps_counts.3),
  ])
}

fn gen_items(count: Int, k: Int, seed: Int) -> #(List(Item), Int) {
  gen_items_go(count, k, seed, [])
}

fn gen_items_go(
  count: Int,
  k: Int,
  seed: Int,
  acc: List(Item),
) -> #(List(Item), Int) {
  case count <= 0 {
    True -> #(list.reverse(acc), seed)
    False -> {
      let #(raw, seed1) = gen_probs(k, seed, [])
      let probs = normalize(raw)
      let top = argmax(probs)
      let #(seed2, flip) = next_float(seed1)
      let label = case flip <. 0.15 {
        True -> { top + 1 } % k
        False -> top
      }
      gen_items_go(count - 1, k, seed2, [#(probs, label), ..acc])
    }
  }
}

fn gen_probs(count: Int, seed: Int, acc: List(Float)) -> #(List(Float), Int) {
  case count <= 0 {
    True -> #(list.reverse(acc), seed)
    False -> {
      let #(seed1, value) = next_float(seed)
      gen_probs(count - 1, seed1, [0.02 +. value *. value, ..acc])
    }
  }
}

fn next_float(seed: Int) -> #(Int, Float) {
  let product = seed * 48_271
  let next = product % 2_147_483_647
  #(next, int.to_float(next) /. 2_147_483_647.0)
}

fn normalize(probs: List(Float)) -> List(Float) {
  let total = list.fold(probs, 0.0, fn(a, p) { a +. p })
  list.map(probs, fn(p) { p /. total })
}

fn argmax(probs: List(Float)) -> Int {
  argmax_go(probs, 0, 0, -1.0)
}

fn argmax_go(
  probs: List(Float),
  index: Int,
  best_index: Int,
  best: Float,
) -> Int {
  case probs {
    [] -> best_index
    [p, ..rest] ->
      case p >. best {
        True -> argmax_go(rest, index + 1, index, p)
        False -> argmax_go(rest, index + 1, best_index, best)
      }
  }
}
