#!/usr/bin/env python3
"""Repeat every CI-gated Godot headless trial and keep results outside Git."""

from __future__ import annotations

import argparse
import contextlib
import ctypes.util
import datetime as dt
import hashlib
import importlib.util
import json
import os
from pathlib import Path
import random
import re
import shutil
import signal
import subprocess
import sys
import tempfile
import threading
import time
from concurrent.futures import FIRST_COMPLETED, ThreadPoolExecutor, wait


ROOT = Path(__file__).resolve().parents[1]
TRIAL_TIMEOUT = 180
IMPORT_TIMEOUT = 600
SEED_IMPORT_TIMEOUT = 1200
DEFAULT_ROUNDS = 20
DEFAULT_BASELINE_ROUNDS = 3
DEFAULT_FLAKY_REPEATS = 30
DEFAULT_DATE_DAYS = 30
CAMPAIGN_HOURS = 10
MEMORY_PER_WORKER = 2 * 1024**3
MEMORY_RESERVE = 1024**3
OFFICIAL_RELEASE = "https://github.com/godotengine/godot/releases/download/4.8-stable"
ANSI = re.compile(r"\x1b\[[\d;]*m")


def load_gate():
    """Import the adjacent CI gate without changing its public test rules."""
    spec = importlib.util.spec_from_file_location("fishing_godot_gate", ROOT / "ci/godot_gate.py")
    if spec is None or spec.loader is None:
        raise RuntimeError("Could not load ci/godot_gate.py")
    gate = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(gate)
    return gate


def ensure_hashlib_file_digest():
    """Keep the gate's SHA verification usable on Python 3.10 hosts too."""
    if hasattr(hashlib, "file_digest"):
        return

    def file_digest(fileobj, digest):
        if isinstance(digest, str):
            digest = hashlib.new(digest)
        while block := fileobj.read(1024 * 1024):
            digest.update(block)
        return digest

    hashlib.file_digest = file_digest


class Results:
    def __init__(self, root):
        self.root = root
        self.path = root / "results.jsonl"
        self.lock = threading.Lock()

    def write(self, event):
        row = {"recorded_at": dt.datetime.now(dt.timezone.utc).isoformat(), **event}
        encoded = json.dumps(row, ensure_ascii=False, separators=(",", ":")) + "\n"
        with self.lock, self.path.open("a", encoding="utf-8") as stream:
            stream.write(encoded)
            stream.flush()
            os.fsync(stream.fileno())


def memory_available():
    try:
        for line in Path("/proc/meminfo").read_text().splitlines():
            if line.startswith("MemAvailable:"):
                return int(line.split()[1]) * 1024
    except (OSError, ValueError):
        pass
    return None


def worker_capacity(requested):
    cpus = os.cpu_count() or 1
    available = memory_available()
    if requested:
        cap = min(requested, cpus)
    elif available is None:
        cap = cpus
    else:
        cap = min(cpus, max(1, (available - MEMORY_RESERVE) // MEMORY_PER_WORKER))
    return max(1, cap)


def safe_name(value):
    return re.sub(r"[^A-Za-z0-9_.-]+", "_", value)


def tail(path, count=30):
    try:
        lines = path.read_text(encoding="utf-8", errors="replace").splitlines()
    except OSError:
        return []
    return [ANSI.sub("", line)[:1000] for line in lines[-count:]]


def kill_group(proc):
    if proc.poll() is None:
        try:
            os.killpg(proc.pid, signal.SIGKILL)
        except ProcessLookupError:
            pass
        proc.wait()


def run_child(command, project, env, limit, log_path, gate, deadline=None):
    """Run one CI-style child, retaining a bounded raw log and enforcing both clocks."""
    log_path.parent.mkdir(parents=True, exist_ok=True)
    started = time.monotonic()
    timed_out = False
    budget_cutoff = False
    too_large = False
    last_sync = started
    proc = None
    try:
        with log_path.open("xb", buffering=0) as log:
            proc = subprocess.Popen(command, cwd=project, env=env, stdout=log, stderr=subprocess.STDOUT,
                                    start_new_session=True)
            while proc.poll() is None:
                now = time.monotonic()
                if deadline is not None and now >= deadline:
                    budget_cutoff = True
                    kill_group(proc)
                    break
                if now - started >= limit:
                    timed_out = True
                    kill_group(proc)
                    break
                try:
                    if log_path.stat().st_size > gate.LOG_LIMIT:
                        too_large = True
                        kill_group(proc)
                        break
                except OSError:
                    pass
                if now - last_sync >= 30:
                    os.fsync(log.fileno())
                    last_sync = now
                time.sleep(0.25)
            if proc.poll() is None:
                kill_group(proc)
            os.fsync(log.fileno())
        elapsed = time.monotonic() - started
        if budget_cutoff:
            status, reason = "budget_cutoff", "10-hour parallel campaign deadline reached"
            return {"status": status, "reason": reason, "elapsed_seconds": elapsed, "returncode": proc.returncode}
        if timed_out:
            status, reason = "timeout", f"exceeded {limit}s CI timeout"
            return {"status": status, "reason": reason, "elapsed_seconds": elapsed, "returncode": proc.returncode}
        if too_large:
            status, reason = "fail", f"raw log exceeded CI limit ({gate.LOG_LIMIT} bytes)"
            return {"status": status, "reason": reason, "elapsed_seconds": elapsed, "returncode": proc.returncode}
        return {"status": "completed", "reason": None, "elapsed_seconds": elapsed, "returncode": proc.returncode}
    except OSError as exc:
        if proc is not None:
            kill_group(proc)
        return {"status": "fail", "reason": f"could not launch child: {exc}",
                "elapsed_seconds": time.monotonic() - started, "returncode": None}
    finally:
        if proc is not None and proc.poll() is None:
            kill_group(proc)


def classify(log_path, outcome, markers):
    if outcome["status"] != "completed":
        return outcome["status"], outcome["reason"], [], []
    text = log_path.read_text(encoding="utf-8", errors="replace") if log_path.exists() else ""
    errors = [line[:1000] for line in ANSI.sub("", text).splitlines() if "ERROR:" in line]
    missing = [marker for marker in markers if not re.search(marker, text)]
    if outcome["returncode"] or errors or missing:
        reasons = []
        if outcome["returncode"]:
            reasons.append(f"exit {outcome['returncode']}")
        if errors:
            reasons.append(f"{len(errors)} ERROR line(s)")
        if missing:
            reasons.append(f"missing {len(missing)} CI marker(s)")
        return "fail", "; ".join(reasons), errors, missing
    return "pass", None, [], []


class Campaign:
    def __init__(self, args, gate, results, root, archive, snapshot, seed, faketime_lib=None):
        self.args = args
        self.gate = gate
        self.results = results
        self.root = root
        self.archive = archive
        self.snapshot = snapshot
        self.seed = seed
        self.faketime_lib = faketime_lib

    def env(self, work, fake_date=None, data_home=None):
        env = self.gate.gate_env(work)
        if data_home is not None:
            env["XDG_DATA_HOME"] = str(data_home)
        if fake_date is not None:
            env["LD_PRELOAD"] = str(self.faketime_lib)
            env["FAKETIME"] = fake_date.strftime("%Y-%m-%d 12:00:00")
            env["FAKETIME_DONT_FAKE_MONOTONIC"] = "1"
        return env

    def record_process(self, *, phase, round_id, trial, mode, attempt, command, work, env,
                       timeout, markers=(), fake_date=None, deadline=None):
        label = "-".join(safe_name(str(value)) for value in (phase, round_id, trial or "setup", mode, attempt))
        log_path = self.root / "logs" / f"{label}.log"
        command = [str(part) for part in command]
        outcome = run_child(command, work / "fishing_3d", env, timeout, log_path, self.gate, deadline)
        status, reason, errors, missing = classify(log_path, outcome, markers)
        row = {
            "kind": "trial" if trial else "setup",
            "phase": phase,
            "round": round_id,
            "trial": trial,
            "mode": mode,
            "attempt": attempt,
            "seed": self.seed,
            "date": fake_date.isoformat() if fake_date else None,
            "status": status,
            "elapsed_seconds": round(outcome["elapsed_seconds"], 3),
            "timeout_seconds": timeout,
            "returncode": outcome["returncode"],
            "reason": reason or outcome.get("reason"),
            "ci_markers": list(markers),
            "missing_markers": missing,
            "error_lines": errors,
            "log_file": str(log_path),
        }
        if status in ("fail", "timeout"):
            row["last_log"] = tail(log_path)
        self.results.write(row)
        return row

    def bootstrap(self, work, phase, round_id, fake_date=None, deadline=None):
        with open(os.devnull, "w") as sink, contextlib.redirect_stdout(sink):
            self.gate.copy_project(work)
            self.gate.restore_snapshot(work, self.snapshot, self.gate.project_tree())
            self.gate.install(work, self.archive, templates=False)
        env = self.env(work, fake_date)
        engine = work / self.gate.ENGINE
        commands = [
            ("version", [engine, "--headless", "--audio-driver", "Dummy", "--version"],
             self.gate.VERSION_MARKER, TRIAL_TIMEOUT),
            ("import", [engine, "--headless", "--audio-driver", "Dummy", "--import"],
             None, IMPORT_TIMEOUT),
            ("main-scene", [engine, "--headless", "--audio-driver", "Dummy", "--quit-after", "5"],
             None, TRIAL_TIMEOUT),
        ]
        for mode, command, marker, timeout in commands:
            row = self.record_process(phase=phase, round_id=round_id, trial=None, mode=mode, attempt=1,
                                      command=command, work=work, env=env, timeout=timeout,
                                      markers=(marker,) if marker else (), fake_date=fake_date, deadline=deadline)
            if row["status"] in ("fail", "timeout", "budget_cutoff"):
                return False, env
        return True, env

    def prepare_snapshot(self):
        with tempfile.TemporaryDirectory(prefix="import-seed-", dir=self.root) as tmp:
            work = Path(tmp)
            with open(os.devnull, "w") as sink, contextlib.redirect_stdout(sink):
                self.gate.copy_project(work)
            project = work / "fishing_3d"
            original = {name: self.gate.file_sha(path) for name, path in self.gate.recipes(project).items()}
            with open(os.devnull, "w") as sink, contextlib.redirect_stdout(sink):
                self.gate.install(work, self.archive, templates=False)
            env = self.env(work)
            engine = work / self.gate.ENGINE
            for mode, command, limit, markers in (
                ("version", [engine, "--headless", "--audio-driver", "Dummy", "--version"],
                 TRIAL_TIMEOUT, (self.gate.VERSION_MARKER,)),
                ("import", [engine, "--headless", "--audio-driver", "Dummy", "--import"],
                 SEED_IMPORT_TIMEOUT, ()),
            ):
                row = self.record_process(phase="snapshot", round_id=1, trial=None, mode=mode, attempt=1,
                                          command=command, work=work, env=env, timeout=limit, markers=markers)
                if row["status"] != "pass":
                    return False
            with open(os.devnull, "w") as sink, contextlib.redirect_stdout(sink):
                self.gate.snapshot_import(work, self.snapshot, original, self.gate.project_tree())
        self.results.write({"kind": "phase", "phase": "snapshot", "status": "verified",
                            "directory": str(self.snapshot), "engine": self.gate.BUILD})
        return True

    def trial_order(self, trials, round_id):
        names = list(trials)
        special = self.gate.DECOR_NOTICE.removesuffix(".gd")
        names = [name for name in names if name != special]
        random.Random(self.seed + round_id * 104729).shuffle(names)
        if special in trials:
            names.append(special)
        return names

    def run_trial(self, *, work, env, phase, round_id, name, markers, mode="trial", attempt=1,
                  fake_date=None, deadline=None, data_home=None):
        trial_env = dict(env)
        if data_home is not None:
            trial_env["XDG_DATA_HOME"] = str(data_home)
        command = [work / self.gate.ENGINE, "--headless", "--audio-driver", "Dummy",
                   "--script", f"tests/{name}.gd"]
        if mode.startswith("notice-"):
            phase_arg = mode.removeprefix("notice-")
            notice_home = data_home or (work / "aquarium-read-only-qa-gate")
            trial_env["XDG_DATA_HOME"] = str(notice_home)
            app_data = notice_home / "godot/app_userdata/Evening Angler"
            command += ["--", phase_arg, str(app_data)]
            checks = 58 if phase_arg == "seed" else 54
            markers = (rf"(?m)^AQUARIUM_DECOR_BACKUP_NOTICE {phase_arg} pid=\d+ checks={checks} failures=0 ",)
        return self.record_process(phase=phase, round_id=round_id, trial=name, mode=mode, attempt=attempt,
                                   command=command, work=work, env=trial_env, timeout=TRIAL_TIMEOUT,
                                   markers=markers, fake_date=fake_date, deadline=deadline)

    def run_notice_phases(self, work, env, phase, round_id, fake_date=None, deadline=None):
        name = self.gate.DECOR_NOTICE.removesuffix(".gd")
        notice_home = work / "aquarium-read-only-qa-gate"
        statuses = []
        for notice_mode in ("notice-seed", "notice-reopen"):
            statuses.append(self.run_trial(work=work, env=env, phase=phase, round_id=round_id,
                                           name=name, markers=(), mode=notice_mode,
                                           fake_date=fake_date, deadline=deadline, data_home=notice_home))
            if statuses[-1]["status"] == "budget_cutoff":
                break
        return statuses

    def round(self, phase, round_id, fake_date=None, deadline=None):
        with tempfile.TemporaryDirectory(prefix=f"{phase}-{round_id:03d}-", dir=self.root) as tmp:
            work = Path(tmp)
            ok, env = self.bootstrap(work, phase, round_id, fake_date, deadline)
            if not ok:
                return "infra_or_budget"
            trials = self.gate.select_checks(work / "fishing_3d")
            for name in self.trial_order(trials, round_id):
                row = self.run_trial(work=work, env=env, phase=phase, round_id=round_id,
                                     name=name, markers=trials[name], fake_date=fake_date, deadline=deadline)
                if row["status"] == "budget_cutoff":
                    return "budget_cutoff"
            if phase != "isolated":
                for row in self.run_notice_phases(work, env, phase, round_id, fake_date, deadline):
                    if row["status"] == "budget_cutoff":
                        return "budget_cutoff"
            return "completed"


def release_archive(gate, root):
    name = gate.ENGINE + ".zip"
    destination = root / name
    url = f"{OFFICIAL_RELEASE}/{name}"
    subprocess.run(["curl", "-q", "-fsSL", "--proto", "=https", "--proto-redir", "=https",
                    "--retry", "2", "--max-time", "480", "--retry-max-time", "540",
                    "-o", str(destination), url], check=True, timeout=600)
    expected = gate.PINS[name]
    with destination.open("rb") as stream:
        actual = hashlib.file_digest(stream, "sha512").hexdigest()
    if actual != expected:
        destination.unlink(missing_ok=True)
        raise RuntimeError(f"SHA-512 mismatch for the official Godot 4.8 release: {actual}")
    return destination.parent, actual


def parallel_rounds(campaign, count, workers, deadline):
    completed = 0
    first_round = campaign.args.baseline_rounds + 1
    next_round = first_round
    futures = set()
    with ThreadPoolExecutor(max_workers=workers) as pool:
        while next_round < first_round + count or futures:
            while next_round < first_round + count and len(futures) < workers and time.monotonic() < deadline:
                available = memory_available()
                if available is not None and available < MEMORY_RESERVE:
                    time.sleep(5)
                    continue
                futures.add(pool.submit(campaign.round, "parallel", next_round, None, deadline))
                next_round += 1
            if not futures:
                break
            done, futures = wait(futures, timeout=30, return_when=FIRST_COMPLETED)
            for future in done:
                try:
                    result = future.result()
                except Exception as exc:
                    result = f"runner_error:{type(exc).__name__}:{exc}"
                    campaign.results.write({"kind": "round", "phase": "parallel", "status": "runner_error",
                                           "reason": result})
                completed += 1
                print(f"PARALLEL_ROUND_DONE completed={completed} result={result}", flush=True)
            if time.monotonic() >= deadline:
                break
    return completed, next_round - first_round


def bootstrap_isolated(campaign, key, phase):
    """Prepare one clean imported project for serial 30-run reproduction."""
    name, mode = key
    tmp = tempfile.mkdtemp(prefix=f"isolated-{safe_name(name)}-", dir=campaign.root)
    work = Path(tmp)
    ok, env = campaign.bootstrap(work, phase, name, None, None)
    if not ok:
        shutil.rmtree(work, ignore_errors=True)
        return None
    return work, env


def isolated_reruns(campaign, failures):
    for name, mode in sorted(failures):
        prepared = bootstrap_isolated(campaign, (name, mode), "flaky-isolation")
        if prepared is None:
            continue
        work, env = prepared
        notice = mode.startswith("notice-")
        try:
            for attempt in range(1, campaign.args.flaky_repeats + 1):
                attempt_home = campaign.root / "isolated-homes" / f"{safe_name(name)}-{safe_name(mode)}-{attempt:02d}"
                attempt_home.mkdir(parents=True, exist_ok=False)
                local_env = dict(env)
                local_env["HOME"] = str(attempt_home)
                local_env["XDG_DATA_HOME"] = str(attempt_home / "data")
                if notice:
                    notice_home = attempt_home / "notice-data"
                    for step in ("notice-seed", "notice-reopen"):
                        campaign.run_trial(work=work, env=local_env, phase="flaky-isolation", round_id=name,
                                           name=name, markers=(), mode=step, attempt=attempt,
                                           data_home=notice_home)
                else:
                    markers = campaign.gate.select_checks(work / "fishing_3d")[name]
                    campaign.run_trial(work=work, env=local_env, phase="flaky-isolation", round_id=name,
                                       name=name, markers=markers, mode="trial", attempt=attempt)
        finally:
            shutil.rmtree(work, ignore_errors=True)


def discover_faketime(explicit):
    candidates = [Path(explicit)] if explicit else []
    found = ctypes.util.find_library("faketime")
    if found and Path(found).is_file():
        candidates.append(Path(found))
    candidates.extend(Path(p) for p in (
        "/usr/lib/x86_64-linux-gnu/faketime/libfaketime.so.1",
        "/usr/lib64/faketime/libfaketime.so.1",
        "/usr/lib/faketime/libfaketime.so.1",
        "/usr/local/lib/faketime/libfaketime.so.1",
    ))
    return next((p.resolve() for p in candidates if p.is_file()), None)


def summary(results_path, output_path):
    rows = [json.loads(line) for line in results_path.read_text(encoding="utf-8").splitlines() if line.strip()]
    trials = [row for row in rows if row.get("kind") == "trial"]
    stats = {}
    for row in trials:
        key = f"{row.get('trial')}:{row.get('mode')}"
        item = stats.setdefault(key, {"trial": row.get("trial"), "mode": row.get("mode"), "runs": 0,
                                      "failures": 0, "passes": 0, "timeouts": 0,
                                      "max_seconds": 0.0, "slowest_phase": None})
        if row["status"] in ("pass", "fail", "timeout"):
            item["runs"] += 1
        if row["status"] in ("fail", "timeout"):
            item["failures"] += 1
        if row["status"] == "pass":
            item["passes"] += 1
        if row["status"] == "timeout":
            item["timeouts"] += 1
        if row.get("elapsed_seconds", 0) > item["max_seconds"]:
            item["max_seconds"] = row["elapsed_seconds"]
            item["slowest_phase"] = row.get("phase")
    durations = sorted(trials, key=lambda row: row.get("elapsed_seconds", 0), reverse=True)
    result = {
        "records": len(rows),
        "trials": len(trials),
        "by_trial_and_mode": sorted(stats.values(), key=lambda item: (item["trial"], item["mode"])),
        "slowest_20": [{key: row.get(key) for key in ("phase", "round", "trial", "mode", "status", "elapsed_seconds", "date")}
                       for row in durations[:20]],
        "campaign_events": [row for row in rows if row.get("kind") != "trial"],
        "failed_trials": [row for row in trials if row.get("status") in ("fail", "timeout")],
        "date_trials": [row for row in trials if row.get("date")],
    }
    output_path.write_text(json.dumps(result, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output-parent", type=Path, default=Path(tempfile.gettempdir()),
                        help="Parent directory for a new per-execution temporary result folder")
    parser.add_argument("--rounds", type=int, default=DEFAULT_ROUNDS,
                        help="Total full-suite rounds, including the sequential baseline")
    parser.add_argument("--baseline-rounds", type=int, default=DEFAULT_BASELINE_ROUNDS)
    parser.add_argument("--time-limit-hours", type=float, default=CAMPAIGN_HOURS,
                        help="Hard limit for the parallel full-suite phase")
    parser.add_argument("--flaky-repeats", type=int, default=DEFAULT_FLAKY_REPEATS)
    parser.add_argument("--date-days", type=int, default=DEFAULT_DATE_DAYS,
                        help="Sequential full-suite runs over consecutive child-process dates")
    parser.add_argument("--workers", type=int, default=0, help="Parallel round workers; 0 selects from CPU/RAM")
    parser.add_argument("--seed", type=int, help="Base shuffle seed (generated when omitted)")
    parser.add_argument("--faketime-lib", type=Path, help="Path to libfaketime.so.1 for the date phase")
    args = parser.parse_args()
    if args.rounds < 1 or args.baseline_rounds < 1 or args.baseline_rounds > args.rounds:
        parser.error("rounds must be >= baseline-rounds >= 1")
    if args.time_limit_hours <= 0 or args.flaky_repeats < 0 or args.date_days < 0 or args.workers < 0:
        parser.error("time, worker and repeat counts must be positive (date-days/flaky-repeats may be zero)")
    if not sys.platform.startswith("linux"):
        parser.error("this runner targets the Linux CI environment")

    ensure_hashlib_file_digest()
    gate = load_gate()
    args.output_parent.mkdir(parents=True, exist_ok=True)
    root = Path(tempfile.mkdtemp(prefix="fishing-repeat-", dir=args.output_parent)).resolve()
    results = Results(root)
    seed = args.seed if args.seed is not None else time.time_ns()
    workers = worker_capacity(args.workers)
    results.write({"kind": "metadata", "root": str(root), "seed": seed, "godot_build": gate.BUILD,
                   "official_release": OFFICIAL_RELEASE, "trial_timeout_seconds": TRIAL_TIMEOUT,
                   "rounds_total": args.rounds, "baseline_rounds": args.baseline_rounds,
                   "parallel_hours": args.time_limit_hours, "parallel_workers": workers,
                   "cpu_count": os.cpu_count(), "memory_available_bytes": memory_available(),
                   "started_at": dt.datetime.now(dt.timezone.utc).isoformat()})
    print(f"RESULTS_DIR={root}", flush=True)

    try:
        archive, engine_sha = release_archive(gate, root)
        results.write({"kind": "engine", "status": "verified", "asset": gate.ENGINE + ".zip",
                       "source": f"{OFFICIAL_RELEASE}/{gate.ENGINE}.zip", "sha512": engine_sha})
        faketime_lib = discover_faketime(args.faketime_lib)
        results.write({"kind": "date_tool", "status": "available" if faketime_lib else "unavailable",
                       "library": str(faketime_lib) if faketime_lib else None,
                       "reason": None if faketime_lib else "libfaketime.so.1 was not found"})
        snapshot = root / "gate-import-v2"
        campaign = Campaign(args, gate, results, root, archive, snapshot, seed, faketime_lib)
        if not campaign.prepare_snapshot():
            raise RuntimeError(f"Could not prepare the CI-style import snapshot (see {results.path})")
        for round_id in range(1, args.baseline_rounds + 1):
            outcome = campaign.round("baseline", round_id)
            print(f"BASELINE_ROUND_DONE round={round_id}/{args.baseline_rounds} result={outcome}", flush=True)

        parallel_count = max(0, args.rounds - args.baseline_rounds)
        if parallel_count:
            started = time.monotonic()
            deadline = started + args.time_limit_hours * 3600
            done, submitted = parallel_rounds(campaign, parallel_count, workers, deadline)
            results.write({"kind": "phase", "phase": "parallel", "status": "finished",
                           "rounds_requested": parallel_count, "rounds_started": submitted,
                           "rounds_finished": done, "time_limit_hours": args.time_limit_hours,
                           "elapsed_seconds": round(time.monotonic() - started, 2)})

        relevant = [json.loads(line) for line in results.path.read_text(encoding="utf-8").splitlines()]
        failures = {(row["trial"], row["mode"]) for row in relevant
                    if row.get("phase") in ("baseline", "parallel") and row.get("kind") == "trial"
                    and row.get("status") in ("fail", "timeout")}
        if failures and args.flaky_repeats:
            isolated_reruns(campaign, failures)
        elif not failures:
            results.write({"kind": "phase", "phase": "flaky-isolation", "status": "not_needed",
                           "reason": "no failed trial in baseline or parallel full-suite rounds"})

        if args.date_days:
            if not faketime_lib:
                results.write({"kind": "phase", "phase": "date", "status": "unavailable",
                               "requested_days": args.date_days,
                               "reason": "libfaketime.so.1 was not found; no host clock changes were made"})
            else:
                first_day = dt.date.today() - dt.timedelta(days=args.date_days - 1)
                for index in range(args.date_days):
                    day = first_day + dt.timedelta(days=index)
                    outcome = campaign.round("date", index + 1,
                                             dt.datetime.combine(day, dt.time(12, 0)))
                    print(f"DATE_ROUND_DONE day={day.isoformat()} result={outcome}", flush=True)
        result = summary(results.path, root / "summary.json")
        failures_count = sum(row["failures"] for row in result["by_trial_and_mode"])
        print(f"RUN_COMPLETE trial_runs={result['trials']} failures={failures_count} results={results.path} summary={root / 'summary.json'}",
              flush=True)
        return 0
    except Exception as exc:
        results.write({"kind": "fatal", "status": "aborted", "reason": f"{type(exc).__name__}: {exc}"})
        summary(results.path, root / "summary.json")
        print(f"RUN_ABORTED reason={type(exc).__name__}:{exc} results={results.path}", flush=True)
        return 2


if __name__ == "__main__":
    raise SystemExit(main())
