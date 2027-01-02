"""Q10 supplement. Usage: qd_creation.py MIXED_TAG NEW_TAG (see qd_notes.md)."""
import re
import sys
from pathlib import Path
from qd_replay import BASE, ENTRY, EV, PROJECT, load, run, sha, table


def main(source, tag):
    assert __debug__ and BASE.name == 'Qd-BC' and PROJECT.name == 'project' and PROJECT.drive.upper() == 'F:'
    assert all(re.fullmatch('[a-z0-9-]+', name) for name in (source, tag))
    src = load(EV / f'mixed-{source}-write/result.json')
    assert src['passed'] and not src['exit']
    files = []
    failed = []
    for mode in ('clean', 'short', 'cut'):
        prior = src
        for phase in ('write', 'read'):
            label = f'creation-{tag}-{mode}-{phase}'
            try:
                run(label, ENTRY + 'creation', args=[phase, mode], seed=Path(prior['data']))
            except RuntimeError:
                failed.append(label)
            result = load(EV / label / 'result.json')
            assert prior['end'] < result['start']
            root = Path(result['data']) / 'qd/mixed'
            for f in sorted(root.rglob('*')):
                if f.is_file():
                    files.append(dict(label=label, name=f.relative_to(root).as_posix(), path=str(f),
                                      bytes=f.stat().st_size, sha256=sha(f), mtime_ns=f.stat().st_mtime_ns,
                                      start=result['start'], end=result['end'], exit=result['exit'], log=result['log']))
            if not result['passed']:
                break
            prior = result
    table(EV / f'creation-{tag}-files.csv', files)
    print('Q10 creation failed:', failed, flush=True)
    return int(bool(failed))


if __name__ == '__main__':
    sys.exit(main(*sys.argv[1:]))
