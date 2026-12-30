"""Exercise the bindings in a private Yazi PTY with a recorder or disposable GUI."""
import fcntl
import json
import os
from pathlib import Path
import pty
import select
import shutil
import struct
import subprocess
import sys
import tempfile
import termios
import time

example = Path(__file__).resolve().parents[1] / "examples/yazi"
mode = sys.argv[1:]
live = mode in (["--live"], ["--denied"], ["--limit"])
build = Path(os.environ.get("POROS_TEST_BIN", example.parents[1] / "build"))


def shelf():
    return json.loads(subprocess.check_output([build / "poros", "list"]))


if mode == ["--unavailable"]:
    build = example.parents[1] / "build"
if live and shelf():
    sys.exit("Live check requires an empty disposable shelf")

with tempfile.TemporaryDirectory(dir="/private/tmp") as tmp:
    root = Path(tmp).resolve()
    files = root / "files '雪'"
    files.mkdir()
    names = ["-dash", "a 'quote' \"double\"", "z\nline", "雪", "$(touch INJECTED);&*"]
    if mode == ["--limit"]:
        names.extend(map(str, range(36)))
    paths = sorted(str(files / name) for name in names)
    sorted_names = [Path(p).name for p in paths]
    for path in paths:
        Path(path).touch()
    if mode == ["--denied"]:
        Path(paths[-1]).chmod(0)
    config = root / "config"
    config.mkdir()
    keymap = config / "keymap.toml"
    original = b"# existing user configuration\n"
    keymap.write_bytes(original)
    env = dict(os.environ, YAZI_CONFIG_HOME=str(config), PATH=str(build) + ":" + os.environ["PATH"])
    install = [build / "poros", "integration", "install", "yazi"]
    doctor = [build / "poros", "integration", "doctor", "yazi"]
    snippet = subprocess.check_output(install, env=env)
    assert b'run = "plugin poros add"' in snippet and b'run = "plugin poros put"' in snippet
    assert keymap.read_bytes() == original
    plugin = config / "plugins/poros.yazi/main.lua"
    bundled = build / "Poros.app/Contents/Resources/poros.yazi/main.lua"
    assert plugin.read_bytes() == bundled.read_bytes()
    assert b"already installed" in subprocess.check_output(install, env=env)
    plugin.write_text("-- custom plugin")
    conflict = subprocess.run(install, env=env, capture_output=True)
    assert conflict.returncode == 7 and plugin.read_text() == "-- custom plugin"
    shutil.copyfile(bundled, plugin)

    keymap.write_text("""[mgr]
prepend_keymap = [
    { on = [';', 'p'], run = "plugin poros put" },
    { on = [";", "y"], run = ["plugin poros add"] },
    { on = ";", run = "noop", for = "linux" },
]
""")
    clean = subprocess.run(doctor, env=env, capture_output=True, text=True)
    assert clean.returncode == 0, clean.stdout + clean.stderr
    with keymap.open("a") as stream:
        stream.write('[[mgr.append_keymap]]\non = ";"\nrun = "noop"\n')
    conflict = subprocess.run(doctor, env=env, capture_output=True, text=True)
    assert conflict.returncode == 7 and "key conflict" in conflict.stdout, conflict.stdout

    keymap.write_text("""[mgr]
append_keymap = [
    { on = "y", run = "plugin poros add" },
    { on = "p", run = "plugin poros put" },
]
""")
    shadowed = subprocess.run(doctor, env=env, capture_output=True, text=True)
    assert shadowed.returncode == 7 and "defaults can shadow" in shadowed.stdout, shadowed.stdout
    home_env = dict(env, HOME=str(root))
    home_env.pop("YAZI_CONFIG_HOME", None)
    home_env.pop("XDG_CONFIG_HOME", None)
    subprocess.check_output(install, env=home_env)
    assert (root / ".config/yazi/plugins/poros.yazi/main.lua").read_bytes() == bundled.read_bytes()

    shutil.copy(example / "keymap-snippet.toml", keymap)
    clean = subprocess.run(doctor, env=env, capture_output=True, text=True)
    assert clean.returncode == 0, clean.stdout + clean.stderr
    bad_env = dict(env, PATH=str(root))
    missing = subprocess.run(doctor, env=bad_env, capture_output=True, text=True)
    assert missing.returncode == 7 and "poros is missing" in missing.stdout and "yazi is missing" in missing.stdout
    for name in ("poros", "yazi"):
        stub = root / name
        stub.write_text("#!/bin/sh\nprintf 'Yazi 26.1.1\\n'\n")
        stub.chmod(0o755)
    incompatible = subprocess.run(doctor, env=bad_env, capture_output=True, text=True)
    assert incompatible.returncode == 7 and "shadows" in incompatible.stdout and "26.1.1" in incompatible.stdout
    (root / "yazi").unlink()
    log = root / "calls"
    log.touch()
    cli = root / "poros"
    cli.write_text("""#!/usr/bin/env python3
import json, os, sys
with open(os.environ["CALLS"], "a") as log:
    print(json.dumps(sys.argv[1:]), file=log)
if sys.argv[1:] == ["list", "--json"]:
    with open(os.environ["CALLS"] + ".shelf") as shelf:
        print(shelf.read())
    sys.exit(0)
if os.path.exists(os.environ["CALLS"] + ".fail"):
    sys.exit("PutDenied" if sys.argv[1] == "put" else "PorosFailureProbe")
""")
    cli.chmod(0o755)
    pid, fd = pty.fork()
    if not pid:
        fcntl.ioctl(0, termios.TIOCSWINSZ, struct.pack("HHHH", 35, 120, 0, 0))
        os.chdir(root)
        os.environ.update(XDG_STATE_HOME=str(root), PWD=str(root), HOME=str(root),
                          YAZI_CONFIG_HOME=str(config), TERM="xterm-256color",
                          PATH=str(build if live or mode == ["--unavailable"] else root) + ":" + os.environ["PATH"], CALLS=str(log))
        os.execvp("yazi", ["yazi", str(files)])

    def send(keys, delay=1.2):
        if len(keys) > 1 and keys.startswith(b";"):
            send(b";", 0.2)
            keys = keys[1:]
        os.write(fd, keys)
        end = time.monotonic() + delay
        screen = b""
        while time.monotonic() < end and select.select([fd], [], [], max(0, end - time.monotonic()))[0]:
            data = os.read(fd, 65536)
            if not data:
                raise RuntimeError("Yazi exited")
            screen += data
        return screen

    def calls():
        return [json.loads(line) for line in log.read_text().splitlines()]

    try:
        send(b"", 2)
        if mode == ["--unavailable"]:
            screen = send(b";h", 4)
            assert b"unexpected" in screen, screen[-200:]
            print("Yazi service failure passed")
            sys.exit(0)
        if live:
            send(b";y", 3)
            before = shelf()
            deadline = time.monotonic() + 10
            while not before and time.monotonic() < deadline:
                send(b"", 0.25)
                before = shelf()
            assert len(before) == 1 and before[0] in sorted_names, before
            send(b"\x01")
            screen = send(b";y", 4)
            if mode != ["--live"]:
                reason = b"access" if mode == ["--denied"] else b"limit"
                assert reason in screen and shelf() == before, (shelf(), reason in screen)
                expected_shelf = before
            else:
                expected_shelf = sorted_names + before
            assert shelf() == expected_shelf, (shelf(), expected_shelf)
        else:
            send(b";y")
            assert len(calls()) == 1 and calls()[0] in [["add", "--", p] for p in paths], calls()
            send(b"\x01")
            log.with_suffix(".fail").touch()
            screen = send(b";y")
            assert b"Failure" in screen, calls()
            log.with_suffix(".fail").unlink()
            send(b";y")
            assert calls()[1:] == [["add", "--", *paths]] * 2, calls()
        send(b";s")
        send(b";h")
        send(b";c")
        send(b"n")
        if live:
            if shelf() != expected_shelf:
                sys.exit("Unexpected shelf contents. Clear cancelled.")
        else:
            assert calls()[3:] == [["show"], ["hide"]], calls()
        send(b";c")
        send(b"y")
        if live:
            assert shelf() == [], shelf()
            if mode == ["--live"]:
                source = root / "Poros live 'put' 雪"
                source.write_bytes(b"Yazi Put bytes\x00")
                subprocess.run([build / "poros", "add", "--", source], check=True)
                send(b";p", 4)
                copied = files / source.name
                assert copied.read_bytes() == source.read_bytes() and shelf() == [source.name]
                copied.unlink()
                subprocess.run([build / "poros", "clear"], check=True)
        else:
            assert calls()[3:] == [["show"], ["hide"], ["clear"]], calls()
            put_log_start = len(calls())
            listing = log.with_suffix(".shelf")
            listing.write_text("[]")
            screen = send(b";p")
            assert b"Poros shelf is empty" in screen, screen[-400:]
            listing.write_text("invalid JSON")
            screen = send(b";p", 2.0)
            assert b"Invalid Poros shelf listing" in screen, screen[-400:]

            items = [
                {"id": f"00000000-0000-0000-0000-{i:012d}", "name": name}
                for i, name in enumerate(["first 'quote'", "z\nline", "雪"], 1)
            ]
            listing.write_text(json.dumps(items[:1]))
            send(b";p")
            listing.write_text(json.dumps(items))
            screen = send(b";p")
            assert b"first 'quote'" in screen and b"z\\nline" in screen, screen[-400:]
            send(b"b")
            send(b"a")
            send(b"b")
            # A newly listed item must never replace a displayed item or join the batch.
            listing.write_text(json.dumps(list(reversed(items)) + [
                {"id": "00000000-0000-0000-0000-000000000004", "name": "new entry"}
            ]))
            send(b"c")
            send(b"\r")
            listing.write_text(json.dumps(items))
            send(b";p")
            send(b"*")
            send(b";p")
            send(b"a")
            send(b"\x1b")
            log.with_suffix(".fail").touch()
            listing.write_text(json.dumps(items[:1]))
            screen = send(b";p")
            assert b"PutDenied" in screen, screen[-400:]
            ids = [item["id"] for item in items]
            list_call = ["list", "--json"]
            assert calls()[put_log_start:] == [
                list_call, list_call,
                list_call, ["put", ids[0], "--to", str(files)],
                list_call, ["put", ids[0], ids[2], "--to", str(files)],
                list_call, ["put", *ids, "--to", str(files)],
                list_call,
                list_call, ["put", ids[0], "--to", str(files)],
            ], calls()[put_log_start:]
            log.with_suffix(".fail").unlink()
            many = [
                {"id": f"00000000-0000-0000-0000-{i:012d}", "name": f"entry-{i}"}
                for i in range(1, 41)
            ]
            listing.write_text(json.dumps(many))
            send(b";p")
            send(b"N")
            send(b"\r")
            assert calls()[-1] == ["put", many[39]["id"], "--to", str(files)], calls()[-2:]
            listing.write_text(json.dumps(many + [
                {"id": "00000000-0000-0000-0000-000000000041", "name": "too-many"}
            ]))
            screen = send(b";p", 2.0)
            assert b"Invalid Poros shelf listing" in screen, screen[-400:]
        assert sorted(p.name for p in files.iterdir()) == sorted(names)
        print("Yazi bindings passed")
    finally:
        os.close(fd)
        os.waitpid(pid, 0)
