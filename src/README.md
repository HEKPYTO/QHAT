# `src/` facade

`src/qhat.gleam` is the public facade: it re-exports the implementation modules so most callers need only import `qhat`.

## Re-exported modules

- `qhat/calibration`: `Calibration` and `Config` types, plus `fit`, `fit_with_config`, `default_config`, and `default_n_eff_min`.
- `qhat/gate`: `Decision` type, plus `decide` and `decide_aps`.
- `qhat/score`: `lac` and `aps` conformity scores.
- `qhat/weights`: `Weights` type, plus `uniform`, `explicit`, `values`, `validate`, `lambda`, `n_eff`, and `mass`.

The facade also aliases the `Refusal` type from `qhat/calibration` and the `WeightError` type from `qhat/weights`.

## Valid inputs

`fit`, `fit_with_config`, `decide`, and `decide_aps` refuse invalid inputs: scores and probabilities must be finite and in [0, 1], and `alpha` must be in (0, 1). `lac` and `aps` are unchecked Float helpers; their precondition is finite probabilities in [0, 1].

See [qhat/README.md](qhat/README.md) for module API, score and quantile semantics, and coverage caveats.
