"""Static effect inference over SHELL commands (proposal step 1: "read Python
ASTs, shell strings and built-in tools").

Until 2026-12-07 every shell command was `proc:exec` (top): a tool whose
`command:` was `wc -l {path}` conflicted with every other step, so it never ran
in parallel. This pass reads the command instead:

  command_effects(cmd, params)          a tool's `command:`, exactly as the
                                        lowering runs it (_run_cmd)
  script_effects(script, cwd_known)     a shell string: os.system("…"),
                                        subprocess.run("…", shell=True)
  argv_effects(words, cwd_known)        subprocess.run([...]) without a shell

Each returns {"effects": [...], "why": ""} or {"effects": None, "why": reason}.
None is UNKNOWN; the caller makes it top. Sound by refusal, as effects.jac is:
  * every command must be in the table below, which says which operands it
    reads and which it writes; any other command (an interpreter running a
    script, xargs, env, sudo, git, make, ...) is unknown;
  * shell syntax we do not follow is unknown: `$(…)`, backticks, process
    substitution, here-docs, subshells and brace groups;
  * options that change what a command touches are refused (`find -exec`,
    `cp -t`, `sed -f` / a sed script that is not plain s///, d, p, q, =, an awk
    program that writes or runs commands).
A target is a literal path, a tool parameter (a `{param}` placeholder, or a
parameter appended at the end the way _run_cmd appends it), or `*` when it is
built at run time (a `$VAR`, a glob, `~`, a brace expansion, text around a
placeholder, any relative path after a `cd`). Running a modelled command is not
itself `proc:exec`: its file and network effects are what it does.

Known imprecision (sound direction): quoting is not tracked, so a quoted `>` or
`*` reads as an operator or a glob, which can only add effects.

Deterministic, judgment-free: MECHANICAL half.
"""

import re;
import shlex;

glob _SH_PARAM: str = "__SIGILP_";

# commands with no file or network effect (their operands are data, not paths)
glob _SH_PURE: list[str] = [
    "echo", "printf", "true", "false", ":", "sleep", "date", "pwd", "basename",
    "dirname", "expr", "seq", "yes", "whoami", "uname", "tr", "id", "hostname",
    "printenv", "export", "unset", "wait", "cd"
];

# every operand is a file READ
glob _SH_READ_ALL: list[str] = [
    "cat", "head", "tail", "wc", "nl", "od", "xxd", "strings", "paste", "fold",
    "column", "ls", "stat", "file", "md5sum", "sha1sum", "sha256sum", "sha512sum",
    "shasum", "cksum", "readlink", "realpath", "du", "diff", "cmp", "comm", "test",
    "[", "base64", "pdfinfo", "tac", "rev", "expand", "unexpand", "fmt", "cut", "sort",
    "md5"
];

# every operand is a file WRITTEN (created, changed or removed)
glob _SH_WRITE_ALL: list[str] = ["touch", "mkdir", "rm", "rmdir", "truncate", "tee", "mv"];

# options that take a VALUE (the next word), per command: that word is not an operand
glob _SH_OPT_VALUE: dict[str, list[str]] = {
    "head": ["-n", "-c"], "tail": ["-n", "-c"], "cut": ["-d", "-f", "-c", "-b"],
    "sort": ["-k", "-t", "-S", "-T", "-o", "--output"], "grep": ["-e", "-f", "-m", "-A", "-B", "-C", "--include", "--exclude"],
    "egrep": ["-e", "-f", "-m", "-A", "-B", "-C"], "fgrep": ["-e", "-f", "-m", "-A", "-B", "-C"],
    "rg": ["-e", "-f", "-m", "-A", "-B", "-C", "-g", "--glob", "-t", "--type"],
    "jq": ["-f", "--from-file", "--arg", "--argjson", "--indent"], "truncate": ["-s"],
    "mkdir": ["-m"], "curl": [], "wget": [], "pandoc": ["-o", "--output", "-f", "--from", "-t", "--to", "--template", "--resource-path", "-M", "-V"],
    "pdftotext": ["-f", "-l", "-enc"], "nl": ["-w", "-s", "-b"], "fold": ["-w"], "column": ["-s", "-t"],
    "diff": ["-U", "-C"], "uniq": ["-f", "-s", "-w"], "od": ["-t", "-N", "-j", "-A"], "xxd": ["-l", "-s", "-c"],
    "du": ["-d"], "zip": [], "unzip": ["-d"], "chmod": [], "tee": [], "base64": ["-w"]
};

glob _CURL_VALUE: list[str] = [
    "-o", "--output", "-d", "--data", "--data-binary", "--data-raw", "--data-urlencode",
    "-F", "--form", "-X", "--request", "-T", "--upload-file", "-H", "--header", "-A",
    "--user-agent", "-u", "--user", "-e", "--referer", "--connect-timeout", "-m",
    "--max-time", "--retry", "-w", "--write-out", "-x", "--proxy", "-b", "--cookie",
    "-c", "--cookie-jar", "--url"
];
glob _WGET_VALUE: list[str] = ["-O", "--output-document", "-P", "--directory-prefix", "-o", "--output-file", "-t", "--tries", "-T", "--timeout", "--header", "-U", "--user-agent"];

glob _SH_SEPS: list[str] = ["|", "||", "&&", ";", "&", ";;", "|&"];
glob _SH_REDIR: list[str] = [">", ">>", ">|", "&>", "&>>", "<", "<>", ">&", "<&"];
glob _DEV_NULLS: list[str] = ["/dev/null", "/dev/stdout", "/dev/stderr", "/dev/stdin", "-"];

def _unk(why: str) -> dict[str, any] {
    return {"effects": None, "why": "shell: " + why};
}

# The command line the lowering actually runs: _cmd_prefix (compiler.jac) keeps
# the FIRST line, drops a `#` comment, splits on spaces and stops after a `.py`
# script or `-m <module>`. Mirrored here (compiler.jac imports this package, so
# it cannot be imported back); keep the two in step.
def _cmd_line(cmd: str) -> str {
    s = str(cmd or "");
    if not s.strip() { return ""; }
    first = s.splitlines()[0].split("#")[0].strip();
    toks: list[str] = [tk for tk in first.split(" ") if tk];
    pfx: list[str] = [];
    i = 0;
    while i < len(toks) {
        tk = str(toks[i]);
        pfx.append(tk);
        if tk.endswith(".py") { return " ".join(pfx); }
        if (tk == "-m") and ((i + 1) < len(toks)) { pfx.append(str(toks[i + 1])); return " ".join(pfx); }
        i += 1;
    }
    return " ".join(toks);
}

# A tool's `command:` as _run_cmd runs it: each `{param}` placeholder is replaced
# by that argument (one shell-quoted word); a parameter with no placeholder is
# appended at the end of the line.
def command_effects(cmd: str, params: list[str]) -> dict[str, any] {
    line = _cmd_line(cmd);
    if not line { return _unk("empty command"); }
    placed: list[str] = [];
    for p in params {
        ph = "{" + str(p) + "}";
        if ph in line {
            line = line.replace(ph, _SH_PARAM + str(p) + "__");
            placed.append(str(p));
        }
    }
    for p in params {
        if str(p) not in placed { line = line + " " + _SH_PARAM + str(p) + "__"; }
    }
    return script_effects(line, True);
}

# One word's target: a parameter, a literal path, or `*` for anything built at
# run time.
def _word_target(w: str, cwd_known: bool) -> str {
    m = re.fullmatch(_SH_PARAM + r"(\w+?)__", w);
    if m { return str(m.group(1)) if cwd_known else "*"; }
    if _SH_PARAM in w { return "*"; }
    if (not w) or re.search(r"[$*?\[~]", w) or (("{" in w) and ("," in w or ".." in w)) { return "*"; }
    if (not cwd_known) and (not w.startswith("/")) { return "*"; }
    return w;
}

def _is_param_word(w: str) -> bool {
    return bool(re.fullmatch(_SH_PARAM + r"\w+?__", w));
}

# An `fd` number glued to a redirection (`2>/dev/null`, `2>&1`) is not an
# operand. shlex splits `2>` into "2", ">", so it is recognised by looking for the
# glued form in the text; a spaced `2 >` keeps "2" as a word (bash's own rule).
def _is_fd(tok: str, script: str) -> bool {
    return bool(re.fullmatch(r"\d", tok)) and bool(re.search(r"(^|[\s;|&])" + tok + r"[<>]", script));
}

def script_effects(script: str, cwd_known: bool = True) -> dict[str, any] {
    s = str(script or "");
    for bad in [["$(", "command substitution"], ["`", "command substitution"], ["<(", "process substitution"],
                [">(", "process substitution"], ["<<", "here-document"]] {
        if bad[0] in s { return _unk(bad[1]); }
    }
    s = s.replace("\\\n", " ").replace("\n", " ; ");
    toks: list[str] = [];
    try {
        lx = shlex.shlex(s, posix=True, punctuation_chars=True);
        lx.whitespace_split = True;
        toks = [str(t) for t in lx];
    } except ValueError as e {
        return _unk("unparsable (" + str(e) + ")");
    }
    effects: list[str] = [];
    cmd_words: list[str] = [];
    cwd = [cwd_known];
    i = 0;
    while i <= len(toks) {
        tk = toks[i] if i < len(toks) else ";";
        if (i < len(toks)) and _is_fd(tk, s) and ((i + 1) < len(toks)) and (toks[i + 1] in _SH_REDIR) {
            i += 1;
            continue;
        }
        if tk in _SH_SEPS or (i == len(toks)) {
            if cmd_words {
                r = _simple_effects(cmd_words, cwd);
                if r.get("effects") is None { return r; }
                for e in r["effects"] { if e not in effects { effects.append(e); } }
            }
            cmd_words = [];
            i += 1;
            continue;
        }
        if tk in _SH_REDIR {
            if (i + 1) >= len(toks) { return _unk("redirection without a target"); }
            tgt = toks[i + 1];
            i += 2;
            if tk in [">&", "<&"] and (re.fullmatch(r"\d+|-", tgt)) { continue; }
            if tgt in _DEV_NULLS { continue; }
            t = _word_target(tgt, cwd[0]);
            if tk in ["<"] { e1 = "fs:read(" + t + ")"; if e1 not in effects { effects.append(e1); } }
            elif tk == "<>" {
                for e2 in ["fs:read(" + t + ")", "fs:write(" + t + ")"] { if e2 not in effects { effects.append(e2); } }
            } else { e3 = "fs:write(" + t + ")"; if e3 not in effects { effects.append(e3); } }
            continue;
        }
        if re.fullmatch(r"[();<>|&{}!]+", tk) { return _unk("shell syntax '" + tk + "'"); }
        cmd_words.append(tk);
        i += 1;
    }
    return {"effects": effects, "why": ""};
}

# subprocess.run([...]) with no shell: the words are the argv, exactly.
def argv_effects(words: list[str], cwd_known: bool = True) -> dict[str, any] {
    cwd = [cwd_known];
    return _simple_effects([str(w) for w in words], cwd);
}

def _opts_and_operands(name: str, args: list[str], value_opts: list[str]) -> list[any] {
    # [[option, value-or-""], …], [operand, …]. `--` ends options; `--opt=v` is one word.
    opts: list[any] = [];
    ops: list[str] = [];
    k = 0;
    ended = False;
    while k < len(args) {
        a = args[k];
        if ended or (not a.startswith("-")) or (a == "-") or _is_param_word(a) {
            ops.append(a);
            k += 1;
            continue;
        }
        if a == "--" { ended = True; k += 1; continue; }
        if a.startswith("--") and ("=" in a) {
            opts.append([a.split("=", 1)[0], a.split("=", 1)[1]]);
            k += 1;
            continue;
        }
        if (a in value_opts) and ((k + 1) < len(args)) {
            opts.append([a, args[k + 1]]);
            k += 2;
            continue;
        }
        # a short option glued to its value (`-n5`, `-o out.txt` as `-oout.txt`)
        if (len(a) > 2) and (not a.startswith("--")) and (a[:2] in value_opts) {
            opts.append([a[:2], a[2:]]);
            k += 1;
            continue;
        }
        opts.append([a, ""]);
        k += 1;
    }
    return [opts, ops];
}

def _has_opt(opts: list[any], names: list[str]) -> bool {
    for o in opts { if str(o[0]) in names { return True; } }
    return False;
}

def _opt_vals(opts: list[any], names: list[str]) -> list[str] {
    return [str(o[1]) for o in opts if (str(o[0]) in names) and str(o[1])];
}

# a sed script we can bound: only s///, d, p, q, = commands (no w/W/e/r/R)
def _sed_script_ok(sc: str) -> bool {
    for part in str(sc).split(";") {
        p = part.strip();
        if not p { continue; }
        if not re.fullmatch(r"(\d+(,\d+)?|\$|/[^/]*/)?\s*(s(.)(?:(?!\4).)*\4(?:(?!\4).)*\4[gIip0-9]*|[dpq=])", p) { return False; }
    }
    return True;
}

def _simple_effects(words: list[str], cwd: list[bool]) -> dict[str, any] {
    w = [x for x in words if x != ""];
    # leading `NAME=value` assignments only set variables for this command
    while w and re.fullmatch(r"[A-Za-z_]\w*=.*", w[0]) { w = w[1:]; }
    if not w { return {"effects": [], "why": ""}; }
    name0 = w[0];
    if _SH_PARAM in name0 or ("$" in name0) { return _unk("the command name is computed"); }
    name = name0.split("/")[-1];
    args = w[1:];
    eff: list[str] = [];
    def R(x: str) { t = "fs:read(" + _word_target(x, cwd[0]) + ")"; if t not in eff { eff.append(t); } }
    def W(x: str) { t = "fs:write(" + _word_target(x, cwd[0]) + ")"; if t not in eff { eff.append(t); } }
    vo = list(_SH_OPT_VALUE.get(name, []));
    if name == "cd" {
        cwd[0] = False;                 # later relative paths resolve somewhere else
        return {"effects": [], "why": ""};
    }
    if name in _SH_PURE { return {"effects": [], "why": ""}; }
    if name in _SH_READ_ALL {
        oo = _opts_and_operands(name, args, vo);
        if name == "sort" {
            for v in _opt_vals(oo[0], ["-o", "--output"]) { W(v); }
        }
        for x in oo[1] { R(x); }
        # with no operand these list the working directory (the others read stdin)
        if (not oo[1]) and (name in ["ls", "du"]) { R("."); }
        return {"effects": eff, "why": ""};
    }
    if name in _SH_WRITE_ALL {
        oo = _opts_and_operands(name, args, vo);
        if (name == "mv") and _has_opt(oo[0], ["-t", "--target-directory"]) { return _unk("mv -t"); }
        for x in oo[1] { W(x); }
        return {"effects": eff, "why": ""};
    }
    if name in ["chmod", "chown", "chgrp"] {
        oo = _opts_and_operands(name, args, vo);
        if len(oo[1]) < 2 { return _unk(name + " without a file"); }
        for x in oo[1][1:] { W(x); }
        return {"effects": eff, "why": ""};
    }
    if name in ["cp", "ln"] {
        oo = _opts_and_operands(name, args, vo);
        if _has_opt(oo[0], ["-t", "--target-directory"]) { return _unk(name + " -t"); }
        if len(oo[1]) < 2 { return _unk(name + " with fewer than two operands"); }
        for x in oo[1][:-1] { R(x); }
        W(oo[1][-1]);
        return {"effects": eff, "why": ""};
    }
    if name == "uniq" {
        oo = _opts_and_operands(name, args, vo);
        if len(oo[1]) >= 1 { R(oo[1][0]); }
        if len(oo[1]) >= 2 { W(oo[1][1]); }
        return {"effects": eff, "why": ""};
    }
    if name in ["grep", "egrep", "fgrep", "rg"] {
        oo = _opts_and_operands(name, args, vo);
        for v in _opt_vals(oo[0], ["-f"]) { R(v); }
        files = oo[1] if _has_opt(oo[0], ["-e", "-f"]) else oo[1][1:];
        for x in files { R(x); }
        if (not files) and (_has_opt(oo[0], ["-r", "-R", "--recursive"]) or name == "rg") { R("."); }
        return {"effects": eff, "why": ""};
    }
    if name == "jq" {
        oo = _opts_and_operands(name, args, vo);
        if _has_opt(oo[0], ["-f", "--from-file"]) {
            for v in _opt_vals(oo[0], ["-f", "--from-file"]) { R(v); }
            for x in oo[1] { R(x); }
        } else {
            for x in oo[1][1:] { R(x); }
        }
        return {"effects": eff, "why": ""};
    }
    if name in ["awk", "gawk", "mawk"] {
        oo = _opts_and_operands(name, args, ["-F", "-v"]);
        if _has_opt(oo[0], ["-f"]) { return _unk("awk -f runs a program file"); }
        if not oo[1] { return _unk("awk without a program"); }
        prog = oo[1][0];
        if re.search(r"system|getline|>|\||close|fflush", prog) { return _unk("awk program writes or runs commands"); }
        for x in oo[1][1:] { if not re.fullmatch(r"[A-Za-z_]\w*=.*", x) { R(x); } }
        return {"effects": eff, "why": ""};
    }
    if name == "sed" {
        # -i (in place) may carry a suffix: `-i.bak`, or macOS `-i ''` (an empty word, dropped above)
        inplace = False;
        scripts: list[str] = [];
        files: list[str] = [];
        k = 0;
        while k < len(args) {
            a = args[k];
            if a in ["-n", "-E", "-r", "-u", "-s", "-z", "--posix"] { k += 1; continue; }
            if a.startswith("-i") or a.startswith("--in-place") { inplace = True; k += 1; continue; }
            if a in ["-e", "--expression"] and ((k + 1) < len(args)) { scripts.append(args[k + 1]); k += 2; continue; }
            if a.startswith("-f") or a.startswith("--file") { return _unk("sed -f runs a script file"); }
            if a.startswith("-") and (not _is_param_word(a)) and (a != "-") { return _unk("sed option " + a); }
            if (not scripts) and (not files) { scripts.append(a); }
            else { files.append(a); }
            k += 1;
        }
        for sc in scripts { if not _sed_script_ok(sc) { return _unk("sed script beyond s///, d, p, q"); } }
        for x in files { if inplace { W(x); } else { R(x); } }
        return {"effects": eff, "why": ""};
    }
    if name == "find" {
        for a in args {
            if a in ["-exec", "-execdir", "-ok", "-okdir", "-delete", "-fprint", "-fprintf", "-fprint0", "-fls"] { return _unk("find " + a); }
        }
        roots: list[str] = [];
        for a in args {
            if a.startswith("-") or a in ["(", ")", "!"] { break; }
            roots.append(a);
        }
        for x in (roots if roots else ["."]) { R(x); }
        return {"effects": eff, "why": ""};
    }
    if name == "curl" {
        oo = _opts_and_operands(name, args, _CURL_VALUE);
        if _has_opt(oo[0], ["-K", "--config"]) { return _unk("curl -K reads options from a file"); }
        urls = oo[1] + _opt_vals(oo[0], ["--url"]);
        meth = " ".join(_opt_vals(oo[0], ["-X", "--request"])).upper();
        sends = _has_opt(oo[0], ["-d", "--data", "--data-binary", "--data-raw", "--data-urlencode", "-F", "--form", "-T", "--upload-file"])
            or bool(re.search(r"POST|PUT|PATCH|DELETE", meth));
        for v in _opt_vals(oo[0], ["-d", "--data", "--data-binary", "-F", "--form"]) {
            mm = re.search(r"@([^;,]+)", v);
            if mm { R(str(mm.group(1))); }
        }
        for v in _opt_vals(oo[0], ["-T", "--upload-file", "-b", "--cookie"]) { R(v); }
        for v in _opt_vals(oo[0], ["-o", "--output", "-c", "--cookie-jar"]) { if v not in _DEV_NULLS { W(v); } }
        if _has_opt(oo[0], ["-O", "--remote-name"]) { W("*"); }
        if not urls { return _unk("curl without a URL"); }
        for u in urls {
            t = "net:" + ("write" if sends else "read") + "(" + _word_target(u, True) + ")";
            if t not in eff { eff.append(t); }
        }
        return {"effects": eff, "why": ""};
    }
    if name == "wget" {
        oo = _opts_and_operands(name, args, _WGET_VALUE);
        if not oo[1] { return _unk("wget without a URL"); }
        outs = _opt_vals(oo[0], ["-O", "--output-document"]);
        for v in outs { if v not in _DEV_NULLS { W(v); } }
        for v in _opt_vals(oo[0], ["-P", "--directory-prefix", "-o", "--output-file"]) { W(v); }
        if not outs { W("*"); }                 # saved under a name taken from the URL
        for u in oo[1] {
            t = "net:read(" + _word_target(u, True) + ")";
            if t not in eff { eff.append(t); }
        }
        return {"effects": eff, "why": ""};
    }
    if name == "pandoc" {
        oo = _opts_and_operands(name, args, vo);
        for v in _opt_vals(oo[0], ["-o", "--output"]) { if v not in _DEV_NULLS { W(v); } }
        for v in _opt_vals(oo[0], ["--template"]) { R(v); }
        for x in oo[1] { R(x); }
        return {"effects": eff, "why": ""};
    }
    if name == "pdftotext" {
        oo = _opts_and_operands(name, args, vo);
        if not oo[1] { return _unk("pdftotext without a file"); }
        R(oo[1][0]);
        if len(oo[1]) >= 2 { if oo[1][1] not in _DEV_NULLS { W(oo[1][1]); } }
        else { W("*"); }                        # writes <input>.txt beside the input
        return {"effects": eff, "why": ""};
    }
    if name == "zip" {
        oo = _opts_and_operands(name, args, vo);
        if not oo[1] { return _unk("zip without an archive"); }
        W(oo[1][0]);
        for x in oo[1][1:] { R(x); }
        return {"effects": eff, "why": ""};
    }
    if name == "unzip" {
        oo = _opts_and_operands(name, args, vo);
        if not oo[1] { return _unk("unzip without an archive"); }
        R(oo[1][0]);
        if _has_opt(oo[0], ["-l", "-t", "-p"]) { return {"effects": eff, "why": ""}; }
        dests = _opt_vals(oo[0], ["-d"]);
        for v in dests { W(v); }
        if not dests { W("*"); }
        return {"effects": eff, "why": ""};
    }
    return _unk("unmodelled command '" + name + "'");
}
