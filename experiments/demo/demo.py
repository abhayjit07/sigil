#!/usr/bin/env python3
"""The five scenes of the presentation demo. Run from anywhere:

    python3 experiments/demo/demo.py setup     # once: compile every version (about 1 min)
    python3 experiments/demo/demo.py analyze   # 1. what the compiler sees
    python3 experiments/demo/demo.py race      # 2. the race      (--runs 10)
    python3 experiments/demo/demo.py speed     # 3. the speedup   (recorded answers)
    python3 experiments/demo/demo.py names     # 4. two names, one file
    python3 experiments/demo/demo.py live      # 5. real model calls (6 calls)

Versions, with the report's names: "Sigil today" = upstream (the module unmodified
Sigil v0.7.16 generated, experiments/final_eval/lowered/), "Data only" = carries
(SIGIL_EFFECTS=0), "Ours" = effects. Stages launch in random order
(SIGIL_ILP_SHUFFLE=1), as in the evaluation.

Every version gets its own jac project in $DEMO_WORK (default $TMPDIR/sigil-demo):
two runs sharing one project can hit a graph-store conflict (PROJECT_LOG 2026-12-10).
With DEMO_RESULTS=<file>, each scene appends one JSON line of what it measured.
"""

import argparse, hashlib, json, os, shutil, subprocess, sys, tempfile, threading, time

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", ".."))
FE = os.path.join(REPO, "experiments", "final_eval")
WORK = os.environ.get("DEMO_WORK", os.path.join(tempfile.gettempdir(), "sigil-demo"))
LANES = {  # folder: (IR, bundle, version)
    "audit_today": ("S05", "S05_audit_ledger", "upstream"), "audit_data": ("S05", "S05_audit_ledger", "carries"),
    "audit_ours": ("S05", "S05_audit_ledger", "effects"), "review_today": ("S01", "S01_multi_angle_review", "upstream"),
    "review_ours": ("S01", "S01_multi_angle_review", "effects"), "names_ours": ("two_names", "", "effects")}
TOML = ('[project]\nname = "sigildemo"\nversion = "0.0.1"\n\n[dependencies.pypi]\npyyaml = "latest"\n\n'
        '[byllm.model]\ndefault_model = "gpt-4o-mini"\n')

# ---- terminal helpers -------------------------------------------------------
def c(hexa, s, bold=False):
    r, g, b = (int(hexa[i:i + 2], 16) for i in (0, 2, 4))
    return f"\x1b[{'1;' if bold else ''}38;2;{r};{g};{b}m{s}\x1b[0m"
GREY, BLUE, ORANGE, RED, GREEN, WHITE = "9AA3B5", "80B1E6", "F0A766", "FF7B72", "7FD1A0", "FFFFFF"
def out(s=""): sys.stdout.write(s + "\r\n"); sys.stdout.flush()
def cue(name): sys.stdout.write(f"\x1b]777;{name}\x07"); sys.stdout.flush()   # read by the video recorder, invisible elsewhere
def hold(s): time.sleep(s)
def result(scene, **kw):
    if os.environ.get("DEMO_RESULTS"):
        with open(os.environ["DEMO_RESULTS"], "a") as f: f.write(json.dumps({"scene": scene, **kw}) + "\n")

# ---- build and run ----------------------------------------------------------
def lane(n): return os.path.join(WORK, n)

def setup():
    os.makedirs(WORK, exist_ok=True)
    for n, (ir, bundle, ver) in LANES.items():
        d = lane(n)
        shutil.rmtree(d, ignore_errors=True)
        if bundle: shutil.copytree(os.path.join(FE, "skills", bundle, "bundle"), d)
        else: os.makedirs(d)
        open(os.path.join(d, "jac.toml"), "w").write(TOML)
        os.makedirs(os.path.join(d, ".jac"))
        os.symlink(os.path.join(REPO, ".jac", "venv"), os.path.join(d, ".jac", "venv"))
        agent = os.path.join(d, "agent.jac")
        if ver == "upstream":
            shutil.copy2(os.path.join(FE, "lowered", f"{ir}.upstream.jac"), agent); ok = True
        else:
            src = os.path.join(HERE, ir + ".agir") if ir == "two_names" else os.path.join(FE, "irs", ir + ".agir")
            env = dict(os.environ, **({"SIGIL_EFFECTS": "0"} if ver == "carries" else {}))
            r = subprocess.run(["bash", os.path.join(REPO, ".claude/skills/run-sigil/drive.sh"), "lower", src, agent], cwd=REPO, env=env, capture_output=True, text=True)
            ok = "check: ok" in r.stdout
        shutil.copy2(os.path.join(HERE, "demo_runner.jac"), d)
        shutil.copy2(os.path.join(REPO, "src", "sigil_claude_cc.jac"), d)
        print(f"{n:14s} {ver:9s} {'ok' if ok else 'FAILED: ' + (r.stdout + r.stderr)[-500:]}", flush=True)

class Run:
    """one run of one version; its events are read while it runs"""
    def __init__(self, name, task, outputs, rec="", mode="replay"):
        self.d, self.outputs = lane(name), outputs
        for f in outputs:
            if os.path.exists(os.path.join(self.d, f)): os.remove(os.path.join(self.d, f))
        self.ev, self.go, self.tr = (os.path.join(self.d, x) for x in ("events.jsonl", "go", "trace.jsonl"))
        for p in (self.ev, self.go, self.tr):
            if os.path.exists(p): os.remove(p)
        env = dict(os.environ, DEMO_MODE=mode, DEMO_TASK=task, DEMO_EVENTS=self.ev, DEMO_GO=self.go, AGIR_PROGRESS=self.tr,
                   DEMO_RECORDING=os.path.join(FE, "raw", "rec", rec) if rec else "", SIGIL_ILP_SHUFFLE="1")
        if mode == "live":   # the evaluation's counting shim: it refuses calls past a cap
            log = os.path.join(self.d, "calls.log")
            if os.path.exists(log): os.remove(log)
            env.update(SIGIL_CLAUDE_BIN=os.path.join(FE, "tools", "claude-count.sh"), CLAUDE_COUNT_LOG=log, CLAUDE_COUNT_CAP="6")
        self.p = subprocess.Popen(["jac", "run", "--no-serve", "demo_runner.jac"], cwd=self.d, env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
    def _read(self, p):
        try: return [json.loads(l) for l in open(p).read().splitlines() if l.endswith("}")]
        except FileNotFoundError: return []
    def events(self): return self._read(self.ev)
    def get(self, ev): return next((e for e in self.events() if e.get("ev") == ev), None)
    def ready(self):
        while not self.get("ready"):
            if self.p.poll() is not None: sys.exit("run failed:\n" + self.p.stdout.read()[-1500:])
            time.sleep(0.02)
        return self
    def start(self): open(self.go, "w").close(); return self
    def finish(self):
        self.p.communicate()
        f = self.get("finish") or {"error": "no result", "report": "", "secs": 0}
        f["files"] = {x: open(os.path.join(self.d, x)).read() if os.path.exists(os.path.join(self.d, x)) else None for x in self.outputs}
        return f
    def guard(self): return next((e for e in self._read(self.tr) if "ilp" in e), None)

# ---- 1. analyze -------------------------------------------------------------
def analyze(a):
    tmp = os.path.join(WORK, "census.jsonl")
    ir = os.path.join(FE, "irs_stripped", "S05.agir")   # the author's declared effects removed: only the code speaks
    p = subprocess.Popen(["jac", "run", "--no-serve", "experiments/final_eval/tools/census.jac", "--", tmp, ir], cwd=REPO, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
    steps = ["fingerprint", "count_rows", "record_header", "count_empty_cells", "report_keys"]
    what = ["save the file's fingerprint", "save the number of rows", "save the column names", "save the empty-cell counts", "list what the log holds"]
    cue("skill"); out(); out("  " + c(WHITE, "The skill: audit a data file", True)); out()
    for i, (s, w) in enumerate(zip(steps, what)): out(f"   {i+1}  {s:19s}" + c(GREY, w)); hold(0.25)
    o, _ = p.communicate()
    if p.returncode: sys.exit(o[-1500:])
    r = json.loads(open(tmp).read().splitlines()[-1])
    hold(6); cue("effects"); out(); out("  " + c(WHITE, "What each step touches, read from its code", True)); out()
    show = {"dataset_path": "sales.csv", "audit_path": "audit.json"}
    for s in steps:
        es = []
        for e in r["effects"][s]:
            f = show.get(e["target"], e["target"]); t = f"{e['mode']} {f}"
            if t not in [x[0] for x in es]: es.append((t, f == "audit.json", e["mode"]))
        out(f"   {s:19s}" + "  ".join(c(ORANGE if m == "write" else (BLUE if sh else GREY), f"{t:15s}" if sh or m == "write" else f"{t:14s}", m == "write") for t, sh, m in es)); hold(0.5)
    hold(8); cue("groups"); out(); out("  " + c(WHITE, "Which steps start together?", True)); out()
    def groups(conc): return [[s for s in st if s in steps] for st in conc["stages"] if any(s in steps for s in st)]
    d, u = groups(r["conc_carries"]), groups(r["conc"])
    out("   " + c(ORANGE, f"{'Data only':12s}", True) + f"{len(d)} group : " + c(ORANGE, "all 5 steps at the same time")) if len(d) == 1 else out(str(d))
    hold(3)
    out("   " + c(BLUE, f"{'Ours':12s}", True) + f"{len(u)} groups: " + c(BLUE, "one step at a time, in order")) if len(u) == 5 else out(str(u))
    out(); out("   " + c(GREY, f"analysis took {r['analysis_ms']} ms, with no model call"))
    result("analyze", data_only=d, ours=u, ms=r["analysis_ms"], effects={s: [f"{e['kind']}:{e['mode']}({e['target']})" for e in r["effects"][s]] for s in steps})

# ---- 2. race ----------------------------------------------------------------
def verdict(f, ref):
    if f["error"]: return "crashed on a half-written log", "crash"
    if f["files"] == ref["files"] and f["report"] == ref["report"]: return "", "ok"
    try: miss = [k for k in json.loads(ref["files"]["audit.json"]) if k not in json.loads(f["files"]["audit.json"])]
    except Exception: return "the log is unreadable", "broken"
    return ("lost: " + ", ".join(miss), "lost") if miss else ("reported too early", "early")

def race(a):
    task, names = "Audit sales.csv", (("audit_data", "Data only", ORANGE), ("audit_ours", "Ours", BLUE))
    cue("start"); out(); out("  " + c(WHITE, f"Audit sales.csv, {a.runs} times with each version", True))
    ref = Run("audit_today", task, ["audit.json"]).ready().start().finish()
    if ref["error"]: sys.exit(ref["error"])
    out("  " + c(GREY, "A run is right if its log matches Sigil today, byte for byte.")); out()
    out(f"  {'run':6s}" + c(ORANGE, f"{'Data only':38s}", True) + c(BLUE, "Ours", True))
    rows, good, saved = [], [0, 0], None
    for k in range(a.runs):
        rs = [Run(n, task, ["audit.json"]) for n, _, _ in names]
        for r in rs: r.ready()
        for r in rs: r.start()
        fs = [r.finish() for r in rs]; vs = [verdict(f, ref) for f in fs]; line = f"  {k+1:<6d}"
        for i, (t, kind) in enumerate(vs):
            good[i] += kind == "ok"; txt = "✓ right" if kind == "ok" else "✗ " + t
            line += c(GREEN if kind == "ok" else RED, f"{txt:38s}" if i == 0 else txt, kind != "ok")
        out(line); rows.append([v[1] for v in vs])
        if vs[0][1] == "lost" and saved is None: saved = (k + 1, fs[0]["files"]["audit.json"], vs[0][0], fs[1]["files"]["audit.json"]); cue("firstloss")
    out(); out(f"  {'right':6s}" + c(ORANGE, f"{str(good[0]) + ' of ' + str(a.runs):38s}", True) + c(BLUE, f"{good[1]} of {a.runs}", True))
    result("race", runs=a.runs, right=good, kinds=rows, lost=saved[2] if saved else None, lost_run=saved[0] if saved else None)
    cue("tally"); hold(6)
    if not saved: out("  no lost entry this time"); return
    bad, ok = json.loads(saved[1]), json.loads(saved[3])
    # No screen clear here (it used to be "\x1b[2J\x1b[H"): the demo is presented with every scene's output
    # left on the terminal, and the clear wiped the 10-run table and anything above it (2026-12-11).
    out(); cue("logs"); out(); out("  " + c(WHITE, f"audit.json after run {saved[0]}", True)); out()
    out("  " + c(ORANGE, f"{'Data only':40s}", True) + c(BLUE, "Ours", True)); out()
    def short(v): s = json.dumps(v); return s if len(s) <= 20 else s[:17] + "..."
    for k in sorted(ok):
        l = f'"{k}": {short(bad[k])}' if k in bad else f'"{k}":  lost'
        out("  " + (c(RED, f"{'✗ ' + l:40s}", True) if k not in bad else c(WHITE, f"{'  ' + l:40s}")) + c(WHITE, f'  "{k}": {short(ok[k])}')); out(); hold(0.3)
    out("  " + c(GREY, "Every step ran. No error was shown."))

# ---- 3 and 5. speed ---------------------------------------------------------
SLOTS = [("security_pass", "security"), ("readability_pass", "readability"), ("coverage_pass", "tests")]
_drawn = [0]   # lines the last draw() printed: the next draw moves up over exactly those
def draw(rows, scale):
    """both versions on one time axis, redrawn in place from the runs' own events.
    Only relative cursor moves: it used to jump to an absolute row ("\x1b[5;1H"), which overwrote whatever
    was on screen there when scenes run one after another without `clear` (2026-12-11)."""
    width = shutil.get_terminal_size((84, 25)).columns
    buf = f"\x1b[{_drawn[0]}A\r" if _drawn[0] else ""   # "\x1b[0A" would still move up one line
    n = 0
    for title, col, r in rows:
        ev = r.events() if r else []; b = next((e["t"] for e in ev if e["ev"] == "begin"), None); f = next((e for e in ev if e["ev"] == "finish"), None)
        now = (f["secs"] if f else time.time() - b) if b else 0.0
        buf += "  " + c(col, f"{title:14s}", True) + c(WHITE, f"{now:5.1f} s", True) + ("  " + c(GREEN, "✓ done", True) if f else "") + "\x1b[K\r\n"; n += 1
        for slot, label in SLOTS:
            s = next((e["t"] - b for e in ev if e.get("call") == slot and e["ev"] == "start"), None); e_ = next((e["t"] - b for e in ev if e.get("call") == slot and e["ev"] == "end"), None)
            bar = ""
            if s is not None:
                e2 = e_ if e_ is not None else now; x0 = round(s * scale); bar = " " * x0 + "█" * max(1, round(e2 * scale) - x0)
            bar = bar[:max(0, width - 18)]   # a wrapped line would break the move-up count (slow live calls)
            buf += c(GREY, f"    {label:13s}") + c(col, bar) + "\x1b[K\r\n"; n += 1
        buf += "\x1b[K\r\n"; n += 1
    _drawn[0] = n
    sys.stdout.write(buf); sys.stdout.flush()

def speed(a, live=False):
    task, rec, mode = "Review change.diff and save the review as review.md", "S01_0.pkl", "live" if live else "replay"
    cue("start"); out(); out("  " + c(WHITE, "Review one code change from three angles", True))
    out("  " + c(GREY, "Live: every answer comes from Claude Sonnet now." if live else "Each bar is one model call, replayed at its recorded speed.")); out()
    mk = lambda n: Run(n, task, ["review.md"], rec, mode)
    scale, cols = 3.1, (("Sigil today", GREY), ("Ours", BLUE)); fin = []
    if live:   # one after the other, so the two versions never compete for the model
        r1 = mk("review_today").ready(); r2 = mk("review_ours").ready(); sets = [([r1, None], r1), ([r1, r2], r2)]
    else: r1, r2 = mk("review_today").ready(), mk("review_ours").ready(); sets = [([r1, r2], None)]
    _drawn[0] = 0; draw([(t, col, None) for t, col in cols], scale); hold(2)
    for shown, only in sets:
        for r in ([only] if only else [r1, r2]): r.start()
        cue("go" if not (live and only is r2) else "go2")
        while True:
            draw([(t, col, r) for (t, col), r in zip(cols, shown)], scale)
            if all(r.get("finish") for r in ([only] if only else [r1, r2])): break
            time.sleep(0.05)
    f1, f2 = r1.finish(), r2.finish()
    if f1["error"] or f2["error"]: sys.exit(f1["error"] or f2["error"])
    draw([(t, col, r) for (t, col), r in zip(cols, (r1, r2))], scale)
    cue("done"); x = f1["secs"] / f2["secs"]; same = f1["files"] == f2["files"] and f1["report"] == f2["report"]
    out("  " + c(WHITE, f"{x:.2f}× faster", True) + ("" if live else "     " + (c(GREEN, "✓ both review.md files are identical", True) if same else c(RED, "✗ the reviews differ", True))))
    if live: out("  " + c(GREY, "Both versions made 3 model calls and saved review.md.") if all(len([e for e in r.events() if e["ev"] == "start"]) == 3 and f["files"]["review.md"] for r, f in ((r1, f1), (r2, f2))) else c(RED, "  unexpected calls or files"))
    result("live" if live else "speed", today=f1["secs"], ours=f2["secs"], speedup=round(x, 3), identical=same, review_chars=[len(f["files"]["review.md"] or "") for f in (f1, f2)],
           calls=[[e for e in r.events() if "call" in e] for r in (r1, r2)])

# ---- 4. two names -----------------------------------------------------------
def names(a):
    cue("start"); out(); out("  " + c(WHITE, "One compiled program, two runs", True)); out("  " + c(GREY, "Step A and step B each add an entry to a file. Each takes 1 s."))
    for k, (fa, fb) in enumerate((("a.json", "b.json"), ("a.json", "./a.json"))):
        r = Run("names_ours", f"Save to {fa} and {fb}", ["a.json", "b.json"]).ready()
        out(); cue(f"run{k+1}"); out("  " + c(WHITE, f"Run {k+1}", True) + "    step A saves to " + c(ORANGE, fa, True) + "    step B saves to " + c(ORANGE, fb, True)); hold(3)
        r.start(); g = None; said = False
        while not r.get("finish"):
            g = g or r.guard()
            if g and not said:
                said = True; cue(f"check{k+1}")
                out("    check   " + (c(GREEN, "different files: run together", True) if g["ilp"] == "parallel" else c(ORANGE, "same file: keep in order", True)))
            b = r.get("begin")
            if b and said: sys.stdout.write(f"\r    time    {time.time() - b['t']:.1f} s\x1b[K"); sys.stdout.flush()
            time.sleep(0.04)
        f = r.finish()
        if f["error"]: sys.exit(f["error"])
        sys.stdout.write("\r\x1b[K"); out("    time    " + c(WHITE, f"{f['secs']:.1f} s", True))
        for n, t in f["files"].items():
            if t is not None: out(f"    {n:8s}" + c(GREEN, t))
        result("names", run=k + 1, files=[fa, fb], check=(g or r.guard())["ilp"], detail=(g or r.guard())["detail"], secs=f["secs"], saved=f["files"]); cue(f"end{k+1}"); hold(4)

if __name__ == "__main__":
    ap = argparse.ArgumentParser(); ap.add_argument("scene", choices=["setup", "analyze", "race", "speed", "names", "live"]); ap.add_argument("--runs", type=int, default=10); a = ap.parse_args()
    if a.scene != "setup" and not os.path.isdir(lane("names_ours")): sys.exit("run `demo.py setup` first")
    {"setup": lambda: setup(), "analyze": lambda: analyze(a), "race": lambda: race(a), "speed": lambda: speed(a), "names": lambda: names(a), "live": lambda: speed(a, True)}[a.scene]()
