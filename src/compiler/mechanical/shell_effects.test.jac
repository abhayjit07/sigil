"""shell_effects — reading a shell command's file and network effects. Pure code."""

def _effs(cmd: str, params: list[str] = []) -> any {
    return command_effects(cmd, list(params)).get("effects");
}

test "a read-only command reads its file operands, including an appended param" {
    assert _effs("wc -l data.csv") == ["fs:read(data.csv)"];
    # no placeholder: _run_cmd appends the argument at the end of the line
    assert _effs("wc -l", ["path"]) == ["fs:read(path)"];
    assert _effs("head -n 5 {path}", ["path"]) == ["fs:read(path)"];
    assert _effs("echo hello") == [];
}

test "redirections, pipes and && are followed; /dev/null and fd dups are not files" {
    e = _effs("grep -i error {log} | sort -u > {out} 2>/dev/null", ["log", "out"]);
    assert sorted(e) == ["fs:read(log)", "fs:write(out)"], e;
    e2 = _effs("mkdir -p build && cp a.txt build/a.txt 2>&1");
    assert sorted(e2) == ["fs:read(a.txt)", "fs:write(build)", "fs:write(build/a.txt)"], e2;
    assert sorted(_effs("cat a >> log.txt")) == ["fs:read(a)", "fs:write(log.txt)"];
    assert sorted(_effs("sort -o sorted.txt in.txt")) == ["fs:read(in.txt)", "fs:write(sorted.txt)"];
}

test "the pattern of grep, the filter of jq and an awk program are not files" {
    assert _effs("grep -n TODO notes.md") == ["fs:read(notes.md)"];
    assert _effs("grep -e TODO -e FIXME notes.md") == ["fs:read(notes.md)"];
    assert _effs("jq .items data.json") == ["fs:read(data.json)"];
    assert _effs("awk '{print $1}' data.txt") == ["fs:read(data.txt)"];
}

test "curl and wget are network effects; -o is a file write; data makes it a write" {
    assert sorted(_effs("curl -s https://x.org/a.json -o a.json")) == ["fs:write(a.json)", "net:read(https://x.org/a.json)"];
    assert sorted(_effs("curl -X POST -d @body.json https://api.x/y")) == ["fs:read(body.json)", "net:write(https://api.x/y)"];
    assert sorted(_effs("wget -O page.html https://x.org")) == ["fs:write(page.html)", "net:read(https://x.org)"];
}

test "sed reads, sed -i writes, and a sed script that writes files is unknown" {
    assert _effs("sed 's/a/b/g' in.txt") == ["fs:read(in.txt)"];
    assert _effs("sed -i 's/a/b/' {path}", ["path"]) == ["fs:write(path)"];
    assert _effs("sed 's/a/b/w out.txt' in.txt") is None;
    assert _effs("sed -f prog.sed in.txt") is None;
}

test "anything the reader cannot follow is unknown, never pure" {
    for cmd in ["python3 build.py {x}", "bash run.sh", "node app.js", "echo $(cat a)", "ls `pwd`",
                "find . -name '*.tmp' -delete", "xargs rm", "sudo rm x", "git commit -am x",
                "diff <(sort a) <(sort b)", "cat <<EOF", "(cd x && rm y)", "awk '{print > \"o\"}' f",
                "cp -t dir a b", "frobnicate --all"] {
        r = command_effects(cmd, ["x"]);
        assert r["effects"] is None, cmd + " -> " + str(r);
        assert str(r["why"]).startswith("shell: "), r;
    }
}

test "run-time targets are *: variables, globs, ~, text around a placeholder, paths after cd" {
    assert _effs("cat $HOME/a") == ["fs:read(*)"];
    assert _effs("rm -f *.tmp") == ["fs:write(*)"];
    assert _effs("cat {dir}/out.txt", ["dir"]) == ["fs:read(*)"];
    e = _effs("cd {dir} && rm old.txt && rm /tmp/abs.txt", ["dir"]);
    assert sorted(e) == ["fs:write(*)", "fs:write(/tmp/abs.txt)"], e;
}

test "the command line is the one the lowering runs (_cmd_prefix)" {
    # only the first line, without its comment
    assert _effs("cat a.txt  # then\nrm -rf /") == ["fs:read(a.txt)"];
    # a `.py` script ends the line: everything after it is dropped, the script is code
    assert _effs("python3 tool.py --out x.txt") is None;
}

test "argv form (subprocess without a shell) has no redirections" {
    assert argv_effects(["cat", "a.txt"])["effects"] == ["fs:read(a.txt)"];
    # `>` in an argv is a literal argument to cat, i.e. a file named ">"
    assert argv_effects(["cat", ">", "b.txt"])["effects"] == ["fs:read(>)", "fs:read(b.txt)"];
    assert argv_effects(["cat", "a.txt"], False)["effects"] == ["fs:read(*)"];
}
