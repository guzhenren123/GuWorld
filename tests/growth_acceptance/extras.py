"""Serial G1 follow-up measurements. Each invocation owns a new APPDATA."""

import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import tempfile
import time

from regression import check_candidate


HERE = Path(__file__).resolve().parent
ROOT = HERE.parent.parent
ENGINE = ROOT / ".tools/bin/Godot_v4.8-stable_win64_console.exe"
CUTS = {
    4: "rename:/characters/demo-a.v1->/characters/demo-a.v1.previous",
    7: "rename:/account.v1->/account.v1.previous",
    10: "rename:/transactions/q-g1-a-1.v1->/transactions/q-g1-a-1.v1.previous",
    11: "rename:/transactions/q-g1-a-1.v1.tmp->/transactions/q-g1-a-1.v1",
}


def files(path):
    return {str(p.relative_to(path)): [p.stat().st_size, p.stat().st_mtime_ns,
                                      hashlib.sha256(p.read_bytes()).hexdigest()]
            for p in sorted(path.rglob("*")) if p.is_file()}


def timings(stage, text, start):
    """Retain raw logs and report nearest-rank percentiles, without speed limits."""
    launches = re.findall(r"^Q_STARTUP (.+)$", text, flags=re.MULTILINE)
    samples = re.findall(r"^Q_PERF (.+)$", text, flags=re.MULTILINE)
    if len(launches) != 1 or len(samples) != 1:
        return {"missing": "Q_STARTUP or Q_PERF"}
    launch, perf = json.loads(launches[0]), json.loads(samples[0])
    if launch.get("process_start_us") != start or perf.get("stage") != stage:
        return {"missing": "matching stage and process start"}
    groups = perf["microseconds"]
    required = ("mount_to_png", "well", "other_exit", "breach", "pursuit_step", "pursuit_frame", "save", "resume")
    durations = {"launch_to_field": [launch["unix_us"] - start]}
    durations.update({key: groups.get(key, []) for key in required})
    report = {"environment": perf["env"], "character_bytes": perf["role_bytes"], "microseconds": {}}
    for key, data in durations.items():
        if not data or any(type(t) is not int or t < 0 for t in data):
            report.setdefault("missing", []).append(key)
            continue
        ordered = sorted(data)
        n = len(ordered)
        report["microseconds"][key] = dict(n=n, minimum=ordered[0], p50=ordered[(n * 50 - 1) // 100],
                                           p95=ordered[(n * 95 - 1) // 100], maximum=ordered[-1])
    if not report["character_bytes"] or not all(size > 0 for size in report["character_bytes"]):
        report.setdefault("missing", []).append("character_bytes")
    return report


def evaluate(stage, candidate, user, text, code):
    """Validate a single process. A deliberate interruption has no summary."""
    row = dict(candidate=candidate, stage=stage, code=code, expected=False,
               errors=text.count("ERROR:"), warnings=text.count("WARNING:"))
    if stage in ("a4", "a8"):
        label = "GROWTH_A4" if stage == "a4" else "growth_a8"
        pattern = rf"^{label} checks=(\d+) failures=(\d+)$"
    else:
        headers = [line[8:] for line in text.splitlines() if line.startswith("Q_STAGE ")]
        if len(headers) != 1:
            return row
        header = json.loads(headers[0])
        row["pid"] = header.get("pid")
        if (header.get("stage") != stage or header.get("candidate") != candidate
                or Path(header.get("user", "")) != user or not row["pid"]):
            return row
        if stage.startswith("break"):
            # OS.kill(self) can exit 0 on Windows. Require both independent
            # records to agree on the operation, process and isolated root.
            marker = user / (stage + ".marker")
            cut = int(stage[5:])
            point = json.loads(marker.read_text(encoding="utf-8")) if marker.is_file() else {}
            steps = point.get("steps", [])
            prefix = f"Q_BREAK {cut} "
            events = [line[len(prefix):] for line in text.splitlines() if line.startswith(prefix)]
            row["expected"] = (len(steps) == cut and steps[-1] == CUTS[cut]
                               and point.get("pid") == row["pid"] and point.get("root") == "user://storage/" + stage
                               and len(events) == 1 and json.loads(events[0]) == steps
                               and "Q_STAGE_END" not in text and not row["errors"])
            return row
        pattern = rf"^Q_STAGE_END {re.escape(stage)} checks=(\d+) failures=(\d+) skipped=(\d+)$"
    totals = re.findall(pattern, text, re.MULTILINE)
    if len(totals) == 1:
        checks, failures, *skipped = map(int, totals[0])
        row.update(checks=checks, failures=failures, skipped=skipped[0] if skipped else None)
        row["expected"] = code == 0 and not row["errors"] and checks > 0 and failures == 0 and not any(skipped)
    return row


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--candidate", required=True)
    parser.add_argument("part", choices=["storage", "legacy", "routes", "battle", "windows", "raw", "a4", "a8"])
    args = parser.parse_args()
    if not args.candidate.strip():
        parser.error("Candidate ID required")
    base = Path(tempfile.mkdtemp(dir=HERE, prefix=".q-extended-"))
    print("Q evidence:", base, flush=True)
    before = check_candidate(base, args.candidate)
    env = os.environ.copy()
    for name in ("APPDATA", "LOCALAPPDATA", "TEMP", "TMP"):
        (base / name).mkdir()
        env[name] = str(base / name)
    env["GUWORLD_Q_CANDIDATE"] = args.candidate
    user = base / "APPDATA/Godot/app_userdata/GuWorld"
    results = []
    tasks = {
        "storage": [f"{prefix}{n}" for n in CUTS for prefix in ("break", "recover")] + ["store", "replay"],
        "legacy": ["absent", "prepare", "present", "readback"],
        "windows": ["1280x800", "960x600"],
        "battle": ["battle", "reload"],
    }
    for stage in tasks.get(args.part, [args.part]):
        env["GUWORLD_Q_STAGE"] = stage
        log = base / (stage + ".log")
        script = "res://tests/growth_acceptance/supplement.gd"
        flags = ["--candidate=" + args.candidate, "--no-transitions"]
        if stage in ("a4", "a8"):
            script = f"res://tests/growth_{stage}.gd"
            flags = ["--a4-live" if stage == "a4" else "--with-a1-a2"]
        options = ["--headless"] if args.part != "windows" else ["--windowed", "--resolution", stage]
        cmd = [str(ENGINE), *options, "--path", str(ROOT), "--script", script, "--quit-after", "3600", "--", *flags]
        env["GUWORLD_Q_START"] = str(time.time_ns() // 1000)
        with log.open("wb") as stream:
            run = subprocess.run(cmd, cwd=ROOT, env=env, stdout=stream, stderr=subprocess.STDOUT)
        text = log.read_text(encoding="utf-8", errors="replace")
        try:
            row = evaluate(stage, args.candidate, user, text, run.returncode)
        except json.JSONDecodeError as exc:
            row = dict(candidate=args.candidate, stage=stage, code=run.returncode, expected=False, error=str(exc))
        if args.part == "windows":
            row["captures"] = files(user / stage / "images")
            try:
                row["performance"] = timings(stage, text, int(env["GUWORLD_Q_START"]))
            except (KeyError, TypeError, ValueError) as exc:
                row["performance"] = {"missing": str(exc)}
            row["expected"] &= bool(row["captures"]) and "missing" not in row["performance"]
            row["process_ms"] = time.time_ns() // 1000000 - int(env["GUWORLD_Q_START"]) // 1000
        if args.part == "storage":
            row["image"] = files(user / "storage")
            if stage.startswith("recover") or stage == "replay":
                row["disk_equal"] = row["image"] == results[-1]["image"]
                if stage == "replay":
                    row["expected"] &= row["disk_equal"]
        if args.part == "legacy":
            row["image"] = {k: v for k, v in files(user / "legacy").items() if not k.startswith("growth")}
            if stage in ("present", "readback"):
                row["expected"] &= row["image"] == results[1]["image"]
            if stage == "absent":
                row["expected"] &= not row["image"]
        results.append(row)
        (base / "steps.json").write_text(json.dumps(results, indent=2), encoding="utf-8")
        print(stage, "exit", run.returncode, "expected", row["expected"], flush=True)
        for line in text.splitlines():
            if any(s in line for s in ('"probe":"FAIL"', '"probe":"UNTESTED"', "ERROR:", "WARNING:", "checks=")):
                print(line[:320].encode("ascii", "backslashreplace").decode("ascii"))
    check_candidate(base, args.candidate, before)
    return int(any(not row["expected"] for row in results))


if __name__ == "__main__":
    raise SystemExit(main())
