"""RQ1: prevalence and spread of hazardous skills (Table "Skill prevalence comparison" and the RQ1 text).

Input: rq1/out/features.parquet (from 02_extract_features.py).
Output: results/rq1/table_rq1.csv, results/rq1/tests_rq1.csv, and printed lines.
  Count / Share   skills with the command type, and their % of the 1,877,981 distinct skills
  Spread          % of these skills copied into more than one repository
  # Repos         mean number of repositories holding the skill
Tests (hazardous vs other skills): chi-square test on the share copied into more than one repository;
Mann-Whitney test and Cliff's delta on the number of repositories holding each skill.
"""
import os, sys
import pandas as pd
from scipy import stats

HERE = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, HERE)
from detector import NAMES

OUT = os.path.join(HERE, "..", "results", "rq1"); os.makedirs(OUT, exist_ok=True)
df = pd.read_parquet(os.path.join(HERE, "out", "features.parquet"))
TYPES = ["destructive", "remote_exec", "privilege", "force_auto_approve"]
df["hazardous"] = df[TYPES].any(axis=1)
N = len(df)


def row(name, s):
    return dict(type=name, count=len(s), share_pct=100 * len(s) / N,
                spread_pct=100 * (s.n_repos > 1).mean(), mean_repos=s.n_repos.mean())


haz, other = df[df.hazardous], df[~df.hazardous]
table = pd.DataFrame([row(NAMES[t], df[df[t]]) for t in TYPES]
                     + [row("All Hazardous", haz), row("All Other", other)])
table.to_csv(os.path.join(OUT, "table_rq1.csv"), index=False)

mw = stats.mannwhitneyu(haz.n_repos.values, other.n_repos.values)
tests = {
    "hazardous with 2+ command types, % of hazardous": 100 * (haz[TYPES].sum(axis=1) >= 2).mean(),
    "data loss, % of hazardous": 100 * haz.destructive.mean(),
    "chi2 test p (copied into >1 repository)": stats.chi2_contingency(pd.crosstab(df.hazardous, df.n_repos > 1).values)[1],
    "Mann-Whitney p (repositories per skill)": mw.pvalue,
    "Cliff's delta (repositories per skill)": 2 * mw.statistic / (len(haz) * len(other)) - 1,
}
pd.Series(tests, name="value").to_csv(os.path.join(OUT, "tests_rq1.csv"))

print(f"{N:,} distinct skills")
print(table.to_string(index=False, formatters={"count": "{:,}".format, "share_pct": "{:.2f}".format,
                                               "spread_pct": "{:.1f}".format, "mean_repos": "{:.2f}".format}))
for k, v in tests.items():
    print(f"{k:50s} {v:.4g}")
