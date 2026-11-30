"""Concurrency extraction (SkillRT AOT Pass 3 — made mechanical).

SkillRT's insight: 76% of skills carry procedural structure, but *sequential
prose does not reflect actual data dependencies* — so their compiler runs an
LLM-assisted analysis to recover a step DAG (inputs consumed, outputs
produced) and then extracts DLP / ILP / TLP. Up to 3.2x end-to-end.

The AG-IR is a strictly better substrate for the same pass: the IO view
already TYPES the dataflow (`reads` / `writes` / `produced_by` carries), so
the DAG SkillRT must ask a model to guess is simply *read off the IR* — no
LLM, no recovery error. What sigil lacked was the pass itself: the PARALLEL
decision was model-judged (`spawn_note`) and validated only for being
*stated*, never for being *right*.

extract_concurrency(ir) -> {
  "stages":        [[node ids]]   ILP: consecutive chain nodes with no mutual
                                  data dependency, packed into parallel stages
  "opportunities": [str]          stages of >=2 (missed parallelism) — advisory
  "issues":        [str]          FALSE parallelism: a PARALLEL whose branches
                                  share moving data (hard G6_PAR gate issues —
                                  read-shared/write-isolated is the law, A.6)
  "dlp":           [str]          list-typed carry feeding one tool-backed
                                  code node: an item-parallel map candidate
}

Deterministic, judgment-free — it belongs to the MECHANICAL half. The ai gate
(G6_PAR) wraps it; lowering stages to `flow`/`wait` is the natural next step (the
generated modules' PARALLEL lowering already uses that mechanism).
"""

import from src.sigil_ais { canonical_opcode }
import from .toolib { BUILTINS }

# control-flow node types that end a linear chain (a BRANCH fans out to
# EXCLUSIVE alternatives — never a parallel stage; PARALLEL is already parallel)
glob _BARRIERS: list[any] = ["BRANCH", "PARALLEL", "LOOP", "RETURN"];

def _lst(v: any) -> list[any] {
    return list(v) if isinstance(v, list) else [];
}

def _dct(v: any) -> dict[str, any] {
    return v if isinstance(v, dict) else {};
}

def _slist(v: any) -> list[any] {
    return [str(x) for x in v] if isinstance(v, list) else [];
}

def _nodes(ir: any) -> list[any] {
    return _lst(_dct(ir).get("nodes"));
}

def _edges(ir: any) -> list[any] {
    return _lst(_dct(ir).get("edges"));
}

def _ntype(n: any) -> str {
    return canonical_opcode(_dct(n).get("type", ""));
}

def _is_hil(n: any) -> bool {
    return "REQUIRE HUMAN GATE" in str(_dct(n).get("doc", ""));
}

def _producers(ir: any) -> dict[str, any] {
    # carry name -> producing node id. Node `writes` is authoritative; the
    # walker.carries `produced_by` fills any carry no node declares.
    prod: dict[str, any] = {};
    for n in _nodes(ir) {
        for w in _slist(_dct(n).get("writes")) { prod[w] = str(_dct(n).get("id", "")); }
    }
    carries = _dct(_dct(_dct(ir).get("walker")).get("carries"));
    for kv in carries.items() {
        cname = str(kv[0]);
        meta = _dct(kv[1]);
        if (cname not in prod) and meta.get("produced_by") {
            prod[cname] = str(meta.get("produced_by"));
        }
    }
    return prod;
}

def _data_deps(ir: any) -> dict[str, any] {
    # node id -> direct data-dependency node ids (producers of what it reads)
    prod = _producers(ir);
    deps: dict[str, any] = {};
    for n in _nodes(ir) {
        nid = str(_dct(n).get("id", ""));
        dd: list = [];
        for r in _slist(_dct(n).get("reads")) {
            p = str(prod.get(r, ""));
            if p and (p != nid) and (p not in dd) { dd.append(p); }
        }
        deps[nid] = dd;
    }
    return deps;
}

def _parse_effect(raw: str) -> dict[str, str] {
    s = str(raw or "").strip();
    if (not s) or (s == "pure") {
        return {"kind": "pure", "mode": "none", "target": ""};
    }
    target = "*";
    head = s;
    if "(" in s and s.endswith(")") {
        idx = s.index("(");
        head = s[:idx].strip();
        inner = s[idx + 1:-1].strip();
        if inner { target = inner; }
    }
    if ":" in head {
        parts = head.split(":", 1);
        return {"kind": parts[0].strip().lower(), "mode": parts[1].strip().lower(), "target": target};
    }
    if head.lower() == "proc" {
        return {"kind": "proc", "mode": "exec", "target": target};
    }
    return {"kind": head.lower(), "mode": "write", "target": target};
}

def _sig_params(sig: str) -> list[str] {
    s = str(sig or "").strip();
    if ("(" not in s) or (")" not in s) { return []; }
    inner = s[s.index("(") + 1:s.index(")")];
    out: list[str] = [];
    for raw_p in inner.split(",") {
        p = raw_p.strip();
        if not p { continue; }
        if "=" in p { p = p.split("=", 1)[0].strip(); }
        if ":" in p { p = p.split(":", 1)[0].strip(); }
        if p { out.append(p); }
    }
    return out;
}

def _bind_effect_target(target: str, param_names: list[str], reads: list[any]) -> str {
    t = str(target or "").strip();
    if (not t) or (t == "*") { return "*"; }
    rlist = [str(r) for r in reads];
    if t in rlist { return t; }
    if t in param_names {
        pidx = param_names.index(t);
        if pidx < len(rlist) { return rlist[pidx]; }
    }
    if (len(rlist) == 1) and (t in ["path", "url", "file", "dir", "target", "channel"]) {
        return rlist[0];
    }
    return t;
}

# A declared tool named after a builtin, with no body/command of its own, IS that
# builtin: the lowering embeds it (compiler.jac `_normalize_builtins`). Read its
# effects the same way. Taking the stub as written gave it no effects, so the ACT
# fallback `fs:write(*)` made every such write alias every other and no stage formed.
def _builtin_backed(name: str, tm: dict[str, any]) -> dict[str, any] {
    if _slist(tm.get("effects")) or (name not in BUILTINS) { return tm; }
    if str(tm.get("body") or "").strip() or str(tm.get("command") or "").strip() { return tm; }
    merged = dict(_dct(BUILTINS.get(name)));
    merged.update({k: v for (k, v) in tm.items() if v});   # author's serves/doc win; effects come from the builtin
    return merged;
}

def _node_tool_meta(n: any, ir: any) -> dict[str, any] {
    nid = str(_dct(n).get("id", ""));
    tname = str(_dct(n).get("tool", "")).strip();
    tools = _dct(_dct(ir).get("tools"));
    if tname and (tname in tools) {
        return _builtin_backed(tname, _dct(tools.get(tname)));
    }
    for kv in tools.items() {
        tm = _dct(kv[1]);
        if nid in _slist(tm.get("serves")) { return _builtin_backed(str(kv[0]), tm); }
    }
    if tname and (tname in BUILTINS) {
        return _dct(BUILTINS.get(tname));
    }
    return {};
}

def _node_effects(n: any, ir: any) -> list[dict[str, str]] {
    raw_effs = _slist(_dct(n).get("effects"));
    if raw_effs {
        return [_parse_effect(e) for e in raw_effs];
    }
    tmeta = _node_tool_meta(n, ir);
    tool_effs = _slist(tmeta.get("effects"));
    reads = _slist(_dct(n).get("reads"));
    if tool_effs {
        pnames = _sig_params(str(tmeta.get("sig", "")));
        bound: list[dict[str, str]] = [];
        for te in tool_effs {
            pe = _parse_effect(te);
            pe["target"] = _bind_effect_target(pe["target"], pnames, reads);
            bound.append(pe);
        }
        return bound;
    }
    nt = _ntype(n);
    if nt in ["SELECT", "EXTRACT", "MUTATE", "GENERATE", "DELEGATE"] {
        au = _dct(_dct(n).get("autonomy"));
        if _slist(au.get("tools")) {
            return [{"kind": "proc", "mode": "exec", "target": "*"}];
        }
        return [{"kind": "pure", "mode": "none", "target": ""}];
    }
    if nt == "COMPUTE" {
        return [{"kind": "pure", "mode": "none", "target": ""}];
    }
    if nt == "OBSERVE" {
        surf = str(tmeta.get("surface", "")).upper();
        if "NET" in surf {
            return [{"kind": "net", "mode": "read", "target": "*"}];
        }
        return [{"kind": "fs", "mode": "read", "target": "*"}];
    }
    if nt == "ACT" {
        surf = str(tmeta.get("surface", "")).upper();
        if surf.startswith("OBSERVE") {
            return [{"kind": "fs", "mode": "read", "target": "*"}];
        }
        return [{"kind": "fs", "mode": "write", "target": "*"}];
    }
    return [{"kind": "pure", "mode": "none", "target": ""}];
}

def _targets_alias(t1: str, t2: str) -> bool {
    if (t1 == "*") or (t2 == "*") or (not t1) or (not t2) { return True; }
    return t1 == t2;
}

def _effect_pair_conflicts(e1: dict[str, str], e2: dict[str, str]) -> bool {
    k1 = e1["kind"];
    k2 = e2["kind"];
    if (k1 == "pure") or (k2 == "pure") { return False; }
    if (k1 == "proc") or (k2 == "proc") { return True; }
    if k1 != k2 { return False; }
    if (e1["mode"] == "read") and (e2["mode"] == "read") { return False; }
    return _targets_alias(e1["target"], e2["target"]);
}

def _effects_conflict(effs1: list[dict[str, str]], effs2: list[dict[str, str]]) -> str {
    for e1 in effs1 {
        for e2 in effs2 {
            if _effect_pair_conflicts(e1, e2) {
                s1 = e1["kind"] + ":" + e1["mode"] + ("(" + e1["target"] + ")" if e1["target"] else "");
                s2 = e2["kind"] + ":" + e2["mode"] + ("(" + e2["target"] + ")" if e2["target"] else "");
                return s1 + " vs " + s2;
            }
        }
    }
    return "";
}

def _trans_deps(nid: str, deps: dict[str, any], memo: dict[str, any]) -> list[any] {
    # transitive data dependencies, memoized DFS (cycle-safe: a repair LOOP's
    # back-edge can make the carry graph cyclic — mark-before-recurse)
    if nid in memo { return _lst(memo.get(nid)); }
    memo[nid] = [];
    acc: list[any] = [];
    for d in _lst(deps.get(nid)) {
        ds = str(d);
        if ds not in acc { acc.append(ds); }
        for t in _trans_deps(ds, deps, memo) {
            if t not in acc { acc.append(t); }
        }
    }
    memo[nid] = acc;
    return list(acc);
}

def _reach(start: str, succ: dict[str, any]) -> list[any] {
    seen: list[any] = [start];
    frontier: list[any] = [start];
    while frontier {
        cur = str(frontier.pop());
        for nxt in _lst(succ.get(cur)) {
            if nxt not in seen { seen.append(nxt); frontier.append(nxt); }
        }
    }
    return seen;
}

def _plain(nid: str, by_id: dict[str, any]) -> bool {
    # "plain" = eligible to sit inside a linear chain: not a control barrier,
    # not a human gate
    n = by_id.get(nid);
    if n is None { return False; }
    return (_ntype(n) not in _BARRIERS) and (not _is_hil(n));
}

def _chain_segments(ir: any) -> list[any] {
    # maximal linear runs of "plain" nodes: each link u->v where u has exactly
    # one out-edge, v exactly one in-edge, and neither is a control barrier or
    # a human gate. These are the spans where prose ORDER may exceed data NEED.
    nodes = _nodes(ir);
    by_id: dict[str, any] = {};
    for n in nodes { by_id[str(_dct(n).get("id", ""))] = n; }
    outs: dict[str, any] = {};
    ins: dict[str, any] = {};
    for e in _edges(ir) {
        f = str(_dct(e).get("from", ""));
        t = str(_dct(e).get("to", ""));
        outs[f] = _lst(outs.get(f)) + [t];
        ins[t] = _lst(ins.get(t)) + [f];
    }
    segments: list[any] = [];
    assigned: list[any] = [];
    for n in nodes {
        nid = str(_dct(n).get("id", ""));
        if (nid in assigned) or (not _plain(nid, by_id)) { continue; }
        # only start a segment at a chain HEAD (predecessor is not a
        # continuable link), so each run is emitted once, maximal
        preds = _slist(ins.get(nid));
        if (len(preds) == 1) and _plain(preds[0], by_id) and (len(_lst(outs.get(preds[0]))) == 1) { continue; }
        seg: list[any] = [nid];
        cur = nid;
        while True {
            nxt = _slist(outs.get(cur));
            if len(nxt) != 1 { break; }
            v = nxt[0];
            if (not _plain(v, by_id)) or (len(_lst(ins.get(v))) != 1) or (v in seg) { break; }
            seg.append(v);
            cur = v;
        }
        for s in seg { assigned.append(s); }
        segments.append(seg);
    }
    return segments;
}

def _pack_stages(seg: list[any], deps: dict[str, any], memo: dict[str, any]) -> list[any] {
    # greedy ILP packing: walk the chain in control order; a node joins the
    # open stage iff it has no transitive data dependency on a stage member.
    stages: list[any] = [];
    cur: list = [];
    for nid in seg {
        td = _trans_deps(str(nid), deps, memo);
        blocked = False;
        for m in cur { if m in td { blocked = True; } }
        if cur and blocked { stages.append(cur); cur = [str(nid)]; }
        else { cur.append(str(nid)); }
    }
    if cur { stages.append(cur); }
    return stages;
}

def extract_concurrency(ir: any) -> dict[str, any] {
    nodes = _nodes(ir);
    by_id: dict[str, any] = {};
    for n in nodes { by_id[str(_dct(n).get("id", ""))] = n; }
    deps = _data_deps(ir);
    effs: dict[str, list[dict[str, str]]] = {};
    for n in nodes {
        effs[str(_dct(n).get("id", ""))] = _node_effects(n, ir);
    }
    segs = _chain_segments(ir);
    for seg in segs {
        slist = _slist(seg);
        for i in range(len(slist)) {
            u = slist[i];
            for j in range(i + 1, len(slist)) {
                v = slist[j];
                if _effects_conflict(effs.get(u, []), effs.get(v, [])) {
                    cur_deps = _lst(deps.get(v));
                    if u not in cur_deps {
                        deps[v] = cur_deps + [u];
                    }
                }
            }
        }
    }
    memo: dict[str, any] = {};
    spawn_decl = _dct(_dct(ir).get("concurrency"));
    spawn_state = str(spawn_decl.get("spawn", "none"));
    spawn_reason = str(spawn_decl.get("reason", ""));

    stages: list[any] = [];
    opportunities: list = [];
    issues: list = [];
    dlp: list = [];

    # ---- ILP: stage-pack every linear chain segment -------------------------
    for seg in segs {
        for st in _pack_stages(_lst(seg), deps, memo) {
            stg = _slist(st);
            stages.append(stg);
            if len(stg) < 2 { continue; }
            note: str = "G6_PAR: nodes [" + ", ".join(stg) + "] are sequential in the CFG but share no data or effect dependency — parallelizable stage (flow/wait)";
            if spawn_state == "none" {
                why = (" spawn_note: '" + spawn_reason[:80] + "'") if spawn_reason else " (concurrency declared none)";
                note = note + ";" + why;
            }
            opportunities.append(note);
        }
    }

    # ---- TLP check: a declared SPAWN must be genuinely independent ----------
    succ: dict[str, any] = {};
    for e in _edges(ir) {
        f = str(_dct(e).get("from", ""));
        succ[f] = _lst(succ.get(f)) + [str(_dct(e).get("to", ""))];
    }
    for n in nodes {
        if _ntype(n) != "PARALLEL" { continue; }
        sid = str(_dct(n).get("id", ""));
        branches = _slist(succ.get(sid));
        if len(branches) < 2 { continue; }
        reach: dict[str, any] = {};
        for b in branches { reach[b] = _reach(b, succ); }
        # nodes visible from more than one branch are the JOIN suffix — shared
        # by construction, excluded from the cross-branch test
        shared: list[any] = [];
        for b in branches {
            for x in _lst(reach.get(b)) {
                cnt = 0;
                for b2 in branches { if x in _lst(reach.get(b2)) { cnt += 1; } }
                if (cnt > 1) and (x not in shared) { shared.append(x); }
            }
        }
        nconc = _dct(_dct(n).get("concurrency"));
        iso = str(nconc.get("isolation") or _dct(n).get("isolation") or "shared_read").lower();
        write_isolated = iso in ["private_write", "worktree"];
        for i in range(len(branches)) {
            for j in range(len(branches)) {
                if i == j { continue; }
                a_nodes = [x for x in _lst(reach.get(branches[i])) if x not in shared];
                b_nodes = [x for x in _lst(reach.get(branches[j])) if x not in shared];
                for an in a_nodes {
                    aw = _slist(_dct(by_id.get(str(an))).get("writes"));
                    for bn in b_nodes {
                        for rd in _slist(_dct(by_id.get(str(bn))).get("reads")) {
                            if rd in aw {
                                issues.append("G6_PAR: PARALLEL '" + sid + "' branches share moving data — '" + str(rd)
                                    + "' is written in branch '" + str(branches[i]) + "' (node '" + str(an)
                                    + "') and read in branch '" + str(branches[j]) + "' (node '" + str(bn)
                                    + "'). False parallelism: hoist the carry to the orchestrator or serialize the branches (A.6 read-shared/write-isolated).");
                            }
                        }
                        if (i < j) and (not write_isolated) {
                            e_conflict = _effects_conflict(effs.get(str(an), []), effs.get(str(bn), []));
                            if e_conflict {
                                issues.append("G6_PAR: PARALLEL '" + sid + "' branches have conflicting side effects (" + e_conflict
                                    + ") between branch '" + str(branches[i]) + "' (node '" + str(an)
                                    + "') and branch '" + str(branches[j]) + "' (node '" + str(bn)
                                    + "'). False parallelism: isolate writes (private_write/worktree) or serialize the branches.");
                            }
                        }
                    }
                }
            }
        }
    }

    # ---- DLP: list-typed carry into a single tool-backed code node ----------
    served: list[any] = [];
    for kv in _dct(_dct(ir).get("tools")).items() {
        t = _dct(kv[1]);
        for sv in _slist(t.get("serves")) { served.append(sv); }
    }
    carries = _dct(_dct(_dct(ir).get("walker")).get("carries"));
    for kv2 in carries.items() {
        cname = str(kv2[0]);
        meta = _dct(kv2[1]);
        if not str(meta.get("type", "")).startswith("list[") { continue; }
        for n2 in nodes {
            nid2 = str(_dct(n2).get("id", ""));
            if cname not in _slist(_dct(n2).get("reads")) { continue; }
            if str(_dct(n2).get("owner", "")).lower() != "code" { continue; }
            if nid2 not in served { continue; }
            dlp.append("G6_PAR-DLP: carry '" + cname + "' (list) feeds tool-backed code node '" + nid2
                + "' — item-parallel map candidate (language-level parallelism, no harness support needed)");
        }
    }

    return {"stages": stages, "opportunities": opportunities, "issues": issues, "dlp": dlp};
}
