"""Static census of the final evaluation (no model calls).

    jac run --no-serve experiments/final_eval/tools/census.jac -- <out.jsonl> <ir.agir> ...

Run from the repo root. Per IR: what OUR analysis decides, exactly as the
lowering calls it (extract_concurrency(ir, _lowering_bindings(ir))), once with
effects (default) and once carries-only (SIGIL_EFFECTS=0); every node's effects
with src/param/why; every code tool's inferred effects; the stages and alias
guards the lowering emits; analysis and lowering time.
"""

import os;
import sys;
import json;
import time;
import from src.compiler.mechanical.compiler { _load_ir, transpile_ir, _lowering_bindings, _alias_when_guards, _normalize_builtins, _widen_repair_reads }
import from src.compiler.mechanical.effects { infer_effects_explained }
import src.compiler.mechanical.concurrency as C;

def _conc(ir: any, binds: any, effects_on: bool) -> dict[str, any] {
    prev = os.environ.get("SIGIL_EFFECTS");
    if effects_on { os.environ.pop("SIGIL_EFFECTS", None); } else { os.environ["SIGIL_EFFECTS"] = "0"; }
    try { return C.extract_concurrency(ir, binds); }
    finally {
        if prev is None { os.environ.pop("SIGIL_EFFECTS", None); } else { os.environ["SIGIL_EFFECTS"] = prev; }
    }
}

def dump_one(p: str) -> dict[str, any] {
    with open(p) as f { txt = f.read(); }
    ir = _load_ir(txt);
    # the same prelude _transpile runs before its own extract_concurrency call
    # (without _normalize_builtins a bodiless write_file stub keeps the ACT
    # default fs:write(*), and the census disagreed with the lowering on hipaa)
    if isinstance(ir, dict) and not isinstance(ir.get("types"), dict) { ir["types"] = {}; }
    _alias_when_guards(ir);
    _normalize_builtins(ir);
    _widen_repair_reads(ir);
    t0 = time.perf_counter();
    binds = _lowering_bindings(ir);
    conc = _conc(ir, binds, True);
    t_an = time.perf_counter() - t0;
    conc_carries = _conc(ir, binds, False);
    t1 = time.perf_counter();
    src = "";
    err = "";
    try { src = transpile_ir(txt, "census_mod"); } except Exception as e { err = str(e)[:300]; }
    t_low = time.perf_counter() - t1;
    effs: dict[str, any] = {};
    for n in list(ir.get("nodes") or []) {
        if isinstance(n, dict) {
            nid = str(n.get("id"));
            try { effs[nid] = C._node_effects(n, ir, (binds or {}).get(nid)); }
            except Exception as e { effs[nid] = [{"error": str(e)[:200]}]; }
        }
    }
    tools: dict[str, any] = {};
    tdict = ir.get("tools") if isinstance(ir.get("tools"), dict) else {};
    for tn in tdict {
        tm = tdict[tn];
        if isinstance(tm, dict) {
            tools[str(tn)] = {"meta": tm, "inferred": infer_effects_explained(tm), "params": C._sig_params(str(tm.get("sig") or ""))};
        }
    }
    return {
        "ir": p, "nodes": list(ir.get("nodes") or []), "edges": list(ir.get("edges") or []),
        "conc": conc, "conc_carries": conc_carries, "segments": C._chain_segments(ir),
        "effects": effs, "tools": tools, "bindings": binds,
        "lowered_stages": src.count("# Effect-safe ILP stage"),
        "guarded_stages": src.count("if _ilp_distinct("),
        "lower_error": err, "analysis_ms": round(t_an * 1000, 2), "lowering_ms": round(t_low * 1000, 1)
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
