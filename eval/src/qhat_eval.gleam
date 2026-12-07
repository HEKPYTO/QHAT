import cp
import est_weights
import ffi
import gleam/bit_array
import gleam/dict
import gleam/float
import gleam/int
import gleam/io
import gleam/list
import gleam/string
import mmlu
import pickle_scan

pub type Item {
  Item(
    id: Int,
    subject: String,
    category: String,
    answer: Int,
    logits: List(Float),
  )
}

pub type PairResult {
  PairResult(
    cal: String,
    test_cat: String,
    dropped: Bool,
    n_cal: Int,
    n_test: Int,
    plain_cov: Float,
    plain_size: Float,
    strict_cov: Float,
    strict_size: Float,
    answer_cov: Float,
    answer_size: Float,
    scorebin_cov: Float,
    scorebin_size: Float,
    est_cov: Float,
    est_size: Float,
    est_neff: Float,
    est_lambda: Float,
    est_mass: Float,
  )
}

pub fn main() -> Nil {
  let pkl_path = pickle_path()
  io.println(string.concat(["pickle_path=", pkl_path]))
  case ffi.read_file("data/mmlu_10k.json") {
    Ok(json_bytes) -> {
      case ffi.read_file(pkl_path) {
        Ok(pkl_bytes) -> run(json_bytes, pkl_bytes)
        Error(e) -> {
          io.println("ERROR read pickle: " <> e)
          ffi.halt(1)
        }
      }
    }
    Error(e) -> {
      io.println("ERROR read mmlu json: " <> e)
      ffi.halt(1)
    }
  }
}

fn pickle_path() -> String {
  case ffi.getenv("QHAT_PKL") {
    Ok("") -> "data/Llama-2-7b-hf_mmlu_10k_base_icl1.pkl"
    Ok(path) -> path
    Error(_) -> "data/Llama-2-7b-hf_mmlu_10k_base_icl1.pkl"
  }
}

fn run(json_bytes: BitArray, pkl_bytes: BitArray) -> Nil {
  case bit_array.to_string(json_bytes) {
    Ok(text) -> {
      case mmlu.parse(text) {
        Ok(raws) -> {
          case pickle_scan.parse_items(pkl_bytes) {
            Ok(pairs) -> proceed(raws, pairs)
            Error(e) -> {
              io.println("ERROR pickle parse: " <> e)
              ffi.halt(1)
            }
          }
        }
        Error(e) -> {
          io.println("ERROR mmlu parse: " <> e)
          ffi.halt(1)
        }
      }
    }
    Error(_) -> {
      io.println("ERROR mmlu json is not utf8")
      ffi.halt(1)
    }
  }
}

fn proceed(raws: List(mmlu.Raw), pairs: List(#(Int, List(Float)))) -> Nil {
  io.println(
    "rows mmlu="
    <> int.to_string(list.length(raws))
    <> " pickle="
    <> int.to_string(list.length(pairs)),
  )
  case build_items(raws, pairs, 0, []) {
    Ok(items) -> {
      case validate_items(items) {
        Ok(Nil) -> {
          case write_jsonl(items) {
            Ok(Nil) -> {
              let kept = exclude(items)
              io.println(
                "rows after excluding indices 1,3,5,7,9: "
                <> int.to_string(list.length(kept)),
              )
              print_softmax_check(kept)
              let cats = ["STEM", "humanities", "social sciences", "other"]
              let est_map = load_est_weights()
              let results = pairs_go(cats, cats, kept, est_map, [])
              print_summary(list.reverse(results))
            }
            Error(e) -> {
              io.println("ERROR jsonl: " <> e)
              ffi.halt(1)
            }
          }
        }
        Error(e) -> {
          io.println("ERROR validate: " <> e)
          ffi.halt(1)
        }
      }
    }
    Error(e) -> {
      io.println("ERROR join: " <> e)
      ffi.halt(1)
    }
  }
}

fn load_est_weights() -> dict.Dict(est_weights.Key, Float) {
  case ffi.getenv("QHAT_EST_WEIGHTS") {
    Ok("none") -> {
      io.println("estimated weights disabled: QHAT_EST_WEIGHTS=none")
      dict.new()
    }
    Ok("") -> load_est_weights_from("data/estimated_weights.jsonl")
    Ok(path) -> load_est_weights_from(path)
    Error(_) -> load_est_weights_from("data/estimated_weights.jsonl")
  }
}

fn load_est_weights_from(path: String) -> dict.Dict(est_weights.Key, Float) {
  case ffi.read_file(path) {
    Ok(bytes) -> {
      case bit_array.to_string(bytes) {
        Ok(text) -> {
          case est_weights.parse(text) {
            Ok(map) -> {
              io.println(
                "estimated weights rows=" <> int.to_string(dict.size(map)),
              )
              map
            }
            Error(e) -> {
              io.println("ERROR estimated weights parse: " <> e)
              ffi.halt(1)
              dict.new()
            }
          }
        }
        Error(_) -> {
          io.println("ERROR estimated weights not utf8")
          ffi.halt(1)
          dict.new()
        }
      }
    }
    Error(e) ->
      case e == "enoent" {
        True -> {
          io.println("estimated weights not loaded: " <> e)
          dict.new()
        }
        False -> {
          io.println("ERROR read estimated weights: " <> e)
          ffi.halt(1)
          dict.new()
        }
      }
  }
}

fn build_items(
  raws: List(mmlu.Raw),
  pairs: List(#(Int, List(Float))),
  want_id: Int,
  acc: List(Item),
) -> Result(List(Item), String) {
  case raws {
    [] -> {
      case pairs {
        [] -> Ok(list.reverse(acc))
        _ -> Error("pickle has more rows than mmlu")
      }
    }
    [raw, ..raw_rest] -> {
      case pairs {
        [] -> Error("mmlu has more rows than pickle")
        [#(pid, logits), ..pair_rest] -> {
          case raw.id == pid && pid == want_id {
            True -> {
              let item =
                Item(
                  id: raw.id,
                  subject: raw.subject,
                  category: raw.category,
                  answer: raw.answer,
                  logits: logits,
                )
              build_items(raw_rest, pair_rest, want_id + 1, [item, ..acc])
            }
            False -> Error("id sequence mismatch while joining")
          }
        }
      }
    }
  }
}

fn validate_items(items: List(Item)) -> Result(Nil, String) {
  case list.length(items) == 10_000 {
    True -> validate_len(items)
    False -> Error("expected 10000 joined rows")
  }
}

fn validate_len(items: List(Item)) -> Result(Nil, String) {
  case items {
    [] -> Ok(Nil)
    [item, ..rest] -> {
      case list.length(item.logits) == 6 {
        True -> validate_len(rest)
        False -> Error("logits row is not length 6")
      }
    }
  }
}

fn write_jsonl(items: List(Item)) -> Result(Nil, String) {
  case jsonl_lines(items, []) {
    Ok(lines_rev) -> {
      let text = string.join(list.reverse(lines_rev), "\n") <> "\n"
      ffi.write_file("data/converted.jsonl", bit_array.from_string(text))
    }
    Error(e) -> Error(e)
  }
}

fn jsonl_lines(
  items: List(Item),
  acc: List(String),
) -> Result(List(String), String) {
  case items {
    [] -> Ok(acc)
    [item, ..rest] -> {
      case
        string.contains(item.subject, "\"")
        || string.contains(item.subject, "\\")
      {
        True -> Error("unsafe subject string")
        False -> {
          let nums = string.join(list.map(item.logits, float.to_string), ", ")
          let line =
            "{\"id\": "
            <> int.to_string(item.id)
            <> ", \"subject\": \""
            <> item.subject
            <> "\", \"logits\": ["
            <> nums
            <> "]}"
          jsonl_lines(rest, [line, ..acc])
        }
      }
    }
  }
}

fn exclude(items: List(Item)) -> List(Item) {
  list.filter(items, fn(item) { !list.contains([1, 3, 5, 7, 9], item.id) })
}

fn print_softmax_check(items: List(Item)) -> Nil {
  let worst =
    list.fold(items, 0.0, fn(a, item) {
      let probs = cp.softmax(item.logits)
      let total = list.fold(probs, 0.0, fn(x, y) { x +. y })
      float_max(a, float_abs(total -. 1.0))
    })
  io.println("softmax max abs sum deviation: " <> fmt(worst, 6))
}

fn float_abs(x: Float) -> Float {
  case x >=. 0.0 {
    True -> x
    False -> 0.0 -. x
  }
}

fn float_max(a: Float, b: Float) -> Float {
  case a >=. b {
    True -> a
    False -> b
  }
}

fn pairs_go(
  cal_cats: List(String),
  all_cats: List(String),
  items: List(Item),
  est_map: dict.Dict(est_weights.Key, Float),
  acc: List(PairResult),
) -> List(PairResult) {
  case cal_cats {
    [] -> acc
    [cal, ..rest] -> {
      let acc2 = inner_go(all_cats, cal, items, est_map, acc)
      pairs_go(rest, all_cats, items, est_map, acc2)
    }
  }
}

fn inner_go(
  test_cats: List(String),
  cal: String,
  items: List(Item),
  est_map: dict.Dict(est_weights.Key, Float),
  acc: List(PairResult),
) -> List(PairResult) {
  case test_cats {
    [] -> acc
    [tcat, ..rest] -> {
      case cal == tcat {
        True -> inner_go(rest, cal, items, est_map, acc)
        False -> {
          let result = evaluate_pair(cal, tcat, items, est_map)
          inner_go(rest, cal, items, est_map, [result, ..acc])
        }
      }
    }
  }
}

fn lookup_est(
  map: dict.Dict(est_weights.Key, Float),
  pair: String,
  id: Int,
) -> Float {
  case dict.get(map, est_weights.Key(pair: pair, id: id)) {
    Ok(w) -> w
    Error(_) -> 0.0
  }
}

fn in_category(items: List(Item), cat: String) -> List(Item) {
  list.filter(items, fn(item) { item.category == cat })
}

fn evaluate_pair(
  cal_cat: String,
  test_cat: String,
  items: List(Item),
  est_map: dict.Dict(est_weights.Key, Float),
) -> PairResult {
  let cal_items = in_category(items, cal_cat)
  let test_items = in_category(items, test_cat)
  let n_cal = list.length(cal_items)
  let n_test = list.length(test_items)
  case n_test < 1000 {
    True -> {
      io.println(
        "DROP "
        <> cal_cat
        <> " -> "
        <> test_cat
        <> " n_cal="
        <> int.to_string(n_cal)
        <> " n_test="
        <> int.to_string(n_test)
        <> " reason=n_test_below_1000",
      )
      PairResult(
        cal: cal_cat,
        test_cat: test_cat,
        dropped: True,
        n_cal: n_cal,
        n_test: n_test,
        plain_cov: 0.0,
        plain_size: 0.0,
        strict_cov: 0.0,
        strict_size: 0.0,
        answer_cov: 0.0,
        answer_size: 0.0,
        scorebin_cov: 0.0,
        scorebin_size: 0.0,
        est_cov: 0.0,
        est_size: 0.0,
        est_neff: 0.0,
        est_lambda: 0.0,
        est_mass: 0.0,
      )
    }
    False -> evaluate_full(cal_cat, test_cat, cal_items, test_items, est_map)
  }
}

fn evaluate_full(
  cal_cat: String,
  test_cat: String,
  cal_items: List(Item),
  test_items: List(Item),
  est_map: dict.Dict(est_weights.Key, Float),
) -> PairResult {
  let cal_probs = list.map(cal_items, fn(i) { cp.softmax(i.logits) })
  let cal_scores =
    list.map(
      list.zip(cal_probs, list.map(cal_items, fn(i) { i.answer })),
      fn(p) { cp.lac(p.0, p.1) },
    )
  let cal_points =
    list.map(list.zip(cal_items, cal_scores), fn(p) {
      cp.CalPoint(score: p.1, subject: p.0.subject, answer: p.0.answer)
    })
  let test_probs = list.map(test_items, fn(i) { cp.softmax(i.logits) })
  let test_labels = list.map(test_items, fn(i) { i.answer })
  let test_scores =
    list.map(list.zip(test_probs, test_labels), fn(p) { cp.lac(p.0, p.1) })
  let n_cal = list.length(cal_items)
  let n_test = list.length(test_items)
  let cal_subjects = list.map(cal_items, fn(i) { i.subject })
  let test_subjects = list.map(test_items, fn(i) { i.subject })
  let cal_answers = list.map(cal_items, fn(i) { i.answer })
  let test_answers = list.map(test_items, fn(i) { i.answer })
  let plain =
    cp.evaluate(
      cal_points,
      cp.uniform_weights(n_cal),
      test_probs,
      test_labels,
      0.1,
      6,
    )
  let strict =
    cp.evaluate(
      cal_points,
      cp.subject_oracle_weights(
        cal_subjects,
        cp.count_subjects(cal_subjects),
        cp.count_subjects(test_subjects),
      ),
      test_probs,
      test_labels,
      0.1,
      6,
    )
  let answer_oracle =
    cp.evaluate(
      cal_points,
      cp.answer_oracle_weights(
        cal_answers,
        cp.count_answers(cal_answers),
        cp.count_answers(test_answers),
      ),
      test_probs,
      test_labels,
      0.1,
      6,
    )
  let scorebin =
    cp.evaluate(
      cal_points,
      cp.score_bin_weights(cal_scores, test_scores),
      test_probs,
      test_labels,
      0.1,
      6,
    )
  let pair_key = cal_cat <> "->" <> test_cat
  let est_weight_list =
    list.map(cal_items, fn(i) { lookup_est(est_map, pair_key, i.id) })
  let est_missing =
    list.fold(cal_items, 0, fn(a, i) {
      case dict.get(est_map, est_weights.Key(pair: pair_key, id: i.id)) {
        Ok(_) -> a
        Error(_) -> a + 1
      }
    })
  case est_missing > 0 {
    True ->
      io.println(
        "estimated weights missing "
        <> pair_key
        <> " count="
        <> int.to_string(est_missing),
      )
    False -> Nil
  }
  let est_available = est_missing == 0
  let estimated = case est_available {
    True ->
      cp.evaluate(cal_points, est_weight_list, test_probs, test_labels, 0.1, 6)
    False -> #(0.0 -. 1.0, 0.0 -. 1.0)
  }
  let est_stats = case est_available {
    True -> cp.weight_stats(est_weight_list)
    False -> #(0.0 -. 1.0, 0.0 -. 1.0, 0.0 -. 1.0)
  }
  io.println(
    "PAIR "
    <> cal_cat
    <> " -> "
    <> test_cat
    <> " n_cal="
    <> int.to_string(n_cal)
    <> " n_test="
    <> int.to_string(n_test)
    <> " plain_cov="
    <> fmt(plain.0, 4)
    <> " plain_size="
    <> fmt(plain.1, 4)
    <> " strict_oracle_cov="
    <> fmt(strict.0, 4)
    <> " strict_oracle_size="
    <> fmt(strict.1, 4)
    <> " answer_oracle_cov="
    <> fmt(answer_oracle.0, 4)
    <> " answer_oracle_size="
    <> fmt(answer_oracle.1, 4)
    <> " scorebin_oracle_cov="
    <> fmt(scorebin.0, 4)
    <> " scorebin_oracle_size="
    <> fmt(scorebin.1, 4)
    <> " est_cov="
    <> fmt_optional(estimated.0, 4, est_available)
    <> " est_size="
    <> fmt_optional(estimated.1, 4, est_available)
    <> " est_neff="
    <> fmt_optional(est_stats.0, 1, est_available)
    <> " est_lambda="
    <> fmt_optional(est_stats.1, 4, est_available)
    <> " est_mass="
    <> fmt_optional(est_stats.2, 4, est_available),
  )
  PairResult(
    cal: cal_cat,
    test_cat: test_cat,
    dropped: False,
    n_cal: n_cal,
    n_test: n_test,
    plain_cov: plain.0,
    plain_size: plain.1,
    strict_cov: strict.0,
    strict_size: strict.1,
    answer_cov: answer_oracle.0,
    answer_size: answer_oracle.1,
    scorebin_cov: scorebin.0,
    scorebin_size: scorebin.1,
    est_cov: estimated.0,
    est_size: estimated.1,
    est_neff: est_stats.0,
    est_lambda: est_stats.1,
    est_mass: est_stats.2,
  )
}

fn print_summary(results: List(PairResult)) -> Nil {
  let kept = list.filter(results, fn(r) { !r.dropped })
  let all_plain_ge89 =
    list.fold(kept, True, fn(a, r) { a && r.plain_cov >=. 0.89 })
  let any_pass =
    list.fold(kept, False, fn(a, r) {
      a || pass_pair(r.plain_cov, r.plain_size, r.strict_cov, r.strict_size)
    })
  let any_pass_answer =
    list.fold(kept, False, fn(a, r) {
      a || pass_pair(r.plain_cov, r.plain_size, r.answer_cov, r.answer_size)
    })
  let any_pass_scorebin =
    list.fold(kept, False, fn(a, r) {
      a || pass_pair(r.plain_cov, r.plain_size, r.scorebin_cov, r.scorebin_size)
    })
  let strict_lift_lt2_all =
    list.fold(kept, True, fn(a, r) { a && r.strict_cov -. r.plain_cov <. 0.02 })
  let strict_inflation_any =
    list.fold(kept, False, fn(a, r) {
      a || r.strict_size >. r.plain_size *. 1.2
    })
  io.println("pairs_evaluated=" <> int.to_string(list.length(kept)))
  io.println("criterion1_plain_ge89_all=" <> bool_str(all_plain_ge89))
  io.println("criterion2_strict_lift_lt2_all=" <> bool_str(strict_lift_lt2_all))
  io.println(
    "criterion3_strict_inflation_gt20_any=" <> bool_str(strict_inflation_any),
  )
  io.println("pass_any_strict_oracle=" <> bool_str(any_pass))
  io.println("pass_any_answer_oracle=" <> bool_str(any_pass_answer))
  io.println("pass_any_scorebin_oracle=" <> bool_str(any_pass_scorebin))
  case any_pass {
    True -> io.println("VERDICT PASS strict_oracle_repaired_a_pair")
    False -> io.println("VERDICT KILL strict_oracle_no_pass_pair")
  }
  let est_results = list.filter(kept, fn(r) { r.est_neff >=. 0.0 })
  let any_pass_est =
    list.fold(est_results, False, fn(a, r) {
      a || pass_pair(r.plain_cov, r.plain_size, r.est_cov, r.est_size)
    })
  io.println("phase05_pass_any_estimated=" <> bool_str(any_pass_est))
  let _ =
    list.fold(est_results, Nil, fn(_, r) {
      case r.plain_cov <. 0.88 && r.plain_size >. 0.0 {
        True ->
          io.println(
            "EST_ELIGIBLE "
            <> r.cal
            <> " -> "
            <> r.test_cat
            <> " plain_cov="
            <> fmt(r.plain_cov, 4)
            <> " est_cov="
            <> fmt(r.est_cov, 4)
            <> " lift_pts="
            <> fmt({ r.est_cov -. r.plain_cov } *. 100.0, 2)
            <> " plain_size="
            <> fmt(r.plain_size, 4)
            <> " est_size="
            <> fmt(r.est_size, 4)
            <> " size_ratio="
            <> fmt(r.est_size /. r.plain_size, 4)
            <> " est_neff="
            <> fmt(r.est_neff, 1)
            <> " est_mass="
            <> fmt(r.est_mass, 4)
            <> " pass="
            <> bool_str(pass_pair(
              r.plain_cov,
              r.plain_size,
              r.est_cov,
              r.est_size,
            )),
          )
        False -> Nil
      }
    })
  case list.length(est_results) == list.length(kept) {
    False ->
      io.println("PHASE05_VERDICT UNVERIFIED estimated_weights_incomplete")
    True ->
      case any_pass_est {
        True -> io.println("PHASE05_VERDICT PASS estimated_repaired_a_pair")
        False -> io.println("PHASE05_VERDICT KILL estimated_no_pass_pair")
      }
  }
}

fn pass_pair(
  plain_cov: Float,
  plain_size: Float,
  cov: Float,
  size: Float,
) -> Bool {
  plain_cov <. 0.88
  && cov >=. 0.88
  && cov <=. 0.92
  && size <=. plain_size *. 1.2
}

fn bool_str(b: Bool) -> String {
  case b {
    True -> "true"
    False -> "false"
  }
}

fn fmt_optional(x: Float, digits: Int, available: Bool) -> String {
  case available {
    True -> fmt(x, digits)
    False -> "unavailable"
  }
}

fn fmt(x: Float, digits: Int) -> String {
  let s = float.to_string(float_abs(x))
  let prefix = case x >=. 0.0 {
    True -> ""
    False -> "-"
  }
  case string.contains(s, "e") {
    True -> prefix <> s
    False -> fmt_decimal(prefix, s, digits)
  }
}

fn fmt_decimal(prefix: String, s: String, digits: Int) -> String {
  case string.split_once(s, ".") {
    Ok(#(whole, frac)) -> {
      let f = string.slice(frac, 0, digits)
      let padded = case list.length(string.to_graphemes(f)) < digits {
        True -> f <> zeros_str(digits - list.length(string.to_graphemes(f)))
        False -> f
      }
      prefix <> whole <> "." <> padded
    }
    Error(_) -> prefix <> s
  }
}

fn zeros_str(n: Int) -> String {
  zeros_go(n, "")
}

fn zeros_go(n: Int, acc: String) -> String {
  case n {
    0 -> acc
    _ -> zeros_go(n - 1, acc <> "0")
  }
}
