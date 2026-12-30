#!/usr/bin/env python3
"""Reproducible production benchmark and staging check for build/poros + build/Poros.app."""
import hashlib
import json
import os
import shutil
import statistics
import subprocess
import time
from pathlib import Path

REPO = Path(__file__).resolve().parents[1]
CLI = REPO / "build/poros"
APP_BIN = REPO / "build/Poros.app/Contents/MacOS/Poros"


def run_cmd(cmd, check=True):
    return subprocess.run(cmd, capture_output=True, check=check)


def stop_gui():
    subprocess.run(["pkill", "-x", "Poros"], capture_output=True)
    for _ in range(40):
        if subprocess.run(["pgrep", "-x", "Poros"], capture_output=True).returncode != 0:
            break
        time.sleep(0.05)
    time.sleep(0.25)


def gui_pid():
    res = subprocess.run(["pgrep", "-x", "Poros"], capture_output=True)
    if res.returncode != 0:
        return None
    return int(res.stdout.decode().strip().splitlines()[0])


def summarize_ms(values_ns):
    ms = sorted(v / 1e6 for v in values_ns)
    p95_idx = min(len(ms) - 1, max(0, int(0.95 * (len(ms) - 1) + 0.999)))
    return {
        "n": len(ms),
        "min_ms": round(ms[0], 3),
        "median_ms": round(statistics.median(ms), 3),
        "p95_ms": round(ms[p95_idx], 3),
        "max_ms": round(ms[-1], 3),
    }


def make_random_file(path: Path, size_bytes: int):
    chunk = os.urandom(min(size_bytes, 1024 * 1024))
    written = 0
    with open(path, "wb") as f:
        while written < size_bytes:
            n = min(len(chunk), size_bytes - written)
            f.write(chunk[:n])
            written += n


def sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    with open(path, "rb") as f:
        while True:
            chunk = f.read(262144)
            if not chunk:
                break
            h.update(chunk)
    return h.hexdigest()


def time_l_peak_rss(cmd):
    res = subprocess.run(["/usr/bin/time", "-l"] + cmd, capture_output=True, check=True)
    for line in res.stderr.decode().splitlines():
        if "maximum resident set size" in line:
            return int(line.strip().split()[0])
    return None


def main():
    stop_gui()
    temp_root = Path(run_cmd(["getconf", "DARWIN_USER_TEMP_DIR"]).stdout.decode().strip()) / "poros"
    objects_dir = temp_root / "spool/objects"
    work = Path("/private/tmp/poros-prod-bench")
    if work.exists():
        shutil.rmtree(work)
    work.mkdir(parents=True)

    protected = [
        Path.home() / "Desktop/poros-prod-bench-desktop.txt",
        Path.home() / "Documents/poros-prod-bench-documents.txt",
        Path.home() / "Downloads/poros-prod-bench-downloads.txt",
    ]
    dmg_path = Path("/private/tmp/poros-prod-exdev.dmg")
    dmg_mnt = Path("/private/tmp/poros-prod-exdev-mnt")
    results = {}

    try:
        # 1. Cold-start 1 MiB add (n=3)
        f1m = work / "cold_1m.bin"
        make_random_file(f1m, 1024 * 1024)
        cold_ns = []
        for _ in range(3):
            stop_gui()
            t0 = time.perf_counter_ns()
            r = run_cmd([str(CLI), "add", "--", str(f1m)], check=False)
            t1 = time.perf_counter_ns()
            assert r.returncode == 0, r.stderr.decode()
            cold_ns.append(t1 - t0)
        results["cold_start_1MiB"] = summarize_ms(cold_ns)
        run_cmd([str(CLI), "clear"])

        # 2. Single-file warm add (4 KiB, 1 MiB, 10 MiB, 100 MiB)
        single = {}
        for label, sz, iters in [
            ("4KiB", 4 * 1024, 15),
            ("1MiB", 1024 * 1024, 15),
            ("10MiB", 10 * 1024 * 1024, 10),
            ("100MiB", 100 * 1024 * 1024, 5),
        ]:
            fp = work / f"f_{label}.bin"
            make_random_file(fp, sz)
            times = []
            for _ in range(iters):
                t0 = time.perf_counter_ns()
                run_cmd([str(CLI), "add", "--", str(fp)])
                t1 = time.perf_counter_ns()
                times.append(t1 - t0)
                run_cmd([str(CLI), "clear"])
            single[label] = summarize_ms(times)
        results["single_file_warm_add"] = single

        # 3. Multi-file batch warm add (1, 5, 10, 20, 40 x 1 MiB)
        stop_gui()
        run_cmd([str(CLI), "show"])
        bdir = work / "batch"
        bdir.mkdir()
        batch_files = []
        for i in range(40):
            bf = bdir / f"b_{i:02d}.bin"
            make_random_file(bf, 1024 * 1024)
            batch_files.append(str(bf))

        batch = {}
        for count in [1, 5, 10, 20, 40]:
            subset = batch_files[:count]
            times = []
            for _ in range(5):
                t0 = time.perf_counter_ns()
                run_cmd([str(CLI), "add", "--"] + subset)
                t1 = time.perf_counter_ns()
                times.append(t1 - t0)
                run_cmd([str(CLI), "clear"])
            batch[str(count)] = summarize_ms(times)
        results["batch_1MiB_warm_add"] = batch

        # 4. Memory usage (GUI idle vs 40x 1 MiB, CLI peak RSS on 100 MiB clone)
        stop_gui()
        run_cmd([str(CLI), "show"])
        pid = gui_pid()
        assert pid is not None
        idle_rss_kb = int(run_cmd(["ps", "-o", "rss=", "-p", str(pid)]).stdout.decode().strip())
        run_cmd([str(CLI), "add", "--"] + batch_files)
        loaded_rss_kb = int(run_cmd(["ps", "-o", "rss=", "-p", str(pid)]).stdout.decode().strip())
        run_cmd([str(CLI), "clear"])
        cli_rss_100m = time_l_peak_rss([str(CLI), "add", "--", str(work / "f_100MiB.bin")])
        run_cmd([str(CLI), "clear"])
        results["memory"] = {
            "gui_idle_rss_kb": idle_rss_kb,
            "gui_40_items_rss_kb": loaded_rss_kb,
            "cli_100MiB_clone_peak_rss_bytes": cli_rss_100m,
        }

        # 5. Protected folders (Desktop, Documents, Downloads) with SHA-256 verification
        stop_gui()
        expected = {}
        for p in protected:
            p.write_bytes(f"poros-prod-bench-{p.name}\n".encode())
            expected[p.name] = sha256_file(p)
        run_cmd([str(CLI), "add", "--"] + [str(p) for p in protected])
        listed = json.loads(run_cmd([str(CLI), "list", "--json"]).stdout.decode())
        assert len(listed) == 3
        prot_results = []
        for entry in listed:
            obj_file = objects_dir / entry["id"] / entry["name"]
            assert obj_file.exists(), f"Missing staged object {obj_file}"
            digest = sha256_file(obj_file)
            assert digest == expected[entry["name"]]
            st = os.lstat(obj_file)
            prot_results.append({
                "name": entry["name"],
                "method": entry["method"],
                "size": entry["size"],
                "mode": oct(st.st_mode & 0o777),
                "nlink": st.st_nlink,
                "sha256_match": digest == expected[entry["name"]],
            })
        results["protected_folders"] = prot_results
        run_cmd([str(CLI), "clear"])

        # 6. Cross-volume EXDEV copy fallback (APFS DMG -> main DARWIN_USER_TEMP_DIR spool)
        dmg_mnt.mkdir(parents=True, exist_ok=True)
        run_cmd(["hdiutil", "create", "-size", "32m", "-fs", "APFS", "-volname", "PorosBench", "-ov", str(dmg_path)])
        run_cmd(["hdiutil", "attach", str(dmg_path), "-nobrowse", "-mountpoint", str(dmg_mnt)])
        exdev_src = dmg_mnt / "exdev_10m.bin"
        make_random_file(exdev_src, 10 * 1024 * 1024)
        exdev_hash = sha256_file(exdev_src)
        exdev_times = []
        for _ in range(5):
            t0 = time.perf_counter_ns()
            run_cmd([str(CLI), "add", "--", str(exdev_src)])
            t1 = time.perf_counter_ns()
            exdev_times.append(t1 - t0)
            entry = json.loads(run_cmd([str(CLI), "list", "--json"]).stdout.decode())[0]
            assert entry["method"] == "copy"
            assert sha256_file(objects_dir / entry["id"] / entry["name"]) == exdev_hash
            run_cmd([str(CLI), "clear"])
        results["exdev_10MiB_copy_warm_add"] = summarize_ms(exdev_times)

        print(json.dumps(results, indent=2))
    finally:
        stop_gui()
        if dmg_mnt.exists():
            subprocess.run(["hdiutil", "detach", str(dmg_mnt), "-force"], capture_output=True)
            shutil.rmtree(dmg_mnt, ignore_errors=True)
        if dmg_path.exists():
            dmg_path.unlink()
        for p in protected:
            if p.exists():
                p.unlink()
        if work.exists():
            shutil.rmtree(work, ignore_errors=True)


if __name__ == "__main__":
    main()
