"""Run from the repo root in an isolated graphical account with Poros stopped."""
import concurrent.futures
import json
import os
import signal
import subprocess
import tempfile
import time
from pathlib import Path


CLI = Path.cwd() / "build/poros"


def run(*args, data=None, code=0, cli=CLI, cwd=None):
    result = subprocess.run([cli, *args], input=data, capture_output=True, timeout=15, cwd=cwd)
    assert result.returncode == code, (args, result.returncode, result.stderr)
    if code:
        assert not result.stdout and result.stderr
        return result.stderr
    assert not result.stderr, result.stderr
    if args == ("list", "--numbered"):
        return result.stdout.decode().splitlines()
    if args[0] in ("status", "list", "put"):
        return json.loads(result.stdout)
    assert not result.stdout


def gui_pid(executable):
    processes = subprocess.check_output(["ps", "-ax", "-o", "pid=", "-o", "comm="], text=True)
    [pid] = [int(line.split(maxsplit=1)[0]) for line in processes.splitlines()
             if line.split(maxsplit=1)[1:] == [str(executable.resolve())]]
    return pid


def wait_for_exit(pid):
    for _ in range(100):
        if subprocess.run(["ps", "-p", str(pid)], capture_output=True).returncode:
            return
        time.sleep(0.05)
    raise AssertionError(f"Poros process {pid} did not exit")


assert run("status", "--json") == {"state": "stopped", "count": 0}
run("hide")
run("clear")
run("quit")
run("quit", "--json", code=2)
run("put", "--all", code=3)
run("add", "--stdin0", data=b"bad", code=2)
run("add", "--stdin0", data=b"\xff\0", code=2)
run("add", "--stdin0", data=b"a" * 131073, code=7)
for bad in [(), ("--name",), ("--name", ""), ("--name", "a/b"), ("--name", "a", "b")]:
    run("add", "--stdin", *bad, data=b"output", code=2)
for output in [b"", bytes(128 * 1024 * 1024 + 1)]:
    assert b"Standard input" in run("add", "--stdin", "--name", "output", data=output, code=7)
assert run("list") == []
assert run("status", "--json")["state"] == "stopped"
with tempfile.TemporaryDirectory(dir="/private/tmp") as tmp:
    names = ("one file", "-two\n文", "three")
    paths = [Path(tmp, name) for name in names]
    for path in paths:
        path.write_bytes(b"fixture")
    with concurrent.futures.ThreadPoolExecutor(2) as pool:
        list(pool.map(lambda p: run("add", "--", p), paths[:2]))
    assert set(run("list")) == set(names[:2])
    run("add", "--stdin0", data=b"".join(bytes(p) + b"\0" for p in paths))
    before = run("list", "--json")
    assert len(before) == 5
    assert [entry["name"] for entry in before[:3]] == list(names)
    for entry in before:
        assert set(entry.keys()) == {"id", "name", "size", "method"}
        assert entry["size"] == len(b"fixture")
        assert entry["method"] == "clone"
    assert run("status", "--json") == {"state": "running", "count": 5}
    assert [json.loads(row.split("  ", 1)[1]) for row in run("list", "--numbered")] == run("list")
    destination = Path(tmp, "output")
    destination.mkdir()
    paths[0].write_bytes(b"changed after staging")
    assert run("put", before[0]["id"], cwd=destination) == [names[0]]
    assert (destination / names[0]).read_bytes() == b"fixture"
    run("put", "1,2", "--to", destination, code=7)
    assert set(destination.iterdir()) == {destination / names[0]}
    sentinel = destination / names[1]
    sentinel.symlink_to(destination / "missing")
    run("put", "2", "--to", destination, code=7)
    assert sentinel.is_symlink()
    sentinel.unlink()
    assert run("put", f"2...3,{before[1]['id']}", "--to", destination) == list(names[1:])
    assert (destination / names[1]).read_bytes() == b"fixture"
    assert run("list", "--json") == before

    empty = Path(tmp, "empty")
    empty.mkdir()
    run("put", "1,40", "--to", empty, code=3)
    run("put", "1...41", "--to", empty, code=2)
    run("put", "1,,2", "--to", empty, code=2)
    assert b"Not a directory" in run("put", "1", "--to", paths[0], code=3)
    assert b"No such file or directory" in run("put", "1", "--to", empty / "missing", code=3)
    run("put", "--all", "--to", empty, code=7)
    run("put", "--all", "--to", empty, "--as-dir", "conflict", code=7)
    run("put", "40", "--as-dir", "missing", "--to", empty, code=3)
    for name in ["", ".", "..", "nested/name", "../\u0301name", "a" * 256]:
        assert b"single directory name" in run("put", "1", "--to", empty, "--as-dir", name, code=2)
    for flag in ["--to", "--as-dir"]:
        for value in [(), ("--to",), ("--as-dir",), ("--all",)]:
            assert f"{flag} requires".encode() in run("put", "1", flag, *value, code=2)
        assert f"{flag} can only be used once".encode() in run("put", "1", flag, "one", flag, "two", code=2)
    assert b"--to requires" in run("put", "1", "--to", "", code=2)
    assert not list(empty.iterdir())
    assert run("put", "1,3", "--as-dir", "My Export", cwd=destination) == [names[0], names[2]]
    grouped = destination / "My Export"
    assert {path.name: path.read_bytes() for path in grouped.iterdir()} == {
        names[0]: b"fixture", names[2]: b"fixture",
    }
    run("put", "2", "--as-dir", grouped.name, "--to", destination, code=7)
    assert {path.name for path in grouped.iterdir()} == {names[0], names[2]}
    sentinel = destination / "folder link"
    sentinel.symlink_to(destination / "missing")
    run("put", "1", "--to", destination, "--as-dir", sentinel.name, code=7)
    assert sentinel.is_symlink()
    sentinel.unlink()
    assert not list(destination.glob(".poros-put-*"))
    run("show")
    run("hide")
    denied = Path(tmp, "denied\n\x1b")
    denied.touch(mode=0)
    error = run("add", tmp, denied, code=7)
    assert b"\x1b" not in error and error.count(b"\n") == 1
    error2 = run("add", paths[0], denied, code=4)
    assert b"denied" in error2 and b"\x1b" not in error2 and error2.count(b"\n") == 1
    assert run("list", "--json") == before
    run("remove", before[0]["id"])
    run("remove", before[0]["id"], code=3)
    # Re-adding creates a fresh snapshot with a new ID.
    paths[0].write_bytes(b"updated-fixture")
    run("add", paths[0])
    after_readd = run("list", "--json")
    assert after_readd[0]["id"] != before[0]["id"]
    assert after_readd[0]["size"] == len(b"updated-fixture")
    # Directories are rejected (deferred).
    run("add", tmp, code=7)
    run("clear")
    assert run("list") == []
    output = bytes(range(256)) * 4096
    run("add", "--stdin", "--name", "-output.bin", data=output)
    [item] = run("list", "--json")
    assert (item["name"], item["size"], item["method"]) == ("-output.bin", len(output), "copy")
    assert run("put", "1", "--to", empty) == ["-output.bin"]
    assert (empty / "-output.bin").read_bytes() == output
    run("clear")
    forty = [Path(tmp, f"item-{i}") for i in range(40)]
    for path in forty:
        path.write_text(path.name)
    run("add", *forty)
    assert run("put", "--all", "--to", empty, "--as-dir", "all") == [path.name for path in forty]
    assert len(run("list")) == 40
    assert all((empty / "all" / path.name).read_text() == path.name for path in forty)
    extra_one = Path(tmp, "item-40")
    extra_one.write_text(extra_one.name)
    run("add", *forty, extra_one, code=7)
    assert len(run("list")) == 40
    run("clear")
    assert all(path.read_bytes() == b"fixture" for path in paths[1:])
    # Signal the paired GUI while it still owns a staged snapshot.
    run("add", "--", paths[0])
    [item] = run("list", "--json")
    user_temp = subprocess.check_output(["getconf", "DARWIN_USER_TEMP_DIR"], text=True).strip()
    snapshot = Path(user_temp, "poros", "spool", "objects", item["id"], item["name"])
    assert snapshot.read_bytes() == b"updated-fixture"
    pid = gui_pid(Path("build/Poros.app/Contents/MacOS/Poros"))
    os.kill(pid, signal.SIGTERM)
    wait_for_exit(pid)
    assert not snapshot.exists() and paths[0].read_bytes() == b"updated-fixture"
    assert run("status", "--json") == {"state": "stopped", "count": 0}
    # Give Launch Services time to unregister the previous instance before relaunch.
    time.sleep(0.3)
    run("add", "--", paths[0])
    [item] = run("list", "--json")
    snapshot = Path(user_temp, "poros", "spool", "objects", item["id"], item["name"])
    assert snapshot.is_file()
    other_app = Path(tmp, "Other Poros.app")
    subprocess.run(["ditto", "build/Poros.app", other_app], check=True, timeout=10)
    result = subprocess.run([other_app / "Contents/MacOS/poros-cli", "quit"], capture_output=True, timeout=15)
    assert result.returncode == 5 and b"unexpected running application" in result.stderr, result
    assert snapshot.is_file()

    run("quit")
    assert not snapshot.exists() and paths[0].read_bytes() == b"updated-fixture"
    assert run("status", "--json") == {"state": "stopped", "count": 0}
    run("quit")

    # Remove only the executable in the disposable installation.
    time.sleep(0.3)
    other_cli = other_app / "Contents/MacOS/poros-cli"
    run("add", "--", paths[0], cli=other_cli)
    [item] = run("list", "--json", cli=other_cli)
    snapshot = Path(user_temp, "poros", "spool", "objects", item["id"], item["name"])
    assert snapshot.is_file()
    other_executable = other_app / "Contents/MacOS/Poros"
    pid = gui_pid(other_executable)
    other_executable.unlink()
    wait_for_exit(pid)
    assert not snapshot.exists() and paths[0].read_bytes() == b"updated-fixture"
print("CLI smoke, SIGTERM shutdown, quit, and executable removal passed.")
