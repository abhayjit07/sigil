"""Record / replay runner (EVALUATION_PLAN_3H.md, Phase 2). Copied next to a
lowered `agent.jac` and run there by replay_eval.py:

  EVAL_MODE=record  answers every model slot with the real model (claude-cc via
                    the user's Claude Code subscription), and saves, per prompt,
                    the slot's PARSED return value and its latency (pickle).
  EVAL_MODE=replay  answers from that recording and sleeps EVAL_SCALE x the
                    recorded latency. No model is called.

The seam is byLLM's `invoke(mt_run)`: it returns the slot's final typed value, so
enums, lists and objects replay exactly. The key is a hash of the prompt messages,
which depend only on the slot and its inputs, not on scheduling.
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
glob _MISS: list[str] = [];
glob _CALLS: list[int] = [0];

def _key(mt_run: any) -> str {
    parts: list[str] = [];
    for m in mt_run.get_msg_list() {
        if isinstance(m, dict) { parts.append(str(m.get("role")) + "|" + str(m.get("content"))); }
        else { parts.append(str(getattr(m, "role", "")) + "|" + str(getattr(m, "content", m))); }
    }
    return hashlib.md5("\n".join(parts).encode()).hexdigest();
}

# A recorded answer that is a slot's output OBJECT (e.g. S11's ExtractTicketOut) pickles
# with the module path of the folder it was recorded in (`_jac_app_<hash>.run.<ID>.upstream.agent`).
# Replayed in another configuration's folder, that module does not exist and every run died
# with ModuleNotFoundError (final evaluation 2026-12-10, S11). Resolve such a class by NAME in
# the agent module this run imported; the class is the same generated `obj` in every lowering.
::py::
import io as _io


class _AgentUnpickler(pickle.Unpickler):
    def find_class(self, module, name):
        try:
            return super().find_class(module, name)
        except (ModuleNotFoundError, AttributeError):
            for mn, mod in list(sys.modules.items()):
                if (mn == "agent" or mn.endswith(".agent")) and mod is not None and hasattr(mod, name):
                    return getattr(mod, name)
            raise


def _loads(b):
    return _AgentUnpickler(_io.BytesIO(b)).load()
::py::

obj RecModel(Model) {
    override def invoke(mt_run: any) -> any {
        k = _key(mt_run);
        with _LOCK { _CALLS[0] += 1; }
        t0 = time.time();
        r = super.invoke(mt_run);
        dt = time.time() - t0;
        with _LOCK { _REC[k] = {"latency": dt, "value": pickle.dumps(r)}; }
        return r;
    }
}

obj ReplayModel(MockLLM) {
    has scale: float = 0.25;

    override def invoke(mt_run: any) -> any {
        k = _key(mt_run);
        with _LOCK { _CALLS[0] += 1; }
        e = _REC.get(k);
        if e is None {
            with _LOCK { _MISS.append(k); }
            raise RuntimeError("replay miss: no recorded answer for prompt " + k);
        }
        time.sleep(float(e["latency"]) * self.scale);
        return _loads(e["value"]);
    }
}

with entry {
    mode = os.environ.get("EVAL_MODE", "replay");
    recp = os.environ["EVAL_RECORDING"];
    task = os.environ["EVAL_TASK"];
    m: any = None;
    if mode == "record" {
        install();
        m = RecModel(model_name=os.environ.get("EVAL_MODEL", "claude-cc/haiku"), config={"native_tools": False});
    } else {
        with open(recp, "rb") as f { _REC.update(pickle.load(f)); }
        m = ReplayModel(model_name="mockllm", scale=float(os.environ.get("EVAL_SCALE", "0.25")));
    }
    t0 = time.time();
    err = "";
    r = "";
    try { r = str(run(task, m, "eval")); }
    except Exception as e { err = type(e).__name__ + ": " + str(e)[:300]; }
    dt = time.time() - t0;
    if mode == "record" {
        with open(recp, "wb") as f { pickle.dump(dict(_REC), f); }
    }
    print("RESULT " + json.dumps({"t": round(dt, 3), "report": r, "error": err,
                                  "calls": _CALLS[0], "recorded": len(_REC), "misses": len(_MISS)}));
}
