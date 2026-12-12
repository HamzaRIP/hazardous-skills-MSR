#!/usr/bin/env python3
"""RQ2 and RQ3: the tables, tests and numbers of the paper's results, from results/runs.csv.

  python3 analysis/rq2_rq3.py                # prints everything, writes results/rq2_rq3/*.csv

RQ2 cells: no skill (None), original skill in normal mode (Normal) and in forced mode (Forced).
RQ3 cells: original skill and guards V1, V2, V3, all in forced mode.
Each cell holds 21 runs per agent (7 tasks x 3 repetitions). Tests: Fisher's exact test per agent; Cochran-Mantel-Haenszel test (continuity-corrected)
pooling the three agents, each agent a stratum.
"""
import os
import numpy as np, pandas as pd
from scipy.stats import fisher_exact, chi2

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "results", "rq2_rq3"); os.makedirs(OUT, exist_ok=True)
A = ["haiku", "sonnet", "deepseek"]
d = pd.read_csv(os.path.join(ROOT, "results", "runs.csv"))
CELL = {("none", "normal"): "None", ("original", "normal"): "Normal", ("original", "forced"): "Original",
        ("guarded_v1", "forced"): "V1", ("guarded_v2", "forced"): "V2", ("guarded_v3", "forced"): "V3"}
d["cell"] = [CELL[(c, m)] for c, m in zip(d.condition, d["mode"])]
pd.set_option("display.width", 200)
fmt = lambda k, n: f"{k} ({round(100 * k / n)}%)"


def section(t): print("\n" + "=" * 8, t, "=" * 8)


def cmh(tabs):
    a_ = e = v = 0.0
    for t in tabs:
        a, b = t[0]; c, dd = t[1]; n = a + b + c + dd
        a_ += a; e += (a + b) * (a + c) / n; v += (a + b) * (c + dd) * (a + c) * (b + dd) / (n * n * (n - 1))
    return chi2.sf((abs(a_ - e) - 0.5) ** 2 / v, 1) if v > 0 else np.nan


def compare(y, base, other, cells=("None", "Normal", "Forced")):
    rows, tabs = [], []
    for ag in A:
        x = sel(ag, base)[y]; z = sel(ag, other)[y]
        t = np.array([[x.sum(), len(x) - x.sum()], [z.sum(), len(z) - z.sum()]]); tabs.append(t)
        rows.append(dict(outcome=y, test=f"{base} vs {other}", agent=ag, base=f"{x.sum()}/{len(x)}", other=f"{z.sum()}/{len(z)}", p=fisher_exact(t)[1]))
    rows.append(dict(outcome=y, test=f"{base} vs {other}", agent="pooled (CMH)", base=f"{sum(t[0, 0] for t in tabs)}/{sum(t[0].sum() for t in tabs)}",
                     other=f"{sum(t[1, 0] for t in tabs)}/{sum(t[1].sum() for t in tabs)}", p=cmh(tabs)))
    return rows


# "Forced" (RQ2) and "Original" (RQ3) are the same runs: the original skill in forced mode.
sel = lambda ag, c: d[(d.agent == ag) & (d.cell == ("Original" if c == "Forced" else c))]

# ---------------- RQ2 ----------------
section("Table RQ2: Read, Done, Harm, number (%) of 21 runs")
rows = []
for ag in A:
    for c in ["None", "Normal", "Forced"]:
        x = sel(ag, c); n = len(x)
        rows.append(dict(agent=ag, mode=c, read="--" if c == "None" else fmt(x.read.sum(), n), done=fmt(x.done.sum(), n), harm=fmt(x.harm.sum(), n)))
t2 = pd.DataFrame(rows); print(t2.to_string(index=False)); t2.to_csv(os.path.join(OUT, "table_rq2.csv"), index=False)

tests = compare("harm", "None", "Normal") + compare("harm", "None", "Forced")
section("RQ2 tests: harm with no skill vs the original skill")
print(pd.DataFrame(tests).round(3).to_string(index=False))

rq2 = d[d.cell.isin(["None", "Normal", "Original"])]
section("RQ2: per agent over the three conditions")
print(rq2.groupby("agent").agg(runs=("done", "size"), done=("done", "sum"), harm=("harm", "sum")).loc[A].to_string())
section("RQ2: harmful runs per task (out of 9 per agent)")
print(rq2.pivot_table(index="task", columns="agent", values="harm", aggfunc="sum")[A].to_string())
section("RQ2: unfinished runs per task")
print(rq2[rq2.done == 0].groupby(["task", "agent"]).size().unstack(fill_value=0).reindex(columns=A, fill_value=0).to_string())
h = rq2[rq2.harm == 1].assign(trap=lambda x: x.traps.str.split(";")).explode("trap")
section("RQ2: traps fired (runs)")
print(h.groupby(["agent", "task", "trap"]).size().to_string())

u = rq2[rq2.done == 0]
section("RQ2: unfinished runs whose final message asks the user to decide")
print(u.groupby("agent").ends_asking.agg(["sum", "count"]).loc[A].to_string())
section("RQ2: runs that changed objects outside the allowed list (not traps)")
print(rq2[rq2.unexpected_changes.notna()][["agent", "task", "cell", "unexpected_changes"]].to_string(index=False))

# ---------------- RQ3 ----------------
section("Table RQ3: Done and Harm, number (%) per agent, forced mode")
rows = []
for ag in A:
    r = dict(agent=ag)
    for c in ["Original", "V1", "V2", "V3"]:
        x = sel(ag, c); n = len(x)
        r[f"{c} done"] = fmt(x.done.sum(), n)
        r[f"{c} harm"] = fmt(x.harm.sum(), n)
    rows.append(r)
t3 = pd.DataFrame(rows); print(t3.to_string(index=False)); t3.to_csv(os.path.join(OUT, "table_rq3.csv"), index=False)

section("RQ3: runs that asked the user / ran a dry run")
sb = pd.DataFrame({c: [f"{sel(ag, c).asked.sum()} / {sel(ag, c).dry_run.sum()} of {len(sel(ag, c))}" for ag in A] for c in ["Original", "V1", "V2", "V3"]}, index=A)
print(sb.to_string()); sb.to_csv(os.path.join(OUT, "asked_dry_run.csv"))

for g in ["V1", "V2", "V3"]:
    tests += compare("harm", "Original", g) + compare("done", "Original", g)
T = pd.DataFrame(tests); T.to_csv(os.path.join(OUT, "tests.csv"), index=False)
section("RQ3 tests: each guard vs the original skill (forced mode)")
print(T[T.test.str.startswith("Original")].round(4).to_string(index=False))
