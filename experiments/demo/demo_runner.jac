"""Runs one lowered `agent.jac` for the demo (copied next to it by demo.py).

  DEMO_MODE=replay  answers every model slot from DEMO_RECORDING at its recorded speed
  DEMO_MODE=live    calls the real model (claude-cc, the Claude Code subscription)

Same record/replay seam as experiments/effects/replay_runner.jac (byLLM's `invoke`,
keyed by a hash of the prompt), plus two things the video needs: each model call's
start and end goes to DEMO_EVENTS, and the run waits for DEMO_GO, so two versions
can start at the same moment and interpreter start-up stays out of the timers.
"""

import os;
import sys;
import time;
import json;
import pickle;
import hashlib;
import threading;
import from jaclang.byllm.lib { Model, MockLLM }
import from sigil_claude_cc { install }
import from agent { run }

glob _LOCK: any = threading.Lock();
glob _REC: dict[str, any] = {};

def _event(d: dict[str, any]) {
    d["t"] = time.time();
    with _LOCK {
        with open(os.environ["DEMO_EVENTS"], "a") as f { f.write(json.dumps(d) + "\n"); }
    }
}

def _slot(mt_run: any) -> str { return str(getattr(getattr(getattr(mt_run, "mtir", None), "caller", None), "__name__", "?")); }

def _key(mt_run: any) -> str {
    parts: list[str] = [];
    for m in mt_run.get_msg_list() {
        if isinstance(m, dict) { parts.append(str(m.get("role")) + "|" + str(m.get("content"))); }
        else { parts.append(str(getattr(m, "role", "")) + "|" + str(getattr(m, "content", m))); }
    }
    return hashlib.md5("\n".join(parts).encode()).hexdigest();
}

obj LiveModel(Model) {
    override def invoke(mt_run: any) -> any {
        _event({"call": _slot(mt_run), "ev": "start"});
        r = super.invoke(mt_run);
        _event({"call": _slot(mt_run), "ev": "end"});
        return r;
    }
}

obj ReplayModel(MockLLM) {
    override def invoke(mt_run: any) -> any {
        e = _REC.get(_key(mt_run));
        if e is None { raise RuntimeError("no recorded answer for this prompt"); }
        _event({"call": _slot(mt_run), "ev": "start"});
        time.sleep(float(e["latency"]));
        _event({"call": _slot(mt_run), "ev": "end"});
        return pickle.loads(e["value"]);
    }
}

with entry {
    m: any = None;
    if os.environ.get("DEMO_MODE", "replay") == "live" {
        install();
        m = LiveModel(model_name=os.environ.get("DEMO_MODEL", "claude-cc/sonnet"), config={"native_tools": False});
    } else {
        rec = os.environ.get("DEMO_RECORDING", "");
        if rec { with open(rec, "rb") as f { _REC.update(pickle.load(f)); } }
        m = ReplayModel(model_name="mockllm");
    }
    _event({"ev": "ready"});
    go = os.environ["DEMO_GO"];
    while not os.path.exists(go) { time.sleep(0.005); }
    _event({"ev": "begin"});
    t0 = time.time();
    err = "";
    r = "";
    try { r = str(run(os.environ["DEMO_TASK"], m, "demo")); }
    except Exception as e { err = type(e).__name__ + ": " + str(e)[:200]; }
    _event({"ev": "finish", "secs": round(time.time() - t0, 3), "report": r, "error": err});
}
