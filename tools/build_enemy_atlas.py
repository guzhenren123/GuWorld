"""Compatibility entry point. All pixel packing is done by the project's Godot."""
import os
from pathlib import Path
import shutil
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]


def build(check=False):
    bundled = ROOT / ".tools/bin/Godot_v4.8-stable_win64_console.exe"
    godot = os.getenv("GODOT") or (str(bundled) if bundled.exists() else shutil.which("godot"))
    if not godot:
        raise SystemExit("Set GODOT to the Godot 4.8 executable or put godot on PATH.")
    cmd = [godot, "--headless", "--path", str(ROOT), "--script", "res://tools/build_enemy_atlas.gd"]
    if check:
        cmd.extend(["--", "--check"])
    subprocess.run(cmd, check=True)


if __name__ == "__main__":
    if sys.argv[1:] not in ([], ["--check"]):
        raise SystemExit("Usage: python tools/build_enemy_atlas.py [--check]")
    build("--check" in sys.argv[1:])
