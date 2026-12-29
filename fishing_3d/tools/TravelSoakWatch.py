#!/usr/bin/env python3
"""Run isolated seeded TravelSoak.gd workers and summarize their CSV/logs."""

from __future__ import annotations

import argparse
import csv
from collections import Counter, defaultdict
from datetime import datetime, timezone
import json
import math
import os
from pathlib import Path
import re
import signal
import shutil
import statistics
import subprocess
import sys
import tempfile
import time

MIB = 1024 * 1024
ERROR_LINE = re.compile(r"^\s*(?:SCRIPT ERROR|ERROR|Parse Error|Failed to load resource):\s*(.*)$")


def memory_bytes() -> tuple[int, int]:
    values = {}
    for line in Path("/proc/meminfo").read_text().splitlines():
        key, _, rest = line.partition(":")
        parts = rest.split()
        if parts and parts[0].isdigit():
            values[key] = int(parts[0]) * 1024
    total = values.get("MemTotal", 0)
    available = values.get("MemAvailable", values.get("MemFree", 0))
    groups = Path("/proc/self/cgroup").read_text().splitlines()
    candidates = [Path("/sys/fs/cgroup")]
    for group in groups:
        _, controllers, path = group.split(":", 2)
        if controllers in ("", "memory"):
            candidates.extend((Path("/sys/fs/cgroup") / path.lstrip("/"),
                               Path("/sys/fs/cgroup/memory") / path.lstrip("/")))
    limits = []
    usages = []
    for folder in candidates:
        for limit_name, usage_name in (("memory.max", "memory.current"),
                                       ("memory.limit_in_bytes", "memory.usage_in_bytes")):
            try:
                raw_limit = (folder / limit_name).read_text().strip()
                raw_usage = (folder / usage_name).read_text().strip()
                if raw_limit != "max":
                    limit = int(raw_limit)
                    if 0 < limit < (1 << 60):
                        limits.append(limit)
                        usages.append(int(raw_usage))
            except (OSError, ValueError):
                continue
    if limits:
        at = min(range(len(limits)), key=limits.__getitem__)
        total = min(total, limits[at]) if total else limits[at]
        available = min(available, max(0, limits[at] - usages[at]))
    return total, available


def process_rss(pid: int) -> int:
    try:
        for line in Path(f"/proc/{pid}/status").read_text().splitlines():
            if line.startswith("VmRSS:"):
                return int(line.split()[1]) * 1024
    except (OSError, ValueError):
        pass
    return 0


def load_status(path: Path) -> dict:
    try:
        return json.loads(path.read_text())
    except (OSError, json.JSONDecodeError):
        return {}


def terminate(proc: subprocess.Popen) -> None:
    if proc.poll() is not None:
        return
    proc.terminate()
    try:
        proc.wait(timeout=5)
    except subprocess.TimeoutExpired:
        proc.kill()
        proc.wait(timeout=5)


def last_lines(source: Path, count: int = 100) -> list[str]:
    try:
        with source.open("rb") as stream:
            stream.seek(0, os.SEEK_END)
            size = stream.tell()
            stream.seek(max(0, size - 128 * 1024))
            return stream.read().decode("utf-8", errors="replace").splitlines()[-count:]
    except OSError:
        return []


def write_incident(out: Path, event: dict, log: Path) -> None:
    incident_dir = out / "incidents"
    incident_dir.mkdir(parents=True, exist_ok=True)
    seed = event["seed"]
    stem = f"seed-{seed:06d}"
    (incident_dir / f"{stem}.json").write_text(json.dumps(event, ensure_ascii=False, indent=2) + "\n")
    tail = last_lines(log)
    (incident_dir / f"{stem}-last100.log").write_text("\n".join(tail) + ("\n" if tail else ""))


def remove_worker_temp(status: dict) -> None:
    raw = status.get("temp_dir")
    if not raw:
        return
    base = Path(tempfile.gettempdir()).resolve()
    candidate = Path(raw).resolve()
    if candidate.parent == base and candidate.name.startswith("travel-soak-"):
        shutil.rmtree(candidate, ignore_errors=True)


def append_hang_row(path: Path, status: dict, seed: int, elapsed: float) -> None:
    metrics = status.get("last_metrics") or {}
    row = {
        "seed": seed,
        "trip": int(status.get("trip", 0)),
        "map": status.get("target_map") or status.get("map") or "unknown",
        "elapsed_seconds": f"{elapsed:.3f}",
        "static_memory_bytes": int(metrics.get("static_memory_bytes", 0)),
        "node_count": int(metrics.get("node_count", 0)),
        "orphan_node_count": int(metrics.get("orphan_node_count", 0)),
        "resource_count": int(metrics.get("resource_count", 0)),
        "map_visit": int(status.get("map_visit", 1)),
        "unique_maps_seen": int(status.get("unique_maps_seen", 0)),
        "total_maps": int(status.get("total_maps", 0)),
        "status": "HANG",
    }
    with path.open("a", newline="", encoding="utf-8") as stream:
        csv.DictWriter(stream, fieldnames=row.keys()).writerow(row)


def record_worker_end(worker: dict, events: list[dict], out: Path,
                      reason: str, returncode: int | None, status: dict) -> None:
    proc = worker["proc"]
    proc.wait()
    worker["log_stream"].close()
    remove_worker_temp(status)
    event = {
        "seed": worker["seed"],
        "reason": reason,
        "exit_code": returncode,
        "status": status,
        "started_utc": worker["started_utc"],
        "finished_utc": datetime.now(timezone.utc).isoformat(),
        "log": str(worker["log_path"]),
    }
    events.append(event)
    if reason not in ("completed", "duration_deadline"):
        write_incident(out, event, worker["log_path"])


def slope_per_hundred(values: list[float]) -> float | None:
    if len(values) < 3:
        return None
    xs = list(range(1, len(values)))
    ys = values[1:]
    mean_x = statistics.mean(xs)
    mean_y = statistics.mean(ys)
    denominator = sum((x - mean_x) ** 2 for x in xs)
    if denominator == 0:
        return None
    return 100 * sum((x - mean_x) * (y - mean_y) for x, y in zip(xs, ys)) / denominator


def format_value(value: float | None, scale: float = 1.0, suffix: str = "") -> str:
    return "n/a" if value is None else f"{value / scale:+.2f}{suffix}"


def analyze(out: Path, metadata: dict, events: list[dict]) -> str:
    rows = []
    for path in sorted(out.glob("seed-*.csv")):
        with path.open(newline="", encoding="utf-8") as stream:
            rows.extend(dict(row) for row in csv.DictReader(stream))
    successful = [row for row in rows if row.get("status") == "OK"]
    errors = Counter()
    for path in sorted(out.glob("seed-*.log")):
        try:
            with path.open(encoding="utf-8", errors="replace") as stream:
                for line in stream:
                    match = ERROR_LINE.match(line.rstrip())
                    if match:
                        phrase = re.sub(r"\s+at:\s.*$", "", match.group(1)).strip()
                        phrase = re.sub(r"\s+\(res://[^)]*\)$", "", phrase)
                        if phrase:
                            errors[phrase] += 1
        except OSError:
            continue
    by_map = defaultdict(list)
    for row in successful:
        by_map[row["map"]].append(row)
    expected_maps = max((int(row.get("total_maps", 0)) for row in successful), default=0)
    hang_events = [e for e in events if e["reason"] == "HANG"]
    crashes = [e for e in events if e["reason"] == "game_crash"]
    memory_kills = [e for e in events if e["reason"] == "resource_or_external_kill"]
    harness_errors = [e for e in events if e["reason"] in ("startup_timeout", "idle_timeout", "early_exit")]
    lines = [
        "# Travel soak run summary",
        "",
        f"- Window: {metadata['started_utc']} — {metadata['finished_utc']}",
        f"- Godot: {metadata['godot_version']}",
        f"- Seeds started / workers peak: {metadata['seeds_started']} / {metadata['workers_peak']}",
        f"- Moves recorded: {len(rows)} total; {len(successful)} completed",
        f"- Map coverage: {len(by_map)} / {expected_maps} places",
        f"- HANG: {len(hang_events)} ({', '.join(str(e['seed']) for e in hang_events) or 'none'})",
        f"- Abnormal game exits: {len(crashes)} ({', '.join(str(e['seed']) for e in crashes) or 'none'})",
        f"- SIGKILL/resource terminations (excluded from game crashes): {len(memory_kills)}",
        f"- Startup/idle harness timeouts: {len(harness_errors)}",
        f"- Run output: `{out}` (CSV and logs are intentionally untracked)",
        "",
        "## Godot error phrases",
    ]
    if errors:
        lines.extend(f"- `{phrase}` — {count}" for phrase, count in errors.most_common())
    else:
        lines.append("- None captured.")
    lines += [
        "",
        "## Per-map memory and node trends",
        "",
        "First-visit cache use is separated from fully warmed revisits: later medians and slopes use only visits after all places have been loaded, per 100 revisits.",
        "",
        "| Map | Visits | Static memory first / warm median (MiB) | Memory slope (MiB/100) | Nodes first / warm median | Node slope (/100) | Orphans slope (/100) | Resources slope (/100) |",
        "|---|---:|---:|---:|---:|---:|---:|---:|",
    ]
    for map_id in sorted(by_map):
        samples = by_map[map_id]
        first = [row for row in samples if int(row.get("map_visit", 0)) == 1]
        warmed = [row for row in samples
                  if int(row.get("total_maps", 0)) > 0
                  and int(row.get("unique_maps_seen", 0)) == int(row.get("total_maps", 0))
                  and int(row.get("map_visit", 0)) > 1]
        memory_first = [float(row["static_memory_bytes"]) for row in first]
        memory_warm = [float(row["static_memory_bytes"]) for row in warmed]
        nodes_first = [float(row["node_count"]) for row in first]
        nodes_warm = [float(row["node_count"]) for row in warmed]

        def warm_slope(field: str) -> float | None:
            slopes = []
            seeds = {int(row["seed"]) for row in warmed}
            for seed in seeds:
                series = [float(row[field]) for row in sorted(warmed, key=lambda row: int(row["trip"]))
                          if int(row["seed"]) == seed]
                slope = slope_per_hundred(series)
                if slope is not None:
                    slopes.append(slope)
            return statistics.mean(slopes) if slopes else None

        first_later_memory = f"{statistics.median(memory_first) / MIB:.1f} / {statistics.median(memory_warm) / MIB:.1f}" if memory_first and memory_warm else f"{statistics.median(memory_first) / MIB:.1f} / n/a" if memory_first else "n/a"
        first_later_nodes = f"{statistics.median(nodes_first):.0f} / {statistics.median(nodes_warm):.0f}" if nodes_first and nodes_warm else f"{statistics.median(nodes_first):.0f} / n/a" if nodes_first else "n/a"
        lines.append("| %s | %d | %s | %s | %s | %s | %s | %s |" % (
            map_id, len(samples), first_later_memory,
            format_value(warm_slope("static_memory_bytes"), MIB), first_later_nodes,
            format_value(warm_slope("node_count")),
            format_value(warm_slope("orphan_node_count")),
            format_value(warm_slope("resource_count")),
        ))
    if not by_map:
        lines.append("| No completed map visits | 0 | n/a | n/a | n/a | n/a | n/a | n/a |")
    lines += [
        "",
        "A first-to-warm difference is consistent with one-time resource loading; a persistent positive post-warm slope is a candidate leak, not proof by itself.",
        "",
    ]
    return "\n".join(lines)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    project = Path(__file__).resolve().parents[1]
    parser.add_argument("--godot", default=os.environ.get("GODOT_BIN", "godot"))
    parser.add_argument("--duration-hours", type=float, default=8.0)
    parser.add_argument("--workers", type=int, default=0, help="0 selects a memory-safe automatic count")
    parser.add_argument("--worker-memory-mib", type=int, default=1800)
    parser.add_argument("--reserve-memory-mib", type=int, default=2200)
    parser.add_argument("--startup-timeout-seconds", type=int, default=240)
    parser.add_argument("--idle-timeout-seconds", type=int, default=120)
    parser.add_argument("--first-seed", type=int, default=1)
    parser.add_argument("--output-dir", type=Path)
    parser.add_argument("--project", type=Path, default=project)
    args = parser.parse_args()
    if args.duration_hours <= 0 or args.worker_memory_mib <= 0 or args.reserve_memory_mib < 0 or args.workers < 0:
        parser.error("duration and worker memory must be positive; workers and reserve must be non-negative")

    godot = str(Path(args.godot).expanduser().resolve()) if os.sep in args.godot else args.godot
    version = subprocess.run([godot, "--version"], check=True, capture_output=True, text=True, timeout=20).stdout.strip()
    if not version.startswith("4.8.stable.official.6b1d9928d"):
        parser.error(f"Expected the CI-pinned Godot 4.8 build, got {version!r}")
    project = args.project.expanduser().resolve()
    script = project / "tools" / "TravelSoak.gd"
    if not script.is_file():
        parser.error(f"Missing {script}")
    stamp = datetime.now().strftime("%Y%m%dT%H%M%S")
    out = args.output_dir.expanduser().resolve() if args.output_dir else project.parent / "builds" / "travel-soak" / stamp
    out.mkdir(parents=True, exist_ok=True)

    total, available = memory_bytes()
    reserve = args.reserve_memory_mib * MIB
    per_worker = args.worker_memory_mib * MIB
    cpu_count = max(1, os.cpu_count() or 1)
    memory_slots = max(1, (total - reserve) // per_worker) if total else 1
    target_workers = min(cpu_count, memory_slots)
    if args.workers:
        target_workers = min(target_workers, args.workers)
    deadline = time.monotonic() + args.duration_hours * 3600
    started_utc = datetime.now(timezone.utc).isoformat()
    events: list[dict] = []
    active: dict[int, dict] = {}
    next_seed = args.first_seed
    workers_peak = 0
    resource_kills = 0
    last_progress = time.monotonic()

    print(f"TRAVEL_SOAK_START version={version} duration_h={args.duration_hours:g} workers={target_workers} "
          f"mem_total_mib={total / MIB:.0f} mem_available_mib={available / MIB:.0f} "
          f"reserve_mib={args.reserve_memory_mib} per_worker_mib={args.worker_memory_mib}", flush=True)

    def spawn(seed: int) -> dict:
        csv_path = out / f"seed-{seed:06d}.csv"
        status_path = out / f"seed-{seed:06d}.status.json"
        log_path = out / f"seed-{seed:06d}.log"
        status_path.write_text(json.dumps({"seed": seed, "phase": "starting", "updated_unix": time.time()}))
        remaining = max(1, int(deadline - time.monotonic()))
        command = [godot, "--headless", "--path", str(project), "--audio-driver", "Dummy",
                   "--script", "res://tools/TravelSoak.gd", "--", "--seed", str(seed),
                   "--duration-seconds", str(remaining), "--csv", str(csv_path), "--status", str(status_path)]
        stream = log_path.open("wb")
        proc = subprocess.Popen(command, cwd=project, stdout=stream, stderr=subprocess.STDOUT, start_new_session=True)
        return {"seed": seed, "proc": proc, "log_stream": stream, "log_path": log_path,
                "csv_path": csv_path, "status_path": status_path, "started": time.monotonic(),
                "started_utc": datetime.now(timezone.utc).isoformat()}

    try:
        while time.monotonic() < deadline or active:
            now = time.monotonic()
            total_mem, available = memory_bytes()
            launch_budget_ok = available >= reserve + per_worker
            if not active and not launch_budget_ok and available >= per_worker + 768 * MIB:
                launch_budget_ok = True
            while now < deadline and len(active) < target_workers and launch_budget_ok:
                worker = spawn(next_seed)
                active[worker["proc"].pid] = worker
                next_seed += 1
                workers_peak = max(workers_peak, len(active))
                total_mem, available = memory_bytes()
                launch_budget_ok = available >= reserve + per_worker

            for pid, worker in list(active.items()):
                proc = worker["proc"]
                status = load_status(worker["status_path"])
                phase = status.get("phase", "starting")
                age = now - worker["started"]
                finished = proc.poll()
                reason = None
                if finished is not None:
                    if phase == "hang":
                        reason = "HANG"
                    elif finished == 0 and phase == "done":
                        reason = "completed"
                    elif finished == 0 and now >= deadline:
                        reason = "duration_deadline"
                    elif finished == -signal.SIGKILL or finished == 137:
                        reason = "resource_or_external_kill"
                        resource_kills += 1
                        target_workers = max(1, target_workers - 1)
                    elif finished == 0:
                        reason = "early_exit"
                    else:
                        reason = "game_crash"
                elif phase == "travel":
                    try:
                        move_age = max(0.0, time.time() - float(status.get("trip_started_unix", time.time())))
                    except (TypeError, ValueError):
                        move_age = 0.0
                    if move_age >= 60.0:
                        terminate(proc)
                        append_hang_row(worker["csv_path"], status, worker["seed"], move_age)
                        reason = "HANG"
                elif phase == "starting" and age >= args.startup_timeout_seconds:
                    terminate(proc)
                    reason = "startup_timeout"
                elif phase not in ("done", "hang", "starting"):
                    updated = float(status.get("updated_unix", time.time()))
                    if time.time() - updated >= args.idle_timeout_seconds:
                        terminate(proc)
                        reason = "idle_timeout"
                if reason:
                    if reason == "HANG":
                        status.setdefault("target_map", status.get("map", "unknown"))
                        status.setdefault("trip_started_unix", time.time())
                    record_worker_end(worker, events, out, reason, proc.returncode, status)
                    del active[pid]
                    last_progress = now
                    print(f"TRAVEL_SOAK_SEED_END seed={worker['seed']} reason={reason} exit={proc.returncode} "
                          f"trips={status.get('trip', 0)} active={len(active)}", flush=True)

            if now - last_progress >= 600:
                elapsed = args.duration_hours * 3600 - max(0.0, deadline - now)
                move_count = 0
                for path in out.glob("seed-*.csv"):
                    try:
                        with path.open(encoding="utf-8") as stream:
                            move_count += max(0, sum(1 for _ in stream) - 1)
                    except OSError:
                        continue
                print(f"TRAVEL_SOAK_PROGRESS elapsed_s={elapsed:.0f} active={len(active)} "
                      f"moves={move_count} "
                      f"memory_available_mib={available / MIB:.0f}", flush=True)
                last_progress = now
            if now >= deadline:
                for pid, worker in list(active.items()):
                    proc = worker["proc"]
                    status = load_status(worker["status_path"])
                    phase = status.get("phase", "")
                    if phase == "travel":
                        move_age = max(0.0, time.time() - float(status.get("trip_started_unix", time.time())))
                        if move_age >= 60.0:
                            terminate(proc)
                            append_hang_row(worker["csv_path"], status, worker["seed"], move_age)
                            record_worker_end(worker, events, out, "HANG", proc.returncode, status)
                            del active[pid]
                            continue
                    terminate(proc)
                    status = load_status(worker["status_path"])
                    record_worker_end(worker, events, out, "duration_deadline", proc.returncode, status)
                    del active[pid]
                break
            time.sleep(1)
    except KeyboardInterrupt:
        for worker in active.values():
            terminate(worker["proc"])
            record_worker_end(worker, events, out, "interrupted", worker["proc"].returncode,
                              load_status(worker["status_path"]))
        raise

    metadata = {
        "started_utc": started_utc,
        "finished_utc": datetime.now(timezone.utc).isoformat(),
        "godot_version": version,
        "seeds_started": next_seed - args.first_seed,
        "workers_peak": workers_peak,
    }
    report = analyze(out, metadata, events)
    (out / "summary.md").write_text(report, encoding="utf-8")
    print(report)
    print(f"TRAVEL_SOAK_DONE output={out} resource_kill_events={resource_kills}", flush=True)
    return 0


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except subprocess.CalledProcessError as exc:
        print(f"TRAVEL_SOAK_ERROR command failed: {exc}", file=sys.stderr)
        raise SystemExit(2)
