%% THROWAWAY EVAL SCAFFOLDING for the Phase 0 spike. Not shipped product code.
-module(qhat_eval_ffi).
-export([read_file/1, write_file/2]).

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
