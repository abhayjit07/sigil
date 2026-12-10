#!/usr/bin/env python3
"""Phase 1 (EVALUATION_PLAN_3H.md): check static effect inference against a tracer.

    python3 experiments/effects/trace_effects.py tools.jsonl out.md

tools.jsonl comes from census.jac (one line per code tool: name, sig, body, the
inferred effects or null = unknown/top, and why). Each tool body runs ONCE in its
own `python3 -I` subprocess, in a fresh temp dir, with synthetic arguments, under
a sys.addaudithook tracer that

  * records every file / process / network / env event while the tool runs, and
  * DENIES anything that would leave the sandbox: a write outside the temp dir,
    any subprocess, any network connection (the bodies come from downloaded
    skills: untrusted code never acts outside its temp dir).

Observed events map to the effect grammar and are compared with the inferred
effects:
  soundness  every observed effect is covered by the inference (miss = bug)
  precision  of the tools inferred UNKNOWN (top), how many showed no effect
  coverage   share of tools inferred unknown, by reason
Limits: one synthetic input per tool (paths a tool never reaches on that input
are not observed), os.environ READS are not audited by CPython, and a tool that
raises early is reported with the events seen until then.
"""

import json
import os
import subprocess
import sys
import tempfile

RUNNER = r'''
import sys, os, json, textwrap
SANDBOX = os.path.realpath(os.getcwd())
EVENTS = []
ACTIVE = [False]
PYROOTS = tuple(os.path.realpath(p) for p in {sys.prefix, sys.base_prefix, sys.exec_prefix} if p)
def _inside(p):
    try:
        rp = os.path.realpath(os.fspath(p))
    except Exception:
        return False
    return rp == SANDBOX or rp.startswith(SANDBOX + os.sep)
def _hook(ev, args):
    if not ACTIVE[0]:
        return
    if ev == "open":
        path, mode = args[0], args[1]
        if isinstance(path, int):
            return
        sp = os.fspath(path) if not isinstance(path, (bytes,)) else path.decode("utf-8", "replace")
        if os.path.realpath(sp).startswith(PYROOTS) or sp.endswith((".pyc", ".py")):
            return
        # Pseudo-filenames ('<unknown>', '<string>') are the interpreter's, not the
        # tool's: on a Python whose blake2 is broken, `import hashlib` logs a
        # traceback and traceback/linecache "opens" '<unknown>'. Seen as two false
        # "unsound" rows (record_sha256, final evaluation 2026-12-10).
        if isinstance(sp, str) and sp.startswith("<") and sp.endswith(">"):
            return
        m = str(mode or "r")
        w = any(c in m for c in "wax+")
        EVENTS.append(["fs", "write" if w else "read", sp])
        if w and not _inside(sp):
            raise PermissionError("tracer: write outside sandbox: " + sp)
    elif ev in ("os.remove", "os.rename", "os.rmdir", "os.mkdir", "shutil.rmtree", "shutil.copyfile",
                "shutil.copytree", "shutil.move", "os.chmod", "os.truncate", "os.symlink", "os.link", "os.utime"):
        sp = os.fspath(args[0]) if args and not isinstance(args[0], int) else "*"
        EVENTS.append(["fs", "write", str(sp)])
        if not _inside(sp):
            raise PermissionError("tracer: fs write outside sandbox: " + str(sp))
    elif ev in ("os.listdir", "os.scandir", "glob.glob", "os.chdir"):
        sp = os.fspath(args[0]) if args and args[0] is not None and not isinstance(args[0], int) else "."
        if ev == "os.chdir":
            EVENTS.append(["proc", "exec", "chdir"])
        else:
            EVENTS.append(["fs", "read", str(sp)])
    elif ev in ("subprocess.Popen", "os.system", "os.exec", "os.posix_spawn", "os.spawn", "os.fork", "os.kill"):
        EVENTS.append(["proc", "exec", str(args[0])[:80] if args else ""])
        raise PermissionError("tracer: process denied")
    elif ev in ("socket.connect", "socket.getaddrinfo", "urllib.Request", "http.client.connect"):
        EVENTS.append(["net", "write", str(args[1] if len(args) > 1 else args)[:80]])
        raise PermissionError("tracer: network denied")
    elif ev in ("os.putenv", "os.unsetenv"):
        EVENTS.append(["env", "write", str(args[0])[:60]])
spec = json.loads(sys.stdin.read())
import ast as _ast
body = textwrap.dedent(spec["body"])
ns = {}
err = ""
call = None
try:
    tree = _ast.parse(body)
    defs = [n for n in tree.body if isinstance(n, _ast.FunctionDef)]
    has_ret = any(isinstance(n, _ast.Return) for n in tree.body)
except SyntaxError:
    defs, has_ret = [], True
try:
    if defs and not has_ret:
        # a full  body: define it, then call the def the tool names
        exec(compile(body, "<tool>", "exec"), ns)
        fdef = next((d for d in defs if d.name == spec["name"]), defs[-1])
        call = ns[fdef.name]
        names = [a.arg for a in fdef.args.args]
        kwargs = {n: spec["args"].get(n, "sample") for n in names}
    else:
        src = "def __tool(" + ", ".join(p + "=None" for p in spec["params"]) + "):\n" + textwrap.indent(body, "    ")
        exec(compile(src, "<tool>", "exec"), ns)
        call = ns["__tool"]
        kwargs = spec["args"]
except Exception as e:
    print(json.dumps({"events": [], "error": "compile: " + type(e).__name__ + ": " + str(e)[:160]})); sys.exit(0)
sys.addaudithook(_hook)
try:
    ACTIVE[0] = True
    call(**kwargs)
except Exception as e:
    err = type(e).__name__ + ": " + str(e)[:160]
finally:
    ACTIVE[0] = False
print(json.dumps({"events": EVENTS, "error": err}))
'''


def synth_args(params, sandbox):
    """One synthetic value per parameter: a path-like name gets a file inside the
    sandbox (created, with a little JSON/text in it), anything else a short str."""
    args = {}
    for p in params:
        pl = p.lower()
        if any(k in pl for k in ("path", "file", "dir", "dest", "out", "src", "target", "output", "input", "folder")):
            fp = os.path.join(sandbox, p + (".json" if "json" in pl else ".txt"))
            if "dir" in pl or "folder" in pl:
                os.makedirs(fp, exist_ok=True)
            else:
                with open(fp, "w") as f:
                    f.write('{"k": 1}\n' if fp.endswith(".json") else "sample text\n")
            args[p] = fp
        elif pl.endswith("s") and pl not in ("status", "process", "address"):
            args[p] = []
        else:
            args[p] = "sample"
    return args


def covered(obs, inferred, args):
    """Is one observed [kind, mode, target] covered by the inferred effects?"""
    kind, mode, target = obs
    if inferred is None:
        return True                                  # top covers everything
    for e in inferred:
        if e == "proc:exec" or e.startswith("proc:"):
            return True
        if e == "pure":
            continue
        head, _, rest = e.partition("(")
        ek, _, em = head.partition(":")
        et = rest[:-1] if rest.endswith(")") else "*"
        if ek != kind:
            continue
        if mode == "write" and em == "read":
            continue
        if et in ("*", ""):
            return True
        val = args.get(et, et)                       # a param target binds to our argument
        try:
            if os.path.realpath(str(val)) == os.path.realpath(target) or str(val) == target:
                return True
            if os.path.realpath(target).startswith(os.path.realpath(str(val)) + os.sep):
                return True
        except Exception:
            pass
    return False


def _trace(spec, sandbox):
    try:
        r = subprocess.run([sys.executable, "-I", "-c", RUNNER], input=json.dumps(spec),
                           capture_output=True, text=True, timeout=20, cwd=sandbox)
        return json.loads((r.stdout.strip().splitlines() or ["{}"])[-1])
    except subprocess.TimeoutExpired:
        return {"events": [], "error": "timeout"}
    except Exception as e:
        return {"events": [], "error": "runner: " + str(e)[:120]}


def main():
    tools_path, out_md = sys.argv[1], sys.argv[2]
    rows = [json.loads(l) for l in open(tools_path) if l.strip()]
    results = []
    for t in rows:
        sandbox = tempfile.mkdtemp(prefix="sigil_trace_")
        args = synth_args(t["params"], sandbox)
        spec = {"params": t["params"], "body": t["body"], "args": args, "name": t["tool"]}
        out = _trace(spec, sandbox)
        evs = [tuple(e) for e in out.get("events", [])]
        # A tool that parses its input file as JSON stops at the first line on the default
        # "sample text" input, before it reaches its write (seen on the S05/M1 ledger tools,
        # final evaluation 2026-12-10). Retry once with JSON content in every synthetic file
        # and check the events of both runs.
        if str(out.get("error", "")).startswith("JSONDecodeError"):
            for a in args.values():
                if isinstance(a, str) and os.path.isfile(a):
                    with open(a, "w") as f:
                        f.write('{"k": 1}\n')
            out2 = _trace(spec, sandbox)
            evs += [tuple(e) for e in out2.get("events", [])]
            out = {"events": out.get("events", []), "error": out2.get("error", ""),
                   "retried": "json input" + (" (still raised)" if out2.get("error") else "")}
        uniq = sorted(set(evs))
        misses = [list(e) for e in uniq if not covered(list(e), t["inferred"], args)]
        results.append({**{k: t[k] for k in ("ir", "tool", "inferred", "why")},
                        "observed": [list(e) for e in uniq], "error": out.get("error", ""), "retried": out.get("retried", ""),
                        "misses": misses})
    n = len(results)
    unknown = [r for r in results if r["inferred"] is None]
    unknown_quiet = [r for r in unknown if not r["observed"] and not r["error"]]
    unsound = [r for r in results if r["misses"]]
    errored = [r for r in results if r["error"]]
    reasons = {}
    for r in unknown:
        k = (r["why"] or "?").split("'")[0].strip()
        reasons[k] = reasons.get(k, 0) + 1
    L = ["# Phase 1: inferred effects vs the tracer", "",
         f"Tools traced: **{n}** (code tools with a Python body, across the census IRs). "
         "Each ran once on synthetic arguments in a sandbox; events outside the sandbox were recorded and denied.", "",
         "| Metric | Value |", "|---|---|",
         f"| Soundness: tools with an observed effect the inference missed | **{len(unsound)} / {n}** |",
         f"| Coverage: tools inferred unknown (top) | {len(unknown)} / {n} |",
         f"| Precision loss: unknown tools that showed no effect when traced | {len(unknown_quiet)} / {len(unknown)} |",
         f"| Tools that raised on the synthetic input (events up to the error still checked) | {len(errored)} / {n} |",
         f"| Tools re-run with JSON file contents after a JSONDecodeError | {sum(1 for r in results if r.get('retried'))} / {n} |", "",
         "Unknown, by reason: " + (", ".join(f"{k} ({v})" for k, v in sorted(reasons.items(), key=lambda x: -x[1])) or "none"), "",
         "| IR | Tool | Inferred | Observed | Missed | Error |", "|---|---|---|---|---|---|"]
    for r in results:
        inf = "unknown (" + (r["why"] or "?")[:40] + ")" if r["inferred"] is None else (", ".join(r["inferred"]) or "pure")
        obs = "; ".join(f"{k}:{m}({os.path.basename(t) or t})" for k, m, t in r["observed"])[:120] or "—"
        L.append(f"| {os.path.basename(r['ir'])} | {r['tool']} | {inf} | {obs} | {len(r['misses'])} | {r['error'][:50]} |")
    open(out_md, "w").write("\n".join(L) + "\n")
    json.dump(results, open(out_md.replace(".md", ".json"), "w"), indent=1)
    print(f"traced {n}: unsound {len(unsound)}, unknown {len(unknown)}, unknown-but-quiet {len(unknown_quiet)}, errored {len(errored)}")


if __name__ == "__main__":
    main()
