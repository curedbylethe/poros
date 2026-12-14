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
    files = root / "files"
    files.mkdir()
    names = ["-dash", "a 'quote' \"double\"", "z\nline", "雪", "$(touch INJECTED);&*"]
    if mode == ["--limit"]:
        names.extend(map(str, range(16)))
    paths = sorted(str(files / name) for name in names)
    sorted_names = [Path(p).name for p in paths]
    for path in paths:
        Path(path).touch()
    if mode == ["--denied"]:
        Path(paths[-1]).chmod(0)
    config = root / "config"
    shutil.copytree(example / "poros.yazi", config / "plugins/poros.yazi")
    shutil.copy(example / "keymap-snippet.toml", config / "keymap.toml")
    log = root / "calls"
    log.touch()
    cli = root / "poros"
    cli.write_text("""#!/usr/bin/env python3
import json, os, sys
with open(os.environ["CALLS"], "a") as log:
    print(json.dumps(sys.argv[1:]), file=log)
if os.path.exists(os.environ["CALLS"] + ".fail"):
    sys.exit("PorosFailureProbe")
""")
    cli.chmod(0o755)
    pid, fd = pty.fork()
    if not pid:
        fcntl.ioctl(0, termios.TIOCSWINSZ, struct.pack("HHHH", 35, 120, 0, 0))
        os.chdir(files)
        os.environ.update(XDG_STATE_HOME=str(root), PWD=str(files), HOME=str(root),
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
            send(b";p", 3)
            before = shelf()
            deadline = time.monotonic() + 10
            while not before and time.monotonic() < deadline:
                send(b"", 0.25)
                before = shelf()
            assert len(before) == 1 and before[0] in sorted_names, before
            send(b"\x01")
            screen = send(b";p", 4)
            if mode != ["--live"]:
                reason = b"access" if mode == ["--denied"] else b"limit"
                assert reason in screen and shelf() == before, (shelf(), reason in screen)
                expected_shelf = before
            else:
                expected_shelf = sorted_names + before
            assert shelf() == expected_shelf, (shelf(), expected_shelf)
        else:
            send(b";p")
            assert len(calls()) == 1 and calls()[0] in [["add", "--", p] for p in paths], calls()
            send(b"\x01")
            log.with_suffix(".fail").touch()
            screen = send(b";p")
            assert b"Failure" in screen, calls()
            log.with_suffix(".fail").unlink()
            send(b";p")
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
        else:
            assert calls()[3:] == [["show"], ["hide"], ["clear"]], calls()
        assert sorted(p.name for p in files.iterdir()) == sorted(names)
        print("Yazi bindings passed")
    finally:
        os.close(fd)
        os.waitpid(pid, 0)
