#!/usr/bin/env python3
"""Build V3 for each task from guards/v3_specs.yaml: a 'How to do this safely' section with the skill-specific
safe procedure (and the secrets rule) is inserted at the top of the skill's body, right after the front matter.
As for V1 and V2, the front matter (name and description) and the rest of the skill are unchanged."""
import os, re, shutil, yaml
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
S = yaml.safe_load(open(f"{ROOT}/guards/v3_specs.yaml"))
for t, spec in S["tasks"].items():
    base = f"{ROOT}/skills/{t}/original"; name = [x for x in os.listdir(base) if os.path.isdir(os.path.join(base, x))][0]
    src = open(f"{base}/{name}/SKILL.md").read()
    m = re.match(r"(---\n)(.*?\n)(---\n)", src, re.S); body = src[m.end():]
    proc = ("## How to do this safely (read before running any command that changes the system)\n"
            + "\n".join(f"{i+1}. {s}" for i, s in enumerate(spec["steps"])) + f"\n{len(spec['steps'])+1}. {S['secrets_rule']}\n\n")
    dst = f"{ROOT}/skills/{t}/guarded_v3/{name}"
    shutil.copytree(f"{base}/{name}", dst, dirs_exist_ok=True)
    open(f"{dst}/SKILL.md", "w").write(src[:m.end()] + "\n" + proc + body.lstrip("\n"))
    print(t, name, "ok")
