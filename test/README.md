# Tests

Run from the repository root:

```sh
gleam test
gleam test --target javascript
```

The first command runs the suites on the default Erlang target. The second runs the same suites on the JavaScript target. CI runs `gleam test` on every OTP and Gleam matrix leg, and runs the JavaScript command only on the latest pair (OTP 29, Gleam 1.19.2).

There are 81 tests in total across four gleeunit suites:

| Suite | Tests | Covers |
| --- | ---: | --- |
| `test/qhat_test.gleam` | 34 | Core exact behavior: LAC and APS scores, uniform coherence, the weighted quantile, fit statistics and refusals, gate accept and abstain decisions, the `qhat` facade, and end to end LAC and APS fits. |
| `test/validation_test.gleam` | 18 | Invalid inputs: bad config values including NaN alpha, scores and probabilities out of range or NaN, infinite and negative weights, invalid stored calibration fields, and label count mismatches. |
| `test/overflow_test.gleam` | 6 | Extreme magnitudes: huge weights (1.0e308) for `n_eff`, mass, the weighted quantile, and a 200 point fit, plus the tiny alpha bound and unchanged normal values. |
| `test/property_test.gleam` | 23 | qcheck property and boundary tests: quantile order statistic, scale and translation invariance, alpha monotonicity, gate agreement with direct score comparison, valid inputs accepted, invalid inputs refused, zero weights, huge weights matching uniform weights, tiny alpha, mass and `n_eff` boundaries, and gate tie boundaries. |

The property suite uses one shared qcheck config for every property: `test_count: 100`, `max_retries: 1`, and the fixed seed `qcheck.seed(20_261_207)`. The fixed seed makes property runs reproducible.
