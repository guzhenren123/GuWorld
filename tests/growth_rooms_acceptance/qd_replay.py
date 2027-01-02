"""Isolated Q09–Q11 replay. Run with Python -B in a verified *copy* on F:.

Usage: py -3 -B -X utf8 tests/growth_rooms_acceptance/qd_replay.py TAG cold mixed ui movie index
The user data of each cold reader is seeded only after its writer exits.
Never writes to the frozen candidate or to the main workspace.
"""
from pathlib import Path
from datetime import datetime, timezone
import csv
import hashlib
import json
import os
import re
import shutil
import subprocess as sp
import sys
import time

PROJECT = Path(__file__).resolve().parents[2]
BASE = PROJECT.parent
ENV = BASE / 'env'
EV = BASE.parent / 'evidence/Qd'
ENGINE = BASE.parent / 'bin/Godot_v4.8-stable_win64_console.exe'
GROWTH = 'APPDATA/Godot/app_userdata/GuWorld'
ENTRY = 'growth_rooms_acceptance/qd_'
STAGES = ['entry', 'gap', 'fork', 'shop', 'half', 'end']
OLD = ['dungeon.v1', 'brotato.v1', 'meta_progress.v1']


def sha(f):
    return hashlib.sha256(f.read_bytes()).hexdigest()


def load(f):
    return json.loads(f.read_text(encoding='utf-8'))


def dump(file, obj):
    file.write_text(json.dumps(obj, ensure_ascii=False, indent=2), encoding='utf-8')


def table(file, rows):
    with file.open('w', encoding='utf-8-sig', newline='') as stream:
        w = csv.DictWriter(stream, fieldnames=list(rows[0]))
        w.writeheader()
        w.writerows(rows)


def now():
    return datetime.now(timezone.utc).isoformat()


def run(name, entry, size='', args=(), seed=None):
    home, evidence = ENV / name, EV / name
    home.mkdir()
    evidence.mkdir()
    env = os.environ.copy()
    for key in 'APPDATA LOCALAPPDATA TEMP TMP HOME USERPROFILE XDG_CACHE_HOME XDG_DATA_HOME XDG_CONFIG_HOME'.split():
        (home / key).mkdir()
        env[key] = str(home / key)
    env.update(__GL_SHADER_DISK_CACHE_PATH=env['LOCALAPPDATA'], MESA_SHADER_CACHE_DIR=env['LOCALAPPDATA'])
    if seed is not None:
        shutil.copytree(seed / 'qd', home / GROWTH / 'qd')
        if entry == ENTRY + 'mixed':
            for old in OLD:
                shutil.copy2(seed / old, home / GROWTH / old)
    opts = ['--windowed', '--resolution', size, '--audio-driver', 'Dummy'] if size else ['--headless']
    if entry == ENTRY + 'movie' and '--native-frames' not in args:
        opts.extend(['--write-movie', str(home / 'capture.avi'), '--fixed-fps', '15'])
    elif '--native-frames' in args:
        opts.extend(['--fixed-fps', '15'])
    cmd = [str(ENGINE), *opts, '--path', '.', '--script', f'res://tests/{entry}.gd',
           '--quit-after', '900' if size else '360']
    if args or size:
        cmd.append('--')
        if size:
            cmd.extend(['--capture', '--no-transitions'])
            if size == '960x600':
                cmd.append('--small-window')
        cmd.extend(args)
    t = time.monotonic()
    row = dict(name=name, cwd=str(PROJECT), cmd=sp.list2cmdline(cmd), start=now(),
               home=str(home), data=str(home / GROWTH), log=str(home / 'stdout.log'),
               stderr=str(home / 'stderr.log'), timeout=3600)
    with Path(row['log']).open('wb') as so, Path(row['stderr']).open('wb') as se:
        p = sp.Popen(cmd, cwd=PROJECT, env=env, stdout=so, stderr=se, stdin=sp.DEVNULL)
        row['pid'] = p.pid
        dump(evidence / 'started.json', row)
        try:
            row['exit'] = p.wait(row['timeout'])
        except sp.TimeoutExpired:
            row['timed_out'] = True
            sp.run(['taskkill', '/T', '/PID', str(p.pid), '/F'], stdout=se, stderr=se)
            row['exit'] = p.wait()
    row.update(seconds=round(time.monotonic() - t, 3), end=now())
    logs = [Path(row['log']), Path(row['stderr']), *home.rglob('godot*.log')]
    text = '\n'.join(f.read_text(encoding='utf-8', errors='replace') for f in logs)
    lines = Path(row['log']).read_text(encoding='utf-8').splitlines()
    summaries = [line for line in lines if 'checks=' in line or 'failures=' in line]
    title = entry.split('/')[-1].upper()
    expected = title + r' checks=([1-9]\d*) failures=(0)'
    parsed = [re.fullmatch(expected, line) for line in summaries]
    ok = len(parsed) == 1 and parsed[0] is not None
    row.update(summaries=[parsed[0].groups()] if ok else summaries, logs={str(f): sha(f) for f in logs},
               errors=text.count('ERROR:'), warnings=text.count('WARNING:'), png=len(list(home.rglob('*.png'))))
    frames = len(list((home / GROWTH / 'qd-movie/frames').glob('*.png')))
    row['native_frames'] = frames
    row['passed'] = (ok and row['exit'] == 0 and not row.get('timed_out') and not row['errors']
                     and not re.search(r'^FAIL\b|^BLOCKED\b', text, re.M)
                     and ('--native-frames' not in args or frames >= 350)
                     and (not size or row['png'] - frames == (22 if entry == ENTRY + 'movie' else 130)))
    dump(evidence / 'result.json', row)
    print(name, row['exit'], summaries, row['passed'], flush=True)
    if not row['passed']:
        raise RuntimeError(row['log'])


def native_movie(name, size):
    import cv2
    home = ENV / name
    root = home / GROWTH / 'qd-movie'
    frames = sorted((root / 'frames').glob('*.png'))
    dim = tuple(map(int, size.split('x')))
    video = home / 'capture.avi'
    stream = cv2.VideoWriter(str(video), cv2.VideoWriter_fourcc(*'MJPG'), 15.0, dim)
    assert stream.isOpened()
    index = []
    try:
        for i, f in enumerate(frames):
            image = cv2.imread(str(f))
            assert f.stem == f'{i:04d}' and image.shape[:2] == dim[::-1]
            stream.write(image)
            index.append(dict(frame=i, path=str(f), sha256=sha(f)))
    finally:
        stream.release()
    assert len(index) >= 350
    marks = re.findall(r'^QD FRAME \d+ (\w+) ([a-z-]+) t=\d+ sample=(\d+) ',
                       (home / 'stdout.log').read_text(encoding='utf-8'), re.M)
    assert len(marks) == 22
    for mode, label, n in marks:
        assert index[int(n)]['sha256'] == sha(root / f'{mode}-{label}.png')
    table(EV / name / 'frames.csv', index)
    print(name, 'native frames', len(index), 'keyframe matches', len(marks), sha(video))


def index_cases(tag):
    failed = []
    for phase, source in [('list', f'mixed-{tag}-write'), ('again', f'mixed-{tag}-read'),
                          ('save', f'mixed-{tag}-read'), ('saved', f'index-{tag}-save')]:
        # Never replay in the original fault directory. Keep even a failed
        # inspection intact, and measure the next normal save separately.
        prior = load(EV / source / 'result.json')
        if not prior.get('passed'):
            raise RuntimeError('Missing clean save for ' + phase)
        try:
            run(f'index-{tag}-{phase}', ENTRY + 'index', args=[phase], seed=Path(prior['data']))
        except RuntimeError as why:
            failed.append(str(why))
    if failed:
        raise RuntimeError('Q10 disk diagnostics failed: ' + ', '.join(failed))


def cold_table(label):
    results = []
    spans = []
    for stage in STAGES:
        name = f'cold-{label}-{stage}'
        w, r = [load(EV / (name + '-' + suffix) / 'result.json') for suffix in ['write', 'read']]
        writer, reader = [Path(x['data']) / 'qd' for x in [w, r]]
        for row in [w, r]:
            assert row['passed'] and row['exit'] == row['errors'] == 0
            assert all(sha(Path(path)) == value for path, value in row['logs'].items())
            lines = [s for s in Path(row['log']).read_text(encoding='utf-8').splitlines()
                     if 'checks=' in s or 'failures=' in s]
            assert len(lines) == 1 and re.fullmatch(r'QD_COLD checks=[1-9]\d* failures=0', lines[0])
        assert w['end'] <= r['start']
        assert all(sha(f) == sha(reader / f.relative_to(writer)) for f in writer.rglob('*') if f.is_file())
        a, b = load(writer / 'write.json'), load(reader / 'read.json')
        assert a['fields'] == b['fields'] and a['files'] == b['files'] and a['pid'] != b['pid']
        assert len(a['files']) == 3 and all(sha(writer / 'growth' / file) == info['sha256']
                                             for file, info in a['files'].items())
        assert 'equal_blocks=true equal_fields=true equal_next=true equal_disk=true' in Path(r['log']).read_text(encoding='utf-8')
        f, t, u = a['fields'], a['time'], b['time']
        slot = a['files']['characters/river-000001.v1']
        room = {'half':'c1.r10.a', 'end':'c1.r10.a', 'shop':'c1.r04.a'}.get(stage, 'c1.r01.a')
        assert f['rooms']['attempts'][room] == 1 and f['stage'] == stage
        results.append(dict(stage=stage, room=room, attempt=1, seed=f['seed'], arena=f['arena'], difficulty=f['difficulty'],
            writer=a['pid'], reader=b['pid'], check_write=w['summaries'][0][0], check_read=r['summaries'][0][0],
            exit_write=w['exit'], exit_read=r['exit'], write_start=w['start'], write_end=w['end'], read_start=r['start'], read_end=r['end'],
            foot=f['foot'], status=f['status'], choices=f['choices'], uid_hp=[(x[0], x[2]) for x in f['uid_id_hp_index']],
            queue_left=f['queue']['left'], cursor=f['queue']['cursor'], rng=f['rng_state'], gold=f['gold'], bag=f['materials'],
            disk=f['disk'], revision=f['rooms']['revision'], gate=f['gates'][room]['gate_state'], services=f['rooms']['services'],
            commands=f['command_count'], cleared=len(f['rooms']['trail']), events=len(f['events']),
            generate_us=t['build_us'], enter_us=t['entry_us'][room], f5_us=t['f5_us'], read_us=u['slot1_us'],
            cold_frame_us=u['first_us'], reinforce_us=u.get('reinforcement_us',''), role_bytes=slot['bytes'],
            all_bytes=sum(o['bytes'] for o in a['files'].values()), role_sha256=slot['sha256'], write_log=w['log'], read_log=r['log'],
            write_dir=str(writer), read_dir=str(reader), oracle_sha256=sha(writer / 'before.var')))
        for door, elapsed in t['entry_us'].items():
            spans.append(dict(stage=stage, door=door, attempt=1, us=elapsed))
    table(EV / f'cold-{label}.csv', results)
    table(EV / f'crossing-{label}.csv', spans)
    print('Q09 verified:', len(results), 'cold reads,', len(spans), 'crossings')


if __name__ == '__main__':
    assert __debug__ and BASE.name == 'Qd-BC' and PROJECT.name == 'project' and PROJECT.drive.upper() == 'F:'
    assert len(sys.argv) >= 3 and re.fullmatch('[a-z0-9-]+', sys.argv[1])
    tag = sys.argv[1]
    for task in sys.argv[2:]:
        if task in ('cold', 'mixed'):
            for suffix in STAGES if task == 'cold' else ['']:
                name = '-'.join(filter(None, [task, tag, suffix]))
                for phase in ['write', 'read']:
                    run(name + '-' + phase, ENTRY + task, args=list(filter(None, [phase, suffix])),
                        seed=ENV / (name + '-write') / GROWTH if phase == 'read' else None)
            if task == 'cold':
                cold_table(tag)
        elif task == 'audit':
            cold_table(tag)
        elif task == 'index':
            index_cases(tag)
        elif task in ('ui', 'movie', 'small'):
            for size in (['960x600'] if task == 'small' else ['1280x800', '960x600']):
                if task == 'ui':
                    run(f'ui-{size}-{tag}', 'growth_rooms_ui', size)
                else:
                    name = f'movie-{size}-{tag}'
                    run(name, ENTRY + 'movie', size, args=['--native-frames'])
                    native_movie(name, size)
        else:
            raise ValueError(task)
