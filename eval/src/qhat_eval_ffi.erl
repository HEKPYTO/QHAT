-module(qhat_eval_ffi).
-export([read_file/1, write_file/2, halt/1, getenv/1]).

read_file(Path) ->
    case file:read_file(Path) of
        {ok, Bin} -> {ok, Bin};
        {error, Reason} -> {error, iolist_to_binary(io_lib:format("~p", [Reason]))}
    end.

write_file(Path, Bin) ->
    case file:write_file(Path, Bin) of
        ok -> {ok, nil};
        {error, Reason} -> {error, iolist_to_binary(io_lib:format("~p", [Reason]))}
    end.

halt(Code) ->
    erlang:halt(Code).

getenv(Key) ->
    case os:getenv(binary_to_list(Key)) of
        false -> {error, nil};
        Value -> {ok, iolist_to_binary(Value)}
    end.
