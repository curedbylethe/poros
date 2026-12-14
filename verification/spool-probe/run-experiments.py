#!/usr/bin/env python3
import hashlib
import json
import os
import resource
import shutil
import signal
import socket
import statistics
import struct
import subprocess
import tempfile
import time
import uuid
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
BUILD_DIR = Path("/private/tmp/poros-spool-probe-build")
CLI = BUILD_DIR / "spool-cli"
APP = BUILD_DIR / "SpoolProbe.app"
GUI_BIN = APP / "Contents/MacOS/SpoolProbeGUI"
RESULTS_OUT = Path("/private/tmp/poros-spool-probe-results.json")


def sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    with open(path, "rb") as f:
        while True:
            chunk = f.read(262144)
            if not chunk:
                break
            h.update(chunk)
    return h.hexdigest()


def run_cmd(cmd, env=None, input_bytes=None, check=False):
    merged_env = os.environ.copy()
    if env:
        merged_env.update(env)
    return subprocess.run(
        cmd,
        env=merged_env,
        input=input_bytes,
        capture_output=True,
        check=check,
    )


def stop_gui(root: Path = None):
    subprocess.run(["pkill", "-x", "SpoolProbeGUI"], capture_output=True)
    for _ in range(30):
        r = subprocess.run(["pgrep", "-x", "SpoolProbeGUI"], capture_output=True)
        if r.returncode != 0:
            break
        time.sleep(0.05)
    if root and root.exists():
        shutil.rmtree(root, ignore_errors=True)


def start_gui_direct(root: Path, extra_env=None, clean_root: bool = True) -> subprocess.Popen:
    stop_gui(root if clean_root else None)
    root.mkdir(parents=True, exist_ok=True)
    os.chmod(root, 0o700)
    env = os.environ.copy()
    env["POROS_SPOOL_PROBE_ROOT"] = str(root)
    if extra_env:
        env.update(extra_env)
    proc = subprocess.Popen([str(GUI_BIN)], env=env, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    ipc = root / "ipc"
    deadline = time.time() + 5.0
    while time.time() < deadline:
        if ipc.exists():
            # verify connectable
            s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
            try:
                s.connect(str(ipc))
                s.close()
                return proc
            except OSError:
                s.close()
        time.sleep(0.05)
    proc.kill()
    raise RuntimeError(f"GUI failed to bind {ipc}")


def send_raw_ipc(ipc_path: Path, payload_obj):
    data = json.dumps(payload_obj).encode("utf-8") if isinstance(payload_obj, dict) else payload_obj
    frame = struct.pack(">I", len(data)) + data
    with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as s:
        s.settimeout(4.0)
        s.connect(str(ipc_path))
        s.sendall(frame)
        hdr = b""
        while len(hdr) < 4:
            chunk = s.recv(4 - len(hdr))
            if not chunk:
                return None
            hdr += chunk
        length = struct.unpack(">I", hdr)[0]
        body = b""
        while len(body) < length:
            chunk = s.recv(length - len(body))
            if not chunk:
                return None
            body += chunk
        return json.loads(body.decode("utf-8"))


def cli_json(args, root: Path, extra_env=None):
    env = {"POROS_SPOOL_PROBE_ROOT": str(root)}
    if extra_env:
        env.update(extra_env)
    res = run_cmd([str(CLI)] + args, env=env)
    if res.returncode != 0:
        raise RuntimeError(f"CLI {args} failed ({res.returncode}): {res.stderr.decode()}")
    return json.loads(res.stdout.decode())


def wait_for_condition(fn, timeout=5.0, interval=0.05):
    deadline = time.time() + timeout
    while time.time() < deadline:
        val = fn()
        if val:
            return val
        time.sleep(interval)
    return fn()


def summarize_ms(values_ns):
    ms = [v / 1e6 for v in values_ns]
    s = sorted(ms)
    p95_idx = min(len(s) - 1, max(0, int(0.95 * (len(s) - 1) + 0.999)))
    return {
        "n": len(ms),
        "min_ms": round(s[0], 3),
        "median_ms": round(statistics.median(s), 3),
        "p95_ms": round(s[p95_idx], 3),
        "max_ms": round(s[-1], 3),
    }


def make_random_file(path: Path, size_bytes: int):
    chunk = os.urandom(min(size_bytes, 1024 * 1024))
    written = 0
    with open(path, "wb") as f:
        while written < size_bytes:
            n = min(len(chunk), size_bytes - written)
            f.write(chunk[:n])
            written += n


def main():
    results = {"host": {}, "protected": {}, "security": {}, "performance": {}, "lifecycle": {}}

    # Host metadata
    results["host"]["sw_vers"] = run_cmd(["sw_vers"]).stdout.decode().strip()
    results["host"]["uname_m"] = run_cmd(["uname", "-m"]).stdout.decode().strip()
    results["host"]["swift_version"] = run_cmd(["swift", "--version"]).stdout.decode().splitlines()[0]
    results["host"]["codesign"] = run_cmd(["codesign", "-dv", "--verbose=2", str(APP)]).stderr.decode().strip()
    results["host"]["entitlements"] = run_cmd(["codesign", "-d", "--entitlements", "-", str(APP)]).stdout.decode().strip()

    default_temp = run_cmd(["getconf", "DARWIN_USER_TEMP_DIR"]).stdout.decode().strip()
    default_root = Path(default_temp) / "poros-spool-probe"

    home = Path.home()
    protected_files = [
        home / "Desktop" / "poros-spool-probe-desktop.txt",
        home / "Documents" / "poros-spool-probe-documents.txt",
        home / "Downloads" / "poros-spool-probe-downloads.txt",
    ]
    tmp_work = Path("/private/tmp/poros-spool-work")
    if tmp_work.exists():
        shutil.rmtree(tmp_work)
    tmp_work.mkdir(parents=True)

    mounted_points = []
    dmg_files = []

    try:
        # ------------------------------------------------------------------
        # 1. Protected-file staging (default DARWIN_USER_TEMP_DIR root, cold start)
        # ------------------------------------------------------------------
        stop_gui(default_root)
        expected_hashes = {}
        for p in protected_files:
            content = f"poros-spool-probe-{p.name}\n".encode()
            p.write_bytes(content)
            expected_hashes[p.name] = {
                "size": len(content),
                "sha256": sha256_file(p),
                "source_path": str(p),
            }

        res = run_cmd([str(CLI), "add", "--"] + [str(p) for p in protected_files])
        assert res.returncode == 0, f"Protected add failed: {res.stderr.decode()}"

        listed = json.loads(run_cmd([str(CLI), "list", "--json"]).stdout.decode())
        assert len(listed) == 3
        staged_records = []
        for entry in listed:
            sp = Path(entry["stagedPath"])
            assert sp.exists(), f"Missing staged path {sp}"
            assert str(default_root / "spool" / "objects") in str(sp)
            fn = entry["filename"]
            digest = sha256_file(sp)
            assert digest == expected_hashes[fn]["sha256"], f"Hash mismatch for {fn}"
            assert entry["method"] == "clone", f"Expected clone, got {entry['method']}"
            st = os.lstat(sp)
            staged_records.append({
                "filename": fn,
                "method": entry["method"],
                "size": int(entry["size"]),
                "sha256": digest,
                "mode_octal": oct(st.st_mode & 0o777),
                "nlink": st.st_nlink,
                "stagedPath": str(sp),
            })

        gui_log = (default_root / "gui.log").read_text() if (default_root / "gui.log").exists() else ""
        results["protected"] = {
            "default_root": str(default_root),
            "expected": expected_hashes,
            "staged": staged_records,
            "gui_log_excerpt": gui_log.splitlines(),
        }
        stop_gui(default_root)

        # ------------------------------------------------------------------
        # 2. Security experiments
        # ------------------------------------------------------------------
        sec_root = Path("/private/tmp/psp-sec")
        stop_gui(sec_root)
        start_gui_direct(sec_root)

        # 2a. Unprivileged (sandboxed) caller cannot stage ~/Desktop file via GUI (zero TCC prompt)
        desktop_file = protected_files[0]
        sandbox_app = BUILD_DIR / "SandboxedCLI.app"
        if sandbox_app.exists():
            shutil.rmtree(sandbox_app)
        sandbox_macos = sandbox_app / "Contents" / "MacOS"
        sandbox_macos.mkdir(parents=True)
        sandbox_cli = sandbox_macos / "spool-cli-sandboxed"
        shutil.copy2(CLI, sandbox_cli)
        (sandbox_app / "Contents" / "Info.plist").write_text(
            '<?xml version="1.0" encoding="UTF-8"?>\n'
            '<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">\n'
            '<plist version="1.0"><dict>\n'
            '<key>CFBundleIdentifier</key><string>org.poros.SpoolCLISandbox</string>\n'
            '<key>CFBundleName</key><string>SandboxedCLI</string>\n'
            '<key>CFBundleExecutable</key><string>spool-cli-sandboxed</string>\n'
            '<key>CFBundlePackageType</key><string>APPL</string>\n'
            '<key>CFBundleShortVersionString</key><string>1.0</string>\n'
            '</dict></plist>\n'
        )
        sandbox_ent = REPO / "verification/authority-probe/entitlements-sandbox.plist"
        cs_res = run_cmd(["codesign", "--force", "--sign", "-", "--entitlements", str(sandbox_ent), str(sandbox_app)])
        assert cs_res.returncode == 0, cs_res.stderr.decode()

        unpriv_res = run_cmd(
            [str(sandbox_cli), "add", "--", str(desktop_file)],
            env={"POROS_SPOOL_PROBE_ROOT": str(sec_root)},
        )
        assert unpriv_res.returncode == 4, f"Expected exit 4 from sandboxed CLI, got {unpriv_res.returncode}: {unpriv_res.stderr.decode()}"

        status_after_unpriv = cli_json(["status", "--json"], sec_root)
        assert status_after_unpriv["count"] == 0 and status_after_unpriv["physicalObjectDirs"] == 0
        results["security"]["unprivileged_caller"] = {
            "sandboxed_cli_exit": unpriv_res.returncode,
            "sandboxed_cli_stderr": unpriv_res.stderr.decode().strip(),
            "shelf_count_after": status_after_unpriv["count"],
            "physical_object_dirs_after": status_after_unpriv["physicalObjectDirs"],
        }

        # 2b. Original paths / malformed IDs / filename traversal over IPC
        ipc = sec_root / "ipc"
        injection_cases = {
            "objectId_as_path": {"v": 1, "op": "add", "token": str(uuid.uuid4()), "batchId": str(uuid.uuid4()),
                                 "objects": [{"objectId": "/etc/passwd", "filename": "passwd", "size": 10, "method": "clone"}]},
            "objectId_as_desktop_path": {"v": 1, "op": "add", "token": str(uuid.uuid4()), "batchId": str(uuid.uuid4()),
                                         "objects": [{"objectId": str(desktop_file), "filename": desktop_file.name, "size": 48, "method": "clone"}]},
            "filename_as_desktop_path": {"v": 1, "op": "add", "token": str(uuid.uuid4()), "batchId": str(uuid.uuid4()),
                                         "objects": [{"objectId": str(uuid.uuid4()), "filename": str(desktop_file), "size": 48, "method": "clone"}]},
            "filename_dotdot_slash": {"v": 1, "op": "add", "token": str(uuid.uuid4()), "batchId": str(uuid.uuid4()),
                                      "objects": [{"objectId": str(uuid.uuid4()), "filename": "../secret", "size": 10, "method": "clone"}]},
            "filename_slash": {"v": 1, "op": "add", "token": str(uuid.uuid4()), "batchId": str(uuid.uuid4()),
                               "objects": [{"objectId": str(uuid.uuid4()), "filename": "a/b", "size": 10, "method": "clone"}]},
            "filename_dot": {"v": 1, "op": "add", "token": str(uuid.uuid4()), "batchId": str(uuid.uuid4()),
                             "objects": [{"objectId": str(uuid.uuid4()), "filename": ".", "size": 10, "method": "clone"}]},
            "filename_dotdot": {"v": 1, "op": "add", "token": str(uuid.uuid4()), "batchId": str(uuid.uuid4()),
                                "objects": [{"objectId": str(uuid.uuid4()), "filename": "..", "size": 10, "method": "clone"}]},
            "filename_empty": {"v": 1, "op": "add", "token": str(uuid.uuid4()), "batchId": str(uuid.uuid4()),
                               "objects": [{"objectId": str(uuid.uuid4()), "filename": "", "size": 10, "method": "clone"}]},
            "filename_nul": {"v": 1, "op": "add", "token": str(uuid.uuid4()), "batchId": str(uuid.uuid4()),
                             "objects": [{"objectId": str(uuid.uuid4()), "filename": "bad\x00name", "size": 10, "method": "clone"}]},
            "filename_over_255": {"v": 1, "op": "add", "token": str(uuid.uuid4()), "batchId": str(uuid.uuid4()),
                                  "objects": [{"objectId": str(uuid.uuid4()), "filename": "a" * 256, "size": 10, "method": "clone"}]},
        }
        inj_results = {}
        for name, payload in injection_cases.items():
            rep = send_raw_ipc(ipc, payload)
            inj_results[name] = rep.get("error") if rep else "closed"
        results["security"]["ipc_injection_rejections"] = inj_results

        # 2c. Spool boundary escapes (crafted staging objects rejected by GUI)
        outside_target = tmp_work / "outside.txt"
        outside_target.write_text("outside-secret\n")
        os.chmod(outside_target, 0o400)
        outside_dir = tmp_work / "outside-dir"
        outside_dir.mkdir()
        (outside_dir / "x.txt").write_text("x\n")
        os.chmod(outside_dir / "x.txt", 0o400)

        def send_crafted_staging(setup_fn, filename="x.txt", size=15):
            bid = str(uuid.uuid4())
            oid = str(uuid.uuid4())
            bdir = sec_root / "spool" / "staging" / bid
            bdir.mkdir(mode=0o700)
            os.chmod(bdir, 0o700)
            odir = bdir / oid
            setup_fn(odir, filename)
            rep = send_raw_ipc(ipc, {
                "v": 1, "op": "add", "token": str(uuid.uuid4()), "batchId": bid,
                "objects": [{"objectId": oid, "filename": filename, "size": size, "method": "clone"}]
            })
            shutil.rmtree(bdir, ignore_errors=True)
            return rep.get("error") if rep else "closed"

        def mk_symlink_file(odir: Path, fn: str):
            odir.mkdir(mode=0o700); os.chmod(odir, 0o700)
            os.symlink(outside_target, odir / fn)

        def mk_symlink_dir(odir: Path, fn: str):
            os.symlink(outside_dir, odir)

        def mk_hardlink(odir: Path, fn: str):
            odir.mkdir(mode=0o700); os.chmod(odir, 0o700)
            os.link(outside_target, odir / fn)

        def mk_bad_mode(odir: Path, fn: str):
            odir.mkdir(mode=0o700); os.chmod(odir, 0o700)
            f = odir / fn; f.write_text("0123456789abcde"); os.chmod(f, 0o644)

        def mk_dir_entry(odir: Path, fn: str):
            odir.mkdir(mode=0o700); os.chmod(odir, 0o700)
            d = odir / fn; d.mkdir(mode=0o700)

        def mk_fifo(odir: Path, fn: str):
            odir.mkdir(mode=0o700); os.chmod(odir, 0o700)
            os.mkfifo(odir / fn, 0o400)

        def mk_extra_sibling(odir: Path, fn: str):
            odir.mkdir(mode=0o700); os.chmod(odir, 0o700)
            f = odir / fn; f.write_text("0123456789abcde"); os.chmod(f, 0o400)
            s = odir / "extra"; s.write_text("junk"); os.chmod(s, 0o400)

        escape_results = {
            "symlink_file": send_crafted_staging(mk_symlink_file),
            "symlink_object_dir": send_crafted_staging(mk_symlink_dir, size=2),
            "hardlink_nlink2": send_crafted_staging(mk_hardlink),
            "bad_mode_0644": send_crafted_staging(mk_bad_mode),
            "directory_not_file": send_crafted_staging(mk_dir_entry, size=0),
            "fifo_special_file": send_crafted_staging(mk_fifo, size=0),
            "extra_sibling_file": send_crafted_staging(mk_extra_sibling),
        }
        os.chmod(outside_target, 0o600)
        results["security"]["spool_boundary_rejections"] = escape_results
        assert cli_json(["status", "--json"], sec_root)["count"] == 0

        # 2d. Source replacement TOCTOU between open/fstat and clone
        race_file = tmp_work / "race.txt"
        v1_bytes = b"version-1-authorized-content\n"
        v2_bytes = b"version-2-REPLACED-content!!\n"
        race_file.write_bytes(v1_bytes)
        v1_hash = sha256_file(race_file)

        env_delay = os.environ.copy()
        env_delay["POROS_SPOOL_PROBE_ROOT"] = str(sec_root)
        env_delay["SPOOL_PROBE_DELAY_AFTER_OPEN_MS"] = "400"
        p_race = subprocess.Popen([str(CLI), "add", "--", str(race_file)], env=env_delay, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
        time.sleep(0.10)
        race_v2 = tmp_work / "race.txt.tmp"
        race_v2.write_bytes(v2_bytes)
        os.replace(race_v2, race_file)
        out_r, err_r = p_race.communicate(timeout=10)
        assert p_race.returncode == 0, err_r.decode()
        staged_race = cli_json(["list", "--json"], sec_root)[0]
        race_staged_hash = sha256_file(Path(staged_race["stagedPath"]))

        # Also test symlink swap during open->clone window
        race_sym = tmp_work / "race-sym.txt"
        race_sym.write_bytes(v1_bytes)
        other_txt = tmp_work / "other.txt"
        other_txt.write_bytes(b"other-target\n")
        p_race2 = subprocess.Popen([str(CLI), "add", "--", str(race_sym)], env=env_delay, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
        time.sleep(0.10)
        race_sym.unlink()
        os.symlink(other_txt, race_sym)
        out_r2, err_r2 = p_race2.communicate(timeout=10)
        assert p_race2.returncode == 0, err_r2.decode()
        staged_race2 = cli_json(["list", "--json"], sec_root)[0]
        race_sym_hash = sha256_file(Path(staged_race2["stagedPath"]))

        results["security"]["toctou_replacement"] = {
            "v1_sha256": v1_hash,
            "staged_after_atomic_replace_sha256": race_staged_hash,
            "staged_after_symlink_swap_sha256": race_sym_hash,
            "atomic_replace_preserved_v1": race_staged_hash == v1_hash,
            "symlink_swap_preserved_v1": race_sym_hash == v1_hash,
        }
        run_cmd([str(CLI), "clear"], env={"POROS_SPOOL_PROBE_ROOT": str(sec_root)})

        # 2e. Staged independence after modify/replace/delete/hardlink-edit
        indep = tmp_work / "indep.txt"
        indep_hl = tmp_work / "indep-hl.txt"
        indep.write_bytes(b"original-indep-bytes\n")
        os.link(indep, indep_hl)
        orig_indep_hash = sha256_file(indep)
        assert run_cmd([str(CLI), "add", "--", str(indep)], env={"POROS_SPOOL_PROBE_ROOT": str(sec_root)}).returncode == 0
        staged_indep = Path(cli_json(["list", "--json"], sec_root)[0]["stagedPath"])

        # Modify via hard link, overwrite original, replace atomically, delete original
        indep_hl.write_bytes(b"modified-via-hardlink\n")
        indep.write_bytes(b"overwritten-in-place\n")
        tmp_rep = tmp_work / "indep.tmp"
        tmp_rep.write_bytes(b"replaced-atomically\n")
        os.replace(tmp_rep, indep)
        indep.unlink()
        indep_hl.unlink()

        after_indep_hash = sha256_file(staged_indep)
        indep_st = os.lstat(staged_indep)
        results["security"]["staged_independence"] = {
            "original_sha256": orig_indep_hash,
            "staged_after_mutations_sha256": after_indep_hash,
            "unchanged": after_indep_hash == orig_indep_hash,
            "staged_nlink": indep_st.st_nlink,
        }
        run_cmd([str(CLI), "clear"], env={"POROS_SPOOL_PROBE_ROOT": str(sec_root)})

        # 2f. Attributes, xattrs, ACLs, BSD flags (uchg), mode 0755 -> 0400
        attr_src = tmp_work / "attr-src.bin"
        attr_src.write_bytes(b"attr-test-payload\n")
        os.chmod(attr_src, 0o755)
        run_cmd(["xattr", "-w", "com.apple.quarantine", "0081;65000000;Safari;", str(attr_src)])
        run_cmd(["xattr", "-w", "com.poros.custom", "secret-tag", str(attr_src)])
        acl_rc = run_cmd(["chmod", "+a", "everyone allow read", str(attr_src)]).returncode
        uchg_rc = run_cmd(["chflags", "uchg", str(attr_src)]).returncode

        attr_results = {"source_acl_rc": acl_rc, "source_uchg_rc": uchg_rc}
        for label, extra in [("clone", {}), ("copy", {"SPOOL_PROBE_FORCE_COPY": "1"})]:
            assert run_cmd([str(CLI), "add", "--", str(attr_src)], env={"POROS_SPOOL_PROBE_ROOT": str(sec_root), **extra}).returncode == 0
            item = cli_json(["list", "--json"], sec_root)[0]
            sp = Path(item["stagedPath"])
            st = os.lstat(sp)
            xattrs = run_cmd(["xattr", "-l", str(sp)]).stdout.decode().strip().splitlines()
            ls_el = run_cmd(["ls", "-leO", str(sp)]).stdout.decode().strip()
            attr_results[label] = {
                "method": item["method"],
                "mode": oct(st.st_mode & 0o777),
                "flags": st.st_flags,
                "xattrs": xattrs,
                "ls_leO": ls_el,
                "has_quarantine": any("com.apple.quarantine" in x for x in xattrs),
                "has_custom_xattr": any("com.poros.custom" in x for x in xattrs),
                "has_acl_marker": "+" in ls_el.split()[0],
            }
            assert run_cmd([str(CLI), "remove", item["id"]], env={"POROS_SPOOL_PROBE_ROOT": str(sec_root)}).returncode == 0

        run_cmd(["chflags", "nouchg", str(attr_src)])
        results["security"]["attributes_policy"] = attr_results

        # 2g. Same-account raw client manipulation (no CLI binary)
        probe_tmp = tmp_work / "same-uid.txt"
        probe_tmp.write_text("same-uid\n")
        assert run_cmd([str(CLI), "add", "--", str(probe_tmp)], env={"POROS_SPOOL_PROBE_ROOT": str(sec_root)}).returncode == 0
        raw_list = send_raw_ipc(ipc, {"v": 1, "op": "list", "token": str(uuid.uuid4())})
        raw_clear = send_raw_ipc(ipc, {"v": 1, "op": "clear", "token": str(uuid.uuid4())})
        results["security"]["same_account_manipulation"] = {
            "raw_list_count": raw_list["count"],
            "raw_list_filenames": raw_list["filenames"],
            "raw_clear_count": raw_clear["count"],
        }
        stop_gui(sec_root)

        # ------------------------------------------------------------------
        # 3. Performance experiments
        # ------------------------------------------------------------------
        perf_root = Path("/private/tmp/psp-perf")
        stop_gui(perf_root)
        perf_src = tmp_work / "perf-src"
        perf_src.mkdir()

        sizes = [
            ("4KiB", 4 * 1024, 15),
            ("1MiB", 1024 * 1024, 15),
            ("10MiB", 10 * 1024 * 1024, 10),
            ("100MiB", 100 * 1024 * 1024, 5),
        ]
        size_files = {}
        for label, sz, _ in sizes:
            fp = perf_src / f"f_{label}.bin"
            make_random_file(fp, sz)
            size_files[label] = fp

        # 3a. Pure clone stage-only latency + full warm add latency
        start_gui_direct(perf_root)
        single_perf = {}
        for label, sz, iters in sizes:
            fp = size_files[label]
            clone_ns_list = []
            stage_total_ns_list = []
            warm_add_ns_list = []
            for _ in range(iters):
                out = cli_json(["stage-only", "--", str(fp)], perf_root)
                clone_ns_list.append(out["results"][0]["stageNs"])
                stage_total_ns_list.append(out["totalNs"])

                t0 = time.perf_counter_ns()
                r = run_cmd([str(CLI), "add", "--", str(fp)], env={"POROS_SPOOL_PROBE_ROOT": str(perf_root)})
                t1 = time.perf_counter_ns()
                assert r.returncode == 0
                warm_add_ns_list.append(t1 - t0)
                run_cmd([str(CLI), "clear"], env={"POROS_SPOOL_PROBE_ROOT": str(perf_root)})
                run_cmd([str(CLI), "gc"], env={"POROS_SPOOL_PROBE_ROOT": str(perf_root)})

            single_perf[label] = {
                "size_bytes": sz,
                "fclonefileat_only": summarize_ms(clone_ns_list),
                "cli_stage_only_total": summarize_ms(stage_total_ns_list),
                "cli_warm_add_e2e": summarize_ms(warm_add_ns_list),
            }

        # Cold-start add latency (3 runs with 1 MiB file)
        cold_ns_list = []
        for _ in range(3):
            stop_gui(perf_root)
            t0 = time.perf_counter_ns()
            r = run_cmd([str(CLI), "add", "--", str(size_files["1MiB"])], env={"POROS_SPOOL_PROBE_ROOT": str(perf_root)})
            t1 = time.perf_counter_ns()
            assert r.returncode == 0, r.stderr.decode()
            cold_ns_list.append(t1 - t0)
        results["performance"]["single_file"] = single_perf
        results["performance"]["cold_start_1MiB"] = summarize_ms(cold_ns_list)

        # 3b. Multi-file batch staging (1, 5, 10, 20 files of 1 MiB each)
        batch_dir = perf_src / "batch"
        batch_dir.mkdir()
        batch_files = []
        for i in range(20):
            bf = batch_dir / f"b_{i:02d}.bin"
            make_random_file(bf, 1024 * 1024)
            batch_files.append(str(bf))

        start_gui_direct(perf_root)
        batch_perf = {}
        for count in [1, 5, 10, 20]:
            subset = batch_files[:count]
            stage_ns = []
            e2e_ns = []
            for _ in range(5):
                out = cli_json(["stage-only", "--"] + subset, perf_root)
                stage_ns.append(out["totalNs"])
                t0 = time.perf_counter_ns()
                r = run_cmd([str(CLI), "add", "--"] + subset, env={"POROS_SPOOL_PROBE_ROOT": str(perf_root)})
                t1 = time.perf_counter_ns()
                assert r.returncode == 0
                e2e_ns.append(t1 - t0)
                run_cmd([str(CLI), "clear"], env={"POROS_SPOOL_PROBE_ROOT": str(perf_root)})
                run_cmd([str(CLI), "gc"], env={"POROS_SPOOL_PROBE_ROOT": str(perf_root)})
            batch_perf[str(count)] = {
                "stage_only": summarize_ms(stage_ns),
                "warm_add_e2e": summarize_ms(e2e_ns),
            }
        results["performance"]["batch_1MiB_files"] = batch_perf

        # 3c. Memory usage (CLI peak RSS via /usr/bin/time -l; GUI RSS idle vs 20 entries)
        gui_proc = start_gui_direct(perf_root)
        idle_rss_kb = int(run_cmd(["ps", "-o", "rss=", "-p", str(gui_proc.pid)]).stdout.decode().strip())
        assert run_cmd([str(CLI), "add", "--"] + batch_files, env={"POROS_SPOOL_PROBE_ROOT": str(perf_root)}).returncode == 0
        loaded_rss_kb = int(run_cmd(["ps", "-o", "rss=", "-p", str(gui_proc.pid)]).stdout.decode().strip())

        def time_l_peak_rss(cmd, env=None):
            res = run_cmd(["/usr/bin/time", "-l"] + cmd, env=env)
            assert res.returncode == 0, res.stderr.decode()
            for line in res.stderr.decode().splitlines():
                if "maximum resident set size" in line:
                    return int(line.strip().split()[0])
            return None

        cli_rss_clone_100m = time_l_peak_rss(
            [str(CLI), "add", "--", str(size_files["100MiB"])],
            env={"POROS_SPOOL_PROBE_ROOT": str(perf_root)},
        )
        cli_rss_copy_10m = time_l_peak_rss(
            [str(CLI), "add", "--", str(size_files["10MiB"])],
            env={"POROS_SPOOL_PROBE_ROOT": str(perf_root), "SPOOL_PROBE_FORCE_COPY": "1"},
        )
        results["performance"]["memory"] = {
            "gui_idle_rss_kb": idle_rss_kb,
            "gui_20_items_rss_kb": loaded_rss_kb,
            "cli_100MiB_clone_peak_rss_bytes": cli_rss_clone_100m,
            "cli_10MiB_copy_peak_rss_bytes": cli_rss_copy_10m,
        }
        stop_gui(perf_root)

        # 3d. Isolated APFS DMG CoW physical storage + EXDEV cross-volume + HFS+ ENOTSUP
        apfs_dmg = Path("/private/tmp/psp-apfs.dmg")
        apfs_mnt = Path("/private/tmp/pmnt-apfs")
        apfs_mnt.mkdir(parents=True, exist_ok=True)
        dmg_files.append(apfs_dmg)
        assert run_cmd(["hdiutil", "create", "-size", "128m", "-fs", "APFS", "-volname", "PorosAPFS", "-ov", str(apfs_dmg)]).returncode == 0
        assert run_cmd(["hdiutil", "attach", str(apfs_dmg), "-nobrowse", "-mountpoint", str(apfs_mnt)]).returncode == 0
        mounted_points.append(apfs_mnt)

        apfs_root = apfs_mnt / "r"
        apfs_root.mkdir(mode=0o700)

        def fs_used_bytes(path: Path) -> int:
            sv = os.statvfs(path)
            return (sv.f_blocks - sv.f_bfree) * sv.f_frsize

        base_used = fs_used_bytes(apfs_mnt)
        cow_src = apfs_mnt / "cow32.bin"
        make_random_file(cow_src, 32 * 1024 * 1024)
        os.sync()
        time.sleep(0.2)
        after_src_used = fs_used_bytes(apfs_mnt)
        src_blocks_bytes = os.lstat(cow_src).st_blocks * 512

        start_gui_direct(apfs_root, extra_env={"SPOOL_PROBE_RETENTION_MS": "0"})
        assert run_cmd([str(CLI), "add", "--", str(cow_src)], env={"POROS_SPOOL_PROBE_ROOT": str(apfs_root)}).returncode == 0
        os.sync()
        time.sleep(0.2)
        after_clone_used = fs_used_bytes(apfs_mnt)
        clone_item = cli_json(["list", "--json"], apfs_root)[0]
        clone_blocks_bytes = os.lstat(clone_item["stagedPath"]).st_blocks * 512

        # Mutate 8 MiB of original in-place -> trigger CoW block divergence
        with open(cow_src, "r+b") as f:
            f.seek(0)
            f.write(os.urandom(8 * 1024 * 1024))
            f.flush()
            os.fsync(f.fileno())
        os.sync()
        time.sleep(0.2)
        after_mutate_8m_used = fs_used_bytes(apfs_mnt)

        assert run_cmd([str(CLI), "clear"], env={"POROS_SPOOL_PROBE_ROOT": str(apfs_root)}).returncode == 0
        assert run_cmd([str(CLI), "gc"], env={"POROS_SPOOL_PROBE_ROOT": str(apfs_root)}).returncode == 0
        os.sync()
        time.sleep(0.2)
        after_delete_clone_used = fs_used_bytes(apfs_mnt)

        results["performance"]["apfs_cow_storage"] = {
            "baseline_used_bytes": base_used,
            "after_32MiB_source_used_bytes": after_src_used,
            "source_delta_bytes": after_src_used - base_used,
            "source_st_blocks_bytes": src_blocks_bytes,
            "after_clone_used_bytes": after_clone_used,
            "clone_delta_bytes": after_clone_used - after_src_used,
            "clone_st_blocks_bytes": clone_blocks_bytes,
            "after_8MiB_orig_edit_used_bytes": after_mutate_8m_used,
            "mutate_8MiB_delta_bytes": after_mutate_8m_used - after_clone_used,
            "after_delete_clone_used_bytes": after_delete_clone_used,
        }
        stop_gui(apfs_root)

        # Cross-volume EXDEV: stage 10 MiB file from APFS DMG into main volume perf_root
        exdev_src = apfs_mnt / "xdev10m.bin"
        make_random_file(exdev_src, 10 * 1024 * 1024)
        exdev_hash = sha256_file(exdev_src)
        start_gui_direct(perf_root)
        exdev_stage_ns = []
        exdev_e2e_ns = []
        for _ in range(5):
            so = cli_json(["stage-only", "--", str(exdev_src)], perf_root)
            assert so["results"][0]["method"] == "copy"
            assert so["results"][0]["cloneErrno"] == 18  # EXDEV
            exdev_stage_ns.append(so["results"][0]["stageNs"])

            t0 = time.perf_counter_ns()
            assert run_cmd([str(CLI), "add", "--", str(exdev_src)], env={"POROS_SPOOL_PROBE_ROOT": str(perf_root)}).returncode == 0
            t1 = time.perf_counter_ns()
            exdev_e2e_ns.append(t1 - t0)
            listed_x = cli_json(["list", "--json"], perf_root)
            assert sha256_file(Path(listed_x[0]["stagedPath"])) == exdev_hash
            run_cmd([str(CLI), "clear"], env={"POROS_SPOOL_PROBE_ROOT": str(perf_root)})
            run_cmd([str(CLI), "gc"], env={"POROS_SPOOL_PROBE_ROOT": str(perf_root)})

        # Cross-volume exceeding SPOOL_PROBE_MAX_COPY_BYTES rejected cleanly (exit 7)
        over_copy = run_cmd(
            [str(CLI), "add", "--", str(exdev_src)],
            env={"POROS_SPOOL_PROBE_ROOT": str(perf_root), "SPOOL_PROBE_MAX_COPY_BYTES": str(1024 * 1024)}
        )
        stop_gui(perf_root)

        # HFS+ ENOTSUP test
        hfs_dmg = Path("/private/tmp/psp-hfs.dmg")
        hfs_mnt = Path("/private/tmp/pmnt-hfs")
        hfs_mnt.mkdir(parents=True, exist_ok=True)
        dmg_files.append(hfs_dmg)
        assert run_cmd(["hdiutil", "create", "-size", "32m", "-fs", "HFS+", "-volname", "PorosHFS", "-ov", str(hfs_dmg)]).returncode == 0
        assert run_cmd(["hdiutil", "attach", str(hfs_dmg), "-nobrowse", "-mountpoint", str(hfs_mnt)]).returncode == 0
        mounted_points.append(hfs_mnt)

        hfs_root = hfs_mnt / "r"
        hfs_root.mkdir(mode=0o700)
        hfs_src = hfs_mnt / "hfs10m.bin"
        make_random_file(hfs_src, 10 * 1024 * 1024)
        hfs_hash = sha256_file(hfs_src)
        start_gui_direct(hfs_root)
        hfs_stage_ns = []
        hfs_clone_errno = None
        for _ in range(3):
            so = cli_json(["stage-only", "--", str(hfs_src)], hfs_root)
            assert so["results"][0]["method"] == "copy"
            hfs_clone_errno = so["results"][0]["cloneErrno"]
            hfs_stage_ns.append(so["results"][0]["stageNs"])
        assert run_cmd([str(CLI), "add", "--", str(hfs_src)], env={"POROS_SPOOL_PROBE_ROOT": str(hfs_root)}).returncode == 0
        assert sha256_file(Path(cli_json(["list", "--json"], hfs_root)[0]["stagedPath"])) == hfs_hash
        stop_gui(hfs_root)

        results["performance"]["cross_volume_and_hfs"] = {
            "exdev_10MiB_copy_stage": summarize_ms(exdev_stage_ns),
            "exdev_10MiB_copy_e2e": summarize_ms(exdev_e2e_ns),
            "exdev_over_max_copy_exit": over_copy.returncode,
            "hfs_10MiB_clone_errno": hfs_clone_errno,
            "hfs_10MiB_copy_stage": summarize_ms(hfs_stage_ns),
        }

        # ------------------------------------------------------------------
        # 4. Lifecycle experiments
        # ------------------------------------------------------------------
        lc_root = Path("/private/tmp/psp-lc")
        stop_gui(lc_root)
        lc_src = tmp_work / "lc-src"
        lc_src.mkdir()
        lc_ok = lc_src / "ok.txt"
        lc_ok.write_text("ok-lc\n")
        lc_denied = lc_src / "denied.txt"
        lc_denied.write_text("no\n")
        os.chmod(lc_denied, 0o000)
        lc_dir = lc_src / "subdir"
        lc_dir.mkdir()

        # 4a. Atomic batch rollback on missing (3), denied (4), directory (7)
        start_gui_direct(lc_root, extra_env={"SPOOL_PROBE_RETENTION_MS": "1200", "SPOOL_PROBE_ENABLE_TEST_OPS": "1"})
        r_miss = run_cmd([str(CLI), "add", "--", str(lc_ok), str(lc_src / "nope.txt")], env={"POROS_SPOOL_PROBE_ROOT": str(lc_root)})
        r_den = run_cmd([str(CLI), "add", "--", str(lc_ok), str(lc_denied)], env={"POROS_SPOOL_PROBE_ROOT": str(lc_root)})
        r_dir = run_cmd([str(CLI), "add", "--", str(lc_ok), str(lc_dir)], env={"POROS_SPOOL_PROBE_ROOT": str(lc_root)})
        st_atomic = cli_json(["status", "--json"], lc_root)
        assert st_atomic["count"] == 0 and st_atomic["physicalObjectDirs"] == 0
        os.chmod(lc_denied, 0o600)

        # 4b. Concurrent CLI invocations (cold start + 4 simultaneous)
        stop_gui(lc_root)
        conc_files = []
        for i in range(4):
            cf = lc_src / f"c_{i}.txt"
            cf.write_text(f"concurrent-{i}\n")
            conc_files.append(cf)
        procs = [
            subprocess.Popen([str(CLI), "add", "--", str(cf)], env={**os.environ, "POROS_SPOOL_PROBE_ROOT": str(lc_root)}, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
            for cf in conc_files
        ]
        conc_rcs = [p.wait(timeout=10) for p in procs]
        st_conc = cli_json(["status", "--json"], lc_root)
        staging_leftovers = list((lc_root / "spool" / "staging").iterdir())
        run_cmd([str(CLI), "clear"], env={"POROS_SPOOL_PROBE_ROOT": str(lc_root)})
        run_cmd([str(CLI), "gc"], env={"POROS_SPOOL_PROBE_ROOT": str(lc_root)})
        stop_gui(lc_root)

        # 4c. Lost acknowledgment (SPOOL_PROBE_DROP_REPLY=1) -> CLI exits 8, GUI keeps admitted item
        start_gui_direct(lc_root, extra_env={"SPOOL_PROBE_DROP_REPLY": "1"})
        r_lost = run_cmd([str(CLI), "add", "--", str(lc_ok)], env={"POROS_SPOOL_PROBE_ROOT": str(lc_root)})
        st_lost = cli_json(["status", "--json"], lc_root)
        stop_gui(lc_root)

        # 4d. Logical remove/clear/evict vs physical retention & active-drag pin
        start_gui_direct(lc_root, extra_env={"SPOOL_PROBE_RETENTION_MS": "1200", "SPOOL_PROBE_ENABLE_TEST_OPS": "1"})
        assert run_cmd([str(CLI), "add", "--", str(lc_ok)], env={"POROS_SPOOL_PROBE_ROOT": str(lc_root)}).returncode == 0
        item1 = cli_json(["list", "--json"], lc_root)[0]
        sp1 = Path(item1["stagedPath"])
        assert run_cmd([str(CLI), "remove", item1["id"]], env={"POROS_SPOOL_PROBE_ROOT": str(lc_root)}).returncode == 0
        st_after_rem = cli_json(["status", "--json"], lc_root)
        readable_during_grace = sp1.exists() and sp1.read_text() == "ok-lc\n"
        time.sleep(1.4)
        run_cmd([str(CLI), "gc"], env={"POROS_SPOOL_PROBE_ROOT": str(lc_root)})
        st_after_grace = cli_json(["status", "--json"], lc_root)
        gone_after_grace = not sp1.exists()

        # Eviction > 20 entries
        evict_files = []
        for i in range(21):
            ef = lc_src / f"ev_{i:02d}.txt"
            ef.write_text(f"ev-{i}\n")
            evict_files.append(ef)
        assert run_cmd([str(CLI), "add", "--"] + [str(f) for f in evict_files[:20]], env={"POROS_SPOOL_PROBE_ROOT": str(lc_root)}).returncode == 0
        oldest_before = cli_json(["list", "--json"], lc_root)[-1]
        assert run_cmd([str(CLI), "add", "--", str(evict_files[20])], env={"POROS_SPOOL_PROBE_ROOT": str(lc_root)}).returncode == 0
        st_evict = cli_json(["status", "--json"], lc_root)
        evicted_readable_during_grace = Path(oldest_before["stagedPath"]).exists()
        time.sleep(1.4)
        run_cmd([str(CLI), "gc"], env={"POROS_SPOOL_PROBE_ROOT": str(lc_root)})
        evicted_gone_after_grace = not Path(oldest_before["stagedPath"]).exists()
        assert run_cmd([str(CLI), "clear"], env={"POROS_SPOOL_PROBE_ROOT": str(lc_root)}).returncode == 0
        time.sleep(1.4)
        run_cmd([str(CLI), "gc"], env={"POROS_SPOOL_PROBE_ROOT": str(lc_root)})

        # Active drag pin
        assert run_cmd([str(CLI), "add", "--", str(lc_ok)], env={"POROS_SPOOL_PROBE_ROOT": str(lc_root)}).returncode == 0
        item2 = cli_json(["list", "--json"], lc_root)[0]
        sp2 = Path(item2["stagedPath"])
        assert run_cmd([str(CLI), "debug-drag-start", item2["id"]], env={"POROS_SPOOL_PROBE_ROOT": str(lc_root)}).returncode == 0
        assert run_cmd([str(CLI), "clear"], env={"POROS_SPOOL_PROBE_ROOT": str(lc_root)}).returncode == 0
        time.sleep(1.4)
        run_cmd([str(CLI), "gc"], env={"POROS_SPOOL_PROBE_ROOT": str(lc_root)})
        pinned_while_dragging = sp2.exists() and cli_json(["status", "--json"], lc_root)["physicalObjectDirs"] == 1
        assert run_cmd([str(CLI), "debug-drag-end", item2["id"]], env={"POROS_SPOOL_PROBE_ROOT": str(lc_root)}).returncode == 0
        run_cmd([str(CLI), "gc"], env={"POROS_SPOOL_PROBE_ROOT": str(lc_root)})
        pinned_during_post_drag_grace = sp2.exists()
        time.sleep(1.4)
        run_cmd([str(CLI), "gc"], env={"POROS_SPOOL_PROBE_ROOT": str(lc_root)})
        deleted_after_post_drag_grace = not sp2.exists()

        # 4e. CLI crash leaves staging orphan; GC sweeps it
        r_crash_cli = run_cmd([str(CLI), "add", "--", str(lc_ok)], env={"POROS_SPOOL_PROBE_ROOT": str(lc_root), "SPOOL_PROBE_CRASH_AFTER_STAGE": "1"})
        staging_before_gc = len(list((lc_root / "spool" / "staging").iterdir()))
        run_cmd([str(CLI), "gc"], env={"POROS_SPOOL_PROBE_ROOT": str(lc_root)})
        staging_after_gc = len(list((lc_root / "spool" / "staging").iterdir()))

        # 4f. GUI crash (SIGKILL) + unrelated sibling preservation on restart
        assert run_cmd([str(CLI), "add", "--", str(lc_ok)], env={"POROS_SPOOL_PROBE_ROOT": str(lc_root)}).returncode == 0
        sibling = lc_root / "keep-me.txt"
        sibling.write_text("unrelated-user-file\n")
        run_cmd(["pkill", "-9", "-x", "SpoolProbeGUI"])
        time.sleep(0.2)
        objects_after_sigkill = len(list((lc_root / "spool" / "objects").iterdir()))
        start_gui_direct(lc_root, clean_root=False)
        objects_after_restart = cli_json(["status", "--json"], lc_root)["physicalObjectDirs"]
        sibling_preserved = sibling.exists() and sibling.read_text() == "unrelated-user-file\n"
        stop_gui(lc_root)

        # 4g. Logical-byte quota (active + retired)
        q_file = lc_src / "q600k.bin"
        make_random_file(q_file, 600 * 1024)
        start_gui_direct(lc_root, extra_env={"SPOOL_PROBE_MAX_BYTES": str(1024 * 1024), "SPOOL_PROBE_RETENTION_MS": "1200"})
        assert run_cmd([str(CLI), "add", "--", str(q_file)], env={"POROS_SPOOL_PROBE_ROOT": str(lc_root)}).returncode == 0
        r_quota_active = run_cmd([str(CLI), "add", "--", str(q_file)], env={"POROS_SPOOL_PROBE_ROOT": str(lc_root)})
        assert run_cmd([str(CLI), "clear"], env={"POROS_SPOOL_PROBE_ROOT": str(lc_root)}).returncode == 0
        r_quota_retired = run_cmd([str(CLI), "add", "--", str(q_file)], env={"POROS_SPOOL_PROBE_ROOT": str(lc_root)})
        time.sleep(1.4)
        r_quota_after_gc = run_cmd([str(CLI), "add", "--", str(q_file)], env={"POROS_SPOOL_PROBE_ROOT": str(lc_root)})
        stop_gui(lc_root)

        # 4h. Real ENOSPC on tiny 4 MiB HFS+ DMG
        tiny_dmg = Path("/private/tmp/psp-tiny.dmg")
        tiny_mnt = Path("/private/tmp/pmnt-tiny")
        tiny_mnt.mkdir(parents=True, exist_ok=True)
        dmg_files.append(tiny_dmg)
        assert run_cmd(["hdiutil", "create", "-size", "4m", "-fs", "HFS+", "-volname", "PorosTiny", "-ov", str(tiny_dmg)]).returncode == 0
        assert run_cmd(["hdiutil", "attach", str(tiny_dmg), "-nobrowse", "-mountpoint", str(tiny_mnt)]).returncode == 0
        mounted_points.append(tiny_mnt)
        tiny_root = tiny_mnt / "r"
        tiny_root.mkdir(mode=0o700)
        # Fill disk leaving ~300 KiB free
        sv_tiny = os.statvfs(tiny_mnt)
        free_b = sv_tiny.f_bavail * sv_tiny.f_frsize
        if free_b > 350 * 1024:
            filler = tiny_mnt / "filler.bin"
            make_random_file(filler, free_b - 300 * 1024)
        big_1m = lc_src / "big1m.bin"
        make_random_file(big_1m, 1024 * 1024)
        start_gui_direct(tiny_root)
        r_enospc = run_cmd([str(CLI), "add", "--", str(big_1m)], env={"POROS_SPOOL_PROBE_ROOT": str(tiny_root)})
        st_enospc = cli_json(["status", "--json"], tiny_root)
        tiny_staging_left = len(list((tiny_root / "spool" / "staging").iterdir()))
        stop_gui(tiny_root)

        results["lifecycle"] = {
            "atomic_rollback": {
                "missing_exit": r_miss.returncode,
                "denied_exit": r_den.returncode,
                "dir_exit": r_dir.returncode,
                "shelf_count_after": st_atomic["count"],
                "physical_dirs_after": st_atomic["physicalObjectDirs"],
            },
            "concurrent_cold_4x": {
                "exits": conc_rcs,
                "admitted_count": st_conc["count"],
                "staging_leftovers": len(staging_leftovers),
            },
            "lost_ack": {
                "cli_exit": r_lost.returncode,
                "gui_count": st_lost["count"],
                "gui_physical_dirs": st_lost["physicalObjectDirs"],
            },
            "logical_vs_physical": {
                "count_immediately_after_remove": st_after_rem["count"],
                "retired_count_during_grace": st_after_rem["retiredCount"],
                "readable_during_grace": readable_during_grace,
                "count_after_grace": st_after_grace["count"],
                "physical_dirs_after_grace": st_after_grace["physicalObjectDirs"],
                "gone_after_grace": gone_after_grace,
                "eviction_21_active_count": st_evict["count"],
                "eviction_21_retired_count": st_evict["retiredCount"],
                "evicted_readable_during_grace": evicted_readable_during_grace,
                "evicted_gone_after_grace": evicted_gone_after_grace,
            },
            "active_drag_pin": {
                "pinned_while_dragging": pinned_while_dragging,
                "pinned_during_post_drag_grace": pinned_during_post_drag_grace,
                "deleted_after_post_drag_grace": deleted_after_post_drag_grace,
            },
            "cli_crash_recovery": {
                "crash_exit": r_crash_cli.returncode,
                "staging_before_gc": staging_before_gc,
                "staging_after_gc": staging_after_gc,
            },
            "gui_sigkill_recovery": {
                "objects_after_sigkill": objects_after_sigkill,
                "objects_after_restart": objects_after_restart,
                "unrelated_sibling_preserved": sibling_preserved,
            },
            "logical_quota": {
                "second_add_while_active_exit": r_quota_active.returncode,
                "add_while_retired_holds_quota_exit": r_quota_retired.returncode,
                "add_after_retention_expiry_exit": r_quota_after_gc.returncode,
            },
            "disk_exhaustion_enospc": {
                "cli_exit": r_enospc.returncode,
                "shelf_count_after": st_enospc["count"],
                "physical_dirs_after": st_enospc["physicalObjectDirs"],
                "staging_leftovers": tiny_staging_left,
            },
        }

        RESULTS_OUT.write_text(json.dumps(results, indent=2))
        print(json.dumps(results, indent=2))

    finally:
        stop_gui(default_root)
        for p in [Path("/private/tmp/psp-sec"), Path("/private/tmp/psp-perf"), Path("/private/tmp/psp-lc")]:
            shutil.rmtree(p, ignore_errors=True)
        for p in protected_files:
            if p.exists():
                p.unlink()
        for f in [Path("/private/tmp/psp-launchd-cat.txt"), Path("/private/tmp/psp-launchd-cli.txt")]:
            if f.exists():
                f.unlink()
        for mp in reversed(mounted_points):
            run_cmd(["hdiutil", "detach", str(mp), "-force"])
            if mp.exists():
                shutil.rmtree(mp, ignore_errors=True)
        for df in dmg_files:
            if df.exists():
                df.unlink()
        if tmp_work.exists():
            # Ensure no uchg remains before deleting
            run_cmd(["chflags", "-R", "nouchg", str(tmp_work)])
            shutil.rmtree(tmp_work, ignore_errors=True)


if __name__ == "__main__":
    main()
