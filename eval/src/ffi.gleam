// THROWAWAY EVAL SCAFFOLDING for the Phase 0 spike. Not shipped product code.
@external(erlang, "qhat_eval_ffi", "read_file")
pub fn read_file(path: String) -> Result(BitArray, String)

@external(erlang, "qhat_eval_ffi", "write_file")
pub fn write_file(path: String, data: BitArray) -> Result(Nil, String)
