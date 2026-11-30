"""Phase 0 census, data dump (EVALUATION_PLAN_3H.md). No model calls.

    jac run --no-serve experiments/effects/census.jac -- census_raw.jsonl <ir.agir> ...
    python3 experiments/effects/census_report.py census_raw.jsonl

Run from the repo root (`src.` imports resolve against the cwd). Per IR it dumps
what the analysis and the lowering decide: extract_concurrency's result, the
chain segments, every node's effects (with src/param/why), every code tool's
inferred effects, and how many stages and alias guards the lowering emits, plus
the analysis and lowering time. All aggregation is in census_report.py.
"""

import sys;
import json;
import time;
import from src.compiler.mechanical.compiler { _load_ir, transpile_ir }
import from src.compiler.mechanical.effects { infer_effects_explained }
import src.compiler.mechanical.concurrency as C;

def dump_one(p: str) -> dict[str, any] {
    with open(p) as f { txt = f.read(); }
    ir = _load_ir(txt);
    t0 = time.perf_counter();
    conc = C.extract_concurrency(ir);
    t_an = time.perf_counter() - t0;
    t1 = time.perf_counter();
    src = "";
    err = "";
    try {
        src = transpile_ir(txt, "census_mod");
    } except Exception as e {
        err = str(e)[:200];
    }
    t_low = time.perf_counter() - t1;
    effs: dict[str, any] = {};
    for n in list(ir.get("nodes") or []) {
        if isinstance(n, dict) {
            effs[str(n.get("id"))] = C._node_effects(n, ir);
        }
    }
    tools: dict[str, any] = {};
    tdict = dict(ir.get("tools") or dict());
    for tn in tdict {
        tm = tdict[tn];
        if isinstance(tm, dict) {
            tools[str(tn)] = {"meta": tm, "inferred": infer_effects_explained(tm), "params": C._sig_params(str(tm.get("sig") or ""))};
        }
    }
    return {
        "ir": p,
        "nodes": list(ir.get("nodes") or []),
        "edges": list(ir.get("edges") or []),
        "conc": conc,
        "segments": C._chain_segments(ir),
        "effects": effs,
        "tools": tools,
        "lowered_stages": src.count("# Effect-safe ILP stage"),
        "guarded_stages": src.count("if _ilp_distinct("),
        "lower_error": err,
        "analysis_ms": round(t_an * 1000, 2),
        "lowering_ms": round(t_low * 1000, 1)
    };
}

with entry:__main__ {
    args = sys.argv[1:];
    if "--" in args { args = args[args.index("--") + 1:]; }
    out_path = args[0];
    with open(out_path, "w") as fo {
        for p in args[1:] {
            if p.endswith(".agir") {
                fo.write(json.dumps(dump_one(p), `default=str) + "\n");
                print("dumped", p);
            }
        }
    }
}
