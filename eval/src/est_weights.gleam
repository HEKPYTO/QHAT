// THROWAWAY EVAL SCAFFOLDING for the Phase 0 spike. Not shipped product code.
import gleam/dict
import gleam/float
import gleam/int
import gleam/list
import gleam/string

pub type Key {
  Key(pair: String, id: Int)
}

pub fn parse(text: String) -> Result(dict.Dict(Key, Float), String) {
  list.fold(string.split(text, "\n"), Ok(dict.new()), fold_line)
}

fn fold_line(
  acc: Result(dict.Dict(Key, Float), String),
  line: String,
) -> Result(dict.Dict(Key, Float), String) {
  case acc {
    Error(e) -> Error(e)
    Ok(map) -> {
      case string.trim(line) {
        "" -> Ok(map)
        trimmed -> {
          case parse_line(trimmed) {
            Ok(#(key, weight)) -> Ok(dict.insert(map, key, weight))
            Error(e) -> Error(e)
          }
        }
      }
    }
  }
}

fn parse_line(line: String) -> Result(#(Key, Float), String) {
  case field_str(line, "\"pair\": \"") {
    Ok(pair) -> {
      case field_int(line, "\"id\": ") {
        Ok(id) -> {
          case field_float(line, "\"weight\": ") {
            Ok(weight) -> Ok(#(Key(pair: pair, id: id), weight))
            Error(e) -> Error(e)
          }
        }
        Error(e) -> Error(e)
      }
    }
    Error(e) -> Error(e)
  }
}

fn field_str(line: String, marker: String) -> Result(String, String) {
  case string.split_once(line, marker) {
    Ok(#(_, rest)) -> {
      case string.split_once(rest, "\"") {
        Ok(#(value, _)) -> Ok(value)
        Error(_) -> Error("bad string field")
      }
    }
    Error(_) -> Error("missing string field")
  }
}

fn field_int(line: String, marker: String) -> Result(Int, String) {
  case string.split_once(line, marker) {
    Ok(#(_, rest)) -> {
      let token = take_until(rest, ",")
      case int.parse(string.trim(token)) {
        Ok(value) -> Ok(value)
        Error(_) -> Error("bad int field")
      }
    }
    Error(_) -> Error("missing int field")
  }
}

fn field_float(line: String, marker: String) -> Result(Float, String) {
  case string.split_once(line, marker) {
    Ok(#(_, rest)) -> {
      let token = string.trim(take_until(rest, "}"))
      case float.parse(token) {
        Ok(value) -> Ok(value)
        Error(_) -> Error("bad float field")
      }
    }
    Error(_) -> Error("missing float field")
  }
}

fn take_until(s: String, delim: String) -> String {
  case string.split_once(s, delim) {
    Ok(#(head, _)) -> head
    Error(_) -> s
  }
}
