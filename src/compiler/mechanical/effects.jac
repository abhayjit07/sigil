"""Static effect inference over a tool's code (proposal step 1).

A tool that declares no `effects:` used to count as `pure` when its node was a
COMPUTE, so two code steps doing a read-modify-write on one file were packed
into one flow/wait stage and lost an update (review probe p8). This pass reads
the tool's own code instead:

  infer_tool_effects(tool_meta) -> list[str] | None

  * a `command:` (shell) is READ by shell_effects.jac: the files and URLs each
    known command touches; a command it cannot follow  -> None (unknown)
  * a body that is not Python (a shell body)       -> ["proc:exec"]
  * a Python body: an AST walk that maps the calls it can MODEL to effects in
    the AG-IR grammar (`fs:read(t)`, `fs:write(t)`, `net:read(t)`,
    `net:write(t)`, `env:read(t)`, `env:write(t)`, `proc:exec`, and
    `carry:write(p)` for an in-place mutation of a parameter)
  * anything it cannot model                       -> None

None means UNKNOWN, and the caller (concurrency.jac) turns it into top
(`proc:exec`), which conflicts with every other step. The pass is sound by
refusal: dynamic code (exec/eval/__import__/importlib/setattr/global), an
import outside the modelled or known-pure modules, a call to a name it cannot
see, or an unknown method on a parameter all give None, never `pure`.

A target is a string literal, a signature parameter name, or a local assigned
exactly once from one of those (or from `Path(<one of those>)`); anything
else is `*`. concurrency.jac binds a parameter target to the carry the
lowering passes for it.

Deterministic, judgment-free: MECHANICAL half.
"""

import ast;
import builtins;
import textwrap;
import from .shell_effects { command_effects, script_effects, argv_effects }

# calls that run a command: read it (shell_effects.jac) when its text is static
glob _SHELL_CALLS: list[str] = [
    "subprocess.run", "subprocess.call", "subprocess.check_call",
    "subprocess.check_output", "subprocess.Popen", "os.system"
];

# modules whose every function is pure for our purposes (no fs/net/env/proc)
glob _PURE_MODS: list[str] = [
    "json", "re", "math", "cmath", "string", "textwrap", "datetime", "time",
    "calendar", "collections", "itertools", "functools", "operator", "random",
    "statistics", "decimal", "fractions", "numbers", "typing", "dataclasses",
    "enum", "copy", "pprint", "hashlib", "hmac", "base64", "binascii", "uuid",
    "html", "unicodedata", "difflib", "csv", "struct", "bisect", "heapq",
    "array", "traceback", "logging", "fnmatch", "tempfile", "secrets", "zlib",
    "abc", "contextlib", "warnings", "inspect", "types", "shlex"
];

# modules we model call by call; a call into one we do not list is unknown
glob _MODELLED_MODS: list[str] = [
    "os", "pathlib", "shutil", "glob", "io", "codecs", "subprocess", "requests",
    "urllib", "httpx", "socket", "sys"
];

glob _FS_WRITE_FNS: list[str] = [
    "os.remove", "os.unlink", "os.rename", "os.replace", "os.makedirs", "os.mkdir",
    "os.rmdir", "os.removedirs", "os.chmod", "os.utime", "os.truncate", "os.symlink",
    "os.link", "shutil.rmtree", "shutil.move", "shutil.copy", "shutil.copy2",
    "shutil.copyfile", "shutil.copytree", "shutil.copymode", "shutil.copystat",
    "shutil.make_archive", "shutil.unpack_archive"
];
# for these the FIRST arg is read and the SECOND written
glob _FS_COPY_FNS: list[str] = [
    "shutil.copy", "shutil.copy2", "shutil.copyfile", "shutil.copytree",
    "shutil.copymode", "shutil.copystat"
];
glob _FS_READ_FNS: list[str] = [
    "os.listdir", "os.scandir", "os.walk", "os.stat", "os.lstat", "os.access",
    "os.path.exists", "os.path.isfile", "os.path.isdir", "os.path.islink",
    "os.path.lexists", "os.path.getsize", "os.path.getmtime", "os.path.getctime",
    "os.path.getatime", "os.path.realpath", "os.path.samefile", "glob.glob",
    "glob.iglob", "shutil.disk_usage", "shutil.which"
];
glob _PROC_PREFIXES: list[str] = [
    "subprocess.", "os.system", "os.popen", "os.exec", "os.spawn", "os.kill",
    "os.fork", "os.chdir", "os._exit", "sys.exit", "multiprocessing.", "signal."
];
glob _NET_READ_FNS: list[str] = [
    "requests.get", "requests.head", "requests.options", "httpx.get", "httpx.head",
    "httpx.options", "urllib.request.urlopen", "urllib.request.urlretrieve"
];
glob _NET_WRITE_FNS: list[str] = [
    "requests.post", "requests.put", "requests.patch", "requests.delete",
    "requests.request", "httpx.post", "httpx.put", "httpx.patch", "httpx.delete",
    "httpx.request"
];
# pure helpers inside modelled modules
glob _OS_PURE: list[str] = [
    "os.getcwd", "os.getpid", "os.cpu_count", "os.fspath", "os.fsencode",
    "os.fsdecode", "os.urandom", "os.path.join", "os.path.basename",
    "os.path.dirname", "os.path.splitext", "os.path.split", "os.path.abspath",
    "os.path.normpath", "os.path.normcase", "os.path.relpath", "os.path.expanduser",
    "os.path.isabs", "os.path.commonpath", "os.path.commonprefix", "os.sep",
    "sys.getsizeof", "sys.stdout.write", "sys.stderr.write", "sys.stdout.flush",
    "sys.stderr.flush", "sys.getrecursionlimit", "io.StringIO", "io.BytesIO",
    "urllib.parse.quote", "urllib.parse.unquote", "urllib.parse.urlparse",
    "urllib.parse.urlencode", "urllib.parse.urljoin", "urllib.parse.quote_plus",
    "pathlib.Path", "pathlib.PurePath", "pathlib.PurePosixPath"
];
# dynamic or global-state builtins: their effect cannot be bounded
glob _DYNAMIC_BUILTINS: list[str] = [
    "exec", "eval", "compile", "__import__", "globals", "locals", "vars",
    "setattr", "delattr", "input", "breakpoint", "exit", "quit"
];
# Path methods
glob _PATH_WRITE_M: list[str] = [
    "write_text", "write_bytes", "touch", "mkdir", "unlink", "rmdir", "rename",
    "replace", "chmod", "symlink_to", "hardlink_to"
];
# Path methods that return another Path
glob _PATH_DERIVE_M: list[str] = [
    "with_suffix", "with_name", "with_stem", "joinpath", "resolve", "absolute",
    "expanduser", "relative_to", "with_segments"
];
glob _PATH_READ_M: list[str] = [
    "read_text", "read_bytes", "exists", "is_file", "is_dir", "iterdir", "glob",
    "rglob", "stat", "resolve", "samefile", "lstat", "is_symlink", "owner"
];
# in-place mutators on a container parameter
glob _MUTATORS: list[str] = [
    "append", "extend", "insert", "pop", "remove", "clear", "update", "setdefault",
    "sort", "reverse", "add", "discard", "popitem", "__setitem__", "__delitem__",
    "difference_update", "intersection_update", "symmetric_difference_update"
];
# read-only methods safe on any str/list/dict/set parameter
glob _PURE_METHODS: list[str] = [
    "split", "rsplit", "splitlines", "strip", "lstrip", "rstrip", "lower", "upper",
    "title", "capitalize", "casefold", "swapcase", "replace", "join", "startswith",
    "endswith", "find", "rfind", "index", "rindex", "count", "format", "format_map",
    "encode", "decode", "partition", "rpartition", "zfill", "center", "ljust",
    "rjust", "expandtabs", "isdigit", "isalpha", "isalnum", "isspace", "islower",
    "isupper", "isnumeric", "isdecimal", "isidentifier", "istitle", "get", "keys",
    "values", "items", "copy", "union", "intersection", "difference",
    "symmetric_difference", "issubset", "issuperset", "isdisjoint", "removeprefix",
    "removesuffix", "translate", "maketrans", "hex", "isoformat", "strftime",
    "timestamp", "date", "time", "total_seconds", "group", "groups", "groupdict",
    "start", "end", "span"
];

def _parse_body(body: str) -> any {
    # Tool bodies arrive as bare statements (often with a top-level `return`) or
    # as a complete def. Same wrapped-then-plain parse as envbind._body_imports.
    src = textwrap.dedent(str(body));
    try { return ast.parse("def _f():\n" + textwrap.indent(src, "    ")); }
    except Exception {
        try { return ast.parse(src); }
        except Exception { return None; }
    }
}

def _sig_param_names(sig: str) -> list[str] {
    s = str(sig or "").strip();
    if ("(" not in s) or (")" not in s) { return []; }
    inner = s[s.index("(") + 1:s.rindex(")")];
    out: list[str] = [];
    depth = 0;
    cur = "";
    for ch in inner {
        if ch in "[(" { depth += 1; }
        if ch in "])" { depth -= 1; }
        if (ch == ",") and (depth == 0) { out.append(cur); cur = ""; continue; }
        cur += ch;
    }
    if cur.strip() { out.append(cur); }
    names: list[str] = [];
    for p in out {
        q = p.strip();
        if "=" in q { q = q.split("=", 1)[0].strip(); }
        if ":" in q { q = q.split(":", 1)[0].strip(); }
        q = q.lstrip("*").strip();
        if q { names.append(q); }
    }
    return names;
}

def _dotted(ex: any) -> str {
    # `a.b.c` -> "a.b.c"; anything that is not a plain Name/Attribute chain -> ""
    parts: list[str] = [];
    cur: any = ex;
    while isinstance(cur, ast.Attribute) {
        parts.insert(0, str(cur.attr));
        cur = cur.value;
    }
    if not isinstance(cur, ast.Name) { return ""; }
    parts.insert(0, str(cur.id));
    return ".".join(parts);
}

def _root_name(ex: any) -> str {
    cur: any = ex;
    while isinstance(cur, ast.Attribute) or isinstance(cur, ast.Subscript) or isinstance(cur, ast.Call) {
        if isinstance(cur, ast.Call) { cur = cur.func; }
        else { cur = cur.value; }
    }
    return str(cur.id) if isinstance(cur, ast.Name) else "";
}

obj _Infer {
    has params: list[str] = [],
        imports: dict[str, str] = {},
        local_names: set[str] = set(),
        def_names: set[str] = set(),
        assign_count: dict[str, int] = {},
        env: dict[str, any] = {},
        path_vars: set[str] = set(),
        handle_vars: set[str] = set(),
        effects: list[str] = [],
        unknown: str = "";

    def give_up(why: str) {
        if not self.unknown { self.unknown = why; }
    }

    def add(e: str) {
        if e not in self.effects { self.effects.append(e); }
    }

    def qualify(name: str) -> str {
        # resolve an import alias at the head of a dotted name
        if not name { return ""; }
        head = name.split(".")[0];
        rest = name[len(head):];
        if head in self.imports { return self.imports[head] + rest; }
        return name;
    }

    def param_of(nm: str) -> str {
        # a parameter, or a local alias assigned once from one
        if nm in self.params { return nm; }
        v = self.env.get(nm);
        if isinstance(v, list) and (v[0] == "param") { return str(v[1]); }
        return "";
    }

    def target(e: any) -> str {
        if e is None { return "*"; }
        if isinstance(e, ast.Constant) and isinstance(e.value, str) {
            return str(e.value) if e.value else "*";
        }
        if isinstance(e, ast.Name) {
            nm = str(e.id);
            if nm in self.params { return nm; }
            v = self.env.get(nm);
            if isinstance(v, list) { return str(v[1]); }
            return "*";
        }
        if isinstance(e, ast.Call) {
            fq = self.qualify(_dotted(e.func));
            if (fq in ["pathlib.Path", "pathlib.PurePath", "Path"]) and e.args {
                return self.target(e.args[0]);
            }
        }
        return "*";
    }

    def is_pathlike(e: any) -> bool {
        if isinstance(e, ast.Name) { return str(e.id) in self.path_vars; }
        if isinstance(e, ast.Call) {
            fq = self.qualify(_dotted(e.func));
            if fq in ["pathlib.Path", "pathlib.PurePath"] { return True; }
            # Path(p).with_suffix(...), .joinpath(...), .resolve() …: still a path
            if isinstance(e.func, ast.Attribute) and (str(e.func.attr) in _PATH_DERIVE_M) { return self.is_pathlike(e.func.value); }
            return False;
        }
        if isinstance(e, ast.Attribute) and (str(e.attr) in ["parent", "parents"]) { return self.is_pathlike(e.value); }
        # Path(x) / "y" composes: target unknown, still a path
        if isinstance(e, ast.BinOp) and isinstance(e.op, ast.Div) { return self.is_pathlike(e.left); }
        return False;
    }

    def arg(c: any, i: int, kw: str) -> any {
        for k in c.keywords {
            if str(k.arg or "") == kw { return k.value; }
        }
        if i < len(c.args) { return c.args[i]; }
        return None;
    }

    def open_effect(c: any, path_e: any, mode_e: any) {
        t = self.target(path_e);
        if mode_e is None { self.add("fs:read(" + t + ")"); return; }
        if isinstance(mode_e, ast.Constant) and isinstance(mode_e.value, str) {
            md = str(mode_e.value);
            if any([ch in md for ch in "wax+"]) { self.add("fs:write(" + t + ")"); }
            else { self.add("fs:read(" + t + ")"); }
            return;
        }
        self.add("fs:write(" + t + ")");
    }

    def prepass(tree: any) {
        for nd in ast.walk(tree) {
            if isinstance(nd, ast.Import) {
                for al in nd.names {
                    nm = str(al.asname or al.name.split(".")[0]);
                    self.imports[nm] = str(al.name) if al.asname else str(al.name).split(".")[0];
                    self.check_module(str(al.name));
                }
            } elif isinstance(nd, ast.ImportFrom) {
                mod = str(nd.module or "");
                if (not mod) or (int(nd.level or 0) > 0) { self.give_up("relative import"); continue; }
                self.check_module(mod);
                for al in nd.names {
                    if str(al.name) == "*" { self.give_up("star import"); continue; }
                    self.imports[str(al.asname or al.name)] = mod + "." + str(al.name);
                }
            } elif isinstance(nd, ast.Global) or isinstance(nd, ast.Nonlocal) {
                self.give_up("global/nonlocal state");
            } elif isinstance(nd, ast.FunctionDef) or isinstance(nd, ast.AsyncFunctionDef) or isinstance(nd, ast.ClassDef) {
                self.local_names.add(str(nd.name));
                self.def_names.add(str(nd.name));
                if isinstance(nd, ast.FunctionDef) or isinstance(nd, ast.AsyncFunctionDef) {
                    for a in (list(nd.args.args) + list(nd.args.kwonlyargs) + list(nd.args.posonlyargs)) {
                        self.local_names.add(str(a.arg));
                    }
                    if nd.args.vararg { self.local_names.add(str(nd.args.vararg.arg)); }
                    if nd.args.kwarg { self.local_names.add(str(nd.args.kwarg.arg)); }
                }
            } elif isinstance(nd, ast.Lambda) {
                for a in nd.args.args { self.local_names.add(str(a.arg)); }
            } elif isinstance(nd, ast.Name) and isinstance(nd.ctx, ast.Store) {
                nm = str(nd.id);
                self.local_names.add(nm);
                self.assign_count[nm] = int(self.assign_count.get(nm, 0)) + 1;
            } elif isinstance(nd, ast.ExceptHandler) and nd.name {
                self.local_names.add(str(nd.name));
            } elif isinstance(nd, ast.arg) {
                self.local_names.add(str(nd.arg));
            }
        }
        # a name ever bound to a Path-valued expression is a path (its target is
        # only known when that is its single assignment, below); a name bound
        # to a lambda is a local def
        for nd in ast.walk(tree) {
            if isinstance(nd, ast.Assign) {
                for tg in nd.targets {
                    if isinstance(tg, ast.Name) and self.is_pathlike(nd.value) { self.path_vars.add(str(tg.id)); }
                    if isinstance(tg, ast.Name) and isinstance(nd.value, ast.Lambda) { self.def_names.add(str(tg.id)); }
                }
            }
        }
        # single-assignment constant / parameter / Path / handle propagation
        for nd in ast.walk(tree) {
            if isinstance(nd, ast.Assign) and (len(nd.targets) == 1) and isinstance(nd.targets[0], ast.Name) {
                nm = str(nd.targets[0].id);
                if int(self.assign_count.get(nm, 0)) != 1 { continue; }
                v = nd.value;
                if isinstance(v, ast.Constant) and isinstance(v.value, str) and v.value {
                    self.env[nm] = ["lit", str(v.value)];
                } elif isinstance(v, ast.Name) and (str(v.id) in self.params) {
                    self.env[nm] = ["param", str(v.id)];
                } elif self.is_pathlike(v) {
                    self.path_vars.add(nm);
                    t = self.target(v.args[0]) if (isinstance(v, ast.Call) and v.args and (self.qualify(_dotted(v.func)) in ["pathlib.Path", "pathlib.PurePath"])) else "*";
                    if t != "*" { self.env[nm] = ["lit" if t not in self.params else "param", t]; }
                } elif isinstance(v, ast.Call) and (self.qualify(_dotted(v.func)) in ["open", "io.open", "codecs.open"]) {
                    self.handle_vars.add(nm);
                }
            } elif isinstance(nd, ast.withitem) and isinstance(nd.optional_vars, ast.Name) {
                ce = nd.context_expr;
                if isinstance(ce, ast.Call) {
                    fq = self.qualify(_dotted(ce.func));
                    if fq in ["open", "io.open", "codecs.open"] { self.handle_vars.add(str(nd.optional_vars.id)); }
                    elif isinstance(ce.func, ast.Attribute) and (str(ce.func.attr) == "open") and self.is_pathlike(ce.func.value) {
                        self.handle_vars.add(str(nd.optional_vars.id));
                    }
                }
            }
        }
    }

    def check_module(mod: str) {
        top = mod.split(".")[0];
        if (top not in _PURE_MODS) and (top not in _MODELLED_MODS) {
            self.give_up("unmodelled import '" + top + "'");
        }
    }

    def visit_store(t: any) {
        # x[i] = …, x.attr = …, del x[i] on a parameter: an in-place carry write
        if isinstance(t, ast.Subscript) or isinstance(t, ast.Attribute) {
            base = t.value;
            dq = self.qualify(_dotted(base));
            if dq == "os.environ" {
                key = self.target(t.slice) if isinstance(t, ast.Subscript) else "*";
                self.add("env:write(" + key + ")");
                return;
            }
            rn = _root_name(base);
            p = self.param_of(rn);
            if p { self.add("carry:write(" + p + ")"); }
        } elif isinstance(t, ast.Tuple) or isinstance(t, ast.List) {
            for el in t.elts { self.visit_store(el); }
        }
    }

    def visit_call(c: any) {
        f = c.func;
        dn = _dotted(f);
        fq = self.qualify(dn);
        # ---- free function -------------------------------------------------
        if isinstance(f, ast.Name) {
            nm = str(f.id);
            if nm in self.imports {
                self.module_call(fq, c);
                return;
            }
            if nm in self.def_names { return; }   # a local def/lambda: its body is walked too
            if nm in self.local_names {
                # a local bound to a function (`rm = getattr(os, "remove")`,
                # `w = open`) or a parameter: a callee we cannot see
                self.give_up("calls local '" + nm + "'");
                return;
            }
            if nm == "open" { self.open_effect(c, self.arg(c, 0, "file"), self.arg(c, 1, "mode")); return; }
            if nm in _DYNAMIC_BUILTINS { self.give_up("dynamic builtin '" + nm + "'"); return; }
            # getattr(<module>, "remove") hands back a function we cannot see
            if (nm == "getattr") and c.args and isinstance(c.args[0], ast.Name) and (str(c.args[0].id) in self.imports) {
                self.give_up("getattr on module '" + str(c.args[0].id) + "'");
                return;
            }
            if nm == "_sigil_run_py" { self.add("proc:exec"); return; }
            if hasattr(builtins, nm) { return; }
            self.give_up("unknown function '" + nm + "'");
            return;
        }
        if not isinstance(f, ast.Attribute) {
            # (lambda: …)(), f()(), x[0]() — a callee we cannot see
            if not isinstance(f, ast.Lambda) { self.give_up("indirect call"); }
            return;
        }
        meth = str(f.attr);
        recv = f.value;
        # ---- module attribute call (os.remove, requests.get, json.dumps) ---
        rn = _root_name(recv);
        if dn and (rn in self.imports) and (rn not in self.local_names) {
            self.module_call(fq, c);
            return;
        }
        # ---- pathlib.Path methods ------------------------------------------
        if self.is_pathlike(recv) {
            t = self.target(recv);
            if meth in _PATH_WRITE_M { self.add("fs:write(" + t + ")"); }
            elif meth == "open" { self.open_effect(c, recv, self.arg(c, 0, "mode")); }
            elif meth in _PATH_READ_M { self.add("fs:read(" + t + ")"); }
            return;
        }
        # ---- file handle opened in this body: open() already recorded -------
        if isinstance(recv, ast.Name) and (str(recv.id) in self.handle_vars) { return; }
        # ---- a Path-only method on a receiver we could not type (a Path built
        # through a helper, a container element): still a file effect. `replace`
        # is str.replace unless called with ONE argument (Path.replace(target)).
        _pw = (meth in _PATH_WRITE_M) and ((meth != "replace") or (len(c.args) == 1));
        if _pw and (meth not in ["replace", "rename"] or len(c.args) == 1) {
            if not (isinstance(recv, ast.Name) and self.param_of(str(recv.id))) {
                self.add("fs:write(*)");
                return;
            }
        }
        if meth in ["read_text", "read_bytes", "iterdir", "rglob"] {
            if not (isinstance(recv, ast.Name) and self.param_of(str(recv.id))) {
                self.add("fs:read(*)");
                return;
            }
        }
        # ---- a method on a parameter -----------------------------------------
        p = self.param_of(rn) if (isinstance(recv, ast.Name) or isinstance(recv, ast.Attribute) or isinstance(recv, ast.Subscript)) else "";
        if p {
            if meth in _MUTATORS { self.add("carry:write(" + p + ")"); return; }
            if meth in _PURE_METHODS { return; }
            self.give_up("unknown method '" + meth + "' on parameter '" + p + "'");
            return;
        }
        # a method on a value built in this body (a list, a str, a regex match, a
        # csv writer over a handle we already counted): local, no outside effect
    }

    # subprocess.run([...]) / subprocess.run("…", shell=True) / os.system("…"):
    # when the command is static (string literals and parameters), its effects
    # are the command's own (shell_effects.jac); otherwise proc:exec, as before.
    def shell_call(fq: str, c: any) {
        shell = fq == "os.system";
        cwd_known = True;
        for k in c.keywords {
            kn = str(k.arg or "");
            if (kn == "shell") and isinstance(k.value, ast.Constant) and (k.value.value is True) { shell = True; }
            elif (kn == "shell") and not (isinstance(k.value, ast.Constant)) { self.add("proc:exec"); return; }
            if kn == "cwd" { cwd_known = False; }
            if kn == "executable" { self.add("proc:exec"); return; }
        }
        a0 = self.arg(c, 0, "command" if fq == "os.system" else "args");
        res: dict[str, any] = {"effects": None, "why": ""};
        if isinstance(a0, ast.Constant) and isinstance(a0.value, str) {
            res = script_effects(str(a0.value), cwd_known) if shell else argv_effects([str(a0.value)], cwd_known);
        } elif (isinstance(a0, ast.List) or isinstance(a0, ast.Tuple)) and (not shell) {
            words: list[str] = [];
            for el in a0.elts {
                if isinstance(el, ast.Constant) and isinstance(el.value, str) { words.append(str(el.value)); continue; }
                pn = self.param_of(str(el.id)) if isinstance(el, ast.Name) else "";
                if pn { words.append("__SIGILP_" + pn + "__"); continue; }
                self.add("proc:exec");
                return;
            }
            res = argv_effects(words, cwd_known);
        }
        if res.get("effects") is None { self.add("proc:exec"); return; }
        for e in res["effects"] { self.add(str(e)); }
    }

    def module_call(fq: str, c: any) {
        top = fq.split(".")[0];
        if top in _PURE_MODS { return; }
        if fq in ["io.open", "codecs.open"] {
            self.open_effect(c, self.arg(c, 0, "file"), self.arg(c, 1, "mode"));
            return;
        }
        if fq in _SHELL_CALLS { self.shell_call(fq, c); return; }
        for pre in _PROC_PREFIXES {
            if fq.startswith(pre) { self.add("proc:exec"); return; }
        }
        if fq in _FS_COPY_FNS {
            self.add("fs:read(" + self.target(self.arg(c, 0, "src")) + ")");
            self.add("fs:write(" + self.target(self.arg(c, 1, "dst")) + ")");
            return;
        }
        if fq == "shutil.move" {
            self.add("fs:write(" + self.target(self.arg(c, 0, "src")) + ")");
            self.add("fs:write(" + self.target(self.arg(c, 1, "dst")) + ")");
            return;
        }
        if fq in ["os.rename", "os.replace"] {
            self.add("fs:write(" + self.target(self.arg(c, 0, "src")) + ")");
            self.add("fs:write(" + self.target(self.arg(c, 1, "dst")) + ")");
            return;
        }
        if fq in _FS_WRITE_FNS { self.add("fs:write(" + self.target(self.arg(c, 0, "path")) + ")"); return; }
        if fq in _FS_READ_FNS { self.add("fs:read(" + self.target(self.arg(c, 0, "path")) + ")"); return; }
        if fq.startswith("os.environ.") {
            m2 = fq[len("os.environ."):];
            key = self.target(c.args[0]) if c.args else "*";
            if m2 in ["get", "copy", "keys", "values", "items", "__getitem__", "__contains__"] { self.add("env:read(" + key + ")"); }
            else { self.add("env:write(" + key + ")"); }
            return;
        }
        if fq in ["os.getenv", "os.environ.get"] { self.add("env:read(" + self.target(self.arg(c, 0, "key")) + ")"); return; }
        if fq in ["os.putenv", "os.unsetenv"] { self.add("env:write(" + self.target(self.arg(c, 0, "key")) + ")"); return; }
        if fq in _NET_READ_FNS {
            if (fq == "urllib.request.urlopen") and (self.arg(c, 1, "data") is not None) {
                self.add("net:write(" + self.target(self.arg(c, 0, "url")) + ")");
            } else { self.add("net:read(" + self.target(self.arg(c, 0, "url")) + ")"); }
            return;
        }
        if fq in _NET_WRITE_FNS { self.add("net:write(" + self.target(self.arg(c, 0, "url")) + ")"); return; }
        if fq.startswith("socket.") { self.add("net:write(*)"); return; }
        if fq in _OS_PURE { return; }
        self.give_up("unmodelled call '" + fq + "'");
    }

    def run(tree: any) {
        self.prepass(tree);
        for nd in ast.walk(tree) {
            if self.unknown { return; }
            if isinstance(nd, ast.Call) { self.visit_call(nd); }
            elif isinstance(nd, ast.Assign) { for t in nd.targets { self.visit_store(t); } }
            elif isinstance(nd, ast.AugAssign) or isinstance(nd, ast.AnnAssign) { self.visit_store(nd.target); }
            elif isinstance(nd, ast.Delete) { for t in nd.targets { self.visit_store(t); } }
            elif isinstance(nd, ast.Subscript) and isinstance(nd.ctx, ast.Load) {
                if self.qualify(_dotted(nd.value)) == "os.environ" {
                    self.add("env:read(" + self.target(nd.slice) + ")");
                }
            }
        }
    }
}

def infer_effects_explained(tool_meta: dict[str, any]) -> dict[str, any] {
    # {"effects": [...] or None, "why": reason when unknown}. The reason rides
    # into G6_PAR notes so an author can see why a step was serialized.
    tm = tool_meta if isinstance(tool_meta, dict) else {};
    cmd = str(tm.get("command") or "").strip();
    body = str(tm.get("body") or "");
    if cmd { return command_effects(cmd, _sig_param_names(str(tm.get("sig") or ""))); }
    if not body.strip() { return {"effects": None, "why": "no code to read"}; }
    tree = _parse_body(body);
    if tree is None { return {"effects": ["proc:exec"], "why": "shell body"}; }
    inf = _Infer(params=_sig_param_names(str(tm.get("sig") or "")));
    inf.run(tree);
    if inf.unknown { return {"effects": None, "why": inf.unknown}; }
    return {"effects": list(inf.effects), "why": ""};
}

def infer_tool_effects(tool_meta: dict[str, any]) -> any {
    return infer_effects_explained(tool_meta).get("effects");
}
