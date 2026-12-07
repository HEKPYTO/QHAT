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
