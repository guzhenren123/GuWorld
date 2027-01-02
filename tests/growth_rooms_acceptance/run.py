"""Q01–Q03: run a frozen Qb copy, or snapshot the caller's tree into Qb evidence."""
import hashlib
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile


ROOT = Path(__file__).resolve().parents[2]
BATCH = Path(r"F:\GUWord-TempCache\Q-BC-20270102")
ENGINE = BATCH / "bin/Godot_v4.8-stable_win64_console.exe"
EVIDENCE = BATCH / "evidence/Qb"
SUITES = ("growth_x", "growth_rooms_journey")


def record(out, line):
    print(line, flush=True)
    with (out / "results.txt").open("a", encoding="utf-8") as stream:
        print(line, file=stream)


def snapshot(out):
    project = ROOT
    if ROOT != BATCH / "Qb-BC/project":
        project = out / "project"
        excluded = {".git", ".godot", ".opencode", ".tools", "exports", "__pycache__"}
        shutil.copytree(ROOT, project, ignore=lambda p, names: excluded.intersection(names) if Path(p) == ROOT else ())
    # Identify the tested code, including the X0 interface and the actual uncommitted workspace.
    manifest = out / "inputs.sha256"
    with manifest.open("w", encoding="utf-8", newline="\n") as stream:
        for path in sorted(project.rglob("*")):
            if path.suffix in {".gd", ".tscn", ".godot", ".json", ".tres"} and path.is_file():
                stream.write(f"{hashlib.sha256(path.read_bytes()).hexdigest()}  {path.relative_to(project).as_posix()}\n")
    record(out, "inputs.sha256 " + hashlib.sha256(manifest.read_bytes()).hexdigest())
    return project


def run(out, project, suite, args=(), timeout=1800):
    name = suite.split("/")[-1]
    data = out / name
    data.mkdir()
    tmp = data / "tmp"
    tmp.mkdir()
    env = dict(os.environ, APPDATA=str(data), LOCALAPPDATA=str(data), TEMP=str(tmp), TMP=str(tmp),
               TMPDIR=str(tmp), PYTHONDONTWRITEBYTECODE="1")
    cmd = [str(ENGINE), "--headless", "--path", str(project), "--script", f"res://tests/{suite}.gd",
           "--quit-after", "360"]
    if args:
        cmd.extend(["--", *args])
    log = out / (name + ".log")
    record(out, "APPDATA=" + str(data))
    record(out, subprocess.list2cmdline(cmd))
    with log.open("wb") as stream:
        try:
            result = subprocess.run(cmd, cwd=project, env=env,
                                    stdout=stream, stderr=subprocess.STDOUT, timeout=timeout)
        except subprocess.TimeoutExpired:
            record(out, suite + " timeout; incomplete")
            return False
    text = log.read_text(encoding="utf-8")
    summaries = re.findall(rf"^{name.upper()} checks=(\d+) failures=(\d+)$", text, re.M)
    internal = list(data.rglob("godot.log"))
    passed = (result.returncode == 0 and "ERROR:" not in text and not re.search(r"^(?:FAIL|BLOCKED|SKIP)", text, re.M)
              and all("ERROR:" not in p.read_text("utf-8") for p in internal) and text.count("checks=") == 1
              and len(summaries) == 1 and int(summaries[0][0]) > 0 and int(summaries[0][1]) == 0)
    if suite == "growth_rooms_journey":
        passed = (passed and re.findall(r"^COMPLETE (\w+)$", text, re.M) == ["v1", "well", "relic", "mine"]
                  and re.findall(r"^CONTROL (\w+) ", text, re.M) == ["gap", "occupied"])
    for number, line in enumerate(text.splitlines(), 1):
        if line.startswith(("OPEN ", "COMPLETE ")):
            record(out, f"{log.name}:{number} {line}")
        elif "ERROR:" in line or line.startswith(("FAIL", "BLOCKED", "CONTROL ")) or "checks=" in line:
            record(out, line)
    record(out, f"{suite} exit={result.returncode} {'PASS' if passed else 'FAIL'} log={log}")
    record(out, f"{log.name} sha256={hashlib.sha256(log.read_bytes()).hexdigest()}")
    return passed


def main():
    sys.stdout.reconfigure(errors="backslashreplace")
    EVIDENCE.mkdir(parents=True, exist_ok=True)
    out = Path(tempfile.mkdtemp(prefix="A-", dir=EVIDENCE))
    print(out, flush=True)
    project = snapshot(out)
    record(out, "run.py sha256=" + hashlib.sha256(Path(__file__).read_bytes()).hexdigest())
    results = [run(out, project, suite) for suite in SUITES]
    code = 0 if all(results) else 1
    record(out, f"run.py exit={code}")
    return code


if __name__ == "__main__":
    sys.exit(main())
