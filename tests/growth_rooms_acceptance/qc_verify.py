"""Check both copies, eight separately recorded suites, and index Qc evidence."""
import argparse
import csv
import datetime as dt
import hashlib
import json
import re
import zipfile
from pathlib import Path

from qc_run import sha, now


HERE = Path(__file__).resolve().parent
PROJECT = HERE.parents[1]
LAB = PROJECT.parent
ROOT = LAB.parent
OUT = ROOT / 'evidence' / 'Qc'
MANIFEST = '93A02436E324B2613C926231E26671808BF0ADA561CCB97D61E2943314BD58C2'
SUITES = {'main0', 'main17', 'retry0', 'retry17', 'boss0', 'boss17', 'alt0', 'empty17'}
GROUPS = {'app/growth', 'rules/growth', 'tests/growth_rooms_acceptance', 'tests/growth_rooms_journey.gd',
          'growth_ui_and_x_tests'}
ENGINES = {'Godot_v4.8-stable_win64_console.exe': 'ED6B4FF9746751385A42427BC2000307002A220D3672A9AED9C0FEA44669527E',
           'Godot_v4.8-stable_win64.exe': '8C7728414C31641C0CE9411DC0E00F2F06915890D7FBF94E63B6592379EE491C'}


def require(ok, why):
    if not ok:
        raise ValueError(str(why))


def read_json(path):
    return json.loads(path.read_text(encoding='utf-8-sig'))


def coverage(name, rows):
    """Require evidence for every requested branch even if the driver exits early."""
    def match(action, room=''):
        return [e for e in rows if e['action'].startswith(action) and e['room'].endswith(room)]

    def one(action, room=''):
        candidates = match(action, room)
        require(len(candidates) == 1, (name, room, action, len(candidates)))
        return candidates[0]

    require(rows[0]['tick'] == 0 and rows[0]['gold'] == 30 and not rows[0]['trail'], name)
    require(rows[0]['actual'][0]['generator_version'] == 2 and rows[0]['site'] == 'D3', name)
    require(all(e['gate'] == e['room'] + ':gate' for e in rows), name)
    require([e['tick'] for e in rows] == sorted(e['tick'] for e in rows), name)
    visits = match('Q06 跨入')
    require([e['room'] for e in visits] == [e['room'] for e in match('进入 ')
            if e['action'] in ('进入 shop_room', '进入 forge_room', '进入 event_room')], name)
    for e in visits:
        v = e['actual']
        require(v['gold'][0] == v['gold'][1] and v['hp'][0] == v['hp'][1] and v['feed'][0] == v['feed'][1]
                and v['alive'] == v['left'] == v['spawn_cells'] == 0 and v['receipt'] == [0]*6, e)
    if name.startswith('main'):
        one('Q06 跨入 shop_room', '04.a')
        one('Q06 跨入 forge_room', '07.a')
        one('Q06 不买离开', '04.a')
        one('Q06 主场景确认 material:mortal', '04.a')
        one('Q06 主场景确认 nurture:', '07.a')
        require(match('Q06 泉边') and match('Q06 实战帧恢复'), name)
        for e in match('Q06 泉边'):
            hp, healed, cap, refusal, _ = e['actual']
            require(hp < healed == min(cap, hp + (cap+3)//4) and refusal == 'already_claimed', e)
        for depth in ('05.a', '08.a'):
            one('进入 elite_room', depth)
            roster = one('Q06 战斗开场', depth)['actual']
            require([x[2] for x in roster] == [True, True, False, False], roster)
            final = one('Q06 实际编制与清房', depth)['actual']
            require(len(set(final['uids'])) == 8 and final['elites'] >= 2, final)
        if name == 'main0':
            a, b = (one('Q06 主战蛊首次实际冷却', room)['actual'] for room in ('01.a', '02.a'))
            require(a[0] == b[0] and [a[1], b[1]] == [0, 5] and abs(b[2]*1.05 - a[2]) < 1e-8, [a, b])
            one('Q06 略过服务', '06.a')
        require(one('Q07 实战只余一敌')['actual'][:2] == ['boss', 9], name)
    if name in ('alt0', 'empty17'):
        one('Q06 跨入 event_room', '04.b' if name == 'alt0' else '03.a')
        expected_stalls = ['06.a', '07.b'] if name == 'alt0' else ['04.a', '05.b']
        denied = match('Q06 零余额尝试')
        require([e['room'][-4:] for e in denied] == expected_stalls, name)
        for e in denied:
            require(e['actual'][:3] == [0, False, 'unmet'] and e['actual'][3]['reason'] == '元石不足', e)
        require(one('进入 forge_room' if name == 'alt0' else '进入 mine_room',
                    '08.c' if name == 'alt0' else '06.a')['gold'] == 0, name)
    if name.startswith(('boss', 'main')):
        gates = match('Q07 第九房已清')
        require(gates and all(len(e['actual']) == 1 and e['actual'][0]['gate_id'] == 'c1.r10.a:gate'
                              and len(e['trail']) == 9 for e in gates), name)
        require(all(len(e['trail']) < 10 for e in rows[:-1]), name)
        final = one('Q07 存活全清')['actual']
        require(len(set(final['uids'])) == 6 and final['boss'] and '10/10' in final['hint']
                and final['alive'] == final['left'] == 0 and final['hp'] > 0, final)
    if name.startswith('boss'):
        first = name == 'boss0'
        marker = 'Q07 boss-first' if first else 'Q07 boss-alone'
        require(len(match(marker)) == len(match('Q07 fifth-escort')) == 2, name)
        require(all(abs(e['actual'][-1] - 1.8) < 1e-8 for e in match('Q07 fifth-escort')), name)
        if first:
            require(all('增援将至' in e['actual'][0] for e in match('Q07 four-escorts-down')), name)
        before = one('Q07 单个 A4.hit')
        after = one('Q07 同帧')
        v = before['actual']
        require(before['tick'] == after['tick'] == v['tick'] and min(v['before_hp']) > 0
                and v['after_hp'] <= 0 and v['player_dead'] and v['left'] == v['alive'] == 0, v)
        require(after['actual'][:4] == ['active' if first else 'defeat', first, 9, False], after)
        if first:
            require(rows[-1]['attempt'] == 1 and rows[-1]['uses'] == 1, name)
        else:
            camp = one('mutual / 回营')['actual']
            require(camp['old'] == camp['camp'] and camp['receipt'] == 'c1.r09.c' and
                    rows[-1]['attempt'] == 2 and sorted(final['replayed']) == list(range(6))
                    and final['xp'] == final['mortal'] == final['spirit'] == 0, name)
    if name.startswith('retry'):
        ways = ['pause', 'fast', 'again'] if name == 'retry0' else ['no-life']
        require(len(match('重读 / 请求旁门')) == len(ways), name)
        for i, way in enumerate(ways, 1):
            camp, retry = one(way + ' / 回营'), one(way + ' / 原路重试')
            v = camp['actual']
            require(v['result']['outcome'] == ('retreat' if way in ('pause', 'fast') else 'defeat')
                    and v['retry'] and v['choices'] == [camp['room']] and '重试' in v['hint'] and v['path']
                    and v['feed'] == [camp['feed']]*3 and v['uses'] == [int(way == 'again')]*2, camp)
            require(camp['attempt'] == i and retry['attempt'] == i+1 and camp['trail'] == retry['trail']
                    and camp['room'] == retry['room'] and camp['feed'] == retry['feed'] and
                    camp['actual']['old'] == camp['actual']['camp'] and camp['uses'] == retry['uses'], way)
        for e in match('重读 / 请求旁门'):
            require(e['actual'] == ['blocked', e['gate']], e)
        require(len(rows[-1]['actual']['replayed']) == 3, name)
    if name in ('retry0', 'boss0'):
        rewind = one('致命判定 / 春秋蝉')['actual']
        require(rewind['uses'] == [0, 1] and rewind['luck'] == [10, 0] and rewind['elapsed'] == 0
                and rewind['sources'][0] == rewind['sources'][2] < rewind['sources'][1]
                and rewind['essence'][0] - rewind['essence'][2] == 0.2*rewind['cap'], name)


def check_copy(base, prefix):
    template = ROOT / 'candidate-sha256.csv'
    require(sha(template) == MANIFEST, template)
    expect = {line[66:]: line[:64] for line in template.read_text(encoding='utf8').splitlines()}
    require(len(expect) == 3736, 'manifest size')
    rows = []
    wrong = []
    for rel, expected in expect.items():
        p = base / rel
        value = sha(p) if p.is_file() else 'MISSING'
        if value != expected:
            wrong.append(rel)
        rows.append(value + '  ' + rel + '\n')
    files = {p.relative_to(base).as_posix() for p in base.rglob('*') if p.is_file()}
    extras = sorted(files - set(expect))
    bad = [p for p in extras if base != PROJECT or not re.fullmatch(
        r'tests/growth_rooms_acceptance/qc_[a-z0-9_]+\.(gd|py|md)', p)]
    path = OUT / f'{prefix}-{base.name}.sha256'
    path.write_bytes(''.join(rows).encode('utf8'))
    groups = {}
    frozen = read_json(ROOT / 'freeze.json')['groups']
    require(set(frozen) == GROUPS, frozen.keys())
    for group, expected in frozen.items():
        # freeze.json's groups use 'path HASH\n', whereas candidate-sha256.csv
        # uses 'HASH  path\n'. Recompute both formats from the actual files.
        names = ('tests/growth_rooms_ui.gd', 'tests/growth_rooms_x.gd') if group == 'growth_ui_and_x_tests' else (group,)
        subset = ''.join(f'{r[66:-1]} {r[:64]}\n' for r in rows
                         if r[66:-1] in names or r[66:].startswith(group + '/'))
        digest = hashlib.sha256(subset.encode('utf8')).hexdigest().upper()
        groups[group] = digest
        if digest != expected['manifest_sha256'] or subset.count('\n') != expected['files']:
            wrong.append(group)
    return {'copy': str(base), 'rows': len(rows), 'sha': sha(path), 'mismatch': wrong,
            'groups': groups, 'extra': extras, 'unexpected': bad}


def check_run(tag, records, entries):
    require(re.fullmatch('[a-z0-9-]+', tag), tag)
    folder = OUT / tag
    result = read_json(folder / 'result.json')
    name = result['suite']
    require(name in SUITES and result['manifest'] == MANIFEST, tag)
    require(result['engine'] == sha(ROOT / 'bin' / 'Godot_v4.8-stable_win64_console.exe'), tag)
    require(result['passed'] and result['exit_code'] == result['errors'] == 0 and not result['timeout_hit'], tag)
    require(result['cwd'] == str(PROJECT) and result['environment'] == str(LAB / 'runs' / tag), tag)
    require(result['argv'] == [str(ROOT / 'bin' / 'Godot_v4.8-stable_win64_console.exe'), '--headless',
            '--path', str(PROJECT), '--log-file', str(folder / 'engine.log'), '--script',
            'res://tests/growth_rooms_acceptance/qc_chapter.gd', '--', name], tag)
    require(result['log'] == sha(folder / 'console.log'), tag)
    require(set(result['driver']) == {p.name for p in HERE.glob('qc_*.gd')} | {'qc_run.py'}, tag)
    for key, value in result['driver'].items():
        require(sha(HERE / key) == sha(folder / 'driver' / key) == value, (tag, key))
    transcript = None
    for log in (folder / 'console.log', folder / 'engine.log'):
        text = log.read_text(encoding='utf8')
        require(not re.search(r'ERROR:|^FAIL\b|^BLOCKED\b', text, re.M), log)
        lines = text.splitlines()
        require(transcript is None or transcript == lines, log)
        transcript = lines
        summaries = [s for s in lines if 'checks=' in s or 'failures=' in s]
        require(lines.count('COMPLETE ' + name) == 1 and len(summaries) == 1 and summaries == result['summaries'], log)
        match = re.fullmatch(r'QC_' + name.upper() + r' checks=([1-9][0-9]*) failures=0', summaries[0])
        require(match, log)
    events = folder / 'events.jsonl'
    event_rows = [json.loads(line) for line in events.read_text(encoding='utf8').splitlines()]
    coverage(name, event_rows)
    case = 'controlled' if name.startswith(('alt', 'boss')) else 'main'
    seed = 17 if name.endswith('17') else 0
    expected = 'stone_forest' if seed else 'qingmao'
    require(event_rows and all(e['suite'] == name and e['mode'] == case and e['seed'] == seed
            and e['arena'] == expected and e['difficulty'] == 'standard' for e in event_rows), tag)
    final = event_rows[-1]
    expected_rooms = {'retry0': 3, 'retry17': 2, 'alt0': 9, 'empty17': 6}.get(name, 10)
    require(len(final['trail']) == expected_rooms and len(set(final['trail'])) == expected_rooms, tag)
    if name != 'alt0':
        require(final['status'] == 'won' and final['actual']['progress'] == expected_rooms and final['hp'] > 0, tag)
    var_files = sorted(folder.glob('*.var'))
    require(var_files and all(p.stat().st_size > 0 for p in var_files), tag)
    stamps = [line.split()[1] for line in transcript if line.startswith('SNAP ')]
    require([p.name for p in var_files] == stamps and
            all(fn.startswith(f'{i:03d}-') for i, fn in enumerate(stamps, 1)), (tag, 'snapshot sequence'))
    messages = [(i, line) for i, line in enumerate(transcript, 1) if line.startswith('QC ')]
    require(len(messages) == len(event_rows), (tag, 'event count'))
    for no, e in enumerate(event_rows, 1):
        log_line, text = messages[no-1]
        require(text.startswith(f"QC {e['room']}/{e['attempt']} {e['action']} -> {e['expect']} : "), (tag, no))
        records.append([name, case, seed, expected, 'standard', e['hero'], e['gate'], e['attempt'], e['tick'],
                        e['action'], e['expect'], json.dumps(e['actual'], ensure_ascii=False),
                        e['hp'], e['gold'], e['feed'], e['uses'], e['status'], str(events), no,
                        str(folder / 'console.log'), log_line])
    for p in var_files + [events, folder / 'result.json', folder / 'console.log', folder / 'engine.log'] + \
            sorted((folder / 'driver').glob('qc_*')):
        entries.append(f'{sha(p)}  {p.relative_to(OUT).as_posix()}\n')
    saves = Path(result['environment']) / 'appdata' / 'Godot' / 'app_userdata' / 'GuWorld'
    roots = list(saves.glob('rooms-Q-*/' + name + '/growth'))
    require(len(roots) == 1, saves)
    require(f"QC_START {name} controlled={str(case == 'controlled').lower()} saves={roots[0].parents[1].as_posix()}/"
            in transcript, tag)
    files = {p.relative_to(roots[0]).as_posix(): sha(p) for p in sorted(roots[0].rglob('*.v1'))}
    require({'account.v1', 'index.v1', 'characters/river-000001.v1'} <= files.keys(), files)
    return {'suite': name, 'tag': tag, 'path': str(folder), 'start': result['start'], 'end': result['end'],
            'exit_code': result['exit_code'], 'summary': summaries[0], 'count': int(match[1]),
            'events': len(event_rows), 'snapshots': len(var_files), 'warnings': result['warnings'],
            'trail': final['trail'], 'environment': result['environment'], 'save_root': str(roots[0]), 'saves': files}


def archive(suites, dest):
    expected = {}
    with zipfile.ZipFile(dest, 'x', compression=zipfile.ZIP_DEFLATED) as z:
        for run in suites:
            for file, digest in run['saves'].items():
                member = run['tag'] + '/growth/' + file
                expected[member] = digest
                z.write(Path(run['save_root']) / file, member)
    with zipfile.ZipFile(dest) as z:
        require(z.testzip() is None and len(z.namelist()) == len(expected), dest)
        for member, digest in expected.items():
            require(hashlib.sha256(z.read(member)).hexdigest().upper() == digest, member)
    return {'path': str(dest), 'files': len(expected), 'sha': sha(dest)}


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('audit')
    parser.add_argument('tags', nargs='*')
    args = parser.parse_args()
    require(LAB.drive.upper() == 'F:' and LAB.name == 'Qc-BC' and PROJECT.name == 'project', PROJECT)
    require(re.fullmatch('[a-z0-9-]+', args.audit) and args.audit != 'before', args.audit)
    target = OUT / (args.audit + '.json')
    require(not target.exists(), target)
    engines = {name: sha(ROOT / 'bin' / name) for name in ENGINES}
    require(engines == ENGINES, engines)
    initial = read_json(OUT / 'before.json')
    require(initial['manifest'] == MANIFEST and initial['rows'] == 3736
            and sha(ROOT / 'bin' / 'Godot_v4.8-stable_win64_console.exe') == initial['engine'], 'before.json')
    for name in ('candidate', 'project'):
        require(initial[name] == {'hash': MANIFEST, 'mismatch': []}
                and sha(OUT / ('before-' + name + '.sha256')) == MANIFEST, name)
    records, entries = [], []
    suites = [check_run(tag, records, entries) for tag in args.tags]
    if suites:
        require(len(suites) == len(SUITES) and {s['suite'] for s in suites} == SUITES, 'suite coverage')
        suites.sort(key=lambda s: s['start'])
        for a, b in zip(suites, suites[1:]):
            require(dt.datetime.fromisoformat(a['end']) <= dt.datetime.fromisoformat(b['start']), (a, b))
        require(len({s['environment'] for s in suites}) == len(suites), 'APPDATA reuse')
        with (OUT / (args.audit + '-events.csv')).open('x', encoding='utf-8-sig', newline='') as stream:
            writer = csv.writer(stream)
            writer.writerow('套件 类型 种子 秘境 难度 人物 门 尝试 帧 操作 预期 实际 气血 元石 喂养 蝉次数 战况 事件文件 事件行 控制台 日志行'.split())
            writer.writerows(records)
        (OUT / (args.audit + '-evidence.sha256')).write_bytes(''.join(entries).encode('utf8'))
    copies = [check_copy(path, args.audit) for path in (ROOT / 'candidate', PROJECT)]
    ok = all(x['sha'] == MANIFEST and not x['mismatch'] and not x['unexpected'] for x in copies)
    report = {'time': now(), 'manifest': MANIFEST, 'engines': engines, 'copies': copies, 'suites': suites,
              'total_checks': sum(s['count'] for s in suites), 'events': len(records),
              'snapshots': sum(s['snapshots'] for s in suites), 'copies_ok': ok}
    if suites:
        report['archive'] = archive(suites, OUT / (args.audit + '-saves.zip'))
        report['driver'] = {p.name: sha(p) for p in sorted(HERE.glob('qc_*')) if p.is_file()}
    target.write_text(json.dumps(report, indent=2, ensure_ascii=False), encoding='utf8')
    print(target, 'copies_ok', ok, 'suites', len(suites), 'checks', report['total_checks'], 'events', len(records))
    require(ok, target)


if __name__ == '__main__':
    main()
