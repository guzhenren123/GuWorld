"""Run only Q's G1 fixtures in a throwaway project with no game files."""

import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile


def main():
    here = Path(__file__).resolve().parent
    root = here.parent.parent
    engine = root / ".tools/bin/Godot_v4.8-stable_win64_console.exe"
    with tempfile.TemporaryDirectory(dir=here, prefix=".q-g1-") as tmp:
        sandbox = Path(tmp)
        project = sandbox / "project"
        (project / "tests/growth_acceptance").mkdir(parents=True)
        (project / "project.godot").write_text(
            'config_version=5\n[application]\nconfig/name="GuWorld_Q_G1"\n', encoding="utf-8"
        )
        for path in (here.parent / "growth_q.gd", *here.glob("*.gd")):
            shutil.copyfile(path, project / path.relative_to(root))
        env = os.environ.copy()
        for name in ("APPDATA", "LOCALAPPDATA", "TEMP", "TMP"):
            (sandbox / name).mkdir()
            env[name] = str(sandbox / name)
        def godot(*options):
            run = subprocess.run(
                [str(engine), "--headless", "--path", str(project), "--script", *options],
                cwd=project, env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=60,
            )
            output = run.stdout.decode("utf-8", "replace").replace("\r", "")
            print(output, end="")
            if run.returncode or "ERROR:" in output:
                raise SystemExit(run.returncode or 1)
            return output

        # Parse the opt-in adapter and its dependencies. Never invoke it here.
        for name in ("candidate", "supplement", "storage", "legacy", "battle", "windows", "raw_origin"):
            godot(f"res://tests/growth_acceptance/{name}.gd", "--check-only")
        output = godot("res://tests/growth_q.gd", "--quit-after", "360")
        summary = r"^GROWTH_Q scope=fixtures_only candidate=none G1=UNTESTED checks=[1-9]\d* failures=0$"
        if not re.search(summary, output, re.MULTILINE):
            raise SystemExit(1)


if __name__ == "__main__":
    main()
