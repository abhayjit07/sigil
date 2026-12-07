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
  "stage_guards":  {head: [[u, v, kind, u_target, u_param, v_target, v_param]]}
                                  pairs in a stage whose effects touch the same
                                  KIND of resource through targets with
                                  DIFFERENT names: statically they may still
                                  alias (two carries holding one path), so the
                                  lowering checks the runtime values before it
                                  runs the stage in parallel (compiler.jac)
}

Dependences inside a chain (all three make an edge u -> v, so u and v never
share a stage):
  * carries, RAW/WAR/WAW: v reads what u writes, writes what u reads, or
    writes what u writes. Upstream only had RAW, through a last-writer
    producer map; once a stage's bodies run on threads a WAR or WAW pair races.
  * effects: declared (`effects:` on the node or its tool), else INFERRED from
    the tool's code (effects.jac), else top. Unknown is top (`proc:exec`), never
    `pure` — an undeclared code step that rewrote a shared file used to be
    packed with its twin and lose an update (review probe p8).
SIGIL_EFFECTS=0 is the carries-only ablation: effect edges and guards off.

Deterministic, judgment-free — it belongs to the MECHANICAL half. The ai gate
(G6_PAR) wraps it; lowering stages to `flow`/`wait` is the natural next step (the
generated modules' PARALLEL lowering already uses that mechanism).
"""

import os;
import re;
import from src.sigil_ais { canonical_opcode }
import from .toolib { BUILTINS }
import from .effects { infer_effects_explained }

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
    if _slist(tm.get("effects")) or (name not in BUILTINS) { return _mark_builtin(name, tm); }
    if str(tm.get("body") or "").strip() or str(tm.get("command") or "").strip() { return _mark_builtin(name, tm); }
    merged = dict(_dct(BUILTINS.get(name)));
    merged.update({k: v for (k, v) in tm.items() if v});   # author's serves/doc win; effects come from the builtin
    return _mark_builtin(name, merged);
}

# A tool whose code IS a builtin's (a stub `_normalize_builtins` filled in, or the
# builtin itself) is checked against the builtin's AUDITED effects (toolib.jac),
# not re-inferred: the bodies use what the inference refuses (`write_file` calls
# `globals`, `http_get` builds a `urllib.request.Request`), so inference would
# call them unknown, and `read_file` would lose its `path` target to `*`.
def _mark_builtin(name: str, tm: dict[str, any]) -> dict[str, any] {
    if name not in BUILTINS { return tm; }
    bb = str(_dct(BUILTINS.get(name)).get("body") or "").strip();
    tb = str(tm.get("body") or "").strip();
    # no code of its own: the lowering embeds the builtin's (_normalize_builtins)
    if str(tm.get("command") or "").strip() or (tb and (tb != bb)) { return tm; }
    out = dict(tm);
    out["__builtin"] = name;
    # …and its signature, as _normalize_builtins does, so targets bind to params
    if not str(out.get("sig") or "").strip() { out["sig"] = str(_dct(BUILTINS.get(name)).get("sig") or ""); }
    return out;
}

# Resolve a node's tool in the SAME order as the lowering (compiler.jac
# `_node_tool`): `tool:` (a list collapses to its first entry), then a tool whose
# `serves` lists the node, then a tool named after the node. Missing the last
# rung read a bodied `aggregate` tool for node `aggregate` as no tool at all, so
# a COMPUTE that rewrote a shared file was classified pure (code review).
def _node_tool_meta(n: any, ir: any) -> dict[str, any] {
    nid = str(_dct(n).get("id", ""));
    traw = _dct(n).get("tool", "");
    if isinstance(traw, list) { traw = traw[0] if traw else ""; }
    tname = str(traw or "").strip();
    tools = _dct(_dct(ir).get("tools"));
    if tname and (tname in tools) {
        return _builtin_backed(tname, _dct(tools.get(tname)));
    }
    for kv in tools.items() {
        tm = _dct(kv[1]);
        if nid in _slist(tm.get("serves")) { return _builtin_backed(str(kv[0]), tm); }
    }
    if nid and (nid in tools) {
        return _builtin_backed(nid, _dct(tools.get(nid)));
    }
    if tname and (tname in BUILTINS) {
        return _mark_builtin(tname, _dct(BUILTINS.get(tname)));
    }
    return {};
}

def _eff(kind: str, mode: str, target: str, src: str, param: str = "", why: str = "") -> dict[str, str] {
    return {"kind": kind, "mode": mode, "target": target, "src": src, "param": param, "why": why};
}

# The lowering's argument expression for one parameter, as a target name: a bare
# `self.<carry>` is that carry (so it still matches carry-named targets of nodes
# without a recorded call); anything else (a literal, `_outname(self.task, …)`,
# `(self.p or …)`) is kept verbatim. Two different expressions are not proven
# equal or distinct, so they become a runtime alias guard (_guard_pair).
def _arg_target(expr: str) -> str {
    e = str(expr or "").strip();
    m = re.fullmatch(r"self\.([A-Za-z_]\w*)", e);
    return str(m.group(1)) if m else e;
}

def _bound_effects(raw: list[str], pnames: list[str], reads: list[any], src: str, binding: any = None) -> list[dict[str, str]] {
    # tool-level effects name the tool's PARAMETERS; bind each to the carry the
    # node passes for it. `param` keeps the parameter name: the lowering resolves
    # it to the exact argument expression it emits (compiler.jac _bind_arg_list),
    # which is what a runtime alias guard must compare.
    bound: list[dict[str, str]] = [];
    for te in raw {
        pe = _parse_effect(te);
        tgt0 = str(pe["target"]);
        pe["target"] = _bind_effect_target(tgt0, pnames, reads);
        pe["src"] = src;
        pe["param"] = tgt0 if (tgt0 in pnames) else "";
        # the single-read heuristic in _bind_effect_target GUESSED a carry (it may
        # be the content, not the path): no runtime value to compare -> "?"
        # makes the lowering keep a guarded stage sequential
        if (not pe["param"]) and (pe["target"] != tgt0) { pe["param"] = "?"; }
        # the lowering recorded the exact argument it passes for this parameter
        # (compiler.jac _bind_args_rec): use it, not the positional guess. The
        # guess bound write_file's `path` to the CONTENT carry, so two writes of
        # one text to two files looked like one target (hipaa, 2026-11-30).
        if pe["param"] and (pe["param"] != "?") and isinstance(binding, dict) {
            bexp = str(binding.get(pe["param"]) or "");
            if bexp and (bexp != "None") { pe["target"] = _arg_target(bexp); }
        }
        pe["why"] = "";
        bound.append(pe);
    }
    return bound;
}

# Does declared effect `d` already account for effect `e`? Same rule as a
# conflict, read as containment: proc:exec covers everything, `*` covers any
# target, a write covers a read of the same target.
def _covers(d: dict[str, str], e: dict[str, str]) -> bool {
    if e["kind"] == "pure" { return True; }
    if d["kind"] == "proc" { return True; }
    if d["kind"] != e["kind"] { return False; }
    if (d["mode"] != e["mode"]) and (not ((d["mode"] == "write") and (e["mode"] == "read"))) { return False; }
    dt = str(d["target"]);
    return (dt == "*") or (dt == str(e["target"]));
}

# The code a node runs, for inference: its tool's body/command, else a
# node-level inline body. {} = no code to read.
def _node_code_meta(n: any, tmeta: dict[str, any]) -> dict[str, any] {
    if str(tmeta.get("body") or "").strip() or str(tmeta.get("command") or "").strip() {
        return tmeta;
    }
    if str(_dct(n).get("body") or "").strip() {
        return {"body": str(_dct(n).get("body")), "sig": ""};
    }
    return {};
}

# Declared effects are CHECKED, not trusted (review open item 1, probe p1: a tool
# declared `pure` while rewriting a shared ledger and raced 0/5). Effects the
# code is seen to have and the declaration misses are ADDED, marked
# `declared≠code`. Code the inference cannot read keeps its declaration, marked
# `unverified` (Vinay, 2026-12-07: declarations are what third-party code has).
def _checked_declared(n: any, declared: list[dict[str, str]], tmeta: dict[str, any],
                      pnames: list[str], reads: list[any], binding: any) -> list[dict[str, str]] {
    bname = str(tmeta.get("__builtin") or "");
    found: list[dict[str, str]] = [];
    if bname {
        found = _bound_effects(_slist(_dct(BUILTINS.get(bname)).get("effects")), pnames, reads, "builtin", binding);
    } else {
        code_meta = _node_code_meta(n, tmeta);
        if not code_meta { return declared; }
        inf = infer_effects_explained(code_meta);
        if inf.get("effects") is None {
            why = "unverified: " + str(inf.get("why") or "unknown code");
            marked: list[dict[str, str]] = [];
            for d in declared {
                d2 = dict(d);
                d2["why"] = why;
                marked.append(d2);
            }
            return marked;
        }
        found = _bound_effects(_slist(inf.get("effects")), pnames, reads, "inferred", binding);
    }
    out = list(declared);
    dstr = ", ".join([d["kind"] + ":" + d["mode"] + ("(" + d["target"] + ")" if d["target"] else "") for d in declared]);
    for e in found {
        if e["kind"] == "pure" { continue; }
        if [d for d in declared if _covers(d, e)] { continue; }
        e2 = dict(e);
        e2["why"] = "declared≠code: declared [" + dstr + "]";
        out.append(e2);
    }
    # a declared `pure` next to a real effect is no longer true: drop it
    if len(out) > len(declared) { out = [x for x in out if x["kind"] != "pure"]; }
    return out;
}

def _node_effects(n: any, ir: any, binding: any = None) -> list[dict[str, str]] {
    raw_effs = _slist(_dct(n).get("effects"));
    tmeta = _node_tool_meta(n, ir);
    tool_effs = _slist(tmeta.get("effects"));
    reads = _slist(_dct(n).get("reads"));
    pnames = _sig_params(str(tmeta.get("sig", "")));
    nt = _ntype(n);
    declared_raw = raw_effs if raw_effs else tool_effs;
    if declared_raw {
        # node-level effects name the same things tool-level ones do (the
        # author_direct prompt suggests `fs:write(out)` on the node): bind them
        # through the node's tool signature, or two nodes declaring
        # fs:write(out) / fs:write(path) compared the NAMES as literals
        declared = _bound_effects(declared_raw, pnames, reads, "declared", binding);
        # a model step runs no code of its own to check the declaration against
        if nt in ["SELECT", "EXTRACT", "MUTATE", "GENERATE", "DELEGATE"] { return declared; }
        return _checked_declared(n, declared, tmeta, pnames, reads, binding);
    }
    if nt in ["SELECT", "EXTRACT", "MUTATE", "GENERATE", "DELEGATE"] {
        au = _dct(_dct(n).get("autonomy"));
        if _slist(au.get("tools")) {
            return [_eff("proc", "exec", "*", "default", "", "model step drives tools")];
        }
        return [_eff("pure", "none", "", "default")];
    }
    # code to read: the tool's body/command, else a node-level inline body
    code_meta = _node_code_meta(n, tmeta);
    if code_meta {
        inf = infer_effects_explained(code_meta);
        if inf.get("effects") is None {
            # UNKNOWN is top: conflicts with every other step (proposal step 1)
            return [_eff("proc", "exec", "*", "default", "", str(inf.get("why") or "unknown code"))];
        }
        effs_i = _bound_effects(_slist(inf.get("effects")), pnames, reads, "inferred", binding);
        return effs_i if effs_i else [_eff("pure", "none", "", "inferred")];
    }
    if nt == "COMPUTE" {
        # nothing runs but the lowering's own carry plumbing
        return [_eff("pure", "none", "", "default")];
    }
    if nt == "OBSERVE" {
        surf = str(tmeta.get("surface", "")).upper();
        if "NET" in surf {
            return [_eff("net", "read", "*", "default")];
        }
        return [_eff("fs", "read", "*", "default")];
    }
    if nt == "ACT" {
        surf = str(tmeta.get("surface", "")).upper();
        if surf.startswith("OBSERVE") {
            return [_eff("fs", "read", "*", "default")];
        }
        # a tool-less ACT writes a file named from the task (_outname): two of
        # them can land on the same deliverable
        return [_eff("fs", "write", "*", "default")];
    }
    return [_eff("pure", "none", "", "default")];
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

def _concrete(t: str) -> bool {
    return bool(t) and (t != "*");
}

def _guard_pair(e1: dict[str, str], e2: dict[str, str]) -> bool {
    # same kind of resource, at least one write, both targets named but with
    # DIFFERENT names: no static edge, but the names may hold one value at run
    # time (review probe p5: path_a and path_b both held the ledger's path)
    k1 = e1["kind"];
    if (k1 != e2["kind"]) or (k1 in ["pure", "proc"]) { return False; }
    if (e1["mode"] == "read") and (e2["mode"] == "read") { return False; }
    t1 = str(e1["target"]);
    t2 = str(e2["target"]);
    return _concrete(t1) and _concrete(t2) and (t1 != t2);
}

def _proven(e1: dict[str, str], e2: dict[str, str]) -> bool {
    # a conflict we can stand behind as a HARD gate issue: both sides declared or
    # inferred (not a default), same kind, and the same concrete target. proc and
    # `*` conflicts are only "cannot prove independent".
    if (str(e1.get("src")) == "default") or (str(e2.get("src")) == "default") { return False; }
    if (e1["kind"] == "proc") or (e2["kind"] == "proc") { return False; }
    return _concrete(str(e1["target"])) and (str(e1["target"]) == str(e2["target"]));
}

def _eff_str(e: dict[str, str]) -> str {
    s = e["kind"] + ":" + e["mode"] + ("(" + e["target"] + ")" if e["target"] else "");
    if str(e.get("why") or "") { s = s + " [" + str(e["why"]) + "]"; }
    return s;
}

def _conflict_pair(effs1: list[dict[str, str]], effs2: list[dict[str, str]]) -> list[any] {
    # the first conflicting pair, preferring a proven one
    first: list[any] = [];
    for e1 in effs1 {
        for e2 in effs2 {
            if _effect_pair_conflicts(e1, e2) {
                if _proven(e1, e2) { return [e1, e2]; }
                if not first { first = [e1, e2]; }
            }
        }
    }
    return first;
}

def _effects_conflict(effs1: list[dict[str, str]], effs2: list[dict[str, str]]) -> str {
    for e1 in effs1 {
        for e2 in effs2 {
            if _effect_pair_conflicts(e1, e2) {
                return _eff_str(e1) + " vs " + _eff_str(e2);
            }
        }
    }
    return "";
}

glob _SCALAR_TYPES: list[str] = ["str", "int", "float", "bool"];

def _mutated_carries(n: any, effs: list[dict[str, str]], carries: dict[str, any]) -> list[str] {
    # carries a step may change IN PLACE without listing them in `writes`: an
    # inferred `carry:write(c)`, and — for code we could not read (top) — every
    # mutable carry it is handed. A str/int/float/bool carry cannot be mutated.
    out: list[str] = [];
    top = False;
    for e in effs {
        if (e["kind"] == "carry") and (e["mode"] != "read") and _concrete(str(e["target"])) {
            out.append(str(e["target"]));
        }
        if (e["kind"] == "proc") and (str(e.get("src")) == "default") { top = True; }
    }
    if top {
        for r in _slist(_dct(n).get("reads")) {
            ty = str(_dct(carries.get(r)).get("type") or "").strip();
            if (r != "task") and (ty not in _SCALAR_TYPES) and (r not in out) { out.append(r); }
        }
    }
    return out;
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

glob _GUARD_SENTINELS: list[str] = ["", "otherwise", "default", "else", "always", "true", "_"];

def _chain_segments(ir: any) -> list[any] {
    # maximal linear runs of "plain" nodes: each link u->v where u has exactly
    # one out-edge, v exactly one in-edge, and neither is a control barrier or
    # a human gate. These are the spans where prose ORDER may exceed data NEED.
    nodes = _nodes(ir);
    by_id: dict[str, any] = {};
    for n in nodes { by_id[str(_dct(n).get("id", ""))] = n; }
    outs: dict[str, any] = {};
    ins: dict[str, any] = {};
    guarded: list[str] = [];
    for e in _edges(ir) {
        f = str(_dct(e).get("from", ""));
        t = str(_dct(e).get("to", ""));
        outs[f] = _lst(outs.get(f)) + [t];
        ins[t] = _lst(ins.get(t)) + [f];
        # A guarded link is a CONTROL dependence: v runs only if the guard holds
        # after u. Today a lone guarded edge lowers to `if g {visit v} else
        # {visit v}`, but a stage that hoists v must not rely on that detail.
        if str(_dct(e).get("guard") or "").strip().lower() not in _GUARD_SENTINELS { guarded.append(f + " -> " + t); }
    }
    segments: list[any] = [];
    assigned: list[any] = [];
    for n in nodes {
        nid = str(_dct(n).get("id", ""));
        if (nid in assigned) or (not _plain(nid, by_id)) { continue; }
        # only start a segment at a chain HEAD (predecessor is not a
        # continuable link), so each run is emitted once, maximal
        preds = _slist(ins.get(nid));
        if (len(preds) == 1) and _plain(preds[0], by_id) and (len(_lst(outs.get(preds[0]))) == 1) and ((preds[0] + " -> " + nid) not in guarded) { continue; }
        seg: list[any] = [nid];
        cur = nid;
        while True {
            nxt = _slist(outs.get(cur));
            if len(nxt) != 1 { break; }
            v = nxt[0];
            if (not _plain(v, by_id)) or (len(_lst(ins.get(v))) != 1) or (v in seg) or ((cur + " -> " + v) in guarded) { break; }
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

def extract_concurrency(ir: any, bindings: any = None) -> dict[str, any] {
    nodes = _nodes(ir);
    by_id: dict[str, any] = {};
    for n in nodes { by_id[str(_dct(n).get("id", ""))] = n; }
    deps = _data_deps(ir);
    effs: dict[str, list[dict[str, str]]] = {};
    bmap = _dct(bindings);
    for n in nodes {
        nid0 = str(_dct(n).get("id", ""));
        effs[nid0] = _node_effects(n, ir, bmap.get(nid0));
    }
    use_effects = str(os.environ.get("SIGIL_EFFECTS", "1")).strip().lower() not in ["0", "false", "off", "no"];
    segs = _chain_segments(ir);
    cmeta = _dct(_dct(_dct(ir).get("walker")).get("carries"));
    pair_guards: dict[str, list[any]] = {};
    for seg in segs {
        slist = _slist(seg);
        for i in range(len(slist)) {
            u = slist[i];
            nu = _dct(by_id.get(u));
            ru = _slist(nu.get("reads"));
            wu = _slist(nu.get("writes"));
            if use_effects { wu = wu + [c for c in _mutated_carries(nu, effs.get(u, []), cmeta) if c not in wu]; }
            for j in range(i + 1, len(slist)) {
                v = slist[j];
                nv = _dct(by_id.get(v));
                rv = _slist(nv.get("reads"));
                wv = _slist(nv.get("writes"));
                if use_effects { wv = wv + [c for c in _mutated_carries(nv, effs.get(v, []), cmeta) if c not in wv]; }
                # carries: RAW is in deps already (through _producers), but
                # the producer map keeps only the LAST writer of a carry and
                # has no WAR/WAW at all
                dep = bool([c for c in wu if (c in rv) or (c in wv)]) or bool([c for c in ru if c in wv]);
                if (not dep) and use_effects {
                    if _effects_conflict(effs.get(u, []), effs.get(v, [])) {
                        dep = True;
                    } else {
                        gl: list[any] = [];
                        for e1 in effs.get(u, []) {
                            for e2 in effs.get(v, []) {
                                if _guard_pair(e1, e2) {
                                    gl.append([u, v, e1["kind"], e1["target"], e1.get("param", ""), e2["target"], e2.get("param", "")]);
                                }
                            }
                        }
                        if gl { pair_guards[u + " -> " + v] = gl; }
                    }
                }
                if dep {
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
    stage_guards: dict[str, list[any]] = {};

    # ---- declared effects the code contradicts, or that could not be checked ----
    if use_effects {
        for n in nodes {
            nid1 = str(_dct(n).get("id", ""));
            miss = [e for e in effs.get(nid1, []) if str(e.get("why") or "").startswith("declared≠code")];
            if miss {
                opportunities.append("G6_PAR (declared≠code): node '" + nid1 + "' declares effects its code exceeds; using "
                    + ", ".join([_eff_str(e) for e in miss]) + " as well");
            }
            unv = [e for e in effs.get(nid1, []) if str(e.get("why") or "").startswith("unverified")];
            if unv {
                opportunities.append("G6_PAR (unverified): node '" + nid1 + "' declares effects its code cannot be checked against ("
                    + str(unv[0].get("why"))[len("unverified: "):] + "); trusting the declaration");
            }
        }
    }

    # ---- ILP: stage-pack every linear chain segment -------------------------
    for seg in segs {
        for st in _pack_stages(_lst(seg), deps, memo) {
            stg = _slist(st);
            stages.append(stg);
            if len(stg) < 2 { continue; }
            sg: list[any] = [];
            for a in range(len(stg)) {
                for b in range(a + 1, len(stg)) {
                    for g in _lst(pair_guards.get(stg[a] + " -> " + stg[b])) { sg.append(g); }
                }
            }
            if sg { stage_guards[stg[0]] = sg; }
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
                        if (i < j) and use_effects {
                            cp = _conflict_pair(effs.get(str(an), []), effs.get(str(bn), []));
                            if cp {
                                e_conflict = _eff_str(cp[0]) + " vs " + _eff_str(cp[1]);
                                where = " between branch '" + str(branches[i]) + "' (node '" + str(an)
                                    + "') and branch '" + str(branches[j]) + "' (node '" + str(bn) + "')";
                                # HARD only for a conflict we can prove: both sides
                                # declared/inferred, same concrete target. A default
                                # (unknown = top) or a `*`/proc overlap means only
                                # "cannot prove independent" — upstream compiled
                                # those, and an undeclared ACT in each branch must
                                # not start failing the gate (review risk 7).
                                if _proven(cp[0], cp[1]) {
                                    issues.append("G6_PAR: PARALLEL '" + sid + "' branches have conflicting side effects (" + e_conflict
                                        + ")" + where + ". False parallelism: serialize the branches.");
                                } else {
                                    opportunities.append("G6_PAR (unproven): PARALLEL '" + sid + "' branches may conflict (" + e_conflict
                                        + ")" + where + "; declare `effects:` on the tools to prove them independent, or serialize the branches.");
                                }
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

    return {"stages": stages, "opportunities": opportunities, "issues": issues, "dlp": dlp, "stage_guards": stage_guards};
}
