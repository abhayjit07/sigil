"""Static effect inference (effects.jac): one test per rule, and the cases
that must stay UNKNOWN (None -> top in concurrency.jac)."""

def _inf(body: str, sig: str = "(path: str) -> str") -> any {
    return infer_tool_effects({"sig": sig, "body": body});
}

# Until 2026-12-07 every `command:` was proc:exec. It is now read
# (shell_effects.jac); a command the reader cannot follow is unknown (None).
test "a shell command is read for its files; a shell body still runs a process" {
    assert sorted(infer_tool_effects({"command": "pandoc in.md -o out.pdf"})) == ["fs:read(in.md)", "fs:write(out.pdf)"];
    assert infer_tool_effects({"command": "python3 make_report.py"}) is None;
    assert str(infer_effects_explained({"command": "python3 make_report.py"})["why"]).startswith("shell: "), "why";
    # parameters: a placeholder, else appended at the end (as _run_cmd does)
    assert sorted(infer_tool_effects({"sig": "(src: str, dst: str) -> str", "command": "cp {src} {dst}"})) == ["fs:read(src)", "fs:write(dst)"];
    assert infer_tool_effects({"sig": "(path: str) -> str", "command": "wc -l"}) == ["fs:read(path)"];
    assert _inf("pandoc $1 -o $2 | tee log") == ["proc:exec"];
}

test "pure python stays pure" {
    assert _inf("import json, re\nreturn json.dumps(re.findall('a', path))") == [];
    assert _inf("x = path.strip().lower()\nreturn x.split(',')[0]") == [];
}

test "open() by mode is fs:read or fs:write of its target" {
    assert _inf("return open(path).read()") == ["fs:read(path)"];
    assert _inf("with open(path, 'w') as f:\n    f.write('x')\nreturn 'ok'") == ["fs:write(path)"];
    assert _inf("f = open(path, 'a')\nf.write('x')\nreturn ''") == ["fs:write(path)"];
    # a non-constant mode might write
    assert _inf("m = 'r' if path else 'w'\nm = m\nreturn open(path, m).read()") == ["fs:write(path)"];
}

test "a literal and a once-assigned local propagate as the target" {
    assert _inf("_p = '/tmp/ledger.json'\nreturn open(_p, 'w').write('1')") == ["fs:write(/tmp/ledger.json)"];
    assert _inf("q = path\nreturn open(q, 'w').write('1')") == ["fs:write(path)"];
    # reassigned, or computed: target unknown
    assert _inf("q = path\nq = q + '.bak'\nreturn open(q, 'w').write('1')") == ["fs:write(*)"];
    assert _inf("import os\nreturn open(os.path.join('a', path), 'w').write('1')") == ["fs:write(*)"];
}

test "read-modify-write of one file is a read and a write of it (review probe p8)" {
    body = "import json, os, time\n_p = '/tmp/ledger.json'\n_d = json.load(open(_p)) if os.path.exists(_p) else {}\ntime.sleep(2)\n_d['A'] = 'A'\njson.dump(_d, open(_p, 'w'))\nreturn 'A-done'";
    effs = _inf(body, "(task: str) -> str");
    assert "fs:write(/tmp/ledger.json)" in effs, effs;
    assert "fs:read(/tmp/ledger.json)" in effs, effs;
}

test "pathlib, os and shutil calls are modelled" {
    assert _inf("from pathlib import Path\nPath(path).write_text('x')\nreturn ''") == ["fs:write(path)"];
    assert _inf("from pathlib import Path\np = Path(path)\nreturn p.read_text()") == ["fs:read(path)"];
    assert _inf("import os\nos.remove(path)\nreturn ''") == ["fs:write(path)"];
    assert _inf("import shutil\nshutil.copy(path, '/tmp/b')\nreturn ''", "(path: str) -> str") == ["fs:read(path)", "fs:write(/tmp/b)"];
    assert _inf("import os\nreturn str(os.listdir(path))") == ["fs:read(path)"];
}

test "subprocess and os.system: a static command is read, anything else runs a process" {
    # a static command: its own effects (shell_effects.jac), since 2026-12-07
    assert _inf("import subprocess\nreturn subprocess.run(['ls'], capture_output=True).stdout") == ["fs:read(.)"];
    assert _inf("import os\nos.system('ls')\nreturn ''") == ["fs:read(.)"];
    assert _inf("import subprocess\nsubprocess.run(['cp', path, 'backup.txt'])\nreturn ''") == ["fs:read(path)", "fs:write(backup.txt)"];
    assert _inf("import subprocess\nsubprocess.run('sort ' + path + ' > out.txt', shell=True)\nreturn ''") == ["proc:exec"];
    assert _inf("import subprocess\nsubprocess.run('grep x a.txt > b.txt', shell=True)\nreturn ''") == ["fs:write(b.txt)", "fs:read(a.txt)"];
    # a cwd= makes every relative path unknown
    assert _inf("import subprocess\nsubprocess.run(['rm', 'x.txt'], cwd='/tmp/w')\nreturn ''") == ["fs:write(*)"];
    # a command the reader cannot follow, or a computed argv: a process
    assert _inf("import subprocess\nsubprocess.run(['python3', 'job.py'])\nreturn ''") == ["proc:exec"];
    assert _inf("import subprocess\nargs = ['ls']\nsubprocess.run(args)\nreturn ''") == ["proc:exec"];
}

test "requests reads and writes the network" {
    assert _inf("import requests\nreturn requests.get(path).text", "(path: str) -> str") == ["net:read(path)"];
    assert _inf("import requests\nreturn requests.post('https://x.io/hook', json={}).text") == ["net:write(https://x.io/hook)"];
}

test "os.environ and os.getenv are env effects" {
    assert _inf("import os\nreturn os.getenv('HOME', '')") == ["env:read(HOME)"];
    assert _inf("import os\nreturn os.environ['HOME']") == ["env:read(HOME)"];
    assert _inf("import os\nos.environ['MODE'] = path\nreturn ''") == ["env:write(MODE)"];
}

test "an in-place mutation of a parameter is a carry write" {
    assert _inf("items.append(1)\nreturn ''", "(items: list) -> str") == ["carry:write(items)"];
    assert _inf("cfg['k'] = 1\nreturn ''", "(cfg: dict) -> str") == ["carry:write(cfg)"];
    # a local copy is not the parameter
    assert _inf("xs = list(items)\nxs.append(1)\nreturn ''", "(items: list) -> str") == [];
}

test "what cannot be modelled is unknown, never pure" {
    assert _inf("exec(path)\nreturn ''") is None;
    assert _inf("import openpyxl\nwb = openpyxl.load_workbook(path)\nreturn ''") is None;
    assert _inf("return helper(path)") is None;                       # a name we cannot see
    assert _inf("wb.save(path)\nreturn ''", "(wb: any, path: str) -> str") is None;   # unknown method on a param
    assert _inf("global X\nX = 1\nreturn ''") is None;
    assert _inf("import os\nos.chmod(path, 0o644)\nos.weird_call()\nreturn ''") is None;
    assert infer_tool_effects({"sig": "() -> str"}) is None;          # no code to read
    assert infer_effects_explained({"body": "import openpyxl"})["why"] == "unmodelled import 'openpyxl'";
}

test "local defs and lambdas are walked, not treated as unknown calls" {
    assert _inf("def norm(s):\n    return s.strip()\nreturn norm(path)") == [];
    assert _inf("def save(s):\n    open(s, 'w').write('x')\nsave(path)\nreturn ''") == ["fs:write(*)"];
}

# ---- code review (2026-11-29): holes in "sound by refusal" -------------------

test "a derived or reassigned Path still writes a file" {
    assert _inf("from pathlib import Path\nout = Path(path).with_suffix('.json')\nout.write_text('x')\nreturn ''") == ["fs:write(*)"];
    assert _inf("from pathlib import Path\nq = Path(path)\nq = q / 'sub'\nq.write_text('x')\nreturn ''") == ["fs:write(*)"];
    assert _inf("from pathlib import Path\n(Path(path).parent / 'x').write_text('y')\nreturn ''") == ["fs:write(*)"];
    # a Path-only method on a receiver we cannot type is still an effect …
    assert _inf("ps = [path]\nfor p in ps:\n    p.unlink()\nreturn ''") == ["fs:write(*)"];
    # … but str.replace (two args) and datetime.replace (keywords) are not
    assert _inf("s = path + ''\nreturn s.replace('a', 'b')") == [];
}

test "a call through a function-valued local or getattr on a module is unknown" {
    assert _inf("import os\nrm = getattr(os, 'remove')\nrm(path)\nreturn ''") is None;
    assert _inf("w = open\nw(path, 'w').write('x')\nreturn ''") is None;
    assert _inf("import shutil\nfn = getattr(shutil, 'rmtree')\nfn(path)\nreturn ''") is None;
    # a lambda bound to a name is a local def: walked, not unknown
    assert _inf("f = lambda s: s.strip()\nreturn f(path)") == [];
    # reading an attribute of a value with getattr is fine; CALLING the result is
    # a computed callee, which is unknown
    assert _inf("d = {'a': 1}\nreturn str(getattr(d, 'x', None))") == [];
    assert _inf("d = {'a': 1}\nreturn str(getattr(d, 'get')('a'))") is None;
}
