"""Qc isolated replay. Run with py -B -X utf8 qc_run.py SUITE TAG from an F: test copy."""
import argparse
import datetime as dt
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import time


def now():
    return dt.datetime.now(dt.timezone.utc).isoformat()


def sha(path):
    digest = hashlib.sha256()
    with path.open('rb') as src:
        for block in iter(lambda: src.read(1024 * 1024), b''):
            digest.update(block)
    return digest.hexdigest().upper()


def stop_tree(proc):
    # Windows Godot console launches a second executable.
    if proc.poll() is None:
        subprocess.run(['taskkill', '/PID', str(proc.pid), '/T', '/F'], check=False)
        if proc.poll() is None:
            proc.kill()
        proc.wait()


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('suite', choices=['main0', 'main17', 'retry0', 'retry17', 'empty17', 'alt0', 'boss0', 'boss17'])
    parser.add_argument('tag')
    parser.add_argument('--timeout', type=int, default=1800)
    opt = parser.parse_args()
    if not all(re.fullmatch('[a-z0-9-]+', x) for x in (opt.suite, opt.tag)):
        parser.error('use lowercase letters, digits and hyphens')
    here = Path(__file__).resolve().parent
    project = here.parents[1]
    lab = project.parent
    cache = lab.parent
    if lab.name != 'Qc-BC' or project.name != 'project' or lab.drive.upper() != 'F:':
        parser.error('only the isolated F: Qc-BC/project is allowed')
    godot = cache / 'bin' / 'Godot_v4.8-stable_win64_console.exe'
    evidence = cache / 'evidence' / 'Qc' / opt.tag
    base = lab / 'runs' / opt.tag
    if evidence.exists() or base.exists():
        parser.error('tag in use; choose a new tag to preserve previous results')
    env = os.environ.copy()
    for key in ('APPDATA', 'LOCALAPPDATA', 'TEMP', 'TMP', 'USERPROFILE'):
        dst = base / key.lower()
        dst.mkdir(parents=True, exist_ok=False)
        env[key] = str(dst)
    env['HOME'] = env['USERPROFILE']
    env['GODOT_SILENCE_ROOT_WARNING'] = '1'
    evidence.mkdir(parents=True, exist_ok=False)
    env['QC_OUT'] = str(evidence)
    argv = [str(godot), '--headless', '--path', str(project), '--log-file', str(evidence / 'engine.log'),
            '--script', 'res://tests/growth_rooms_acceptance/qc_chapter.gd', '--', opt.suite]
    files = list(here.glob('qc_*.gd')) + [here / 'qc_run.py']
    code = evidence / 'driver'
    code.mkdir()
    for path in files:
        shutil.copyfile(path, code / path.name)
    manifest = sha(cache / 'candidate-sha256.csv')
    if manifest != '93A02436E324B2613C926231E26671808BF0ADA561CCB97D61E2943314BD58C2':
        raise RuntimeError('candidate manifest changed')
    if sha(godot) != 'ED6B4FF9746751385A42427BC2000307002A220D3672A9AED9C0FEA44669527E':
        raise RuntimeError('console engine changed')
    meta = {'start': now(), 'suite': opt.suite, 'manifest': manifest, 'engine': sha(godot),
            'argv': argv, 'cwd': str(project), 'timeout': opt.timeout, 'environment': str(base),
            'driver': {p.name: sha(p) for p in files}}
    out = evidence / 'console.log'
    status = evidence / 'result.json'
    started = time.monotonic()
    with out.open('wb') as stream:
        proc = subprocess.Popen(argv, env=env, cwd=project, stdin=subprocess.DEVNULL,
                                stdout=stream, stderr=subprocess.STDOUT)
        meta.update(pid=proc.pid)
        status.write_text(json.dumps(meta, indent=2), encoding='utf8')
        timeout = False
        try:
            proc.wait(opt.timeout)
        except subprocess.TimeoutExpired:
            timeout = True
        finally:
            stop_tree(proc)
    text = out.read_text(encoding='utf8', errors='replace')
    lines = text.splitlines()
    summaries = [s for s in lines if 'checks=' in s or 'failures=' in s]
    valid = len(summaries) == 1 and re.fullmatch('QC_' + opt.suite.upper() +
            r' checks=[1-9][0-9]* failures=0', summaries[0]) is not None
    errors = [s for s in lines if re.search(r'ERROR:|^FAIL\b|^BLOCKED\b', s)]
    engine = evidence / 'engine.log'
    engine_lines = engine.read_text(encoding='utf8', errors='replace').splitlines() if engine.exists() else []
    errors += [s for s in engine_lines if re.search(r'ERROR:|^FAIL\b|^BLOCKED\b', s)]
    valid &= [s for s in engine_lines if 'checks=' in s or 'failures=' in s] == summaries
    passed = bool(not timeout and proc.returncode == 0 and valid and not errors and
                  lines.count('COMPLETE ' + opt.suite) == engine_lines.count('COMPLETE ' + opt.suite) == 1)
    meta.update(end=now(), elapsed=round(time.monotonic() - started, 2), exit_code=proc.returncode,
                timeout_hit=timeout, summaries=summaries, errors=len(errors), first_errors=errors[:6],
                warnings=text.count('WARNING:'), passed=passed, log=sha(out))
    status.write_text(json.dumps(meta, ensure_ascii=False, indent=2), encoding='utf8')
    print('\n'.join(lines[-15:]))
    print(status, 'PASS' if passed else 'INVALID', 'exit', proc.returncode, meta['elapsed'], 's')
    return 0 if passed else 1


if __name__ == '__main__':
    sys.exit(main())
