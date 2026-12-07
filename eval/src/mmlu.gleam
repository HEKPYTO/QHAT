// THROWAWAY EVAL SCAFFOLDING for the Phase 0 spike. Not shipped product code.
import gleam/int
import gleam/list
import gleam/string

pub type Raw {
  Raw(id: Int, subject: String, category: String, answer: Int)
}

type Acc {
  Acc(
    done: List(Raw),
    subject: String,
    category: String,
    answer: Int,
    has_subject: Bool,
  )
}

pub fn parse(text: String) -> Result(List(Raw), String) {
  let start =
    Acc(done: [], subject: "", category: "", answer: 0 - 1, has_subject: False)
  let lines = string.split(text, "\n")
  case list.fold(lines, Ok(start), fold_line) {
    Ok(acc) -> {
      case acc.has_subject {
        True -> Error("incomplete final mmlu record")
        False -> Ok(list.reverse(acc.done))
      }
    }
    Error(e) -> Error(e)
  }
}

fn fold_line(acc: Result(Acc, String), line: String) -> Result(Acc, String) {
  case acc {
    Error(e) -> Error(e)
    Ok(a) -> step(a, string.trim(line))
  }
}

fn step(a: Acc, line: String) -> Result(Acc, String) {
  case string.starts_with(line, "\"subject\":") {
    True -> {
      case a.has_subject {
        True -> Error("subject seen before previous id")
        False -> {
          case quoted(line) {
            Ok(v) -> Ok(Acc(..a, subject: v, has_subject: True))
            Error(e) -> Error(e)
          }
        }
      }
    }
    False -> step_rest(a, line)
  }
}

fn step_rest(a: Acc, line: String) -> Result(Acc, String) {
  case string.starts_with(line, "\"supcategory\":") {
    True -> {
      case quoted(line) {
        Ok(v) -> Ok(Acc(..a, category: map_category(v)))
        Error(e) -> Error(e)
      }
    }
    False -> step_answer(a, line)
  }
}

fn step_answer(a: Acc, line: String) -> Result(Acc, String) {
  case string.starts_with(line, "\"answer\":") {
    True -> {
      case quoted(line) {
        Ok(v) -> {
          case answer_index(v) {
            Ok(idx) -> Ok(Acc(..a, answer: idx))
            Error(e) -> Error(e)
          }
        }
        Error(e) -> Error(e)
      }
    }
    False -> step_id(a, line)
  }
}

fn step_id(a: Acc, line: String) -> Result(Acc, String) {
  case string.starts_with(line, "\"id\":") {
    True -> {
      case plain_int(line) {
        Ok(id) -> {
          case a.has_subject && a.answer >= 0 && a.category != "" {
            True -> {
              let rec =
                Raw(
                  id: id,
                  subject: a.subject,
                  category: a.category,
                  answer: a.answer,
                )
              Ok(Acc(
                done: [rec, ..a.done],
                subject: "",
                category: "",
                answer: 0 - 1,
                has_subject: False,
              ))
            }
            False -> Error("id seen before complete record")
          }
        }
        Error(e) -> Error(e)
      }
    }
    False -> Ok(a)
  }
}

fn map_category(v: String) -> String {
  case v {
    "other (business, health, misc.)" -> "other"
    _ -> v
  }
}

fn answer_index(v: String) -> Result(Int, String) {
  case v {
    "A" -> Ok(0)
    "B" -> Ok(1)
    "C" -> Ok(2)
    "D" -> Ok(3)
    _ -> Error("unexpected answer letter " <> v)
  }
}

fn quoted(line: String) -> Result(String, String) {
  case string.split_once(line, ": \"") {
    Ok(#(_, rest)) -> {
      let n = list.length(string.to_graphemes(rest))
      case string.ends_with(rest, "\",") {
        True -> Ok(string.slice(rest, 0, n - 2))
        False -> {
          case string.ends_with(rest, "\"") {
            True -> Ok(string.slice(rest, 0, n - 1))
            False -> Error("unterminated quoted field")
          }
        }
      }
    }
    Error(_) -> Error("quoted field not found")
  }
}

fn plain_int(line: String) -> Result(Int, String) {
  case string.split_once(line, ": ") {
    Ok(#(_, rest)) -> {
      let trimmed = string.trim(rest)
      let cleaned = case string.ends_with(trimmed, ",") {
        True -> {
          let n = list.length(string.to_graphemes(trimmed))
          string.slice(trimmed, 0, n - 1)
        }
        False -> trimmed
      }
      case int.parse(cleaned) {
        Ok(v) -> Ok(v)
        Error(_) -> Error("bad id value")
      }
    }
    Error(_) -> Error("id separator not found")
  }
}
