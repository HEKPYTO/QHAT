import gleam/float
import gleam/int
import gleam/io
import gleam/list
import qhat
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

pub fn main() {
  run_pairs(pairs, 1, 0, 0)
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
  let #(cal_items, seed1) = gen_items(pair_n_cal, seed)
  let #(test_items, _) = gen_items(pair_n_test, seed1)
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
        <> float.to_string(cal.threshold)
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

fn gen_items(count: Int, seed: Int) -> #(List(Item), Int) {
  gen_items_go(count, seed, [])
}

fn gen_items_go(count: Int, seed: Int, acc: List(Item)) -> #(List(Item), Int) {
  case count <= 0 {
    True -> #(list.reverse(acc), seed)
    False -> {
      let #(raw, seed1) = gen_probs(labels, seed, [])
      let probs = normalize(raw)
      let top = argmax(probs)
      let #(seed2, flip) = next_float(seed1)
      let label = case flip <. 0.15 {
        True -> { top + 1 } % labels
        False -> top
      }
      gen_items_go(count - 1, seed2, [#(probs, label), ..acc])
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
