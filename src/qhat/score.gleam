import gleam/list

pub fn lac(probs: List(Float), label: Int) -> Float {
  case nth(probs, label) {
    Ok(p) -> 1.0 -. p
    Error(_) -> 1.0
  }
}

pub fn aps(probs: List(Float), label: Int) -> Float {
  case nth(probs, label) {
    Ok(p_label) ->
      list.fold(probs, 0.0, fn(acc, p) {
        case p >=. p_label {
          True -> acc +. p
          False -> acc
        }
      })
    Error(_) -> 1.0
  }
}

pub fn is_nan(x: Float) -> Bool {
  case x <. 0.0 || x >. 0.0 || x == 0.0 {
    True -> False
    False -> True
  }
}

pub fn is_infinite(x: Float) -> Bool {
  case is_nan(x) || x == 0.0 {
    True -> False
    False -> is_nan(x /. x)
  }
}

pub fn is_finite(x: Float) -> Bool {
  case is_nan(x) || is_infinite(x) {
    True -> False
    False -> True
  }
}

pub fn valid_unit_interval(values: List(Float)) -> Bool {
  case values {
    [] -> True
    [v, ..rest] ->
      case is_finite(v) && v >=. 0.0 && v <=. 1.0 {
        True -> valid_unit_interval(rest)
        False -> False
      }
  }
}

fn nth(items: List(a), idx: Int) -> Result(a, Nil) {
  case items {
    [] -> Error(Nil)
    [first, ..rest] ->
      case idx {
        0 -> Ok(first)
        _ -> nth(rest, idx - 1)
      }
  }
}
