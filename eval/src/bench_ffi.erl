-module(bench_ffi).
-export([monotonic_time_ms/0, monotonic_time_us/0]).

monotonic_time_ms() ->
    erlang:monotonic_time(millisecond).

monotonic_time_us() ->
    erlang:monotonic_time(microsecond).
