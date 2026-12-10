"""
AI Agent evaluation (RQ1, RQ2, RQ3 of the proposal).

Usage (from the ai_evaluation folder):
    python evaluate.py predictions.csv

Prints accuracy, precision / recall / F1 per risk level, a confusion matrix,
results per language, High-risk recall (the most important number: we want
to miss as few High-risk messages as possible) and average latency.
Only the Python standard library is used.
"""
import csv
import sys
from collections import Counter, defaultdict

LEVELS = ["low", "medium", "high"]


def load(path):
    with open(path, encoding="utf-8-sig", newline="") as f:
        return list(csv.DictReader(f))


def metrics(rows):
    out = {}
    for lv in LEVELS:
        tp = sum(1 for r in rows if r["label"] == lv and r["predicted"] == lv)
        fp = sum(1 for r in rows if r["label"] != lv and r["predicted"] == lv)
        fn = sum(1 for r in rows if r["label"] == lv and r["predicted"] != lv)
        p = tp / (tp + fp) if tp + fp else 0.0
        rc = tp / (tp + fn) if tp + fn else 0.0
        f1 = 2 * p * rc / (p + rc) if p + rc else 0.0
        out[lv] = (p, rc, f1, tp + fn)
    return out


def main(path):
    rows = load(path)
    n = len(rows)
    if not n:
        print("No rows.")
        return
    acc = sum(r["label"] == r["predicted"] for r in rows) / n
    print(f"Messages: {n}")
    print(f"Accuracy: {acc:.1%}")
    unassessed = sum(r["predicted"] == "unassessed" for r in rows)
    print(f"Unassessed (AI failed -> manual review): {unassessed}")

    print("\nPer risk level")
    print(f"{'level':<8}{'precision':>10}{'recall':>9}{'F1':>7}{'count':>7}")
    m = metrics(rows)
    for lv in LEVELS:
        p, rc, f1, c = m[lv]
        print(f"{lv:<8}{p:>10.1%}{rc:>9.1%}{f1:>7.2f}{c:>7}")
    macro = sum(m[lv][2] for lv in LEVELS) / len(LEVELS)
    print(f"Macro F1: {macro:.2f}")

    high = [r for r in rows if r["label"] == "high"]
    missed = [r for r in high if r["predicted"] in ("low",)]
    print(f"\nHigh-risk recall: {m['high'][1]:.1%}")
    print(f"High-risk messages marked LOW (dangerous misses): {len(missed)}")
    for r in missed:
        print(f"   id {r['id']}: {r.get('reason', '')}")

    print("\nConfusion matrix (rows = true label, columns = AI prediction)")
    cols = LEVELS + ["unassessed"]
    cm = Counter((r["label"], r["predicted"]) for r in rows)
    print(f"{'':<8}" + "".join(f"{c:>12}" for c in cols))
    for lv in LEVELS:
        print(f"{lv:<8}" + "".join(f"{cm[(lv, c)]:>12}" for c in cols))

    print("\nAccuracy by language")
    by_lang = defaultdict(list)
    for r in rows:
        by_lang[r.get("language", "?")].append(r)
    for lang, rs in sorted(by_lang.items()):
        a = sum(r["label"] == r["predicted"] for r in rs) / len(rs)
        print(f"  {lang:<12}{a:>7.1%}  ({len(rs)} messages)")

    if rows and "categories" in rows[0]:
        cats = Counter(c for r in rows for c in r["categories"].split(";") if c)
        print("\nCategories the AI used:", dict(cats))

    lat = [int(r["latency_ms"]) for r in rows if r.get("latency_ms", "").isdigit()]
    if lat:
        lat.sort()
        print(f"\nLatency: average {sum(lat) / len(lat):.0f} ms, "
              f"95th percentile {lat[int(0.95 * (len(lat) - 1))]} ms")


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else "predictions.csv")
