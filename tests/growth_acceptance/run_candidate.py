"""Q's opt-in headless candidate run. Use only in the slot assigned by X."""

import argparse
import json
import os
from pathlib import Path
import re
import subprocess
import tempfile

from regression import check_candidate, record


def evaluate(candidate, data, text, code):
    row = dict(candidate=candidate, code=code, errors=text.count("ERROR:"), warnings=text.count("WARNING:"),
               expected=False)
    headers = re.findall(r"^Q_CANDIDATE (.+)$", text, re.MULTILINE)
    pattern = r"^GROWTH_Q scope=candidate_headless checks=(\d+) failures=(\d+) skipped=(\d+) G1=PENDING_REVIEW$"
    totals = re.findall(pattern, text, re.MULTILINE)
    if len(headers) != 1 or len(totals) != 1:
        return row
    try:
        header = json.loads(headers[0])
    except json.JSONDecodeError as exc:
        row["error"] = str(exc)
        return row
    if not isinstance(header, dict) or not isinstance(header.get("root"), str):
        return row
    checks, failures, skipped = map(int, totals[0])
    row.update(header=header, checks=checks, failures=failures, skipped=skipped)
    root = Path(header.get("root", ""))
    isolated = root.parent == data / "Godot/app_userdata/GuWorld" and root.name.startswith("q-g1-")
    row["expected"] = (isolated and header.get("id") == candidate and header.get("display") == "headless"
                       and not code and not row["errors"] and checks > 0 and not failures and not skipped)
    return row


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--candidate", required=True, help="Exact candidate ID assigned by X")
    args = parser.parse_args()
    if not args.candidate.strip() or any(ord(c) < 32 for c in args.candidate):
        parser.error("Missing or invalid candidate ID")
    here = Path(__file__).resolve().parent
    root = here.parent.parent
    engine = root / ".tools/bin/Godot_v4.8-stable_win64_console.exe"
    run_dir = Path(tempfile.mkdtemp(dir=here, prefix=".q-candidate-"))
    print("Q evidence:", run_dir, flush=True)
    before = check_candidate(run_dir, args.candidate)
    env = os.environ.copy()
    for name in ("APPDATA", "LOCALAPPDATA", "TEMP", "TMP"):
        (run_dir / name).mkdir()
        env[name] = str(run_dir / name)
    env["GUWORLD_Q_CANDIDATE"] = args.candidate
    cmd = [str(engine), "--headless", "--path", str(root), "--script",
           "res://tests/growth_q.gd", "--quit-after", "360", "--", "--candidate=" + args.candidate]
    log = run_dir / "headless.log"
    with log.open("wb") as stream:
        result = subprocess.run(cmd, cwd=root, env=env, stdout=stream, stderr=subprocess.STDOUT)
    text = log.read_bytes().decode("utf-8", "replace").replace("\r", "")
    row = evaluate(args.candidate, run_dir / "APPDATA", text, result.returncode)
    record(run_dir / "result.json", row)
    check_candidate(run_dir, args.candidate, before)
    for line in text.splitlines():
        if any(token in line for token in ("Q_CANDIDATE ", '"probe":"FAIL"', '"probe":"UNTESTED"',
                                           "ERROR:", "WARNING:", "checks=")):
            print(line[:480].encode("ascii", "backslashreplace").decode("ascii"))
    if not row["expected"]:
        raise SystemExit(result.returncode or 1)


if __name__ == "__main__":
    main()
