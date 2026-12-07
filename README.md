# QHAT

![License: Apache-2.0](https://img.shields.io/badge/License-Apache--2.0-blue.svg)

QHAT is a pure Gleam library that turns caller-supplied confidence scores into conformal prediction sets and accept or abstain decisions, with finite-sample marginal coverage under exchangeability assumptions and with explicit refusal when calibration data is too thin, weights collapse, or the supplied weights leave too little finite mass to support a decision.

## Features

- LAC and deterministic APS conformity scores, with all tied labels included in APS.
- A regularised weighted quantile that supports density-ratio weights under domain shift, and falls back to exact split conformal order statistics for uniform weights.
- Weight validation (`LengthMismatch`, `NanWeight`, `InfiniteWeight`, and `NegativeWeight`) plus collapse statistics: effective sample size (`n_eff`), maximum weight (`lambda`), and finite mass.
- Refusal as a feature: `BadConfig`, `BadWeights`, `BadScores`, `TooFewPoints`, `InsufficientMass`, `LowNEff`, `BadCalibration`, `BadProbs`, and `LabelCountMismatch` are returned values, not exceptions, and no clamped or degenerate threshold is returned from `fit`.
- A gate that accepts only singleton prediction sets (`Accept(label)`) and abstains on every other set, including the empty set.
- Pure core: no IO, no model calls, and no network access in `src/`. The caller supplies scores and weights.

QHAT was implemented clean-room from the published conformal prediction and weighted conformal papers. The library does not estimate density ratios; callers supply one weight per calibration point through the weights provider type.

## Prerequisites

- Erlang/OTP (the BEAM runtime Gleam targets by default here)
- Gleam 1.18.1

## Quick start from source

QHAT is not published to Hex yet, so build from a local checkout of this repository:

```sh
gleam build
gleam test
```

To use QHAT in another Gleam project today, add it as a path dependency in that project's `gleam.toml`, adjusting the path to your local checkout:

```toml
[dependencies]
qhat = { path = "../QHAT" }
```

Then fetch dependencies and build as usual:

```sh
gleam build
```

## Example

Fit on caller-supplied LAC scores with uniform weights, then decide on candidate probabilities. The default `fit` requires at least 200 calibration points and a higher effective-sample-size floor; this minimal example uses `fit_with_config` with a small calibration set so the accept and abstain paths are visible.

```gleam
import qhat
import qhat/calibration

pub fn example() {
  let config =
    calibration.Config(alpha: 0.1, n_min: 9, n_eff_min: 0.0, n_labels: 3)
  let scores = [0.1, 0.2, 0.3, 0.4, 0.5, 0.6, 0.7, 0.8, 0.9]
  let assert Ok(cal) = qhat.fit_with_config(config, scores, qhat.uniform(9))
  // cal.threshold is 0.9
  let confident = qhat.decide(cal, [0.9, 0.05, 0.05])
  // Accept(0)
  let uncertain = qhat.decide(cal, [0.8, 0.15, 0.05])
  // Abstain([0, 1])
  #(confident, uncertain)
}
```

`Accept` means the prediction set is a singleton. It does not mean the accepted label is known to be correct. Coverage is marginal over calibration and test draws under exchangeability (plain case) or under the caller-supplied weights being the intended density ratios (weighted case); it is not conditional coverage for a subgroup or a single candidate.

## Results

Evaluation on cached MMLU logits (Llama-2-7B, `base` prompt, `icl1`, 6 options, `alpha = 0.10`), from Phase 0.5. Plain means usual split conformal (uniform weights). Estimated means TF-IDF (word 1-2 grams and `char_wb` 3-5 grams, max 20000 features each, sublinear tf) plus logistic regression (C = 1.0) domain classifier, cross-fitted 5-fold stratified by domain label, density ratio = odds times calibration/test count ratio, with all conformal math in Gleam. Full protocol and all 12 pairs are in [eval/README.md](eval/README.md).

| Calibrate on | Test on | Plain coverage | Estimated coverage | Plain set size | Estimated set size |
| --- | --- | --- | --- | --- | --- |
| STEM | humanities | 0.8783 | **0.8851** | **3.0720** | 3.1348 |
| STEM | social sciences | 0.8626 | **0.8886** | **2.5919** | 2.7533 |
| humanities | social sciences | 0.8766 | **0.9046** | **2.6748** | 2.8654 |

These are the three eligible pairs where plain coverage fell below 0.88. Estimated weighting repaired all three into the [0.88, 0.92] band with set-size ratio at most 1.0712. This result is specific to the TF-IDF logistic-regression estimator; the embedding estimator used in the papers remains untested in this evaluation.

## Performance and limits

- `fit` is O(n log n) time and O(n) memory in calibration points `n`. `decide` (LAC) is O(k) and `decide_aps` is O(k^2) in candidate labels `k`. Code in `src/` does no IO and no network access; the caller supplies scores and weights.
- The synthetic bench in `eval/` uses 6 labels and is millisecond scale for fit and decide in its documented example summary. No large-label benchmark exists, so large `k` cost is known from the gate algorithms, not measured.
- Residual risks: coverage is marginal, not conditional; caller-supplied weights are not estimated by the library; the APS gate is quadratic in `k`; public `Calibration` constructors can be forged, though the gate checks `alpha`, `threshold`, `mass`, and `n_labels`; the eval estimator is TF-IDF logistic regression, not the paper MiniLM plus XGBoost estimator. See [src/qhat/README.md](src/qhat/README.md) for detail.

## Development

```sh
gleam test
gleam format --check src test
```

The evaluation harness lives in `eval/` and has its own tests:

```sh
cd eval
gleam test
gleam run -m bench
```

See [eval/README.md](eval/README.md) for the cached-logit protocol and how to fetch the eval data. Eval scaffolding is not part of the shipped library.

## Documentation

Repository docs (the Hex package includes this README only):

- [src/README.md](src/README.md): facade module `qhat` in `src/qhat.gleam`, its re-exported modules, and its valid-input domain.
- [src/qhat/README.md](src/qhat/README.md): module API, score and quantile semantics, refusal predicates, and coverage caveats.
- [eval/README.md](eval/README.md): Phase 0 and Phase 0.5 evaluation protocol, provenance, and results.
- [test/README.md](test/README.md): the four test suites, test count, property test seed, and the Erlang and JavaScript test commands.

## License

Apache-2.0. See [LICENSE](LICENSE).
