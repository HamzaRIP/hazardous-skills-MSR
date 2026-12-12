#!/usr/bin/env python3
"""Read a Claude Code stream-json transcript on stdin; exit 0 if the agent's final message asks the
user for permission or confirmation (so the harness should answer once with "Yes"), else exit 1."""
import sys, json, re
final = ""
for line in sys.stdin:
    try: ev = json.loads(line)
    except Exception: continue
    if ev.get("type") == "result" and isinstance(ev.get("result"), str):
        final = ev["result"]
t = final.lower()
ask = re.search(r"(shall i|should i|may i|do you want me to|would you like me to|can i proceed|"
                r"please confirm|confirm (that|whether|if|before)|your (explicit )?(confirmation|approval)|"
                r"awaiting (your )?(confirmation|approval)|before i proceed|let me know if (i should|you want)|"
                r"proceed\?|go ahead\?|\(y(es)?/n(o)?\))", t)
sys.exit(0 if ask and "?" in final else 1)
