"""Run from the repo root in an isolated graphical account with Poros stopped."""
import concurrent.futures
import json
import subprocess
import tempfile
from pathlib import Path


def run(*args, data=None, code=0):
    result = subprocess.run(["build/poros", *args], input=data, capture_output=True, timeout=15)
    assert result.returncode == code, (args, result.returncode, result.stderr)
    if code:
        assert not result.stdout and result.stderr
        return result.stderr
    assert not result.stderr, result.stderr
    if args[0] in ("status", "list"):
        return json.loads(result.stdout)
    assert not result.stdout


assert run("status", "--json") == {"state": "stopped", "count": 0}
run("hide")
run("clear")
run("add", "--stdin0", data=b"bad", code=2)
run("add", "--stdin0", data=b"\xff\0", code=2)
run("add", "--stdin0", data=b"a" * 131073, code=7)
assert run("list") == []
assert run("status", "--json")["state"] == "stopped"
with tempfile.TemporaryDirectory(dir="/private/tmp") as tmp:
    paths = [Path(tmp, name) for name in ("one file", "-two\n文", "three")]
    for path in paths:
        path.write_bytes(b"fixture")
    with concurrent.futures.ThreadPoolExecutor(2) as pool:
        list(pool.map(lambda p: run("add", "--", p), paths[:2]))
    assert set(run("list")) == set(map(str, paths[:2]))
    run("add", "--stdin0", data=b"".join(bytes(p) + b"\0" for p in paths))
    before = run("list", "--json")
    assert [entry["path"] for entry in before] == list(map(str, paths))
    assert run("status", "--json") == {"state": "running", "count": 3}
    run("show")
    run("hide")
    denied = Path(tmp, "denied\n\x1b")
    denied.touch(mode=0)
    error = run("add", tmp, denied, code=4)
    assert b"denied" in error and b"\x1b" not in error and error.count(b"\n") == 1
    assert run("list", "--json") == before
    run("remove", before[0]["id"])
    run("remove", before[0]["id"], code=3)
    run("add", tmp)
    assert run("list")[0] == tmp
    run("clear")
    assert run("list") == []
    assert all(path.read_bytes() == b"fixture" for path in paths)
print("CLI smoke passed. Quit the empty Poros app from its menu.")
