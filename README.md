# QHAT

[![Hex version](https://img.shields.io/hexpm/v/qhat)](https://hex.pm/packages/qhat)
[![CI](https://img.shields.io/github/actions/workflow/status/HEKPYTO/QHAT/test.yml)](https://github.com/HEKPYTO/QHAT/actions/workflows/test.yml)
![License: Apache-2.0](https://img.shields.io/badge/License-Apache--2.0-blue.svg)

QHAT is a pure Gleam library that turns caller-supplied confidence scores into conformal prediction sets and accept or abstain decisions, with finite-sample marginal coverage under exchangeability assumptions and with explicit refusal when calibration data is too thin, weights collapse, or the supplied weights leave too little finite mass to support a decision.

## Features

- LAC and deterministic APS conformity scores, with all tied labels included in APS.
- Sealed calibration: `Calibration` is opaque and only `fit` constructs it. Read its recorded statistics with the accessors `scores`, `weights`, `n`, `n_eff`, `lambda`, `mass`, `alpha`, `threshold`, and `n_labels`.
- A regularised weighted quantile that supports density-ratio weights under domain shift, and falls back to exact split conformal order statistics for uniform weights.
- Weight validation (`LengthMismatch`, `NanWeight`, `InfiniteWeight`, and `NegativeWeight`) plus collapse statistics: effective sample size (`n_eff`), maximum weight (`lambda`), and finite mass.
- Refusal as a feature: `BadConfig`, `BadWeights`, `BadScores`, `TooFewPoints`, `InsufficientMass`, `LowNEff`, `BadProbs`, and `LabelCountMismatch` are returned values, not exceptions, and no clamped or degenerate threshold is returned from `fit`. The gate trusts the sealed calibration and refuses only `BadProbs` and `LabelCountMismatch`.
- A gate that accepts only singleton prediction sets (`Accept(label)`) and abstains on every other set, including the empty set. `decide_aps` runs in O(k log k) in candidate labels `k`.
- Pure core: no IO, no model calls, and no network access in `src/`. The caller supplies scores and weights.

QHAT was implemented clean-room from the published conformal prediction and weighted conformal papers. The library does not estimate density ratios; callers supply one weight per calibration point through the weights provider type.

## Prerequisites

- Gleam 1.18.1 or later
- Erlang/OTP for the default (BEAM) target

## Quick start

```sh
gleam add qhat
```

### Local development

To work on QHAT itself from a local checkout:

```sh
gleam build
gleam test
```

To use a local checkout in another Gleam project, add it as a path dependency in that project's `gleam.toml`, adjusting the path to your checkout:

```toml
[dependencies]
qhat = { path = "../QHAT" }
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
  let threshold = calibration.threshold(cal)
  let confident = qhat.decide(cal, [0.9, 0.05, 0.05])
  let uncertain = qhat.decide(cal, [0.8, 0.15, 0.05])
  #(threshold, confident, uncertain)
}
```

With this calibration the threshold is 0.9, `confident` is `Accept(0)`, and `uncertain` is `Abstain([0, 1])`. `Accept` means the prediction set is a singleton. It does not mean the accepted label is known to be correct. Coverage is marginal over calibration and test draws under exchangeability (plain case) or under the caller-supplied weights being the intended density ratios (weighted case); it is not conditional coverage for a subgroup or a single candidate.

## Results

Evaluation on cached MMLU logits (Llama-2-7B, `base` prompt, `icl1`, 6 options, `alpha = 0.10`), from Phase 0.5. Plain means usual split conformal (uniform weights). Estimated means TF-IDF (word 1-2 grams and `char_wb` 3-5 grams, max 20000 features each, sublinear tf) plus logistic regression (C = 1.0) domain classifier, cross-fitted 5-fold stratified by domain label, density ratio = odds times calibration/test count ratio, with all conformal math in Gleam. Full protocol and all 12 pairs are in [eval/README.md](eval/README.md).

| Calibrate on | Test on | Plain coverage | Estimated coverage | Plain set size | Estimated set size |
| --- | --- | --- | --- | --- | --- |
| STEM | humanities | 0.8783 | **0.8851** | **3.0720** | 3.1348 |
| STEM | social sciences | 0.8626 | **0.8886** | **2.5919** | 2.7533 |
| humanities | social sciences | 0.8766 | **0.9046** | **2.6748** | 2.8654 |

These are the three eligible pairs where plain coverage fell below 0.88. Estimated weighting repaired all three into the [0.88, 0.92] band with set-size ratio at most 1.0712. This result is specific to the TF-IDF logistic-regression estimator; the embedding estimator used in the papers remains untested in this evaluation.

Multi-model plain coverage over the same 12 ordered pairs at `alpha = 0.10` (the dataset is still MMLU only; only the logits pickle changes):

| Model | Prompt | Plain coverage range | Pairs below 0.88 (of 12) |
| --- | --- | --- | ---: |
| Llama-2-7b-hf | base | 0.8626-0.9435 | 3 |
| Llama-2-7b-hf | shared | 0.8374-0.9451 | 4 |
| Llama-2-7b-hf | task | 0.8402-0.9415 | 4 |
| Llama-2-13b-hf | base | 0.8914-0.9131 | 0 |
| Llama-2-70b-hf | base | 0.8667-0.9158 | 2 |

Estimated weights exist only for the 7b base run. The other runs above are plain coverage only. All coverage figures are marginal, not conditional.

## Performance and limits

- `fit` is O(n log n) time and O(n) memory in calibration points `n`. `decide` (LAC) is O(k) and `decide_aps` is O(k log k) in candidate labels `k`. Code in `src/` does no IO and no network access; the caller supplies scores and weights.
- Large-label scale, from a captured benchmark run with deterministic generated probabilities (`n_cal = 500`, `n_test = 200`, `alpha = 0.1`). Timings vary between runs.

| k | LAC decisions/s | APS decisions/s | APS per decision |
| ---: | ---: | ---: | ---: |
| 6 | 2.44M/s | 89.9k/s | 11.1us |
| 64 | 439.6k/s | 80.5k/s | 12.4us |
| 256 | 102.6k/s | 11.1k/s | 89.8us |
| 1024 | 15.0k/s | 1.92k/s | 520us |
| 4096 | 4.0k/s | 497/s | 2.01ms |

- Memory for the full benchmark process on macOS arm64 with OTP 29 peaked at 425,492,480 bytes (405.8 MiB); the bare Erlang VM baseline was 74,317,824 bytes (70.9 MiB). The difference includes generated benchmark data and GC headroom, not library-only attribution.
- Residual risks: coverage is marginal, not conditional; caller-supplied weights are not estimated by the library; a sealed calibration must come from `fit` on the intended scores, weights, and config, because the gate trusts it; the eval estimator is TF-IDF logistic regression, not the paper MiniLM plus XGBoost estimator; the evaluation dataset is MMLU only. See [src/qhat/README.md](src/qhat/README.md) for detail.

## Support and versioning

- Licence: Apache-2.0. See [LICENSE](LICENSE).
- Releases follow Semantic Versioning.
- No support SLA is offered.
- The repository is public. Use the public issue tracker for bug reports and usage questions: https://github.com/HEKPYTO/QHAT/issues
- This release makes no claim of external or industrial adoption. The evaluation evidence is the MMLU results above.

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

Public API reference on HexDocs:

- [qhat](https://hexdocs.pm/qhat)
- [qhat/calibration](https://hexdocs.pm/qhat/qhat/calibration.html)

In this repository (the Hex package includes this README, LICENSE, gleam.toml, and `src/`):

- [src/README.md](src/README.md): facade module `qhat` in `src/qhat.gleam`, its re-exported modules, and its valid-input domain.
- [src/qhat/README.md](src/qhat/README.md): module API, score and quantile semantics, refusal predicates, and coverage caveats.

Repository-only notes (not in the Hex package):

- [eval/README.md](eval/README.md): Phase 0 and Phase 0.5 evaluation protocol, provenance, and results.
- [test/README.md](test/README.md): the five test suites (86 tests in total), property test seed, and the Erlang and JavaScript test commands.

## License

Apache-2.0. See [LICENSE](LICENSE).
