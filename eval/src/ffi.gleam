@external(erlang, "qhat_eval_ffi", "read_file")
pub fn read_file(path: String) -> Result(BitArray, String)

@external(erlang, "qhat_eval_ffi", "write_file")
pub fn write_file(path: String, data: BitArray) -> Result(Nil, String)

@external(erlang, "qhat_eval_ffi", "halt")
pub fn halt(code: Int) -> Nil

@external(erlang, "qhat_eval_ffi", "getenv")
pub fn getenv(key: String) -> Result(String, Nil)
