// THROWAWAY EVAL SCAFFOLDING for the Phase 0 spike. Not shipped product code.
import gleam/bit_array
import gleam/dict
import gleam/int
import gleam/list
import gleam/string

pub type Val {
  VInt(Int)
  VFloat(Float)
  VStr(String)
  VBytes(BitArray)
  VFloats(BitArray)
  VList(List(Val))
  VDict(List(#(Val, Val)))
  VTuple(List(Val))
  VMark
  VOther(String)
}

pub fn parse_items(
  bytes: BitArray,
) -> Result(List(#(Int, List(Float))), String) {
  case run(bytes, 0, [], dict.new()) {
    Ok(VList(reversed)) -> to_items(list.reverse(reversed))
    Ok(_) -> Error("top level pickle value is not a list")
    Error(e) -> Error(e)
  }
}

fn to_items(items: List(Val)) -> Result(List(#(Int, List(Float))), String) {
  case items {
    [] -> Ok([])
    [item, ..rest] -> {
      case item_to_pair(item) {
        Ok(pair) -> {
          case to_items(rest) {
            Ok(more) -> Ok([pair, ..more])
            Error(e) -> Error(e)
          }
        }
        Error(e) -> Error(e)
      }
    }
  }
}

fn item_to_pair(item: Val) -> Result(#(Int, List(Float)), String) {
  case item {
    VDict(pairs) -> {
      case find_str(pairs, "id") {
        Ok(VInt(id)) -> {
          case find_str(pairs, "logits_options") {
            Ok(VFloats(bs)) -> {
              case decode_floats(bs) {
                Ok(floats) -> Ok(#(id, floats))
                Error(e) -> Error(e)
              }
            }
            Ok(_) -> Error("logits_options is not a float array")
            Error(e) -> Error(e)
          }
        }
        Ok(_) -> Error("id is not an int")
        Error(e) -> Error(e)
      }
    }
    _ -> Error("list item is not a dict")
  }
}

fn find_str(pairs: List(#(Val, Val)), want: String) -> Result(Val, String) {
  case pairs {
    [] -> Error("missing key " <> want)
    [#(VStr(k), v), ..rest] -> {
      case k == want {
        True -> Ok(v)
        False -> find_str(rest, want)
      }
    }
    [_, ..rest] -> find_str(rest, want)
  }
}

fn run(
  rest: BitArray,
  pos: Int,
  stack: List(Val),
  memo: dict.Dict(Int, Val),
) -> Result(Val, String) {
  case rest {
    <<>> -> Error("unexpected end of pickle near byte " <> int.to_string(pos))
    <<op, tail:bytes>> -> step(op, tail, pos, stack, memo)
    _ -> Error("unexpected end of pickle near byte " <> int.to_string(pos))
  }
}

fn step(
  op: Int,
  rest: BitArray,
  pos: Int,
  stack: List(Val),
  memo: dict.Dict(Int, Val),
) -> Result(Val, String) {
  case op {
    0x80 -> {
      case take_bytes(rest, 1) {
        Ok(#(_, tail)) -> run(tail, pos + 1, stack, memo)
        Error(e) -> Error(e)
      }
    }
    0x95 -> {
      case take_bytes(rest, 8) {
        Ok(#(_, tail)) -> run(tail, pos + 1, stack, memo)
        Error(e) -> Error(e)
      }
    }
    46 -> {
      case pop(stack) {
        Ok(#(top, _)) -> Ok(top)
        Error(e) -> Error(e)
      }
    }
    40 -> run(rest, pos + 1, [VMark, ..stack], memo)
    93 -> run(rest, pos + 1, [VList([]), ..stack], memo)
    125 -> run(rest, pos + 1, [VDict([]), ..stack], memo)
    41 -> run(rest, pos + 1, [VTuple([]), ..stack], memo)
    0x8f -> run(rest, pos + 1, [VOther("set"), ..stack], memo)
    78 -> run(rest, pos + 1, [VOther("None"), ..stack], memo)
    0x88 -> run(rest, pos + 1, [VOther("True"), ..stack], memo)
    0x89 -> run(rest, pos + 1, [VOther("False"), ..stack], memo)
    0x94 -> {
      case peek(stack) {
        Ok(top) -> {
          let idx = dict.size(memo)
          run(rest, pos + 1, stack, dict.insert(memo, idx, top))
        }
        Error(e) -> Error(e)
      }
    }
    112 -> {
      case take_line(rest) {
        Ok(#(line, tail)) -> {
          case line_to_int(line) {
            Ok(idx) -> {
              case peek(stack) {
                Ok(top) ->
                  run(tail, pos + 1, stack, dict.insert(memo, idx, top))
                Error(e) -> Error(e)
              }
            }
            Error(e) -> Error(e)
          }
        }
        Error(e) -> Error(e)
      }
    }
    113 -> {
      case take_uint(rest, 1) {
        Ok(#(idx, tail)) -> {
          case peek(stack) {
            Ok(top) -> run(tail, pos + 1, stack, dict.insert(memo, idx, top))
            Error(e) -> Error(e)
          }
        }
        Error(e) -> Error(e)
      }
    }
    114 -> {
      case take_uint(rest, 4) {
        Ok(#(idx, tail)) -> {
          case peek(stack) {
            Ok(top) -> run(tail, pos + 1, stack, dict.insert(memo, idx, top))
            Error(e) -> Error(e)
          }
        }
        Error(e) -> Error(e)
      }
    }
    104 -> memo_get(rest, memo, stack, 1)
    106 -> memo_get(rest, memo, stack, 4)
    103 -> {
      case take_line(rest) {
        Ok(#(line, tail)) -> {
          case line_to_int(line) {
            Ok(idx) -> memo_push(idx, tail, stack, memo)
            Error(e) -> Error(e)
          }
        }
        Error(e) -> Error(e)
      }
    }
    75 -> {
      case take_uint(rest, 1) {
        Ok(#(n, tail)) -> run(tail, pos + 1, [VInt(n), ..stack], memo)
        Error(e) -> Error(e)
      }
    }
    77 -> {
      case take_uint(rest, 2) {
        Ok(#(n, tail)) -> run(tail, pos + 1, [VInt(n), ..stack], memo)
        Error(e) -> Error(e)
      }
    }
    74 -> {
      case take_uint(rest, 4) {
        Ok(#(u, tail)) -> run(tail, pos + 1, [VInt(signed32(u)), ..stack], memo)
        Error(e) -> Error(e)
      }
    }
    73 -> {
      case take_line(rest) {
        Ok(#(line, tail)) -> {
          case line_to_int(line) {
            Ok(n) -> run(tail, pos + 1, [VInt(n), ..stack], memo)
            Error(e) -> Error(e)
          }
        }
        Error(e) -> Error(e)
      }
    }
    76 -> {
      case take_line(rest) {
        Ok(#(line, tail)) -> {
          case line_to_int(line) {
            Ok(n) -> run(tail, pos + 1, [VInt(n), ..stack], memo)
            Error(e) -> Error(e)
          }
        }
        Error(e) -> Error(e)
      }
    }
    71 -> {
      case take_bytes(rest, 8) {
        Ok(#(bs, tail)) -> {
          case decode_float64(bs) {
            Ok(f) -> run(tail, pos + 1, [VFloat(f), ..stack], memo)
            Error(e) -> Error(e)
          }
        }
        Error(e) -> Error(e)
      }
    }
    66 -> take_len_bytes(rest, 4, stack, memo)
    0x8e -> take_len_bytes(rest, 8, stack, memo)
    67 -> take_len_bytes(rest, 1, stack, memo)
    0x96 -> take_len_bytes(rest, 8, stack, memo)
    88 -> take_len_str(rest, 4, stack, memo)
    0x8d -> take_len_str(rest, 8, stack, memo)
    140 -> take_len_str(rest, 1, stack, memo)
    86 -> {
      case take_line(rest) {
        Ok(#(line, tail)) -> {
          case bit_array.to_string(line) {
            Ok(s) -> run(tail, pos + 1, [VStr(s), ..stack], memo)
            Error(_) -> Error("invalid utf8 in UNICODE")
          }
        }
        Error(e) -> Error(e)
      }
    }
    83 -> {
      case take_line(rest) {
        Ok(#(line, tail)) -> {
          case bit_array.to_string(line) {
            Ok(s) -> run(tail, pos + 1, [VStr(strip_quotes(s)), ..stack], memo)
            Error(_) -> Error("invalid utf8 in STRING")
          }
        }
        Error(e) -> Error(e)
      }
    }
    99 -> {
      case take_line(rest) {
        Ok(#(a, tail1)) -> {
          case take_line(tail1) {
            Ok(#(b, tail2)) -> {
              case join_lines(a, b) {
                Ok(name) -> run(tail2, pos + 1, [VOther(name), ..stack], memo)
                Error(e) -> Error(e)
              }
            }
            Error(e) -> Error(e)
          }
        }
        Error(e) -> Error(e)
      }
    }
    0x93 -> {
      case pop(stack) {
        Ok(#(name, s1)) -> {
          case pop(s1) {
            Ok(#(module, s2)) -> {
              run(rest, pos + 1, append_strs(s2, module, name), memo)
            }
            Error(e) -> Error(e)
          }
        }
        Error(e) -> Error(e)
      }
    }
    82 -> {
      case pop(stack) {
        Ok(#(_, s1)) -> {
          case pop(s1) {
            Ok(#(callable, s2)) -> {
              let name = other_name(callable)
              let pushed = case
                string.contains(name, "ndarray")
                || string.contains(name, "_reconstruct")
              {
                True -> VOther("ndarray")
                False -> VOther("reduce")
              }
              run(rest, pos + 1, [pushed, ..s2], memo)
            }
            Error(e) -> Error(e)
          }
        }
        Error(e) -> Error(e)
      }
    }
    98 -> {
      case pop(stack) {
        Ok(#(state, s1)) -> {
          case s1 {
            [VOther(name), ..below] -> {
              case string.contains(name, "ndarray") {
                True -> {
                  case find_bytes24(state) {
                    Ok(bs) -> run(rest, pos + 1, [VFloats(bs), ..below], memo)
                    Error(e) -> Error(e)
                  }
                }
                False -> run(rest, pos + 1, s1, memo)
              }
            }
            _ -> run(rest, pos + 1, s1, memo)
          }
        }
        Error(e) -> Error(e)
      }
    }
    129 -> {
      case pop(stack) {
        Ok(#(_, s1)) -> {
          case pop(s1) {
            Ok(#(_, s2)) -> run(rest, pos + 1, [VOther("newobj"), ..s2], memo)
            Error(e) -> Error(e)
          }
        }
        Error(e) -> Error(e)
      }
    }
    146 -> {
      case pop(stack) {
        Ok(#(_, s1)) -> {
          case pop(s1) {
            Ok(#(_, s2)) -> {
              case pop(s2) {
                Ok(#(_, s3)) ->
                  run(rest, pos + 1, [VOther("newobj"), ..s3], memo)
                Error(e) -> Error(e)
              }
            }
            Error(e) -> Error(e)
          }
        }
        Error(e) -> Error(e)
      }
    }
    111 -> {
      case pop_to_mark(stack, []) {
        Ok(#(_, s1)) -> run(rest, pos + 1, [VOther("obj"), ..s1], memo)
        Error(e) -> Error(e)
      }
    }
    105 -> {
      case take_line(rest) {
        Ok(#(_, tail1)) -> {
          case take_line(tail1) {
            Ok(#(_, tail2)) -> {
              case pop_to_mark(stack, []) {
                Ok(#(_, s1)) ->
                  run(tail2, pos + 1, [VOther("inst"), ..s1], memo)
                Error(e) -> Error(e)
              }
            }
            Error(e) -> Error(e)
          }
        }
        Error(e) -> Error(e)
      }
    }
    80 -> {
      case take_line(rest) {
        Ok(#(_, tail)) -> run(tail, pos + 1, [VOther("persid"), ..stack], memo)
        Error(e) -> Error(e)
      }
    }
    81 -> {
      case pop(stack) {
        Ok(#(_, s1)) -> run(rest, pos + 1, [VOther("persid"), ..s1], memo)
        Error(e) -> Error(e)
      }
    }
    97 -> {
      case pop(stack) {
        Ok(#(val, s1)) -> {
          case s1 {
            [VList(items), ..below] ->
              run(rest, pos + 1, [VList([val, ..items]), ..below], memo)
            _ -> Error("APPEND target is not a list")
          }
        }
        Error(e) -> Error(e)
      }
    }
    101 -> {
      case pop_to_mark(stack, []) {
        Ok(#(items, s1)) -> {
          case s1 {
            [VList(old), ..below] -> {
              let merged = fold_cons(old, items)
              run(rest, pos + 1, [VList(merged), ..below], memo)
            }
            _ -> Error("APPENDS target is not a list")
          }
        }
        Error(e) -> Error(e)
      }
    }
    108 -> {
      case pop_to_mark(stack, []) {
        Ok(#(items, s1)) ->
          run(rest, pos + 1, [VList(list.reverse(items)), ..s1], memo)
        Error(e) -> Error(e)
      }
    }
    100 -> {
      case pop_to_mark(stack, []) {
        Ok(#(items, s1)) -> {
          case chunk_pairs(items) {
            Ok(pairs) -> run(rest, pos + 1, [VDict(pairs), ..s1], memo)
            Error(e) -> Error(e)
          }
        }
        Error(e) -> Error(e)
      }
    }
    115 -> {
      case pop(stack) {
        Ok(#(val, s1)) -> {
          case pop(s1) {
            Ok(#(key, s2)) -> {
              case s2 {
                [VDict(pairs), ..below] ->
                  run(
                    rest,
                    pos + 1,
                    [VDict([#(key, val), ..pairs]), ..below],
                    memo,
                  )
                _ -> Error("SETITEM target is not a dict")
              }
            }
            Error(e) -> Error(e)
          }
        }
        Error(e) -> Error(e)
      }
    }
    117 -> {
      case pop_to_mark(stack, []) {
        Ok(#(items, s1)) -> {
          case s1 {
            [VDict(pairs), ..below] -> {
              case chunk_pairs(items) {
                Ok(new_pairs) -> {
                  let merged = fold_prepend_pairs(pairs, new_pairs)
                  run(rest, pos + 1, [VDict(merged), ..below], memo)
                }
                Error(e) -> Error(e)
              }
            }
            _ -> Error("SETITEMS target is not a dict")
          }
        }
        Error(e) -> Error(e)
      }
    }
    116 -> {
      case pop_to_mark(stack, []) {
        Ok(#(items, s1)) -> run(rest, pos + 1, [VTuple(items), ..s1], memo)
        Error(e) -> Error(e)
      }
    }
    133 -> pop_n_tuple(stack, memo, rest, pos, 1)
    134 -> pop_n_tuple(stack, memo, rest, pos, 2)
    135 -> pop_n_tuple(stack, memo, rest, pos, 3)
    144 -> {
      case pop_to_mark(stack, []) {
        Ok(#(_, s1)) -> run(rest, pos + 1, s1, memo)
        Error(e) -> Error(e)
      }
    }
    145 -> {
      case pop_to_mark(stack, []) {
        Ok(#(_, s1)) -> run(rest, pos + 1, [VOther("set"), ..s1], memo)
        Error(e) -> Error(e)
      }
    }
    48 -> {
      case pop(stack) {
        Ok(#(_, s1)) -> run(rest, pos + 1, s1, memo)
        Error(e) -> Error(e)
      }
    }
    49 -> {
      case pop_to_mark(stack, []) {
        Ok(#(_, s1)) -> run(rest, pos + 1, s1, memo)
        Error(e) -> Error(e)
      }
    }
    50 -> {
      case peek(stack) {
        Ok(top) -> run(rest, pos + 1, [top, ..stack], memo)
        Error(e) -> Error(e)
      }
    }
    _ -> Error("unsupported opcode " <> int.to_string(op))
  }
}

fn append_strs(stack: List(Val), module: Val, name: Val) -> List(Val) {
  case module, name {
    VStr(m), VStr(n) -> [VOther(m <> "." <> n), ..stack]
    _, _ -> [VOther("stack_global"), ..stack]
  }
}

fn other_name(v: Val) -> String {
  case v {
    VOther(s) -> s
    _ -> "unknown"
  }
}

fn memo_get(
  rest: BitArray,
  memo: dict.Dict(Int, Val),
  stack: List(Val),
  nbytes: Int,
) -> Result(Val, String) {
  case take_uint(rest, nbytes) {
    Ok(#(idx, tail)) -> memo_push(idx, tail, stack, memo)
    Error(e) -> Error(e)
  }
}

fn memo_push(
  idx: Int,
  rest: BitArray,
  stack: List(Val),
  memo: dict.Dict(Int, Val),
) -> Result(Val, String) {
  case dict.get(memo, idx) {
    Ok(v) -> run(rest, 0, [v, ..stack], memo)
    Error(_) -> Error("memo index not found")
  }
}

fn take_len_bytes(
  rest: BitArray,
  len_bytes: Int,
  stack: List(Val),
  memo: dict.Dict(Int, Val),
) -> Result(Val, String) {
  case take_uint(rest, len_bytes) {
    Ok(#(len, tail1)) -> {
      case take_bytes(tail1, len) {
        Ok(#(bs, tail2)) -> run(tail2, 0, [VBytes(bs), ..stack], memo)
        Error(e) -> Error(e)
      }
    }
    Error(e) -> Error(e)
  }
}

fn take_len_str(
  rest: BitArray,
  len_bytes: Int,
  stack: List(Val),
  memo: dict.Dict(Int, Val),
) -> Result(Val, String) {
  case take_uint(rest, len_bytes) {
    Ok(#(len, tail1)) -> {
      case take_bytes(tail1, len) {
        Ok(#(bs, tail2)) -> {
          case bit_array.to_string(bs) {
            Ok(s) -> run(tail2, 0, [VStr(s), ..stack], memo)
            Error(_) -> Error("invalid utf8 in unicode string")
          }
        }
        Error(e) -> Error(e)
      }
    }
    Error(e) -> Error(e)
  }
}

fn pop_n_tuple(
  stack: List(Val),
  memo: dict.Dict(Int, Val),
  rest: BitArray,
  pos: Int,
  n: Int,
) -> Result(Val, String) {
  case pop_n(stack, n, []) {
    Ok(#(items, s1)) -> run(rest, pos + 1, [VTuple(items), ..s1], memo)
    Error(e) -> Error(e)
  }
}

fn pop_n(
  stack: List(Val),
  n: Int,
  acc: List(Val),
) -> Result(#(List(Val), List(Val)), String) {
  case n {
    0 -> Ok(#(list.reverse(acc), stack))
    _ -> {
      case pop(stack) {
        Ok(#(v, s1)) -> pop_n(s1, n - 1, [v, ..acc])
        Error(e) -> Error(e)
      }
    }
  }
}

fn fold_cons(old: List(Val), items: List(Val)) -> List(Val) {
  case items {
    [] -> old
    [first, ..rest] -> fold_cons([first, ..old], rest)
  }
}

fn fold_prepend_pairs(
  old: List(#(Val, Val)),
  items: List(#(Val, Val)),
) -> List(#(Val, Val)) {
  case items {
    [] -> old
    [first, ..rest] -> fold_prepend_pairs([first, ..old], rest)
  }
}

fn chunk_pairs(items: List(Val)) -> Result(List(#(Val, Val)), String) {
  case items {
    [] -> Ok([])
    [k, v, ..rest] -> {
      case chunk_pairs(rest) {
        Ok(more) -> Ok([#(k, v), ..more])
        Error(e) -> Error(e)
      }
    }
    [_] -> Error("odd number of dict items")
  }
}

fn find_bytes24(state: Val) -> Result(BitArray, String) {
  case state {
    VTuple(items) -> find_bytes24_list(items)
    _ -> Error("ndarray state is not a tuple")
  }
}

fn find_bytes24_list(items: List(Val)) -> Result(BitArray, String) {
  case items {
    [] -> Error("ndarray state has no 24 byte payload")
    [VBytes(bs), ..rest] -> {
      case bit_array.byte_size(bs) == 24 {
        True -> Ok(bs)
        False -> find_bytes24_list(rest)
      }
    }
    [_, ..rest] -> find_bytes24_list(rest)
  }
}

fn pop(stack: List(Val)) -> Result(#(Val, List(Val)), String) {
  case stack {
    [] -> Error("stack underflow")
    [top, ..rest] -> Ok(#(top, rest))
  }
}

fn peek(stack: List(Val)) -> Result(Val, String) {
  case stack {
    [] -> Error("stack underflow on peek")
    [top, ..] -> Ok(top)
  }
}

fn pop_to_mark(
  stack: List(Val),
  acc: List(Val),
) -> Result(#(List(Val), List(Val)), String) {
  case stack {
    [] -> Error("mark not found")
    [VMark, ..rest] -> Ok(#(acc, rest))
    [top, ..rest] -> pop_to_mark(rest, [top, ..acc])
  }
}

fn take_bytes(rest: BitArray, n: Int) -> Result(#(BitArray, BitArray), String) {
  case bit_array.slice(rest, 0, n) {
    Ok(bs) -> {
      case bit_array.slice(rest, n, bit_array.byte_size(rest) - n) {
        Ok(tail) -> Ok(#(bs, tail))
        Error(_) -> Error("unexpected end of pickle")
      }
    }
    Error(_) -> Error("unexpected end of pickle")
  }
}

fn take_uint(rest: BitArray, n: Int) -> Result(#(Int, BitArray), String) {
  uint_go(rest, n, 0, 1)
}

fn uint_go(
  rest: BitArray,
  n: Int,
  acc: Int,
  pow: Int,
) -> Result(#(Int, BitArray), String) {
  case n {
    0 -> Ok(#(acc, rest))
    _ -> {
      case rest {
        <<b, tail:bytes>> -> uint_go(tail, n - 1, acc + b * pow, pow * 256)
        <<>> -> Error("unexpected end of pickle")
        _ -> Error("unexpected end of pickle")
      }
    }
  }
}

fn take_line(rest: BitArray) -> Result(#(BitArray, BitArray), String) {
  line_go(rest, <<>>)
}

fn line_go(
  rest: BitArray,
  acc: BitArray,
) -> Result(#(BitArray, BitArray), String) {
  case rest {
    <<10, tail:bytes>> -> Ok(#(acc, tail))
    <<b, tail:bytes>> -> line_go(tail, bit_array.append(acc, <<b>>))
    <<>> -> Error("unexpected end of pickle in line")
    _ -> Error("unexpected end of pickle in line")
  }
}

fn line_to_int(line: BitArray) -> Result(Int, String) {
  case bit_array.to_string(line) {
    Ok(s) -> {
      let trimmed = case string.ends_with(s, "L") {
        True -> drop_last(s)
        False -> s
      }
      case int.parse(trimmed) {
        Ok(n) -> Ok(n)
        Error(_) -> Error("bad int text")
      }
    }
    Error(_) -> Error("bad int bytes")
  }
}

fn join_lines(a: BitArray, b: BitArray) -> Result(String, String) {
  case bit_array.to_string(a) {
    Ok(sa) -> {
      case bit_array.to_string(b) {
        Ok(sb) -> Ok(sa <> "." <> sb)
        Error(_) -> Error("bad global name")
      }
    }
    Error(_) -> Error("bad global module")
  }
}

fn strip_quotes(s: String) -> String {
  case string.ends_with(s, "'") {
    True -> drop_last(drop_first(s))
    False -> s
  }
}

fn drop_first(s: String) -> String {
  case string.to_graphemes(s) {
    [] -> s
    [_, ..rest] -> string.join(rest, "")
  }
}

fn drop_last(s: String) -> String {
  drop_last_go(s, string.to_graphemes(s))
}

fn drop_last_go(s: String, graphemes: List(String)) -> String {
  case graphemes {
    [] -> s
    [_] -> ""
    [first, second, ..rest] -> first <> drop_last_go(s, [second, ..rest])
  }
}

fn signed32(u: Int) -> Int {
  case u >= 2_147_483_648 {
    True -> u - 4_294_967_296
    False -> u
  }
}

pub fn decode_floats(bs: BitArray) -> Result(List(Float), String) {
  decode_floats_go(bs, [])
}

fn decode_floats_go(
  rest: BitArray,
  acc: List(Float),
) -> Result(List(Float), String) {
  case rest {
    <<>> -> Ok(list.reverse(acc))
    <<b0, b1, b2, b3, tail:bytes>> -> {
      let u = b0 + b1 * 256 + b2 * 65_536 + b3 * 16_777_216
      case decode_f32(u) {
        Ok(f) -> decode_floats_go(tail, [f, ..acc])
        Error(e) -> Error(e)
      }
    }
    _ -> Error("float payload is not a multiple of 4 bytes")
  }
}

fn decode_f32(u: Int) -> Result(Float, String) {
  let sign_bit = u / 2_147_483_648
  let exp = { u / 8_388_608 } % 256
  let frac = u % 8_388_608
  let sign = case sign_bit {
    1 -> 0.0 -. 1.0
    _ -> 1.0
  }
  case exp {
    255 -> Error("non finite float32")
    0 -> Ok(sign *. { int.to_float(frac) /. 8_388_608.0 } *. pow2(0 - 126))
    _ ->
      Ok(
        sign *. { 1.0 +. int.to_float(frac) /. 8_388_608.0 } *. pow2(exp - 127),
      )
  }
}

fn decode_float64(bs: BitArray) -> Result(Float, String) {
  case bs {
    <<b0, b1, b2, b3, b4, b5, b6, b7, _:bytes>> -> {
      let u =
        b0
        * 72_057_594_037_927_936
        + b1
        * 281_474_976_710_656
        + b2
        * 1_099_511_627_776
        + b3
        * 4_294_967_296
        + b4
        * 16_777_216
        + b5
        * 65_536
        + b6
        * 256
        + b7
      let sign_bit = u / 9_223_372_036_854_775_808
      let exp = { u / 4_503_599_627_370_496 } % 2048
      let frac = u % 4_503_599_627_370_496
      let sign = case sign_bit {
        1 -> 0.0 -. 1.0
        _ -> 1.0
      }
      case exp {
        2047 -> Error("non finite float64")
        0 ->
          Ok(
            sign
            *. { int.to_float(frac) /. 4_503_599_627_370_496.0 }
            *. pow2(0 - 1022),
          )
        _ ->
          Ok(
            sign
            *. { 1.0 +. int.to_float(frac) /. 4_503_599_627_370_496.0 }
            *. pow2(exp - 1023),
          )
      }
    }
    _ -> Error("bad float64 payload")
  }
}

fn pow2(exp: Int) -> Float {
  case exp >= 0 {
    True -> pow2_up(exp, 1.0)
    False -> pow2_down(0 - exp, 1.0)
  }
}

fn pow2_up(n: Int, acc: Float) -> Float {
  case n {
    0 -> acc
    _ -> pow2_up(n - 1, acc *. 2.0)
  }
}

fn pow2_down(n: Int, acc: Float) -> Float {
  case n {
    0 -> acc
    _ -> pow2_down(n - 1, acc /. 2.0)
  }
}
