# `src/` facade

`src/qhat.gleam` is the public facade: it re-exports the implementation modules so most callers need only import `qhat`.

## Re-exported modules

- `qhat/calibration`: opaque `Calibration` type and `Config` type, plus `fit`, `fit_with_config`, `default_config`, `default_n_eff_min`, and the read-only accessors `scores`, `weights`, `n`, `n_eff`, `lambda`, `mass`, `alpha`, `threshold`, and `n_labels`.
- `qhat/gate`: `Decision` type, plus `decide` and `decide_aps`.
- `qhat/score`: `lac` and `aps` conformity scores.
- `qhat/weights`: `Weights` type, plus `uniform`, `explicit`, `values`, `validate`, `lambda`, `n_eff`, and `mass`.

The facade also aliases the `Refusal` type from `qhat/calibration` and the `WeightError` type from `qhat/weights`.

## Valid inputs

`fit` and `fit_with_config` refuse invalid inputs: scores must be finite and in [0, 1], and `alpha` must be in (0, 1). `Calibration` is sealed (opaque): only `fit` constructs it, so the gate trusts it and `decide`/`decide_aps` refuse only invalid candidate probabilities (`BadProbs`) or a candidate label-count mismatch. `decide_aps` runs in O(k log k) in candidate labels `k`. `lac` and `aps` are unchecked Float helpers; their precondition is finite probabilities in [0, 1].

See [qhat/README.md](qhat/README.md) for module API, score and quantile semantics, and coverage caveats.
