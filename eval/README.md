# Phase 0 and Phase 0.5 shift spike (throwaway eval scaffolding)

This directory is measurement scaffolding for the Phase 0 kill gate and the
Phase 0.5 estimated-weights follow-up. It is not the qhat library. Product
code under `src/` is untouched by this spike.

## Data provenance

Fetched at eval time into `eval/data/` (gitignored, never committed):

| File | Source URL | Licence | Size |
| --- | --- | --- | --- |
| `Llama-2-7b-hf_mmlu_10k_base_icl1.pkl` | https://raw.githubusercontent.com/smartyfh/LLM-Uncertainty-Bench/5d189dcc54dbde7f6a327e7139142aa41ff7c42c/outputs_base/Llama-2-7b-hf_mmlu_10k_base_icl1.pkl | MIT | 649982 bytes |
| `Llama-2-7b-hf_mmlu_10k_shared_icl1.pkl` | https://raw.githubusercontent.com/smartyfh/LLM-Uncertainty-Bench/5d189dcc54dbde7f6a327e7139142aa41ff7c42c/outputs_base/Llama-2-7b-hf_mmlu_10k_shared_icl1.pkl | MIT | 649982 bytes |
| `Llama-2-7b-hf_mmlu_10k_task_icl1.pkl` | https://raw.githubusercontent.com/smartyfh/LLM-Uncertainty-Bench/5d189dcc54dbde7f6a327e7139142aa41ff7c42c/outputs_base/Llama-2-7b-hf_mmlu_10k_task_icl1.pkl | MIT | 649982 bytes |
| `Llama-2-13b-hf_mmlu_10k_base_icl1.pkl` | https://raw.githubusercontent.com/smartyfh/LLM-Uncertainty-Bench/5d189dcc54dbde7f6a327e7139142aa41ff7c42c/outputs_base/Llama-2-13b-hf_mmlu_10k_base_icl1.pkl | MIT | 649982 bytes |
| `Llama-2-70b-hf_mmlu_10k_base_icl1.pkl` | https://raw.githubusercontent.com/smartyfh/LLM-Uncertainty-Bench/5d189dcc54dbde7f6a327e7139142aa41ff7c42c/outputs_base/Llama-2-70b-hf_mmlu_10k_base_icl1.pkl | MIT | 649982 bytes |
| `mmlu_10k.json` | https://raw.githubusercontent.com/smartyfh/LLM-Uncertainty-Bench/5d189dcc54dbde7f6a327e7139142aa41ff7c42c/data/mmlu_10k.json | MIT | 7549184 bytes |

Repository: https://github.com/smartyfh/LLM-Uncertainty-Bench at commit
`5d189dcc54dbde7f6a327e7139142aa41ff7c42c` (GitHub API licence SPDX `MIT`,
checked 2026-12-07). Fetch date: 2026-12-07.
Pickle verified after download: 10000 items, each with `id` and 6 float32
logits. The MMLU JSON has 10000 items; ids run 0 to 9999 in file order.

## How to fetch the data

```sh
mkdir -p eval/data
curl -L --fail -o eval/data/Llama-2-7b-hf_mmlu_10k_base_icl1.pkl https://raw.githubusercontent.com/smartyfh/LLM-Uncertainty-Bench/5d189dcc54dbde7f6a327e7139142aa41ff7c42c/outputs_base/Llama-2-7b-hf_mmlu_10k_base_icl1.pkl
curl -L --fail -o eval/data/Llama-2-7b-hf_mmlu_10k_shared_icl1.pkl https://raw.githubusercontent.com/smartyfh/LLM-Uncertainty-Bench/5d189dcc54dbde7f6a327e7139142aa41ff7c42c/outputs_base/Llama-2-7b-hf_mmlu_10k_shared_icl1.pkl
curl -L --fail -o eval/data/Llama-2-7b-hf_mmlu_10k_task_icl1.pkl https://raw.githubusercontent.com/smartyfh/LLM-Uncertainty-Bench/5d189dcc54dbde7f6a327e7139142aa41ff7c42c/outputs_base/Llama-2-7b-hf_mmlu_10k_task_icl1.pkl
curl -L --fail -o eval/data/Llama-2-13b-hf_mmlu_10k_base_icl1.pkl https://raw.githubusercontent.com/smartyfh/LLM-Uncertainty-Bench/5d189dcc54dbde7f6a327e7139142aa41ff7c42c/outputs_base/Llama-2-13b-hf_mmlu_10k_base_icl1.pkl
curl -L --fail -o eval/data/Llama-2-70b-hf_mmlu_10k_base_icl1.pkl https://raw.githubusercontent.com/smartyfh/LLM-Uncertainty-Bench/5d189dcc54dbde7f6a327e7139142aa41ff7c42c/outputs_base/Llama-2-70b-hf_mmlu_10k_base_icl1.pkl
curl -L --fail -o eval/data/mmlu_10k.json https://raw.githubusercontent.com/smartyfh/LLM-Uncertainty-Bench/5d189dcc54dbde7f6a327e7139142aa41ff7c42c/data/mmlu_10k.json
```

## How to run

```sh
cd eval
gleam run
gleam test
gleam run -m bench
```

`gleam run -m bench` benchmarks fit and decide timings on generated items for all 12 ordered pairs in the Results table below, at the documented per-pair counts (labels = 6, alpha = 0.1). It prints one line per pair with generation, fit, and decide timings, threshold, and accept, abstain, and refused counts, then a summary line with the maximum fit and decide timings across pairs. After that section, a large-k scale section fits a real calibration with `n_labels = k` for k in [6, 64, 256, 1024, 4096] (deterministic generated probabilities, n_cal = 500, n_test = 200, alpha = 0.1) and times LAC `decide` and APS `decide_aps` using a microsecond timer. Each scale line prints `fit_ms`, per-decision `decide_lac_us` and `decide_aps_us`, `lac_decisions_per_sec` and `aps_decisions_per_sec`, plus LAC and APS checksums and accept/abstain/refused counts. Example summary from an actual run:

```
summary max_fit_ms=4 max_decide_ms=5
```

`gleam run` reads `data/mmlu_10k.json` and a pickle selection, writes
`data/converted.jsonl` (10000 rows: id, subject, 6 logits), then prints the
results table and the kill/pass flags. Paths are relative to the `eval/`
directory. It prints the selected pickle as `pickle_path=...`.

Environment selection (run from `eval/`):

- `QHAT_PKL`: pickle path relative to `eval/`. Default:
  `data/Llama-2-7b-hf_mmlu_10k_base_icl1.pkl`.
- `QHAT_EST_WEIGHTS`: estimated-weights path relative to `eval/`. Default:
  `data/estimated_weights.jsonl`. The value `none` disables estimated
  weights (the estimated columns are reported unavailable and the Phase 0.5
  verdict is `UNVERIFIED`); plain and oracle numbers are unchanged.

## Converter approach

- `src/pickle_scan.gleam` is a Gleam pickle subset parser (stack machine with
  memo table) covering the opcodes present in this numpy pickle file,
  including FRAME, MEMOIZE/BINGET, SHORT_BINBYTES/BINBYTES,
  SHORT_BINUNICODE, STACK_GLOBAL, REDUCE/BUILD for the numpy ndarray
  reconstruction, and SETITEMS/APPENDS. It decodes float32 payloads manually
  bit by bit. It is a subset reader for this one file shape, not a general
  pickle library.
- `src/mmlu.gleam` reads the pretty-printed MMLU JSON line by line and picks
  out subject, supcategory, answer and id per record.
- Erlang FFI inside `eval/` (`src/qhat_eval_ffi.erl`, wrapped by
  `src/ffi.gleam`) is used only for file read/write, environment lookup, and process exit.
- `src/cp.gleam` implements softmax LAC scores, the regularised weighted
  quantile from architecture section 3.2, the oracle weight variants, and pair
  evaluation. `src/qhat_eval.gleam` is the entry point.

## Protocol

- Model logits: default is Llama-2-7B, prompt `base`, `icl1` (file name
  `Llama-2-7b-hf_mmlu_10k_base_icl1.pkl`). The multi-model section
  below changes only the pickle (selected with `QHAT_PKL`); the
  protocol is otherwise unchanged.
- Scores: LAC, `1 - p_true`, from softmax over the 6 logits. True label from
  the MMLU answer letter (A to D maps to 0 to 3).
- Excluded item indices: 1, 3, 5, 7, 9 (0-based; these equal the item ids).
  Remaining counts per supcategory group: STEM 2499, humanities 2499,
  social sciences 2497, other 2500.
- Pairs: all 12 ordered cross-category pairs (calibrate on one group, test on
  a disjoint group), alpha = 0.10. No pair was dropped; every test group has
  at least 1000 items.
- Plain CP: split conformal LAC quantile (the uniform-weight case of the
  regularised weighted quantile).
- Strict subject oracle (the required oracle): per calibration point,
  weight = (test share of the point fine subject) / (calibration share of the
  point fine subject). All results from this weighting are labelled
  "strict oracle" and are never reported as estimated-weight results.
- Supplementary oracle 1 (labelled "answer oracle"): per calibration point,
  weight = (test share of the point answer letter) / (calibration share).
- Supplementary diagnostic oracle (labelled "scorebin oracle"): per
  calibration point, weight from decile bins of the LAC score,
  (test share of the bin) / (calibration share of the bin), bins fixed by
  calibration-score deciles. This is an oracle upper-bound diagnostic over
  the score distribution. It is not a subject-weight result.
- Estimated weights (MiniLM embeddings plus XGBoost domain classifier) are
  out of scope for Phase 0 and were not implemented there. Phase 0.5 below
  uses a TF-IDF plus logistic-regression estimator instead; the MiniLM plus
  XGBoost estimator remains untested.

Sanity checks from the run: 10000 joined rows, 6 logits per row, softmax sums
deviate from 1 by at most 4.44e-16. Plain CP numbers for three pairs were
cross-checked with an independent jq computation from `converted.jsonl` and
matched.

## Results

Coverage is a fraction at alpha = 0.10. Percentages in the text are the
fraction times 100.

| Calibrate on | Test on | n_cal | n_test | Plain cov | Plain size | Strict oracle cov | Strict oracle size |
| --- | --- | --- | --- | --- | --- | --- | --- |
| STEM | humanities | 2499 | 2499 | 0.8783 | 3.0720 | 1.0000 (Unbounded) | 6.0000 |
| STEM | social sciences | 2499 | 2497 | 0.8626 | 2.5919 | 1.0000 (Unbounded) | 6.0000 |
| STEM | other | 2499 | 2500 | 0.8828 | 2.6592 | 1.0000 (Unbounded) | 6.0000 |
| humanities | STEM | 2499 | 2499 | 0.9187 | 3.3249 | 1.0000 (Unbounded) | 6.0000 |
| humanities | social sciences | 2499 | 2497 | 0.8766 | 2.6748 | 1.0000 (Unbounded) | 6.0000 |
| humanities | other | 2499 | 2500 | 0.8940 | 2.7396 | 1.0000 (Unbounded) | 6.0000 |
| social sciences | STEM | 2497 | 2499 | 0.9407 | 3.4705 | 1.0000 (Unbounded) | 6.0000 |
| social sciences | humanities | 2497 | 2499 | 0.9435 | 3.4197 | 1.0000 (Unbounded) | 6.0000 |
| social sciences | other | 2497 | 2500 | 0.9120 | 2.8944 | 1.0000 (Unbounded) | 6.0000 |
| other | STEM | 2500 | 2499 | 0.9251 | 3.3781 | 1.0000 (Unbounded) | 6.0000 |
| other | humanities | 2500 | 2499 | 0.9171 | 3.2753 | 1.0000 (Unbounded) | 6.0000 |
| other | social sciences | 2500 | 2497 | 0.8858 | 2.7292 | 1.0000 (Unbounded) | 6.0000 |

Supplementary oracle weightings (both labelled oracle, neither is the strict
subject oracle):

| Calibrate on | Test on | Answer oracle cov | Answer oracle size | Scorebin oracle cov | Scorebin oracle size |
| --- | --- | --- | --- | --- | --- |
| STEM | humanities | 0.8799 | 3.0928 | 0.8979 | 3.1880 |
| STEM | social sciences | 0.8610 | 2.5843 | 0.8886 | 2.7533 |
| STEM | other | 0.8832 | 2.6604 | 0.8900 | 2.7140 |
| humanities | STEM | 0.9175 | 3.3205 | 0.8983 | 3.2308 |
| humanities | social sciences | 0.8730 | 2.6595 | 0.8862 | 2.7348 |
| humanities | other | 0.8936 | 2.7356 | 0.8960 | 2.7596 |
| social sciences | STEM | 0.9407 | 3.4765 | 0.9171 | 3.3193 |
| social sciences | humanities | 0.9487 | 3.4521 | 0.9003 | 3.1956 |
| social sciences | other | 0.9132 | 2.9036 | 0.9040 | 2.8160 |
| other | STEM | 0.9251 | 3.3769 | 0.9027 | 3.2456 |
| other | humanities | 0.9231 | 3.3081 | 0.8903 | 3.1508 |
| other | social sciences | 0.8830 | 2.7052 | 0.9010 | 2.8285 |

## Kill criteria and pass bar (roadmap Phase 0)

Kill criteria, evaluated as written:

1. Plain CP coverage at least 89% on all subject pairs: NOT triggered.
   Plain coverage ranges from 0.8626 to 0.9435. Three pairs fall below 88%:
   STEM to humanities 0.8783, STEM to social sciences 0.8626, humanities to
   social sciences 0.8766.
2. Weighting lifts coverage by less than 2 points: triggered for the answer
   oracle (lifts are between -0.36 and +0.60 points across all pairs). Not
   triggered for the strict subject oracle, whose lift to 1.0000 is the
   trivial Unbounded result described below.
3. Set-size inflation above 20% at repaired coverage: TRIGGERED for the
   strict subject oracle. Its set size is 6.0000 on every pair, which is
   73% to 132% above the plain set size for the same pair.

Pass bar (at least one pair with plain coverage below 88% repaired to
88-92% with set size at most plain + 20%): NOT met by the strict subject
oracle (coverage 1.0000, outside the 88-92% band on every pair) and NOT met
by the answer oracle. The supplementary scorebin diagnostic oracle does meet
the pass bar on all three eligible pairs (STEM to humanities 0.8979 at size
3.1880, +3.8%; STEM to social sciences 0.8886 at size 2.7533, +6.2%;
humanities to social sciences 0.8862 at size 2.7348, +2.2%). That diagnostic
is an oracle over the score distribution, not a subject-weight result, so it
does not satisfy the pass bar as written for the subject-weight protocol.

## Verdict

KILL, by criterion 3, with the pass bar unmet on the required strict subject
oracle weighting.

Load-bearing caveat: the strict subject oracle is degenerate by construction
on this protocol. The 57 fine subjects each belong to exactly one
supcategory group, so for a pure-group calibration set tested on a disjoint
group, every calibration point has subject share 0.00 in the test group,
every weight is 0, and the regularised weighted quantile is Unbounded. The
1.0000 coverage and 6.0000 set size above are that degeneracy, not a repair.
The estimated embedding density-ratio estimator (MiniLM plus XGBoost) is the
mechanism that gives nonzero weights across disjoint subject groups in the
DS-CP paper, and it was out of scope here and remains untested by this spike.
Read this verdict as: subject-label oracle weights and answer-label oracle
weights do not repair coverage on this protocol, while an oracle over the
score distribution shows reweighting headroom exists in principle. Whether
estimated embedding weights capture any of that headroom is an open question
this spike does not answer.

## Phase 0.5: estimated density-ratio weights

Owner ruling after Phase 0: run estimated weights before accepting any kill.
Phase 0.5 trains a domain classifier per ordered pair and exports estimated
density-ratio weights. All conformal math stays in the Gleam harness.

Estimator used:

- Text per item: question plus choice texts from `mmlu_10k.json`, joined with
  spaces.
- Features: TF-IDF union of word n-grams 1-2 (max 20000 features,
  sublinear tf) and char_wb n-grams 3-5 (max 20000 features, sublinear tf).
- Classifier: logistic regression (C = 1.0, lbfgs, max_iter 1000),
  domain label 1 = test group, 0 = calibration group.
- Density ratio per DS-CP section 3.3:
  `what = [p / (1 - p)] * (n_cal / n_test)`, where p is the out-of-fold
  predicted probability that a calibration item belongs to the test domain.
  Probabilities are clipped to [1e-9, 1 - 1e-9] as a numeric guard only.
  The section 3.2 regularisation in the Gleam harness then uses
  `lambda = max what` and the infinity mass `lambda / (sum what + lambda)`;
  no other clipping or normalisation is applied. Weight scale does not
  affect the quantile because lambda scales with the weights.

Cross-fitting scheme (exact): for each pair, the calibration and test items
form one pool labelled by domain only. A stratified 5-fold split
(shuffle, seed 0) is made on the domain label. For each fold, TF-IDF and
logistic regression are fitted on the other four folds only, and
probabilities are predicted for the held-out fold. Weights for calibration
points come only from these out-of-fold predictions; no item is scored by a
classifier that trained on it.

Deviation from the paper estimator: the paper uses all-MiniLM-L6-v2
embeddings (384 dimensions) with an untuned XGBoost domain classifier. This
spike uses TF-IDF surface text features with logistic regression and
feature caps instead; no embeddings are computed. Escalation to MiniLM was
not triggered: the estimator run reported out-of-fold domain AUC per pair
from 0.9411 to 0.9974, and the cached weights reproduce `n_eff` from 260.9
to 992.6 and a largest top-5 weight share of 8.9%, so weights do not
collapse onto fewer than 5 points. Domains are
highly separable by text, so calibration-item weights are mostly small
(mean weight 0.16 to 0.58 per pair) with relative differences carrying the
signal.

Weights provenance: `eval/weights_tfidf.py` (throwaway Python scaffolding,
no conformal math in it) run from the worktree root with
`uv run --python 3.12 --no-project --with scikit-learn==1.9.1 python eval/weights_tfidf.py`.
The cached weights were produced with scikit-learn 1.9.1.
Output is `eval/data/estimated_weights.jsonl`: 29985 rows (one per pair per
calibration item after the Phase 0 exclusions), gitignored and never
committed. The Gleam harness loads it by item id
(`eval/src/est_weights.gleam`); run `gleam run` from `eval/` after the
Python step. If the file is absent or a pair is incomplete, the harness
prints a notice, marks the estimated column unavailable for the affected
pairs, and reports `PHASE05_VERDICT UNVERIFIED estimated_weights_incomplete`
instead of a pass or kill. A corrupt or unreadable weights file exits 1.

Results (plain numbers recomputed by the harness and unchanged from
Phase 0):

| Calibrate on | Test on | Plain cov | Plain size | Estimated cov | Estimated size | n_eff | lambda | mass |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| STEM | humanities | 0.8783 | 3.0720 | 0.8851 | 3.1348 | 992.6 | 2.8614 | 0.9927 |
| STEM | social sciences | 0.8626 | 2.5919 | 0.8886 | 2.7533 | 742.1 | 10.6880 | 0.9863 |
| STEM | other | 0.8828 | 2.6592 | 0.8884 | 2.6992 | 813.6 | 10.7571 | 0.9903 |
| humanities | STEM | 0.9187 | 3.3249 | 0.9467 | 3.5170 | 260.9 | 17.4721 | 0.9691 |
| humanities | social sciences | 0.8766 | 2.6748 | 0.9046 | 2.8654 | 439.6 | 15.2429 | 0.9823 |
| humanities | other | 0.8940 | 2.7396 | 0.9112 | 2.8856 | 291.0 | 20.0173 | 0.9783 |
| social sciences | STEM | 0.9407 | 3.4705 | 0.9615 | 3.6438 | 500.9 | 14.6342 | 0.9829 |
| social sciences | humanities | 0.9435 | 3.4197 | 0.9539 | 3.4885 | 917.2 | 7.4594 | 0.9879 |
| social sciences | other | 0.9120 | 2.8944 | 0.9628 | 3.3524 | 566.6 | 23.1475 | 0.9835 |
| other | STEM | 0.9251 | 3.3781 | 0.9295 | 3.4073 | 567.5 | 13.6382 | 0.9881 |
| other | humanities | 0.9171 | 3.2753 | 0.9303 | 3.3473 | 656.5 | 7.9967 | 0.9861 |
| other | social sciences | 0.8858 | 2.7292 | 0.8962 | 2.7973 | 493.5 | 23.0469 | 0.9843 |

Eligible pairs (plain coverage below 0.88), with lift in coverage points:

| Calibrate on | Test on | Plain cov | Estimated cov | Lift (pts) | Plain size | Estimated size | Size ratio |
| --- | --- | --- | --- | --- | --- | --- | --- |
| STEM | humanities | 0.8783 | 0.8851 | +0.68 | 3.0720 | 3.1348 | 1.0204 |
| STEM | social sciences | 0.8626 | 0.8886 | +2.60 | 2.5919 | 2.7533 | 1.0622 |
| humanities | social sciences | 0.8766 | 0.9046 | +2.80 | 2.6748 | 2.8654 | 1.0712 |

Verdict (Phase 0.5 criteria): PASS. All three eligible pairs are repaired
into the [0.88, 0.92] band with mean set size at most plain size times 1.20
(ratios 1.0204, 1.0622, 1.0712). The deciding pair with the largest lift is
humanities to social sciences: 0.8766 to 0.9046 (+2.80 pts) at size ratio
1.0712. Estimated-weighted results are labelled estimated throughout and are
never reported as oracle results. The Phase 0 strict-oracle KILL above stands
for that weighting; it is superseded for the estimated-weighting question by
this PASS. Caveat: this PASS is specific to the TF-IDF logistic-regression
estimator above, not to the paper MiniLM plus XGBoost estimator, which
remains untested. An independent jq recomputation of the weighted quantile
for STEM to social sciences from `converted.jsonl` and the exported weights
matched the Gleam coverage, size, `n_eff`, lambda, and mass.

## Large-k benchmark scale

Scale lines from an actual `gleam run -m bench` run (timings vary between
runs; checksums and counts are deterministic for the generated inputs):

```
scale k=6 n_cal=500 n_test=200 fit_ms=0.204 decide_lac_us=0.41 decide_aps_us=11.12 lac_decisions_per_sec=2439024.3902439023 aps_decisions_per_sec=89928.05755395684 lac_checksum=1760 aps_checksum=1759 lac_accept=8 lac_abstain=192 lac_refused=0 aps_accept=7 aps_abstain=193 aps_refused=0
scale k=64 n_cal=500 n_test=200 fit_ms=0.117 decide_lac_us=2.275 decide_aps_us=12.43 lac_decisions_per_sec=439560.43956043955 aps_decisions_per_sec=80450.52292839903 lac_checksum=205309 aps_checksum=349887 lac_accept=0 lac_abstain=200 lac_refused=0 aps_accept=0 aps_abstain=200 aps_refused=0
scale k=256 n_cal=500 n_test=200 fit_ms=0.122 decide_lac_us=9.745 decide_aps_us=89.815 lac_decisions_per_sec=102616.72652642381 aps_decisions_per_sec=11133.99766186049 lac_checksum=2890724 aps_checksum=6161130 lac_accept=0 lac_abstain=200 lac_refused=0 aps_accept=0 aps_abstain=200 aps_refused=0
scale k=1024 n_cal=500 n_test=200 fit_ms=0.126 decide_lac_us=66.86 decide_aps_us=519.945 lac_decisions_per_sec=14956.625785222854 aps_decisions_per_sec=1923.2803469597745 lac_checksum=36792397 aps_checksum=102671719 lac_accept=0 lac_abstain=200 lac_refused=0 aps_accept=0 aps_abstain=200 aps_refused=0
scale k=4096 n_cal=500 n_test=200 fit_ms=0.13 decide_lac_us=250.985 decide_aps_us=2013.95 lac_decisions_per_sec=3984.3018507082097 aps_decisions_per_sec=496.53665681868966 lac_checksum=746073935 aps_checksum=1671237683 lac_accept=0 lac_abstain=200 lac_refused=0 aps_accept=0 aps_abstain=200 aps_refused=0
```

## Multi-model plain coverage (MMLU only)

The dataset is still MMLU only: every run below uses the same
`mmlu_10k.json` items and the same 12 ordered cross-category pairs at
alpha = 0.10. Only the model logits pickle changes. The 7b base run uses
the existing estimated weights; the other four runs use
`QHAT_EST_WEIGHTS=none`, so only plain coverage is summarised here.

| Model | Prompt | Min plain coverage | Max plain coverage | Pairs below 0.88 (of 12) |
| --- | --- | --- | --- | --- |
| Llama-2-7b-hf | base | 0.8626 | 0.9435 | 3 |
| Llama-2-7b-hf | shared | 0.8374 | 0.9451 | 4 |
| Llama-2-7b-hf | task | 0.8402 | 0.9415 | 4 |
| Llama-2-13b-hf | base | 0.8914 | 0.9131 | 0 |
| Llama-2-70b-hf | base | 0.8667 | 0.9158 | 2 |
