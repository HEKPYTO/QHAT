import gleam/float
import gleam/int
import gleam/io
import gleam/list
import qhat
import qhat/gate

const labels = 6

const n_cal = 2500

const n_test = 2500

const alpha = 0.1

const iterations = 5

type Item =
  #(List(Float), Int)

@external(erlang, "bench_ffi", "monotonic_time_ms")
fn monotonic_time_ms() -> Int

pub fn main() {
  let start = monotonic_time_ms()
  let #(cal_items, seed) = gen_items(n_cal, 987_654_321)
  let #(test_items, _) = gen_items(n_test, seed)
  let cal_scores = list.map(cal_items, fn(i) { qhat.lac(i.0, i.1) })
  let generation_ms = monotonic_time_ms() - start
  let test_probs = list.map(test_items, fn(i) { i.0 })
  io.println(
    "workload labels="
    <> int.to_string(labels)
    <> " n_cal="
    <> int.to_string(list.length(cal_scores))
    <> " n_test="
    <> int.to_string(n_test)
    <> " alpha="
    <> float.to_string(alpha),
  )
  io.println("generation_ms=" <> int.to_string(generation_ms))
  bench_loop(iterations, 1, cal_scores, test_probs)
}

fn bench_loop(
  remaining: Int,
  iteration: Int,
  cal_scores: List(Float),
  test_probs: List(List(Float)),
) -> Nil {
  case remaining <= 0 {
    True -> Nil
    False -> {
      run_iteration(iteration, cal_scores, test_probs)
      bench_loop(remaining - 1, iteration + 1, cal_scores, test_probs)
    }
  }
}

fn run_iteration(
  iteration: Int,
  cal_scores: List(Float),
  test_probs: List(List(Float)),
) -> Nil {
  let fit_start = monotonic_time_ms()
  case qhat.fit(cal_scores, qhat.uniform(n_cal), alpha) {
    Error(_) -> {
      let fit_ms = monotonic_time_ms() - fit_start
      io.println(
        "iteration="
        <> int.to_string(iteration)
        <> " fit_ms="
        <> int.to_string(fit_ms)
        <> " fit_refused=true decide_ms=0 threshold=none accept=0 abstain=0 refused=0",
      )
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
        "iteration="
        <> int.to_string(iteration)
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
