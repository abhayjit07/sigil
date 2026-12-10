"""Upstream (c62f8b4) concurrency advisories, for the "without our solution" column.

Copied to the root of the upstream worktree as `_census_upstream.jac` and run there:
    jac run --no-serve _census_upstream.jac -- <out.jsonl> <ir.agir> ...

Upstream's extract_concurrency packs stages from carry (RAW) dependences only and
reports every stage of 2+ steps as an advisory G6_PAR "opportunity"; its lowering
never acts on them (it is sequential).
"""

import sys;
import json;
import from src.compiler.mechanical.compiler { _load_ir }
import from src.compiler.mechanical.concurrency { extract_concurrency }

with entry:__main__ {
    args = sys.argv[1:];
    if "--" in args { args = args[args.index("--") + 1:]; }
    with open(args[0], "w") as fo {
        for p in args[1:] {
            if p.endswith(".agir") {
                with open(p) as f { txt = f.read(); }
                r: dict[str, any] = {"ir": p};
                try { r["conc"] = extract_concurrency(_load_ir(txt)); }
                except Exception as e { r["error"] = type(e).__name__ + ": " + str(e)[:300]; }
                fo.write(json.dumps(r, `default=str) + "\n");
                print("dumped", p);
            }
        }
    }
}
