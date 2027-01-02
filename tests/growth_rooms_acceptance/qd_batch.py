"""Windows observer for the two unmodified Q12 commands in the isolated Qd copy.

Run via py -3 -B -X utf8 tests/growth_rooms_acceptance/qd_batch.py <unique-tag>.
It will not run in the main workspace. Only observes its own two engine images.
"""
from pathlib import Path
from datetime import datetime, timezone
import csv
import ctypes as C
from ctypes import wintypes as W
import hashlib
import json
import os
import re
import subprocess
import sys
import threading
import time
from PIL import Image, ImageGrab

PROJECT = Path(__file__).resolve().parents[2]
BASE = PROJECT.parent
ROOT = BASE.parent
EV = ROOT / 'evidence/Qd'
TOOLS = PROJECT / '.tools'
LIVE = TOOLS / 'testdata'
MANIFEST = '93A02436E324B2613C926231E26671808BF0ADA561CCB97D61E2943314BD58C2'
HEADLESS = '''brotato gu_combat sword_gu save_resume heroes enemy_art depth_25d transitions hub_lobby
dungeon_core dungeon_p0 dungeon_rules dungeon_journey refinement_transactions combat_regressions
meta_transactions meta_progression android_mobile killer_weave killer_editor cultivation_ui expedition_ui
growth_a1 growth_a2 growth_a3 growth_a4 growth_a5 growth_a6 growth_a7 growth_a8 growth_x
growth_rooms_route growth_rooms_world growth_rooms_gates growth_rooms_combat growth_rooms_rewards
growth_rooms_save growth_rooms_loot growth_rooms_ui growth_rooms_journey growth_rooms_x'''.split()
WINDOWS = '''gu_combat sword_gu save_resume depth_25d dungeon_journey transitions cultivation_ui expedition_ui
killer_editor growth_a6 growth_a7 growth_x growth_rooms_ui growth_rooms_journey'''.split()
EXES = [TOOLS / 'bin' / f'Godot_v4.8-stable_win64{x}.exe' for x in ['_console', '']]
K = C.WinDLL('kernel32', use_last_error=True)
U = C.WinDLL('user32', use_last_error=True)
K.CreateToolhelp32Snapshot.restype = W.HANDLE
K.OpenProcess.restype = W.HANDLE
K.CloseHandle.argtypes = [W.HANDLE]
K.GetExitCodeProcess.argtypes = [W.HANDLE, C.POINTER(W.DWORD)]
K.GetProcessTimes.argtypes = [W.HANDLE] + [C.POINTER(C.c_ulonglong)] * 4
K.QueryFullProcessImageNameW.argtypes = [W.HANDLE, W.DWORD, W.LPWSTR, C.POINTER(W.DWORD)]
U.GetWindowThreadProcessId.argtypes = [W.HWND, C.POINTER(W.DWORD)]
U.IsWindowVisible.argtypes = [W.HWND]


class Proc(C.Structure):
    _fields_ = [('size', W.DWORD), ('usage', W.DWORD), ('pid', W.DWORD),
                ('heap', C.c_size_t), ('mod', W.DWORD), ('threads', W.DWORD),
                ('ppid', W.DWORD), ('priority', W.LONG), ('flags', W.DWORD),
                ('exe', W.WCHAR * 260)]


def now():
    return datetime.now(timezone.utc).isoformat()


def sha(path):
    h = hashlib.sha256()
    with path.open('rb') as f:
        for block in iter(lambda: f.read(1024 * 1024), b''):
            h.update(block)
    return h.hexdigest().upper()


def dump(file, data):
    file.write_text(json.dumps(data, indent=2, ensure_ascii=False), encoding='utf-8')


def table(file, rows):
    with file.open('w', newline='', encoding='utf-8-sig') as f:
        if rows:
            w = csv.DictWriter(f, fieldnames=list(rows[0]))
            w.writeheader()
            w.writerows(rows)


def guard():
    assert __debug__ and BASE.name == 'Qd-BC' and PROJECT.name == 'project' and PROJECT.drive.upper() == 'F:'
    assert not LIVE.exists() and len(HEADLESS) == 41 and len(WINDOWS) == 14
    frozen = ROOT / 'candidate-sha256.csv'
    assert sha(frozen) == MANIFEST
    matches = {line[66:]: line[:64] for line in frozen.read_text('utf-8-sig').splitlines()}
    # Check all code/definitions as well as the entry points before each run.
    for name in matches:
        if name.startswith(('app/', 'rules/', 'tests/', 'content/')) or name in ['test.cmd', 'project.godot']:
            assert sha(PROJECT / name) == matches[name], name
    for path in EXES:
        assert sha(path) == sha(ROOT / 'bin' / path.name)
    loops = re.findall(r'for %%S in \((.*?)\) do', (PROJECT / 'test.cmd').read_text())
    assert [line.split() for line in loops] == [HEADLESS, WINDOWS]
    assert not any((PROJECT / path).is_symlink() for path in ('.tools', '.tools/bin'))


def observe(parent, tracks):
    snap = K.CreateToolhelp32Snapshot(2, 0)
    assert snap != C.c_void_p(-1).value
    try:
        entry = Proc()
        entry.size = C.sizeof(entry)
        found = K.Process32FirstW(W.HANDLE(snap), C.byref(entry))
        while found:
            if (entry.ppid == parent or entry.ppid in tracks) and entry.pid not in tracks and entry.exe in [p.name for p in EXES]:
                handle = K.OpenProcess(0x1000, False, entry.pid)
                if handle:
                    size = W.DWORD(32768)
                    path = C.create_unicode_buffer(size.value)
                    if K.QueryFullProcessImageNameW(handle, 0, path, C.byref(size)) and Path(path.value) in EXES:
                        tracks[entry.pid] = (entry.ppid, handle, entry.exe)
                    else:
                        K.CloseHandle(handle)
            found = K.Process32NextW(W.HANDLE(snap), C.byref(entry))
    finally:
        K.CloseHandle(snap)


def process_rows(tracks, close=False):
    rows = []
    for pid, (parent, h, exe) in tracks.items():
        code = W.DWORD()
        times = [C.c_ulonglong() for _ in range(4)]
        assert K.GetProcessTimes(h, *[C.byref(t) for t in times]) and K.GetExitCodeProcess(h, C.byref(code))
        started, ended = [(n.value - 116444736000000000) / 1e7 if n.value else 0 for n in times[:2]]
        rows.append(dict(pid=pid, parent=parent, exe=exe, exit=code.value, start=started, end=ended,
                         seconds=round(ended - started, 4) if ended else None))
        if close:
            K.CloseHandle(h)
    return sorted(rows, key=lambda r: r['start'])


def witness(pid, home):
    # growth_rooms_journey.gd has no save_png branch. This is an additional
    # client-window observation; it must never be counted as a script PNG.
    @C.WINFUNCTYPE(W.BOOL, W.HWND, W.LPARAM)
    def visit(hwnd, _):
        owner = W.DWORD()
        U.GetWindowThreadProcessId(hwnd, C.byref(owner))
        if owner.value == pid and U.IsWindowVisible(hwnd):
            try:
                img = ImageGrab.grab(window=hwnd)
                if img.width > 500 and img.height > 300:
                    center = img.crop((80, 80, img.width - 80, img.height - 80))
                    if len(set(center.resize((80, 50)).getdata())) > 50:
                        img.save(home / f'journey-window-{pid}-{time.time_ns()}.png')
            except OSError:
                pass
        return True
    U.EnumWindows(visit, 0)


def analyze(home, out, row, procs, targets):
    log = home / 'stdout.log'
    err = home / 'stderr.log'
    pages = log.read_text(encoding='utf-8', errors='replace')
    logs = [log, err, *sorted((home / 'testdata').rglob('*.log'))]
    all_logs = {str(f): sha(f) for f in logs}
    dump(out / 'logs.json', all_logs)
    issues = []
    for f in logs:
        for i, line in enumerate(f.read_text(encoding='utf-8', errors='replace').splitlines(), 1):
            if re.search(r'ERROR:|WARNING:|^FAIL(?: |:)|^BLOCKED|CRASH|SCRIPT ERROR|^WARNING\b', line):
                issues.append(dict(file=str(f), line=i, message=line))
    dump(out / 'diagnostics.json', issues)
    row['warnings'] = sum('WARNING' in x['message'] for x in issues)
    row['errors'] = len(issues) - row['warnings']
    row['stdout_sha256'] = sha(log)
    row['stderr_sha256'] = sha(err)
    row['all_passed_lines'] = pages.splitlines().count('All checks passed')
    row['builds'] = re.findall(r'^GuWorld .+ ready: [1-9]\d* characters, [1-9]\d* weapons, [1-9]\d* items, [1-9]\d* killer moves, [1-9]\d* arenas$', pages, re.M)
    row['engine_banners'] = pages.count('Godot Engine v4.8.stable.official.6b1d9928d')
    consoles = [r for r in procs if r['exe'] == EXES[0].name]
    engines = [r for r in procs if r['exe'] == EXES[1].name]
    row['consoles'], row['engines'] = len(consoles), len(engines)
    matches = list(re.finditer(r'^Testing (rendered )?([a-z0-9_]+)(?: captures)?$', pages, re.M))
    counts = []
    artifacts = []
    for i, (mode, name) in enumerate(targets):
        c = consoles[i] if i < len(consoles) else {}
        e = next((r for r in engines if r['parent'] == c.get('pid')), {})
        selected = []
        for f in (home / 'testdata').rglob('*'):
            if not f.is_file() or not c or not c['start'] <= f.stat().st_mtime <= c['end']:
                continue
            if f.suffix not in ['.v1', '.png']:
                continue
            resolution = ''
            if f.suffix == '.png':
                with Image.open(f) as im:
                    im.load()
                    assert im.width > 0 and im.height > 0
                    resolution = '%dx%d' % im.size
                selected.append(f)
            if mode == 'rendered':
                artifacts.append(dict(suite=name, path=str(f), sha256=sha(f), bytes=f.stat().st_size,
                                      resolution=resolution, mtime=f.stat().st_mtime))
        if mode == 'build':
            ok = len(row['builds']) == 1
            summary = row['builds']
            extra = []
            start_line = pages[:pages.index(row['builds'][0])].count('\n') + 1 if ok else 0
        else:
            j = i - int(mode == 'rendered')
            head = matches[j] if j < len(matches) else None
            start_line = pages[:head.start()].count('\n') + 1 if head else 0
            text = pages[head.end():matches[j+1].start() if j+1<len(matches) else None] if head else ''
            expected = 'a1_world' if name == 'growth_a1' else name
            lines = [line for line in text.splitlines() if re.search(r'\bchecks=|\bfailures=', line)]
            summary = [line for line in lines if line.lower().startswith(expected + ' ')]
            extra = [line for line in lines if line not in summary]
            progress = {'growth_rooms_gates': ['R3 original'], 'growth_rooms_combat': ['R4 A', 'R4_SPECIAL'],
                        'growth_rooms_save': ['R6_BASE through_upgrade', 'R6_SERVICE_REJECTIONS']}
            # R3/R4/R6 print progress counters. Check every counter, but
            # require precisely one final summary with the suite's own name.
            ok = bool(head and head.group(2) == name and bool(head.group(1)) == (mode == 'rendered')
                      and len(summary) == 1
                      and re.fullmatch(expected + r' checks=[1-9]\d* failures=0' +
                          (r' draws=[1-9]\d* capture=' + ('true' if mode == 'rendered' else 'false') if name == 'growth_a7' else ''),
                          summary[0], re.I)
                      and [l.split(' checks=')[0] for l in extra] == progress.get(name, [])
                      and all(re.search(r'\bchecks=[1-9]\d* failures=0(?: |$)', l) for l in extra)
                      and not re.search(r'\bfailed=[1-9]\d*|\bskipped=[1-9]\d*', text))
            if name == 'growth_rooms_journey':
                ok = ok and re.findall(r'^COMPLETE (\w+)$', text, re.M) == ['v1', 'well', 'relic', 'mine']
        native = len(selected)
        saves = sum(a['suite'] == name and a['path'].endswith('.v1') for a in artifacts)
        if mode == 'rendered':
            ok = ok and (native > 0 or (name == 'growth_rooms_journey' and saves > 0))
        counts.append(dict(mode=mode, name=name, line=start_line, console=c.get('pid'), console_exit=c.get('exit'),
                           engine=e.get('pid'), exit=e.get('exit'), seconds=c.get('seconds'),
                           native_png=native, saves=saves, summary=' | '.join(summary), progress=' | '.join(extra),
                           ok=bool(ok and c.get('exit') == 0 and e.get('exit') == 0)))
    table(out / 'suites.csv', counts)
    table(out / 'rendered-files.csv', artifacts)
    row.update(failed=[r['mode'] + ':' + r['name'] for r in counts if not r['ok']],
               png=len(list((home/'testdata').rglob('*.png'))), blocks=len(matches),
               external_frames=[str(f) for f in home.glob('journey-window-*.png')])
    row['verified'] = bool(not row['failed'] and len(matches) + 1 == len(targets) == len(consoles)
                           == len(engines) == row['engine_banners'] and not row['errors'] and row['exit'] == 0
                           and not row['timeout'] and row['all_passed_lines'] == 1)


def run(tag, capture):
    guard()
    name = tag + ('-capture' if capture else '-headless')
    out = EV / name
    home = BASE / 'env' / name
    out.mkdir()
    home.mkdir()
    env = os.environ.copy()
    for key in 'APPDATA LOCALAPPDATA TEMP TMP HOME USERPROFILE XDG_CACHE_HOME XDG_DATA_HOME XDG_CONFIG_HOME'.split():
        (home / key).mkdir()
        env[key] = str(home / key)
    env.update(__GL_SHADER_DISK_CACHE_PATH=env['LOCALAPPDATA'], MESA_SHADER_CACHE_DIR=env['LOCALAPPDATA'])
    cmd = ['cmd', '/c', 'test.cmd'] + (['--capture'] if capture else [])
    targets = [('headless', s) for s in HEADLESS] + [('build', 'check-build')]
    if capture:
        targets += [('rendered', s) for s in WINDOWS]
    t = time.monotonic()
    row = dict(command=' '.join(cmd), start=now(), manifest=MANIFEST, test_cmd_sha256=sha(PROJECT/'test.cmd'),
               cwd=str(PROJECT), stdout=str(home/'stdout.log'), stderr=str(home/'stderr.log'),
               appdata=str(LIVE), archived=str(home/'testdata'), timeout=False,
               environment={k: env[k] for k in ['APPDATA','TEMP','TMP','LOCALAPPDATA']},
               observer=sha(Path(__file__)), engines_sha256={str(p):sha(p) for p in EXES})
    tracks = {}
    shot_time = 0
    worker = None
    with (home/'stdout.log').open('wb') as so, (home/'stderr.log').open('wb') as se:
        p = subprocess.Popen(cmd, cwd=PROJECT, stdin=subprocess.DEVNULL, stdout=so, stderr=se, env=env)
        row['pid'] = p.pid
        dump(out/'started.json', row)
        previous = -1
        try:
            while True:
                observe(p.pid, tracks)
                if len(tracks) != previous:
                    rows = process_rows(tracks)
                    table(out/'progress.csv', rows)
                    previous = len(tracks)
                    index = max(0, (previous - 1) // 2)
                    dump(out/'progress.json', dict(utc=now(), command=row['command'], pid=p.pid, seen=previous,
                         current=targets[index] if index < len(targets) else 'extra', seconds=round(time.monotonic()-t,2),
                         previous_exit_codes=[r['exit'] for r in rows if r['end']], stdout=str(home/'stdout.log')))
                if capture and len(tracks) >= 2 * len(targets) and time.monotonic() - shot_time > 4:
                    if worker is None or not worker.is_alive():
                        shot_time = time.monotonic()
                        pid = next((r['pid'] for r in reversed(rows) if r['exe']==EXES[1].name), None)
                        if pid and len(list(home.glob('journey-window-*.png'))) < 6:
                            worker = threading.Thread(target=witness, args=(pid, home), daemon=True)
                            worker.start()
                if time.monotonic() - t > 6 * 3600:
                    row['timeout'] = True
                    subprocess.run(['taskkill','/T','/PID',str(p.pid),'/F'], stdout=se, stderr=se)
                try:
                    row['exit'] = p.wait(0.15)
                    break
                except subprocess.TimeoutExpired:
                    continue
        finally:
            if p.poll() is None:
                subprocess.run(['taskkill','/T','/PID',str(p.pid),'/F'], stdout=se, stderr=se)
                p.wait()
            row['end'] = now()
            row['seconds'] = round(time.monotonic() - t, 3)
            procs = process_rows(tracks, True)
            table(out/'processes.csv', procs)
            dump(out/'exit.json', row)
    if worker:
        worker.join(3)
    if LIVE.exists():
        LIVE.rename(home/'testdata')
    analyze(home, out, row, procs, targets)
    dump(out/'result.json', row)
    print(name, row['exit'], row['seconds'], row['failed'], row['verified'], flush=True)
    return row['verified']


if __name__ == '__main__':
    assert len(sys.argv) == 2 and re.fullmatch(r'cmd-[a-z0-9-]+', sys.argv[1])
    results = [run(sys.argv[1], mode) for mode in [False, True]]
    sys.exit(int(not all(results)))
