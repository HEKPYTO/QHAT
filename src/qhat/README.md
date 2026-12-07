# qhat core modules

Pure Gleam library code. No IO, no model calls. The caller supplies
per-label probabilities for calibration points and for candidates, plus
one weight per calibration point. Refusals are values, not exceptions.

## Public API

```gleam
qhat.fit(
  scores: List(Float),
  weights: Weights,
  alpha: Float,
) -> Result(Calibration, Refusal)

qhat.fit_with_config(
  config: Config,
  scores: List(Float),
  weights: Weights,
) -> Result(Calibration, Refusal)

// Config(alpha: Float, n_min: Int, n_eff_min: Float, n_labels: Int)
// default_config(alpha) = Config(alpha, n_min: 200,
//   n_eff_min: default_n_eff_min(alpha), n_labels: 0)
// n_labels 0 means unset: candidate label count is not checked.

qhat.decide(cal: Calibration, probs: List(Float)) -> Decision
qhat.decide_aps(cal: Calibration, probs: List(Float)) -> Decision
// Decision = Accept(label: Int) | Abstain(labels: List(Int))
//          | Refused(reason: Refusal)
qhat.scores(cal: Calibration) -> List(Float)
qhat.weights(cal: Calibration) -> List(Float)
qhat.n(cal: Calibration) -> Int
qhat.n_eff(cal: Calibration) -> Float
qhat.lambda(cal: Calibration) -> Float
qhat.mass(cal: Calibration) -> Float
qhat.alpha(cal: Calibration) -> Float
qhat.threshold(cal: Calibration) -> Float
qhat.n_labels(cal: Calibration) -> Int

qhat.lac(probs: List(Float), label: Int) -> Float
qhat.aps(probs: List(Float), label: Int) -> Float

qhat.uniform(count: Int) -> Weights        // UniformWeights constructor
qhat.explicit(values: List(Float)) -> Weights
qhat.values(weights: Weights) -> List(Float)
```

Submodules: `qhat/score` (LAC, APS), `qhat/quantile` (regularised
weighted quantile, `Finite(Float)` or `Unbounded`),
`qhat/weights` (provider type, validation, weight statistics),
`qhat/calibration` (fit, config, refusal reasons),
`qhat/gate` (decide, decide_aps). The `qhat` facade re-exports the
types and functions above by alias and wrapper.

A `Calibration` is opaque: only `fit` and `fit_with_config`
construct it, and the gate trusts it. Read its recorded statistics
with the accessors above: `scores`, `weights` (expanded), `n`,
`n_eff`, `lambda`, `mass`, `alpha`, `threshold` (the finite
quantile), and `n_labels` (from config, 0 when unset).

## Scores

LAC score for a label: one minus the probability of that label.
An out of range label scores 1.0. This matches the Phase 0 eval
harness exactly.

APS score for a label, deterministic version: the sum of the
probabilities of every label whose probability is greater than or
equal to this label probability. Greater labels contribute in full,
all labels tied with this label contribute in full, and the label
own mass is included. An out of range label scores 1.0. There is no
randomisation. Example with probabilities [0.25, 0.5, 0.25]: label 0
scores 0.5 + 0.25 + 0.25 = 1.0, label 1 scores 0.5, label 2 scores 1.0.

Fit scores and the gate function must use the same score kind.
Calibrating with LAC scores and calling `decide_aps`, or the reverse,
compares a threshold against the wrong score scale.

`decide` and `decide_aps` validate candidate probabilities elementwise
and do not require them to sum to 1. Pass normalised probabilities when
using APS. `lac` and `aps` are unchecked helpers. The gate trusts the
sealed calibration and validates only candidate probabilities and the
candidate label count.

## Regularised weighted quantile

Given calibration pairs (score, weight), write S for the sum of the
weights and lambda for the maximum weight. The denominator is
S + lambda. The extra lambda is mass placed at infinity
(the delta-infinity mass lambda / (S + lambda)), so the finite
scores carry total mass S / (S + lambda), called `mass` here.

The quantile at level 1 - alpha is the smallest score at which the
cumulative weight, divided by S + lambda, first reaches 1 - alpha,
walking scores in ascending order. If S / (S + lambda) is below
1 - alpha the walk never reaches the level: the result is
`Unbounded`, never the maximum score and never a clamped value.

Uniform weights of 1.0 give denominator n + 1 and walk steps of
1 / (n + 1), so the result is exactly the split conformal order
statistic S_(k) with k = ceil((n + 1) * (1 - alpha)), 1-based, when
k is at most n. Scaling every weight by the same positive constant
scales S and lambda together and leaves the quantile unchanged.

## Weight statistics and validation

- `lambda` = maximum weight, 0.0 for an empty list.
- `n_eff` = S squared divided by the sum of squared weights,
  0.0 when S or the squared sum is 0. For uniform weights `n_eff`
  equals n. Scaling all weights by a positive constant leaves
  `n_eff` and `mass` unchanged.
- `mass` = S / (S + lambda), 0.0 when S is 0.

The stat helpers assume validated non-negative weights; `fit` validates
before calling them.

Validation of the caller supplied weights, in order: length must
equal the number of scores (`LengthMismatch(expected, actual)`),
then each weight, in list order, must not be NaN (`NanWeight`,
detected by float trichotomy: a NaN is neither below, above, nor
equal to zero), must not be infinite (`InfiniteWeight`), and must
not be negative (`NegativeWeight`). Zero weights are allowed. NaN
and infinite detection matters on runtimes that can represent NaN
or infinity; Erlang floats cannot hold NaN or infinity values at all.

## Fit refusals

`fit_with_config` checks, in this order, and refuses with the first
reason that applies:

1. `BadConfig` - config is invalid: `alpha` is not finite or not in
   (0, 1), `n_eff_min` is not finite or is below 0, `n_min` is
   below 0, or `n_labels` is below 0.
2. `BadWeights(error)` - weight validation failed as above.
3. `BadScores` - a score is not finite or not in [0, 1].
4. `TooFewPoints` - n is below `n_min` (default 200, configurable).
5. `InsufficientMass` - mass S / (S + lambda) is strictly below
   1 - alpha. This is the eval harness Unbounded condition, applied
   before the quantile is computed. `alpha` = 0 never reaches this
   step: it refuses as `BadConfig` at step 1.
6. `LowNEff` - n_eff is strictly below `n_eff_min`. The default is
   ((1 - alpha) / alpha) squared for alpha above 0, capped at
   1.0e308 when alpha is so small that the square is effectively
   unbounded. Non-positive alpha never reaches this step because
   step 1 refuses it first. The squared bound is the DS-CP Prop. 4.5 form used
   here: the sum of squared weights is at least lambda squared, so
   n_eff at most (S / lambda) squared, hence n_eff at or above
   ((1 - alpha) / alpha) squared implies S / lambda at or above
   (1 - alpha) / alpha, which rearranges to infinity mass
   lambda / (S + lambda) at or below alpha. Config may override
   `n_eff_min` directly.

Because step 5 runs before step 6, `LowNEff` is reachable only when
mass passes but n_eff does not: for example 9 weights of 1.0 plus
191 weights of 0.01 at alpha 0.1 give mass about 0.916 (passes) and
n_eff about 13.2 against a bound of 81 (refuses).

After the checks, the regularised weighted quantile is computed.
`Unbounded` there also maps to `InsufficientMass`; given step 5 it
is a defensive fallback, not an expected path.

## Gate decisions

`decide` and `decide_aps` first check, in order:

1. `BadProbs` - a candidate probability is not finite or not in
   [0, 1].
2. `LabelCountMismatch(expected, actual)` - candidate label count
   against `n_labels` when `n_labels` is above 0.

A sealed `Calibration` is trusted: the gate does not revalidate its
stored statistics and does not recheck its mass. Only `fit` and
`fit_with_config` construct a `Calibration`.

Prediction sets, labels in ascending index order:

- LAC (`decide`): label included when its probability is at least
  1 - threshold. This is the eval harness set construction.
- APS (`decide_aps`): label included when its APS score (above) is
  at most threshold. `decide_aps` sorts (probability, index) pairs
  descending, groups exact ties so every tied label gets the same
  cumulative APS score, assigns each label the cumulative sum of
  all probabilities at or above its value, restores ascending index
  order, and filters by threshold.

`decide` is linear in candidate count; `decide_aps` is O(k log k)
in candidate count, dominated by the sort.

A prediction set with exactly one label is `Accept(label)`. Every
other set, including the empty set and the full set, is
`Abstain(labels)`. Accept means the set is a singleton. It does not
mean the label is known to be correct.

## Performance and limits

- `fit` is O(n log n) time in calibration points `n`: the weighted quantile sorts the (score, weight) pairs. It is O(n) memory: the expanded weights and scores are stored in the `Calibration` record, plus the scaled and sorted pair lists used during the quantile walk.
- `decide` (LAC) is O(k) in candidate labels `k`: one pass over the candidate probabilities. `decide_aps` is O(k log k): it sorts candidate (probability, index) pairs descending, groups exact ties, and walks the cumulative sums once before restoring index order.
- No code in `src/` does IO or network access. Every function is pure over caller-supplied lists and floats; the caller supplies scores, weights, and candidate probabilities.
- The synthetic bench in `eval/` (`gleam run -m bench`) fixes 6 labels for its per-pair summary and reports millisecond-scale fit and decide times there. A separate large-k scale section in the same bench measures `decide` and `decide_aps` for k up to 4096: in the captured run APS per-decision time ranged from 11.1us at k = 6 to 2.01ms at k = 4096, following the O(k log k) sort in `decide_aps`. Timings vary between runs; see [eval/README.md](../../eval/README.md) for the scale lines.
- Residual risks:
  - Coverage is marginal over calibration and test draws, not conditional on a subgroup, a subject, or a single candidate. See the coverage caveat below.
  - Caller-supplied weights are not estimated by the library. Weight quality is the caller responsibility; `fit` checks weight shape and collapse statistics only.
  - `decide_aps` sorts per decision, so large label counts pay O(k log k) per decision, not quadratic recomputation.
  - `Calibration` is opaque (sealed): callers cannot construct or update it by hand, and only `fit` produces it. The gate trusts the sealed record, so a calibration must come from `fit` on the intended scores, weights, and config.
  - The eval estimator is TF-IDF logistic regression. It is not the paper MiniLM plus XGBoost estimator, and results using the eval estimator do not establish results for that estimator. See [eval/README.md](../../eval/README.md).

## Coverage caveat

Coverage is marginal over the calibration and test draws, under
exchangeability between calibration and test points for the plain
(uniform weight) case, and under the caller supplied weights being
the intended density ratios for the weighted case. It is not
conditional coverage for a subgroup, a subject, or a single
candidate, and no individual decision is guaranteed correct.
Weight quality is the caller responsibility: the library checks
weight shape and weight collapse statistics (mass, n_eff), it does
not estimate density ratios. When the checks fail the library
refuses rather than returning a set built on a degenerate quantile.
