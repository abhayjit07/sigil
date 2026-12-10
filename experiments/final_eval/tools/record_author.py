#!/usr/bin/env python3
"""Record one blind author's metrics and freeze its IR hash.
    python3 tools/record_author.py <ID> <subagent_tokens> <tool_uses> <duration_ms> <validation_runs> <final> <findings_left> "<notes>" ["<first_run>"]
"""
import hashlib, json, os, sys
HERE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
a = sys.argv[1:]
v = {"id": a[0], "subagent_tokens": int(a[1]), "tool_uses": int(a[2]), "duration_ms": int(a[3]),
     "validation_runs": int(a[4]), "final": a[5], "findings_left": int(a[6]), "notes": a[7],
     "author": "Claude Code subagent (general-purpose, Opus 5.5)"}
if len(a) > 8: v["first_run"] = a[8]
v["ir_sha256"] = hashlib.sha256(open(os.path.join(HERE, "irs", a[0] + ".agir"), "rb").read()).hexdigest()
json.dump(v, open(os.path.join(HERE, "authoring", a[0] + ".json"), "w"), indent=1)
print("recorded", a[0], v["ir_sha256"][:12])
