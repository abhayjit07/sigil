"""concurrency — the SkillRT Pass-3 analog: ILP stage packing, SPAWN
cross-branch validation, DLP candidates. Pure code, no model."""

def _n(nid: str, ntype: str = "CODE", owner: str = "code", reads: list[any] = [], writes: list[any] = []) -> dict[str, any] {
    return {"id": nid, "type": ntype, "owner": owner, "reads": list(reads), "writes": list(writes)};
}

def _e(src: str, dst: str) -> dict[str, any] {
    return {"from": src, "to": dst};
}

test "data-independent chain nodes pack into one stage (ILP)" {
    # a -> b -> c -> d, but b and c both read only what a wrote: b || c
    ir = {
        "nodes": [
            _n("a", writes=["x"]),
            _n("b", reads=["x"], writes=["y"]),
            _n("c", reads=["x"], writes=["z"]),
            _n("d", reads=["y", "z"])
        ],
        "edges": [_e("a", "b"), _e("b", "c"), _e("c", "d")],
        "walker": {"carries": {}},
        "concurrency": {"spawn": "none", "reason": "sequential prose"}
    };
    c = extract_concurrency(ir);
    multi = [s for s in c["stages"] if len(s) >= 2];
    assert len(multi) == 1;
    assert list(multi[0]) == ["b", "c"];
    assert len(c["opportunities"]) == 1;
    assert "b, c" in str(c["opportunities"][0]);
    assert not c["issues"];
}

test "a genuinely sequential chain yields no multi-node stage" {
    ir = {
        "nodes": [
            _n("a", writes=["x"]),
            _n("b", reads=["x"], writes=["y"]),
            _n("c", reads=["y"], writes=["z"])
        ],
        "edges": [_e("a", "b"), _e("b", "c")],
        "walker": {"carries": {}}
    };
    c = extract_concurrency(ir);
    assert not [s for s in c["stages"] if len(s) >= 2];
    assert not c["opportunities"];
}

test "transitive dependency blocks packing across an intermediate" {
    # b writes y; c reads z produced by m which reads y: c transitively needs b
    ir = {
        "nodes": [
            _n("a", writes=["x"]),
            _n("b", reads=["x"], writes=["y"]),
            _n("m", reads=["y"], writes=["z"]),
            _n("c", reads=["z"])
        ],
        "edges": [_e("a", "b"), _e("b", "m"), _e("m", "c")],
        "walker": {"carries": {}}
    };
    c = extract_concurrency(ir);
    assert not [s for s in c["stages"] if len(s) >= 2];
}

test "ROUTE fan-out is exclusive, never a parallel stage" {
    ir = {
        "nodes": [
            _n("a", writes=["x"]),
            _n("r", ntype="ROUTE", reads=["x"]),
            _n("b1", reads=["x"]),
            _n("b2", reads=["x"])
        ],
        "edges": [_e("a", "r"), _e("r", "b1"), _e("r", "b2")],
        "walker": {"carries": {}}
    };
    c = extract_concurrency(ir);
    assert not [s for s in c["stages"] if len(s) >= 2];
}

test "a human gate is a barrier" {
    ir = {
        "nodes": [
            _n("a", writes=["x"]),
            {"id": "g", "type": "GEN-RAW", "owner": "model", "reads": ["x"],
             "writes": ["ans"], "doc": "REQUIRE HUMAN GATE — CONFIRM: proceed?"},
            _n("b", reads=["x"])
        ],
        "edges": [_e("a", "g"), _e("g", "b")],
        "walker": {"carries": {}}
    };
    c = extract_concurrency(ir);
    assert not [s for s in c["stages"] if len(s) >= 2];
}

test "SPAWN branches sharing moving data is a hard G6_PAR issue" {
    ir = {
        "nodes": [
            _n("s", ntype="SPAWN"),
            _n("a1", writes=["shared"]),
            _n("a2", reads=["shared"]),
            _n("j", ntype="TERMINAL")
        ],
        "edges": [_e("s", "a1"), _e("s", "a2"), _e("a1", "j"), _e("a2", "j")],
        "walker": {"carries": {}}
    };
    c = extract_concurrency(ir);
    assert len(c["issues"]) == 1;
    assert "False parallelism" in str(c["issues"][0]);
    assert "shared" in str(c["issues"][0]);
}

test "independent SPAWN branches raise no issue" {
    ir = {
        "nodes": [
            _n("s", ntype="SPAWN"),
            _n("a1", writes=["r1"]),
            _n("a2", writes=["r2"]),
            _n("j", ntype="TERMINAL", reads=["r1", "r2"])
        ],
        "edges": [_e("s", "a1"), _e("s", "a2"), _e("a1", "j"), _e("a2", "j")],
        "walker": {"carries": {}}
    };
    c = extract_concurrency(ir);
    assert not c["issues"];
}

test "a list carry into a tool-backed code node is a DLP candidate" {
    ir = {
        "nodes": [
            _n("gen", ntype="GEN-FILL", owner="model", writes=["frames"]),
            _n("assemble", reads=["frames"], writes=["gif"])
        ],
        "edges": [_e("gen", "assemble")],
        "walker": {"carries": {"frames": {"type": "list[str]", "produced_by": "gen"}}},
        "tools": {"builder": {"body": "return 1", "serves": ["assemble"]}}
    };
    c = extract_concurrency(ir);
    assert len(c["dlp"]) == 1;
    assert "frames" in str(c["dlp"][0]);
}

test "same-target fs:write effects block ILP packing even with no shared carry" {
    ir = {
        "nodes": [
            {"id": "a", "type": "COMPUTE", "owner": "code", "reads": [], "writes": ["out_path"]},
            {"id": "b", "type": "ACT", "owner": "code", "tool": "write_file", "reads": ["out_path", "d1"], "writes": []},
            {"id": "c", "type": "ACT", "owner": "code", "tool": "write_file", "reads": ["out_path", "d2"], "writes": []}
        ],
        "edges": [_e("a", "b"), _e("b", "c")],
        "walker": {"carries": {}}
    };
    c = extract_concurrency(ir);
    assert not [s for s in c["stages"] if len(s) >= 2];
    assert not c["opportunities"];
}

test "disjoint fs:write effects allow ILP packing" {
    ir = {
        "nodes": [
            {"id": "a", "type": "COMPUTE", "owner": "code", "reads": [], "writes": ["path_a", "path_b"]},
            {"id": "b", "type": "ACT", "owner": "code", "tool": "write_file", "reads": ["path_a", "d1"], "writes": []},
            {"id": "c", "type": "ACT", "owner": "code", "tool": "write_file", "reads": ["path_b", "d2"], "writes": []}
        ],
        "edges": [_e("a", "b"), _e("b", "c")],
        "walker": {"carries": {}}
    };
    c = extract_concurrency(ir);
    multi = [s for s in c["stages"] if len(s) >= 2];
    assert len(multi) == 1;
    assert list(multi[0]) == ["b", "c"];
    assert len(c["opportunities"]) == 1;
}

test "shared fs:read effects allow ILP packing (read-shared)" {
    ir = {
        "nodes": [
            {"id": "a", "type": "COMPUTE", "owner": "code", "reads": [], "writes": ["in_path"]},
            {"id": "b", "type": "OBSERVE", "owner": "code", "tool": "read_file", "reads": ["in_path"], "writes": ["txt1"]},
            {"id": "c", "type": "OBSERVE", "owner": "code", "tool": "grep", "reads": ["pat", "in_path"], "writes": ["hits"]}
        ],
        "edges": [_e("a", "b"), _e("b", "c")],
        "walker": {"carries": {}}
    };
    c = extract_concurrency(ir);
    multi = [s for s in c["stages"] if len(s) >= 2];
    assert len(multi) == 1;
    assert list(multi[0]) == ["b", "c"];
}

test "proc:exec effect conservatively serializes with fs:read" {
    ir = {
        "nodes": [
            {"id": "a", "type": "ACT", "owner": "code", "tool": "run_command", "reads": ["cmd"], "writes": ["out"]},
            {"id": "b", "type": "OBSERVE", "owner": "code", "tool": "read_file", "reads": ["in_path"], "writes": ["txt"]}
        ],
        "edges": [_e("a", "b")],
        "walker": {"carries": {}}
    };
    c = extract_concurrency(ir);
    assert not [s for s in c["stages"] if len(s) >= 2];
}

test "PARALLEL branches with conflicting fs:write effects raise G6_PAR unless isolated" {
    ir_shared = {
        "nodes": [
            _n("s", ntype="PARALLEL"),
            {"id": "b1", "type": "ACT", "owner": "code", "tool": "write_file", "reads": ["out_path", "x1"], "writes": ["r1"]},
            {"id": "b2", "type": "ACT", "owner": "code", "tool": "write_file", "reads": ["out_path", "x2"], "writes": ["r2"]},
            _n("j", ntype="RETURN", reads=["r1", "r2"])
        ],
        "edges": [_e("s", "b1"), _e("s", "b2"), _e("b1", "j"), _e("b2", "j")],
        "walker": {"carries": {}}
    };
    c_shared = extract_concurrency(ir_shared);
    assert len(c_shared["issues"]) == 1;
    assert "conflicting side effects" in str(c_shared["issues"][0]);

    ir_iso = {
        "nodes": [
            {"id": "s", "type": "PARALLEL", "owner": "code", "reads": [], "writes": [], "concurrency": {"isolation": "private_write"}},
            {"id": "b1", "type": "ACT", "owner": "code", "tool": "write_file", "reads": ["out_path", "x1"], "writes": ["r1"]},
            {"id": "b2", "type": "ACT", "owner": "code", "tool": "write_file", "reads": ["out_path", "x2"], "writes": ["r2"]},
            _n("j", ntype="RETURN", reads=["r1", "r2"])
        ],
        "edges": [_e("s", "b1"), _e("s", "b2"), _e("b1", "j"), _e("b2", "j")],
        "walker": {"carries": {}}
    };
    c_iso = extract_concurrency(ir_iso);
    assert not c_iso["issues"];
}

# ---- 2026-11-29 soundness round: carry WAR/WAW, unknown = top, inference,
# ---- runtime alias guards, the carries-only ablation, PARALLEL proof level

def _rmw_tool(serves: list[any], path: str) -> dict[str, any] {
    # a read-modify-write of one ledger with NO declared effects (review probe p8)
    return {"sig": "(task: str) -> str", "surface": "COMPUTE", "serves": list(serves),
            "body": "import json, os\n_p = '" + path + "'\n_d = json.load(open(_p)) if os.path.exists(_p) else {}\n_d['k'] = 1\njson.dump(_d, open(_p, 'w'))\nreturn 'ok'"};
}

test "a step that overwrites a carry its stage-mate reads is not packed (WAR)" {
    ir = {
        "nodes": [_n("a", writes=["x"]), _n("b", reads=["x"], writes=["y"]), _n("c", writes=["x"])],
        "edges": [_e("a", "b"), _e("b", "c")],
        "walker": {"carries": {}}
    };
    c = extract_concurrency(ir);
    assert not [s for s in c["stages"] if ("b" in s) and ("c" in s)], c["stages"];
}

test "two steps writing one carry are not packed (WAW)" {
    ir = {
        "nodes": [_n("a", writes=["x"]), _n("b", reads=["x"], writes=["y"]), _n("c", reads=["x"], writes=["y"])],
        "edges": [_e("a", "b"), _e("b", "c")],
        "walker": {"carries": {}}
    };
    c = extract_concurrency(ir);
    assert not [s for s in c["stages"] if len(s) >= 2], c["stages"];
}

test "undeclared code that rewrites one file is inferred and serialized (p8)" {
    ir = {
        "nodes": [
            {"id": "a", "type": "COMPUTE", "owner": "code", "reads": ["task"], "writes": []},
            {"id": "b", "type": "COMPUTE", "owner": "code", "reads": ["task"], "writes": []}
        ],
        "edges": [_e("a", "b")],
        "walker": {"carries": {}},
        "tools": {"ta": _rmw_tool(["a"], "/tmp/ledger.json"), "tb": _rmw_tool(["b"], "/tmp/ledger.json")}
    };
    c = extract_concurrency(ir);
    assert not [s for s in c["stages"] if len(s) >= 2], c["stages"];
    # different literal files: parallel, and a guard compares the paths at run time
    ir["tools"]["tb"] = _rmw_tool(["b"], "/tmp/other.json");
    c2 = extract_concurrency(ir);
    assert [s for s in c2["stages"] if len(s) >= 2] == [["a", "b"]], c2["stages"];
    assert "a" in c2["stage_guards"], c2;
}

test "unknown code is top, never pure" {
    ir = {
        "nodes": [
            {"id": "a", "type": "COMPUTE", "owner": "code", "reads": ["task"], "writes": ["r1"]},
            {"id": "b", "type": "COMPUTE", "owner": "code", "reads": ["task"], "writes": ["r2"]}
        ],
        "edges": [_e("a", "b")],
        "walker": {"carries": {}},
        "tools": {
            "ta": {"sig": "(task: str) -> str", "serves": ["a"], "body": "import openpyxl\nreturn ''"},
            "tb": {"sig": "(task: str) -> str", "serves": ["b"], "body": "open('/tmp/x.txt', 'w').write(task)\nreturn ''"}
        }
    };
    effs = _node_effects(ir["nodes"][0], ir);
    assert effs[0]["kind"] == "proc" and effs[0]["src"] == "default", effs;
    assert "openpyxl" in effs[0]["why"], effs;
    c = extract_concurrency(ir);
    assert not [s for s in c["stages"] if len(s) >= 2], c["stages"];
    # top against a PURE step sharing only the immutable task string: independent
    ir["tools"]["tb"] = {"sig": "(task: str) -> str", "serves": ["b"], "body": "return task.upper()"};
    c2 = extract_concurrency(ir);
    assert [s for s in c2["stages"] if len(s) >= 2] == [["a", "b"]], c2["stages"];
    # …but not when it is handed a mutable carry the other step reads
    ir["nodes"][0]["reads"] = ["rows"];
    ir["nodes"][1]["reads"] = ["rows"];
    ir["walker"]["carries"] = {"rows": {"type": "list[str]"}};
    c3 = extract_concurrency(ir);
    assert not [s for s in c3["stages"] if len(s) >= 2], c3["stages"];
}

test "an inferred in-place mutation of a carry orders it after a reader" {
    ir = {
        "nodes": [
            {"id": "a", "type": "COMPUTE", "owner": "code", "reads": ["rows"], "writes": ["n"]},
            {"id": "b", "type": "COMPUTE", "owner": "code", "reads": ["rows"], "writes": ["m"]}
        ],
        "edges": [_e("a", "b")],
        "walker": {"carries": {"rows": {"type": "list[str]"}}},
        "tools": {
            "ta": {"sig": "(rows: list) -> int", "serves": ["a"], "body": "return len(rows)"},
            "tb": {"sig": "(rows: list) -> int", "serves": ["b"], "body": "rows.sort()\nreturn 0"}
        }
    };
    assert _node_effects(ir["nodes"][1], ir)[0]["kind"] == "carry";
    c = extract_concurrency(ir);
    assert not [s for s in c["stages"] if len(s) >= 2], c["stages"];
}

test "differently named write targets pack with a runtime alias guard (p5)" {
    ir = {
        "nodes": [
            {"id": "p", "type": "COMPUTE", "owner": "code", "reads": [], "writes": ["path_a", "path_b"]},
            {"id": "a", "type": "ACT", "owner": "code", "tool": "write_file", "reads": ["path_a", "d1"], "writes": []},
            {"id": "b", "type": "ACT", "owner": "code", "tool": "write_file", "reads": ["path_b", "d2"], "writes": []}
        ],
        "edges": [_e("p", "a"), _e("a", "b")],
        "walker": {"carries": {}}
    };
    c = extract_concurrency(ir);
    assert [s for s in c["stages"] if len(s) >= 2] == [["a", "b"]], c["stages"];
    g = c["stage_guards"]["a"][0];
    assert g[:3] == ["a", "b", "fs"], g;
    assert (g[3], g[4], g[5], g[6]) == ("path_a", "path", "path_b", "path"), g;
}

test "SIGIL_EFFECTS=0 is the carries-only ablation" {
    ir = {
        "nodes": [
            {"id": "a", "type": "COMPUTE", "owner": "code", "reads": ["task"], "writes": []},
            {"id": "b", "type": "COMPUTE", "owner": "code", "reads": ["task"], "writes": []}
        ],
        "edges": [_e("a", "b")],
        "walker": {"carries": {}},
        "tools": {"ta": _rmw_tool(["a"], "/tmp/ledger.json"), "tb": _rmw_tool(["b"], "/tmp/ledger.json")}
    };
    prev = os.environ.get("SIGIL_EFFECTS");
    os.environ["SIGIL_EFFECTS"] = "0";
    try {
        c = extract_concurrency(ir);
    } finally {
        if prev is None { os.environ.pop("SIGIL_EFFECTS", None); } else { os.environ["SIGIL_EFFECTS"] = prev; }
    }
    assert [s for s in c["stages"] if len(s) >= 2] == [["a", "b"]], c["stages"];
    assert not c["stage_guards"];
}

test "a PARALLEL conflict from unknown effects is advisory, not a hard issue" {
    ir = {
        "nodes": [
            _n("s", ntype="PARALLEL"),
            {"id": "b1", "type": "ACT", "owner": "code", "reads": ["x1"], "writes": ["r1"]},
            {"id": "b2", "type": "ACT", "owner": "code", "reads": ["x2"], "writes": ["r2"]},
            _n("j", ntype="RETURN", reads=["r1", "r2"])
        ],
        "edges": [_e("s", "b1"), _e("s", "b2"), _e("b1", "j"), _e("b2", "j")],
        "walker": {"carries": {}}
    };
    c = extract_concurrency(ir);
    assert not c["issues"], c["issues"];
    assert [o for o in c["opportunities"] if "G6_PAR (unproven)" in o], c["opportunities"];
}

test "a tool named after its node is found, as the lowering finds it" {
    # no `tool:` and no `serves:` — compiler._node_tool falls back to `nid in tools`
    ir = {
        "nodes": [
            {"id": "aggregate", "type": "COMPUTE", "owner": "code", "reads": ["task"], "writes": []},
            {"id": "summarize", "type": "COMPUTE", "owner": "code", "reads": ["task"], "writes": []}
        ],
        "edges": [_e("aggregate", "summarize")],
        "walker": {"carries": {}},
        "tools": {"aggregate": _rmw_tool([], "/tmp/ledger.json"), "summarize": _rmw_tool([], "/tmp/ledger.json")}
    };
    assert _node_effects(ir["nodes"][0], ir)[0]["kind"] == "fs";
    c = extract_concurrency(ir);
    assert not [s for s in c["stages"] if len(s) >= 2], c["stages"];
    # a list-valued `tool:` resolves to its first entry
    ir["nodes"][0]["tool"] = ["aggregate", "other"];
    assert _node_effects(ir["nodes"][0], ir)[0]["kind"] == "fs";
}

test "node-level effects bind through the tool signature; a guessed carry is unresolvable" {
    ir = {
        "nodes": [
            {"id": "a", "type": "ACT", "owner": "code", "tool": "wa", "reads": ["out_a", "body"], "writes": [], "effects": ["fs:write(out)"]},
            {"id": "b", "type": "ACT", "owner": "code", "tool": "wb", "reads": ["body"], "writes": [], "effects": ["fs:write(path)"]}
        ],
        "edges": [_e("a", "b")],
        "walker": {"carries": {}},
        "tools": {
            "wa": {"sig": "(out: str, body: str) -> str", "body": "return ''"},
            "wb": {"sig": "(content: str) -> str", "body": "return ''"}
        }
    };
    ea = _node_effects(ir["nodes"][0], ir)[0];
    assert (ea["target"], ea["param"]) == ("out_a", "out"), ea;       # a param: the lowering's argument
    eb = _node_effects(ir["nodes"][1], ir)[0];
    assert (eb["target"], eb["param"]) == ("body", "?"), eb;          # a single-read GUESS
}

test "a guarded link ends the chain (control dependence)" {
    ir = {
        "nodes": [_n("a", writes=["x"]), _n("b", reads=["x"], writes=["y"]), _n("c", reads=["x"], writes=["z"]), _n("d", reads=["y", "z"])],
        "edges": [_e("a", "b"), {"from": "b", "to": "c", "guard": "y == 'go'"}, _e("c", "d")],
        "walker": {"carries": {}}
    };
    c = extract_concurrency(ir);
    assert not [s for s in c["stages"] if ("b" in s) and ("c" in s)], c["stages"];
    # sentinel guards are not control
    ir["edges"][1] = {"from": "b", "to": "c", "guard": "otherwise"};
    c2 = extract_concurrency(ir);
    assert [s for s in c2["stages"] if len(s) >= 2] == [["b", "c"]], c2["stages"];
}
