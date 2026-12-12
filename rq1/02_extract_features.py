"""Run the detector on every distinct skill of GitSkills.

Output: rq1/out/features.parquet, one row per distinct skill (1,877,981 rows) with
  repo_full_name, path, body_chars, has_scripts,
  n_repos      number of repositories holding a file with the same content (over all 3.8M files),
  <type>       the four command types (destructive, remote_exec, privilege, force_auto_approve).

Takes about 30 minutes and 5 GB of memory on two cores. Requires duckdb and pandas.
"""
import os, glob, time
import duckdb, pandas as pd
import pyarrow.parquet as pq
import detector as D

HERE = os.path.dirname(os.path.abspath(__file__))
DATA = os.path.join(HERE, "data", "gitskills", "data")
OUT = os.path.join(HERE, "out"); os.makedirs(OUT + "/tmp", exist_ok=True)

con = duckdb.connect(os.path.join(OUT, "work.duckdb"))
con.execute("SET memory_limit='2GB'"); con.execute("SET threads=1")
con.execute(f"SET temp_directory='{OUT}/tmp'"); con.execute("SET preserve_insertion_order=false")
t0 = time.time()

# Bundled scripts: script-like files next to each SKILL.md, concatenated (first 20,000 characters of
# each file, at most 200,000 characters per skill).
if "scripts" not in [r[0] for r in con.execute("show tables").fetchall()]:
    con.execute(f"""CREATE TABLE scripts AS
      SELECT repo_full_name, artifact_path AS path,
             substr(string_agg(substr(content, 1, 20000), chr(10)), 1, 200000) AS script_text
      FROM read_parquet('{DATA}/artifact_siblings/*.parquet')
      WHERE entry_type = 'file' AND content IS NOT NULL
        AND regexp_matches(lower(entry_name), '{D.SCRIPT_RX}')
      GROUP BY 1, 2""")
print("scripts", con.execute("select count(*) from scripts").fetchone()[0], round(time.time() - t0), "s", flush=True)

# Spread: number of repositories holding each distinct content (all files, not only distinct ones).
con.execute(f"""CREATE OR REPLACE TEMP TABLE copies AS
  SELECT file_sha, count(DISTINCT repo_full_name)::INT AS n_repos
  FROM read_parquet('{DATA}/artifacts/*.parquet') GROUP BY 1""")

parts = []
tmp = os.path.join(OUT, "tmp", "part.parquet")
for f in sorted(glob.glob(f"{DATA}/artifacts/*.parquet")):
    # Write each part (with its copy counts) to disk and stream it in batches; fetch the bundled
    # scripts of this part's skills separately. Keeps memory under about 4 GB.
    con.execute(f"""COPY (SELECT a.repo_full_name, a.path, a.content, a.body_chars, a.has_scripts,
                                 coalesce(c.n_repos, 1) AS n_repos
        FROM read_parquet('{f}') a LEFT JOIN copies c USING (file_sha)
        WHERE a.dedup_primary = 1 AND a.content IS NOT NULL) TO '{tmp}' (FORMAT parquet)""")
    sc_part = con.execute(f"""SELECT s.repo_full_name, s.path, s.script_text FROM scripts s
        SEMI JOIN (SELECT repo_full_name, path FROM '{tmp}') k USING (repo_full_name, path)""").df()
    scripts_of = dict(zip(zip(sc_part.repo_full_name, sc_part.path), sc_part.script_text)); del sc_part
    for batch in pq.ParquetFile(tmp).iter_batches(batch_size=10000):
        a = batch.to_pandas()
        rows = []
        for r, pth, content in zip(a.repo_full_name, a.path, a.content):
            sc = scripts_of.get((r, pth)) or ""
            rows.append(D.risk_flags(content, sc))
        parts.append(pd.concat([a[["repo_full_name", "path", "body_chars", "has_scripts", "n_repos"]].reset_index(drop=True),
                                pd.DataFrame(rows)], axis=1))
        del a, batch
    del scripts_of
    print(os.path.basename(f), sum(map(len, parts)), round(time.time() - t0), "s", flush=True)
os.remove(tmp)

feat = pd.concat(parts, ignore_index=True).sort_values(["repo_full_name", "path"], ignore_index=True)  # fixed order
feat.to_parquet(os.path.join(OUT, "features.parquet"), index=False)
print(len(feat), "distinct skills ->", os.path.join(OUT, "features.parquet"))
