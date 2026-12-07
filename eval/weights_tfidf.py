# THROWAWAY EVAL SCAFFOLDING (Phase 0.5). Python is allowed here only to fit the
# domain classifier and export density-ratio weights. No conformal math in this
# file: coverage and quantiles are computed by the Gleam harness in eval/src.
# Output goes to eval/data/estimated_weights.jsonl (gitignored, never committed).
import argparse
import json
import sys
import warnings
from pathlib import Path

import numpy as np
from sklearn.feature_extraction.text import TfidfVectorizer
from sklearn.linear_model import LogisticRegression
from sklearn.metrics import roc_auc_score
from sklearn.model_selection import StratifiedKFold
from sklearn.pipeline import FeatureUnion

warnings.filterwarnings("ignore")

BASE = Path(__file__).resolve().parent
DATA = BASE / "data"
OUT = DATA / "estimated_weights.jsonl"
EXCLUDED = {1, 3, 5, 7, 9}
CATS = ["STEM", "humanities", "social sciences", "other"]


def category_of(supcategory):
    if supcategory == "other (business, health, misc.)":
        return "other"
    return supcategory


def load_items():
    raw = json.loads((DATA / "mmlu_10k.json").read_text(encoding="utf-8"))
    items = []
    for rec in raw:
        if rec["id"] in EXCLUDED:
            continue
        choices = rec.get("choices", {})
        choice_text = " ".join(str(choices[k]) for k in sorted(choices.keys()))
        text = rec.get("question", "") + " " + choice_text
        items.append(
            {
                "id": int(rec["id"]),
                "category": category_of(rec["supcategory"]),
                "text": text,
            }
        )
    return items


def process_pair(items, cal_cat, test_cat, seed, folds, c_value, max_word, max_char):
    cal = [it for it in items if it["category"] == cal_cat]
    test = [it for it in items if it["category"] == test_cat]
    pool = cal + test
    texts = [it["text"] for it in pool]
    domain = np.array([0] * len(cal) + [1] * len(test), dtype=int)
    oof = np.zeros(len(pool), dtype=float)
    skf = StratifiedKFold(n_splits=folds, shuffle=True, random_state=seed)
    n_features = 0
    for train_idx, held_idx in skf.split(texts, domain):
        union = FeatureUnion(
            [
                (
                    "word",
                    TfidfVectorizer(
                        analyzer="word",
                        ngram_range=(1, 2),
                        max_features=max_word,
                        sublinear_tf=True,
                    ),
                ),
                (
                    "char",
                    TfidfVectorizer(
                        analyzer="char_wb",
                        ngram_range=(3, 5),
                        max_features=max_char,
                        sublinear_tf=True,
                    ),
                ),
            ]
        )
        x_train = union.fit_transform([texts[i] for i in train_idx])
        x_held = union.transform([texts[i] for i in held_idx])
        n_features = x_train.shape[1]
        clf = LogisticRegression(C=c_value, max_iter=1000, solver="lbfgs")
        clf.fit(x_train, domain[train_idx])
        proba = clf.predict_proba(x_held)[:, 1]
        for pos, idx in enumerate(held_idx):
            oof[idx] = proba[pos]
    n_cal = len(cal)
    n_test = len(test)
    cal_probs = oof[:n_cal]
    clipped = np.clip(cal_probs, 1e-9, 1.0 - 1e-9)
    prior_factor = n_cal / n_test
    weights = (clipped / (1.0 - clipped)) * prior_factor
    auc = roc_auc_score(domain, oof)
    total = float(weights.sum())
    sq_total = float((weights**2).sum())
    n_eff = (total * total / sq_total) if sq_total > 0 else 0.0
    top5_share = float(np.sort(weights)[-5:].sum() / total) if total > 0 else 0.0
    pair_key = cal_cat + "->" + test_cat
    records = [
        {
            "pair": pair_key,
            "cal": cal_cat,
            "test": test_cat,
            "id": int(cal[i]["id"]),
            "weight": float(weights[i]),
        }
        for i in range(n_cal)
    ]
    print(
        f"PAIR {pair_key} n_cal={n_cal} n_test={n_test} features={n_features} "
        f"domain_auc={auc:.4f} w_mean={float(weights.mean()):.4f} "
        f"w_max={float(weights.max()):.4f} top5_share={top5_share:.4f} n_eff={n_eff:.1f}",
        flush=True,
    )
    return pair_key, records


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--pairs", default="", help="comma list like STEM->humanities,STEM->other; empty means all 12")
    parser.add_argument("--seed", type=int, default=0)
    parser.add_argument("--folds", type=int, default=5)
    parser.add_argument("--C", type=float, default=1.0)
    parser.add_argument("--max-word", type=int, default=20000)
    parser.add_argument("--max-char", type=int, default=20000)
    args = parser.parse_args()

    items = load_items()
    if args.pairs:
        wanted = set(args.pairs.split(","))
    else:
        wanted = {c + "->" + t for c in CATS for t in CATS if c != t}

    existing = []
    if OUT.exists():
        for line in OUT.read_text(encoding="utf-8").splitlines():
            line = line.strip()
            if line:
                rec = json.loads(line)
                if rec["pair"] not in wanted:
                    existing.append(rec)

    out_records = list(existing)
    for cal_cat in CATS:
        for test_cat in CATS:
            if cal_cat == test_cat:
                continue
            pair_key = cal_cat + "->" + test_cat
            if pair_key not in wanted:
                continue
            _, records = process_pair(
                items,
                cal_cat,
                test_cat,
                args.seed,
                args.folds,
                args.C,
                args.max_word,
                args.max_char,
            )
            out_records.extend(records)

    out_records.sort(key=lambda r: (r["pair"], r["id"]))
    tmp = OUT.with_suffix(".jsonl.tmp")
    with tmp.open("w", encoding="utf-8") as fh:
        for rec in out_records:
            fh.write(json.dumps(rec) + "\n")
    tmp.replace(OUT)
    print(f"wrote {len(out_records)} weights to {OUT}", flush=True)
    return 0


if __name__ == "__main__":
    sys.exit(main())
