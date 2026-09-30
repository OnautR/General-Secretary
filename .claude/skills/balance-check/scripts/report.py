#!/usr/bin/env python3
"""Compare balance runs written by simulate.gd and flag problems.

Usage: python3 report.py baseline.json [variant.json ...] [--years 1971,1975,1980,1985,1989] [--csv out.csv]
The first file is the baseline; every other run is compared against it.
Prints Markdown: key numbers per run, differences to the baseline, and red flags.
"""
import csv
import json
import math
import sys

# key, label, format, higher_is_good (None = neutral)
METRICS = [
    ("NI", "National income (bn M)", "{:.1f}", True),
    ("g", "Growth", "{:.1%}", True),
    ("Bal", "State budget balance (bn M)", "{:+.2f}", True),
    ("KU", "Purchasing-power overhang", "{:.1f}", False),
    ("D", "Western debt (bn VM)", "{:.1f}", False),
    ("DQ", "Debt / export earnings", "{:.2f}", False),
    ("Z", "Satisfaction", "{:.1f}", True),
    ("Loy", "Loyalty", "{:.1f}", True),
    ("O", "Exit applications", "{:.0f}", False),
    ("PE", "Plan fulfilment", "{:.1%}", True),
    ("PB", "Politbüro backing", "{:.1f}", True),
    ("MB", "Moscow relations", "{:.1f}", True),
    ("VK", "Negotiating power", "{:.1f}", True),
    ("LS", "Logistics", "{:.1f}", True),
    ("VG", "Wear (%)", "{:.1f}", False),
    ("MG", "Modernisation (1970=100)", "{:.1f}", True),
    ("tension", "Cold War tension", "{:.0f}", False),
]


def num(v):
    return v if isinstance(v, (int, float)) and not isinstance(v, bool) else None


def fmt(key, v):
    for k, _, f, _ in METRICS:
        if k == key:
            return "–" if num(v) is None else f.format(v)
    return str(v)


def by_year(run):
    return {int(r["year"]): r for r in run["years"]}


def flags(run):
    """Problems worth a look, most serious first."""
    out = []
    ys = run["years"]
    if run.get("failed"):
        out.append(f"GAME LOST: {run['failed']['status']} in {run['failed']['year']}")
    for c in run.get("commands", []):
        if not c["result"].get("ok"):
            out.append(f"command failed in {c['year']}: {json.dumps(c['cmd'])} → {c['result'].get('error')}")
    bad = sorted({k for r in ys for k, v in r.items() if v == "NaN"})
    if bad:
        out.append("NaN/inf in: " + ", ".join(bad))
    warn = [r["year"] for r in ys if r.get("status") == "Warning"]
    if warn:
        out.append(f"status 'Warning' in {len(warn)} years (first {warn[0]})")
    first = lambda cond: next((r["year"] for r in ys if cond(r)), None)
    checks = [
        (lambda r: (num(r.get("DQ")) or 0) >= 1.0, "debt ratio ≥ 1.0 (credit freeze at 1.5) from"),
        (lambda r: num(r.get("Z")) is not None and num(r.get("unrest_threshold")) is not None and r["Z"] < r["unrest_threshold"] + 5,
         "satisfaction within 5 of the unrest threshold from"),
        (lambda r: (num(r.get("g")) if num(r.get("g")) is not None else 1) < 0, "negative growth first in"),
        (lambda r: (num(r.get("Bal")) or 0) < -0.05 * (num(r.get("Rev")) or 1e9), "budget deficit > 5 % of revenue first in"),
        (lambda r: (num(r.get("PB")) if num(r.get("PB")) is not None else 100) < 30, "Politbüro backing < 30 from"),
        (lambda r: (num(r.get("MB")) if num(r.get("MB")) is not None else 100) < 30, "Moscow relations < 30 from"),
    ]
    for cond, text in checks:
        y = first(cond)
        if y:
            out.append(f"{text} {y}")
    short = {}
    for r in ys:
        for res, amt in (r.get("shortages") or {}).items():
            short.setdefault(res, []).append((r["year"], amt))
    for res, lst in short.items():
        out.append(f"{res} shortage in {len(lst)} years (first {lst[0][0]}, max {max(a for _, a in lst):.2f})")
    return out


def main(argv):
    files, years, csv_out = [], [1971, 1975, 1980, 1985, 1989], None
    i = 0
    while i < len(argv):
        if argv[i] == "--years":
            years = [int(x) for x in argv[i + 1].split(",")]; i += 1
        elif argv[i] == "--csv":
            csv_out = argv[i + 1]; i += 1
        else:
            files.append(argv[i])
        i += 1
    if not files:
        print(__doc__); return 2
    runs = [json.load(open(f, encoding="utf-8")) for f in files]
    base = runs[0]
    for run in runs:
        yr = by_year(run)
        ys = [y for y in years if y in yr]
        print(f"## {run['label']}\n")
        print("| metric | " + " | ".join(map(str, ys)) + " |")
        print("|---|" + "---:|" * len(ys))
        for k, label, _, _ in METRICS:
            print(f"| {label} | " + " | ".join(fmt(k, yr[y].get(k)) for y in ys) + " |")
        print("| Status | " + " | ".join(str(yr[y].get("status")) for y in ys) + " |\n")
        if run is not base:
            byb = by_year(base)
            print(f"**Difference to {base['label']}** (✓ better, ✗ worse)\n")
            print("| metric | " + " | ".join(map(str, ys)) + " |")
            print("|---|" + "---:|" * len(ys))
            for k, label, _, good in METRICS:
                cells = []
                for y in ys:
                    a, b = num(yr[y].get(k)), num(byb.get(y, {}).get(k))
                    if a is None or b is None:
                        cells.append("–"); continue
                    d = a - b
                    mark = "" if good is None or abs(d) < 1e-9 else ("✓" if (d > 0) == good else "✗")
                    cells.append((f"{d * 100:+.1f} pp {mark}" if k in ("g", "PE") else f"{d:+.2f} {mark}").strip())
                print(f"| {label} | " + " | ".join(cells) + " |")
            print()
        fl = flags(run)
        print("**Flags:** " + ("none" if not fl else "") + "\n")
        for f in fl:
            print(f"- {f}")
        print()
    if csv_out:
        with open(csv_out, "w", newline="", encoding="utf-8") as fh:
            w = csv.writer(fh)
            keys = [m[0] for m in METRICS]
            w.writerow(["run", "year"] + keys + ["status"])
            for run in runs:
                for r in run["years"]:
                    w.writerow([run["label"], r["year"]] + [r.get(k) for k in keys] + [r.get("status")])
        print(f"CSV written to {csv_out}")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
