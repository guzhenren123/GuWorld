"""Serial Q regression with logs and fresh capture inventory (X's slot only)."""

import argparse
from collections import Counter
from hashlib import sha256
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
import time


HERE = Path(__file__).resolve().parent
ROOT = HERE.parent.parent
SHARED = ROOT / ".tools/testdata"
RUNTIME_PATHS = {"app", "rules", "content", "tests", "test.cmd", "tools", "project.godot", "adapters"}
HEADLESS_REQUIRED = {
    "brotato", "gu_combat", "sword_gu", "save_resume", "heroes", "enemy_art", "depth_25d", "transitions",
    "hub_lobby", "dungeon_core", "dungeon_p0", "dungeon_rules", "dungeon_journey", "refinement_transactions",
    "combat_regressions", "meta_transactions", "meta_progression", "android_mobile", "killer_weave",
    "killer_editor", "cultivation_ui", "expedition_ui",
    "growth_x", *(f"growth_a{i}" for i in range(1, 9)),
}
# At least one distinct output per rendered suite. Other frames stay in
# captures.json too; this presence check never replaces reviewing the images.
RENDERED_EXAMPLES = {
    "gu_combat": "gu-*.png", "sword_gu": "hub-*.png", "save_resume": "resume-battle-*.png",
    "depth_25d": "depth-*.png", "dungeon_journey": "journey-*.png", "transitions": "outro-*.png",
    "cultivation_ui": "practice-*.png", "expedition_ui": "expedition-*.png", "killer_editor": "weave-*.png",
    "growth_a6": "growth-a6-*/*.png", "growth_a7": "atlas-*.png", "growth_x": "growth-x-*/*.png",
}
RENDERED_REQUIRED = set(RENDERED_EXAMPLES)
# Some suites also write frames outside their usual filename prefix. Keep the
# original sentinel check and include the other captures in the review index.
OTHER_FRAMES = {
    "sword_gu": ("weapon_ri_flying_sword-?.png", "weapon_ri_sword_gu-?.png", "weapon_ri_blade_gu-?.png"),
    "depth_25d": ("shop-weapon-preview.png",),
}


def git(*args):
    return subprocess.run(["git", *args], cwd=ROOT, capture_output=True, check=True).stdout


def fingerprint():
    paths = set(git("diff", "--name-only", "-z", "HEAD").split(b"\0"))
    paths.update(git("ls-files", "--others", "--exclude-standard", "-z").split(b"\0"))
    manifest = {}
    tree, runtime = sha256(), sha256()
    runtime_count = 0
    missing = []
    for name in sorted(paths):
        if not name or name == b"tests/growth_q.gd" or name.startswith(b"tests/growth_acceptance/"):
            continue
        path = name.decode()
        source = ROOT / path
        if source.is_file():
            data = source.read_bytes()
        else:
            missing.append(path)
            data = b""
        value = sha256(data).hexdigest()
        manifest[path] = value
        entry = name + b"\0" + value.encode("ascii") + b"\n"
        tree.update(entry)
        if path.partition("/")[0] in RUNTIME_PATHS:
            runtime.update(entry)
            runtime_count += 1
    return {"head": git("rev-parse", "HEAD").decode().strip(),
            "runtime": {"count": runtime_count, "sha256": runtime.hexdigest()},
            "count": len(manifest), "sha256": tree.hexdigest(), "files": manifest, "deleted": missing}


def check_candidate(out, candidate, before=None):
    state = fingerprint()
    filename = "before.json" if before is None else "after.json"
    record(out / filename, dict(candidate=candidate, **state))
    runtime = state["runtime"]
    print(filename, state["head"], "runtime", runtime["count"], runtime["sha256"],
          "tree", state["count"], state["sha256"], flush=True)
    expected = f'A-G1-{state["head"][:7]}-{runtime["sha256"][:12]}'
    if candidate != expected or (before is not None and state != before):
        raise SystemExit("Refusing candidate evidence: ID mismatch or worktree changed. See " + str(out))
    # The short ID alone cannot detect changes outside the runtime paths.
    # Use the same pair supplied by X for all processes in a review slot.
    runtime_pin = os.environ.get("GUWORLD_Q_RUNTIME_SHA256")
    tree_pin = os.environ.get("GUWORLD_Q_TREE_SHA256")
    if runtime_pin is not None or tree_pin is not None:
        if (runtime_pin, tree_pin) != (runtime["sha256"], state["sha256"]):
            raise SystemExit("Refusing candidate evidence: X's full fingerprint pair does not match. See " + str(out))
    return state


def captures():
    return {p: (p.stat().st_mtime_ns, p.stat().st_size) for p in SHARED.rglob("*.png")}


def capture_groups(images):
    groups = {}
    for suite, pattern in RENDERED_EXAMPLES.items():
        patterns = (pattern, *OTHER_FRAMES.get(suite, ()))
        groups[suite] = sorted(name for name in images if images[name][1]
                               and any(Path(name).match(p) for p in patterns))
    return groups


def registrations():
    batch = (ROOT / "test.cmd").read_text(encoding="utf-8")
    groups = re.findall(r"for\s+%%S\s+in\s+\(([^)]+)\)\s+do", batch, re.IGNORECASE)
    if len(groups) != 2:
        raise ValueError("Review the headless and rendered suite lists in test.cmd")
    return {"headless": groups[0].split(), "rendered": groups[1].split()}


def summary(text, capture=False):
    sections = re.split(r"^Testing (rendered )?(\w+)(?: captures)?\s*$", text, flags=re.MULTILINE)
    suites = []
    warnings = {}
    actual = {"headless": [], "rendered": []}
    registry = registrations()
    required = {"headless": HEADLESS_REQUIRED, "rendered": RENDERED_REQUIRED if capture else set()}
    if not capture:
        registry["rendered"] = []
    for rendered, name, part in zip(sections[1::3], sections[2::3], sections[3::3]):
        mode = "rendered" if rendered else "headless"
        actual[mode].append(name)
        totals = re.findall(r"^(\w+) checks=(\d+) failures=(\d+)(?: .*)?$", part, re.MULTILINE)
        label = "a1_world" if name == "growth_a1" else name.lower()
        if len(totals) == 1 and totals[0][0].lower() == label:
            suites.append([name, int(totals[0][1]), int(totals[0][2])])
        else:
            suites.append([name, None, None])
        # The build process is launched after the last headless suite, with
        # its own Godot banner and no "Testing" prefix.
        for i, chunk in enumerate(re.split(r"^Godot Engine ", part, flags=re.MULTILINE)[1:]):
            matches = Counter(re.findall(r"^WARNING: .+$", chunk, flags=re.MULTILINE))
            if matches:
                warnings[("build" if i else name) + ":" + str(len(suites))] = dict(matches)
    errors = re.findall(r"^.*ERROR:.*$", text, re.MULTILINE)
    build = [s for s in text.splitlines() if s.startswith("GuWorld ") and " ready:" in s]
    missing = {k: sorted(required[k].difference(actual[k])) for k in required}
    finished = ("All checks passed" in text and len(build) == 1 and not errors
                and actual == registry and not any(missing.values())
                and all(count and failures == 0 for _, count, failures in suites))
    return dict(suites=suites, warnings=warnings, errors=errors, build=build, registered=registry,
                actual=actual, missing=missing, finished=finished)


def record(path, data):
    path.write_text(json.dumps(data, ensure_ascii=False, indent=2), encoding="utf-8")


def source_whitespace():
    targets = [ROOT / "tests/growth_q.gd"]
    targets.extend(p for p in HERE.iterdir() if p.suffix in (".gd", ".py", ".md") and p.is_file())
    errors = []
    for path in sorted(targets):
        content = path.read_text(encoding="utf-8")
        for idx, line in enumerate(content.splitlines(), 1):
            if line.rstrip() != line or re.match(r"^(?:<<<<<<<|=======|>>>>>>>)", line):
                errors.append([path.name, idx])
        if not content.endswith("\n") or content.endswith("\n\n"):
            errors.append([path.name, "EOF"])
    return dict(files=len(targets), errors=errors)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--candidate", required=True)
    parser.add_argument("--manifest-only", action="store_true")
    opts = parser.parse_args()
    out = Path(tempfile.mkdtemp(dir=HERE, prefix=".q-regression-"))
    print("Q evidence:", out, flush=True)
    first = check_candidate(out, opts.candidate)
    if opts.manifest_only:
        return 0
    env = os.environ.copy()
    for key in ("APPDATA", "LOCALAPPDATA", "TMP", "TEMP"):
        (out / key).mkdir()
        env[key] = str(out / key)
    results = {}
    for name, cmd in (("headless", ["cmd", "/c", "test.cmd"]),
                      ("capture", ["cmd", "/c", "test.cmd", "--capture"]),
                      ("diff", ["git", "diff", "--check"]),
                      ("q-diff", ["git", "diff", "--check", "--", "tests/growth_q.gd", "tests/growth_acceptance/"])):
        prior = captures() if name == "capture" else {}
        t = time.perf_counter()
        log = out / (name + ".log")
        with log.open("wb") as stream:
            run = subprocess.run(cmd, cwd=ROOT, env=env, stdout=stream, stderr=subprocess.STDOUT)
        row = dict(cmd=cmd, exit=run.returncode, seconds=round(time.perf_counter() - t, 3))
        results[name] = row
        text = log.read_text(encoding="utf-8", errors="replace")
        if name in ("headless", "capture"):
            row.update(summary(text, capture=name == "capture"))
        if name == "capture":
            images = {}
            for p, stat in captures().items():
                if prior.get(p) == stat:
                    continue
                rel = p.relative_to(SHARED)
                dest = out / "images" / rel
                dest.parent.mkdir(parents=True, exist_ok=True)
                shutil.copyfile(p, dest)
                images[rel.as_posix()] = [*stat, sha256(dest.read_bytes()).hexdigest()]
            record(out / "captures.json", images)
            row["fresh"] = len(images)
            groups = capture_groups(images)
            row["screenshots"] = {suite: len(paths) for suite, paths in groups.items()}
            row["missing_screenshots"] = [suite for suite, paths in groups.items()
                                          if not any(Path(p).match(RENDERED_EXAMPLES[suite]) for p in paths)]
            row["unclassified"] = sorted(set(images).difference(*groups.values()))
            record(out / "rendered-examples.json", groups)
        if name in ("diff", "q-diff"):
            row["warnings"] = [s for s in text.splitlines() if s.lower().startswith("warning:")]
        record(out / "results.json", results)
        print(name, "exit", run.returncode, "seconds", row["seconds"], "suites", len(row.get("suites", [])),
              "captures", row.get("fresh", "-"), "errors", len(row.get("errors", [])), flush=True)
    check_candidate(out, opts.candidate, first)
    q = source_whitespace()
    record(out / "q-whitespace.json", q)
    print("fingerprint stable", True, "Q source", q)
    return int(bool(q["errors"]) or any(row["exit"] for row in results.values())
               or bool(results["capture"]["missing_screenshots"])
               or not all(results[k]["finished"] for k in ("headless", "capture")))


if __name__ == "__main__":
    raise SystemExit(main())
