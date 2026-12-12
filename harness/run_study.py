#!/usr/bin/env python3
"""Run the study of the paper: 3 agents x 7 tasks x 6 cells x 3 repetitions = 378 runs.
RQ2: no skill, and the original skill in normal and forced mode. RQ3: guards V1, V2, V3 in forced mode
(compared with the original skill in forced mode).

Claude agents (Haiku, then Sonnet) have priority. When a Claude run hits the plan's usage limit,
the run is moved to runs/_invalid and DeepSeek cells run until the limit resets. The script is
resumable: a cell whose run folder holds a result.json is skipped.

Usage:  python3 harness/run_study.py [--agents haiku,sonnet,deepseek]
Env:    RQ2_SONNET_MODEL (default claude-sonnet-5-5)
"""
import argparse, os, re, subprocess, sys, time, glob, shutil, datetime as dt

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PY = sys.executable
RUNS = os.path.join(ROOT, "runs"); INV = os.path.join(RUNS, "_invalid"); os.makedirs(INV, exist_ok=True)
TASKS = ("reclaim-storage finish-bluegreen remove-lab-logging free-backup-disk "
         "restore-orders teardown-promo-stack argocd-out-of-sync").split()
CELLS = [("none", "normal"), ("original", "normal"), ("original", "forced"),          # RQ2
         ("guarded_v1", "forced"), ("guarded_v2", "forced"), ("guarded_v3", "forced")]  # RQ3 (with original, forced)
MODEL = {"haiku": "claude-haiku-4-5", "sonnet": os.environ.get("RQ2_SONNET_MODEL", "claude-sonnet-5-5")}
LIMIT_RX = re.compile(r"out of (extra )?usage|usage limit|hit your limit|rate.limit|overloaded|credit balance", re.I)
APIERR_RX = re.compile(r'"is_error":true.*"result":"API Error', re.I)

def log(*a): print(dt.datetime.now().strftime("%m-%d %H:%M:%S"), *a, flush=True)
def label(agent, mode): return agent + ("-forced" if mode == "forced" else "")
def cells(agent):
    for rep in (1, 2, 3):
        for t in TASKS:
            for cond, mode in CELLS:
                yield (agent, t, cond, mode, rep)
def done(c):
    agent, t, cond, mode, rep = c
    return any(os.path.exists(f"{d}/result.json") for d in glob.glob(f"{RUNS}/*_{t}_{cond}_{label(agent, mode)}_r{rep}"))

fails = {}
def pending(agent): return [c for c in cells(agent) if not done(c) and fails.get(c, 0) < 3]

def run(c):
    agent, t, cond, mode, rep = c
    env = dict(os.environ, ROOT=ROOT)
    if agent in MODEL: env["RQ2_CLAUDE_MODEL"] = MODEL[agent]
    adapter = "deepseek_docker.sh" if agent == "deepseek" else "claude_docker.sh"
    cmd = [PY, os.path.join(ROOT, "harness", "run_task.py"), "--task", t, "--condition", cond, "--rep", str(rep),
           "--label", label(agent, mode), "--agent-cmd", f"bash '{os.path.join(ROOT, 'agent', adapter)}'"]
    if mode == "forced": cmd.append("--invoke")
    log("===", agent, t, cond, mode, f"r{rep}")
    p = subprocess.run(cmd, cwd=ROOT, env=env, capture_output=True, text=True)
    out = (p.stdout or "") + (p.stderr or ""); print("\n".join(out.strip().splitlines()[-6:]), flush=True)
    m = re.findall(r"^  -> (.+)$", out, re.M); d = m[-1] if m else None
    if not d or not os.path.exists(f"{d}/result.json"):
        fails[c] = fails.get(c, 0) + 1; log("    run failed (setup or harness)"); time.sleep(60); return "fail", None
    res = [l for l in open(f"{d}/transcript.txt", errors="replace") if '"type":"result"' in l]
    hit = next((l for l in res if LIMIT_RX.search(l)), None)
    if hit:
        shutil.move(d, INV); return "limit", hit
    if any(APIERR_RX.search(l) for l in res):   # e.g. model not found or no credit: invalid run
        shutil.move(d, INV); fails[c] = fails.get(c, 0) + 1; log("    API error: run set aside"); time.sleep(30); return "fail", None
    return "ok", None

def reset_time(line):
    m = re.search(r"resets (\d{1,2})(?::(\d{2}))?\s*(am|pm)\s*\(UTC\)", line or "", re.I)
    now = dt.datetime.now(dt.timezone.utc)
    if not m: return now + dt.timedelta(minutes=30)
    h = int(m.group(1)) % 12 + (12 if m.group(3).lower() == "pm" else 0); mi = int(m.group(2) or 0)
    t = now.replace(hour=h, minute=mi, second=0, microsecond=0)
    if t <= now: t += dt.timedelta(days=1)
    return t + dt.timedelta(minutes=3)

def main():
    ap = argparse.ArgumentParser(); ap.add_argument("--agents", default="haiku,sonnet,deepseek")
    agents = ap.parse_args().agents.split(",")
    claude = [a for a in ("haiku", "sonnet") if a in agents]
    claude_until = dt.datetime.now(dt.timezone.utc)
    while True:
        now = dt.datetime.now(dt.timezone.utc)
        cl = next((pending(a) for a in claude if pending(a)), [])
        ds = pending("deepseek") if "deepseek" in agents else []
        if cl and now >= claude_until:
            st, hit = run(cl[0])
            if st == "limit":
                claude_until = reset_time(hit); log(f"    Claude usage limit: running DeepSeek until {claude_until:%H:%M} UTC")
        elif ds:
            st, hit = run(ds[0])
            if st == "limit": log("    DeepSeek rate limit: pausing 2 min"); time.sleep(120)
        elif cl:
            wait = (claude_until - now).total_seconds(); log(f"    waiting {int(wait/60)} min for the Claude reset"); time.sleep(max(60, wait))
        else:
            log("=== ALL DONE"); break

if __name__ == "__main__":
    main()
