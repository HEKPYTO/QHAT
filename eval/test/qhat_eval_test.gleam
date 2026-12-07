// THROWAWAY EVAL SCAFFOLDING for the Phase 0 spike. Not shipped product code.
import cp
import est_weights
import gleam/bit_array
import gleam/dict
import gleam/list
import gleeunit
import mmlu
import pickle_scan

pub fn main() -> Nil {
  gleeunit.main()
}

pub fn softmax_sums_test() {
  let probs = cp.softmax([0.0, 0.0, -1.0])
  let total = list.fold(probs, 0.0, fn(a, b) { a +. b })
  assert total >. 0.999 && total <. 1.001
}

pub fn lac_test() {
  let score = cp.lac([0.7, 0.2, 0.1], 0)
  assert score >. 0.29 && score <. 0.31
}

pub fn uniform_coherence_test() {
  let scores = [0.1, 0.2, 0.3, 0.4, 0.5, 0.6, 0.7, 0.8, 0.9]
  let pairs = zip_scores(scores, cp.uniform_weights(9))
  assert cp.weighted_quantile(pairs, 0.1) == Ok(0.9)
  assert cp.weighted_quantile(pairs, 0.5) == Ok(0.5)
}

pub fn weight_stats_test() {
  let stats = cp.weight_stats(cp.uniform_weights(9))
  assert stats.0 >. 8.99 && stats.0 <. 9.01
  assert stats.1 == 1.0
  assert stats.2 >. 0.899 && stats.2 <. 0.901
  assert cp.weight_stats([0.0, 0.0]) == #(0.0, 0.0, 0.0)
}

pub fn est_weights_parser_test() {
  let text =
    "{\"pair\": \"STEM->other\", \"cal\": \"STEM\", \"test\": \"other\", \"id\": 3, \"weight\": 1.25}\n{\"pair\": \"STEM->other\", \"cal\": \"STEM\", \"test\": \"other\", \"id\": 4, \"weight\": 2.5e-05}\n"
  let assert Ok(map) = est_weights.parse(text)
  assert dict.size(map) == 2
  let assert Ok(w) = dict.get(map, est_weights.Key(pair: "STEM->other", id: 3))
  assert w == 1.25
}

pub fn unbounded_mass_test() {
  let pairs = zip_scores([0.1, 0.2, 0.3, 0.4], cp.uniform_weights(4))
  assert cp.weighted_quantile(pairs, 0.1) == Error(Nil)
}

pub fn scale_invariance_test() {
  let scores = [0.1, 0.2, 0.3, 0.4, 0.5, 0.6, 0.7, 0.8, 0.9]
  let base = [1.0, 2.0, 1.0, 2.0, 1.0, 2.0, 1.0, 2.0, 3.0]
  let scaled = list.map(base, fn(w) { w *. 3.0 })
  let a = cp.weighted_quantile(zip_scores(scores, base), 0.25)
  let b = cp.weighted_quantile(zip_scores(scores, scaled), 0.25)
  assert a == b
}

pub fn subject_oracle_degenerate_test() {
  let cal_subjects = ["college_mathematics", "high_school_mathematics"]
  let test_subjects = ["prehistory", "formal_logic"]
  let weights =
    cp.subject_oracle_weights(
      cal_subjects,
      cp.count_subjects(cal_subjects),
      cp.count_subjects(test_subjects),
    )
  assert weights == [0.0, 0.0]
}

pub fn answer_oracle_test() {
  let cal_answers = [0, 0, 1]
  let test_answers = [0, 1, 1]
  let weights =
    cp.answer_oracle_weights(
      cal_answers,
      cp.count_answers(cal_answers),
      cp.count_answers(test_answers),
    )
  let assert Ok(w0) = cp.nth(weights, 2)
  assert w0 >. 1.99 && w0 <. 2.01
  let assert Ok(w1) = cp.nth(weights, 0)
  assert w1 >. 0.49 && w1 <. 0.51
}

pub fn score_bin_weights_test() {
  let scores = [0.1, 0.2, 0.3, 0.4, 0.5, 0.6, 0.7, 0.8, 0.9]
  let weights = cp.score_bin_weights(scores, scores)
  assert weights == cp.uniform_weights(9)
}

pub fn pickle_fixture_test() {
  let bytes = pickle_fixture()
  let assert Ok(items) = pickle_scan.parse_items(bytes)
  assert list.length(items) == 2
  let assert Ok(first) = cp.nth(items, 0)
  let assert Ok(second) = cp.nth(items, 1)
  assert first.0 == 0
  assert second.0 == 1
  assert list.length(first.1) == 6
  let assert Ok(top) = cp.nth(first.1, 0)
  assert top == 1.0
}

pub fn mmlu_parser_test() {
  let text =
    "[\n  {\n    \"subject\": \"college_mathematics\",\n    \"supcategory\": \"STEM\",\n    \"answer\": \"B\",\n    \"id\": 7\n  },\n  {\n    \"subject\": \"miscellaneous\",\n    \"supcategory\": \"other (business, health, misc.)\",\n    \"answer\": \"A\",\n    \"id\": 8\n  }\n]\n"
  let assert Ok(rows) = mmlu.parse(text)
  assert list.length(rows) == 2
  let assert Ok(first) = cp.nth(rows, 0)
  let assert Ok(second) = cp.nth(rows, 1)
  assert first.category == "STEM"
  assert first.answer == 1
  assert second.category == "other"
}

fn zip_scores(
  scores: List(Float),
  weights: List(Float),
) -> List(#(Float, Float)) {
  zip_scores_go(scores, weights, [])
}

fn zip_scores_go(
  scores: List(Float),
  weights: List(Float),
  acc: List(#(Float, Float)),
) -> List(#(Float, Float)) {
  case scores {
    [] -> list.reverse(acc)
    [s, ..srest] -> {
      case weights {
        [] -> list.reverse(acc)
        [w, ..wrest] -> zip_scores_go(srest, wrest, [#(s, w), ..acc])
      }
    }
  }
}

fn zeros_bytes(n: Int) -> BitArray {
  zeros_go(n, <<>>)
}

fn zeros_go(n: Int, acc: BitArray) -> BitArray {
  case n {
    0 -> acc
    _ -> zeros_go(n - 1, bit_array.append(acc, <<0>>))
  }
}

fn short_str(s: String) -> BitArray {
  let bs = bit_array.from_string(s)
  bit_array.append(<<140, bit_array.byte_size(bs)>>, bs)
}

fn pickle_item(id: Int, payload: BitArray) -> BitArray {
  let parts = [
    <<125, 148, 40>>,
    short_str("id"),
    <<148, 75, id, 148>>,
    short_str("logits_options"),
    <<148>>,
    short_str("numpy.core.multiarray"),
    <<148>>,
    short_str("_reconstruct"),
    <<148, 147, 148>>,
    short_str("numpy"),
    <<148>>,
    short_str("ndarray"),
    <<148, 147, 148>>,
    <<75, 0, 148, 133, 148>>,
    <<67, 1, 98, 148>>,
    <<135, 148, 82, 148>>,
    <<40, 75, 1, 148, 41, 148, 78, 148, 137, 148>>,
    bit_array.append(<<66, 24, 0, 0, 0>>, payload),
    <<148, 116, 148, 98>>,
    <<117, 97>>,
  ]
  bit_array.concat(parts)
}

fn pickle_fixture() -> BitArray {
  let one_tail = bit_array.concat([<<0, 0, 128, 63>>, zeros_bytes(20)])
  let zero_tail = zeros_bytes(24)
  let parts = [
    <<128, 4, 93, 148>>,
    pickle_item(0, one_tail),
    <<125, 148, 40>>,
    short_str("id"),
    <<148, 75, 1, 148>>,
    short_str("logits_options"),
    <<148>>,
    short_str("numpy.core.multiarray"),
    <<148>>,
    short_str("_reconstruct"),
    <<148, 147, 148>>,
    short_str("numpy"),
    <<148>>,
    short_str("ndarray"),
    <<148, 147, 148>>,
    <<75, 0, 148, 133, 148>>,
    <<67, 1, 98, 148>>,
    <<135, 148, 82, 148>>,
    <<40, 75, 1, 148, 41, 148, 78, 148, 137, 148>>,
    bit_array.append(<<66, 24, 0, 0, 0>>, zero_tail),
    <<148, 116, 148, 98>>,
    <<117, 97>>,
    <<46>>,
  ]
  bit_array.concat(parts)
}
