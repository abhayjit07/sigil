"""Direct-invocation driver for Sigil's mechanical compiler (LOWER).

    jac run --no-serve .claude/skills/run-sigil/lower.jac -- <file.agir> [out.jac]

Reads one AG-IR file, runs it through transpile_ir (the same lowering every
compile path uses), writes the generated Jac module (default: /tmp/<name>.jac),
then runs `jac check` on it and exits with check's status. No model, no graph,
no API key. This skips the ~60s CLI boot (`sigil gate` loads all of main.jac),
so it is the fast loop for PRs that touch src/compiler/mechanical/.

Must be run from the repo root: `src.` imports resolve against the cwd.
"""

import os;
import sys;
import subprocess;
import from src.compiler.mechanical.compiler { transpile_ir }

with entry:__main__ {
    args = sys.argv[1:];
    if "--" in args { args = args[args.index("--") + 1:]; }
    args = [a for a in args if not a.endswith("lower.jac")];
    if not args {
        print("usage: jac run --no-serve .claude/skills/run-sigil/lower.jac -- <file.agir> [out.jac]");
        sys.exit(2);
    }
    irp = args[0];
    name = os.path.splitext(os.path.basename(irp))[0].replace("-", "_");
    out = args[1] if len(args) > 1 else os.path.join("/tmp", name + ".jac");
    with open(irp) as f { ir_text = f.read(); }
    src = transpile_ir(ir_text, name);
    with open(out, "w") as f { f.write(src); }
    print(f"lowered {irp} -> {out}  ({len(src.splitlines())} lines)");
    jac = os.environ.get("SIGIL_JAC") or "jac";
    r = subprocess.run([jac, "check", out], capture_output=True, text=True);
    lines = (r.stdout + r.stderr).splitlines();
    # print each error with its `--> file:line:col` locator (the line after it)
    for (i, ln) in enumerate(lines) {
        if "error[" in ln {
            print(ln);
            if i + 1 < len(lines) { print(lines[i + 1]); }
        }
    }
    print("check: ok" if r.returncode == 0 else f"check: FAILED (exit {r.returncode})");
    sys.exit(r.returncode);
}
