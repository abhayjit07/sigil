"""Mechanical validation of a hand- or agent-authored AG-IR (final evaluation).

    jac run --no-serve experiments/final_eval/validate_ir.jac -- <file.agir> [--json out.json]

Run from the repo root (`src.` imports resolve against the cwd). No model calls.
It is the part of Sigil's compile pathway that needs no model, in the order
`lift.jac` runs it:

  1. load_agir            the YAML parses into an AG-IR document
  2. transpile_ir         the mechanical lowering (every construct has one lowering)
  3. jac check            the COMPILE oracle on the generated module
  4. residual gates       G4 (type unification), G4_INPUT (input provenance),
                          constraint gates, G6_ENV (env binding), G6_PAR hard issues

It deliberately does NOT print G6_PAR *opportunities* or DLP candidates: Sigil
keeps those in an advisory report, not in the findings its repair ladder sees,
and the evaluation's authors must stay blind to the concurrency analysis.

Exit status: 0 when the IR lowers and passes `jac check` (VALID), else 1.
"""

import os;
import sys;
import json;
import time;
import tempfile;
import subprocess;
import from src.sigil_agir_yaml { load_agir }
import from src.compiler.mechanical.compiler { transpile_ir }
import from src.compiler.ai.gates { gate_env_binding, gate_concurrency, gate_type_unification, gate_input_provenance, gate_constraints }

with entry:__main__ {
    args = sys.argv[1:];
    if "--" in args { args = args[args.index("--") + 1:]; }
    args = [a for a in args if not a.endswith("validate_ir.jac")];
    jout = "";
    if "--json" in args {
        i = args.index("--json");
        jout = args[i + 1];
        args = args[:i] + args[i + 2:];
    }
    if not args {
        print("usage: jac run --no-serve experiments/final_eval/validate_ir.jac -- <file.agir> [--json out.json]");
        sys.exit(2);
    }
    irp = args[0];
    with open(irp) as f { ir_text = f.read(); }
    res: dict[str, any] = {"ir": irp, "parse": False, "lower": False, "check": False,
                           "check_errors": [], "findings": [], "valid": False, "gate_clean": False};
    t0 = time.time();
    try {
        load_agir(ir_text);
        res["parse"] = True;
    } except Exception as e {
        res["check_errors"].append("PARSE: " + type(e).__name__ + ": " + str(e)[:400]);
    }
    src = "";
    if res["parse"] {
        try {
            name = os.path.splitext(os.path.basename(irp))[0].replace("-", "_").replace(".", "_");
            src = transpile_ir(ir_text, name);
            res["lower"] = True;
        } except Exception as e {
            res["check_errors"].append("LOWER: " + type(e).__name__ + ": " + str(e)[:400]);
        }
    }
    if res["lower"] {
        d = tempfile.mkdtemp(prefix="validate_ir_");
        mod = os.path.join(d, "agent.jac");
        with open(mod, "w") as f { f.write(src); }
        jac = os.environ.get("SIGIL_JAC") or "jac";
        r = subprocess.run([jac, "check", mod], capture_output=True, text=True);
        lines = (r.stdout + r.stderr).splitlines();
        for (i, ln) in enumerate(lines) {
            if "error[" in ln {
                loc = lines[i + 1].strip() if i + 1 < len(lines) else "";
                # the locator names a line of the GENERATED module: show that line too
                gl = "";
                if ":" in loc {
                    try {
                        ln_no = int(loc.split(":")[-2]);
                        gl = src.splitlines()[ln_no - 1].strip();
                    } except Exception { gl = ""; }
                }
                res["check_errors"].append(ln.strip() + "  " + loc + ("  | generated: " + gl[:160] if gl else ""));
            }
        }
        res["check"] = (r.returncode == 0);
        res["module_lines"] = len(src.splitlines());
    }
    if res["lower"] {
        for x in gate_type_unification(ir_text) { res["findings"].append(["G4", str(x)]); }
        for x in gate_input_provenance(ir_text) { res["findings"].append(["G4_INPUT", str(x)]); }
        for x in gate_constraints(ir_text) { res["findings"].append([str(x[0]), str(x[1])]); }
        for x in gate_env_binding(ir_text) { res["findings"].append(["G6_ENV", str(x)]); }
        g8 = gate_concurrency(ir_text);
        for x in list(g8.get("issues", [])) { res["findings"].append(["G6_PAR", str(x)]); }
    }
    res["valid"] = res["parse"] and res["lower"] and res["check"];
    res["gate_clean"] = res["valid"] and (len(res["findings"]) == 0);
    res["secs"] = round(time.time() - t0, 2);
    print("parse:  " + ("ok" if res["parse"] else "FAILED"));
    print("lower:  " + ("ok" if res["lower"] else "FAILED"));
    print("check:  " + ("ok" if res["check"] else ("FAILED" if res["lower"] else "skipped")));
    for e in res["check_errors"] { print("  error: " + e); }
    print("findings: " + str(len(res["findings"])));
    for fd in res["findings"] { print("  [" + fd[0] + "] " + fd[1][:400]); }
    print("VALID" if res["valid"] else "INVALID");
    if jout { with open(jout, "w") as f { json.dump(res, f, indent=1); } }
    sys.exit(0 if res["valid"] else 1);
}
