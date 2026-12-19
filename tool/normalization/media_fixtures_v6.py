"""Re-expresses the frozen v5 Media action fixtures in history format v6.

Independent Python canonical SHA-256 (design/schema.md "History format v6").
The frozen v5 files stay unchanged; each `<name>.applog` gets a sibling
`<name>.v6.applog`: record 1 of a converted (sealed) prefix of the same
space, epoch and writer, holding the byte-identical operations with their
anchors (what the offline conversion writes). Run from the repository root.

The retired r1 operations are only refused, so their v6 copies may differ:
the person names in their values (`who` lists) become the neutral test
name Kim.
"""
import hashlib
import json
from pathlib import Path

DIR = Path(__file__).resolve().parents[2] / 'test/fixtures/media'
NAMES = ['import-action-v1', 'import-families-v1', 'import-action-r2']


def canonical(value):
    return json.dumps(value, ensure_ascii=False, sort_keys=True, separators=(',', ':'))


def digest(value):
    return hashlib.sha256(value.encode()).hexdigest()


def genesis6(space, epoch, writer):
    return digest('tandemlog:app-genesis:v6\n' + canonical(dict(
        format='tandemlog.history', version=6, space=space, epoch=epoch, writer=writer)))


def neutral(value):
    if isinstance(value, dict):
        return {k: (['Kim'] * len(v) if k == 'who' and isinstance(v, list) else neutral(v))
                for k, v in value.items()}
    if isinstance(value, list):
        return [neutral(v) for v in value]
    return value


for name in NAMES:
    v5 = json.loads((DIR / f'{name}.applog').read_text().splitlines()[0])
    space, epoch, writer = v5['space'], v5['epoch'], v5['writer']
    head = genesis6(space, epoch, writer)
    ops, prior, logical = [], head, 0
    for effect in v5['effects']:
        op = json.loads(effect['raw'])
        if op['operation']['revision'] == 1:
            op['value'] = neutral(op['value'])
        prefix = 'history.' if effect['kind'].startswith('history.') else ''
        o = dict(type=f"{prefix}{op['module']}.{op['operation']['family']}/{op['operation']['revision']}",
                 value=op['value'], clock=op['clock'])
        if op['subject'] != space: o['subject'] = op['subject']
        if op['identity'] != dict(writer=writer, sequence=logical + 1): o['id'] = op['identity']
        if op['author'] != writer: o['author'] = op['author']
        if op['predecessor'] != prior: o['predecessor'] = op['predecessor']
        if op['referenceHash'] != op['contentHash']: o['referenceHash'] = op['referenceHash']
        if op['identity']['writer'] == writer:
            logical = max(logical, op['identity']['sequence'])
        prior = op['contentHash']
        ops.append(o)
    body = dict(clock=int(json.loads(v5['effects'][-1]['raw'])['clock']) // 10**6, ops=ops)
    if v5.get('provenance') is not None: body['provenance'] = v5['provenance']
    full = digest('tandemlog:app-action:v6\n' + head + '\n' + canonical(body))
    (DIR / f'{name}.v6.applog').write_text(canonical(dict(body, hash=full[:32])) + '\n')
