"""Independent Python spelling of history format v6 lines (design/schema.md
"History format v6", "Values on the line"), shared by the fixture
generators in this directory. Written from the design text, not from the
Dart code, so frozen fixtures cross-check the app's codec."""
import base64
import hashlib
import json
import re

MAX_SAFE = 9007199254740991
HEX64 = re.compile(r'[0-9a-f]{64}')
UUID = re.compile(r'[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}')


def canonical(value):
    return json.dumps(value, ensure_ascii=False, sort_keys=True, separators=(',', ':'))


def digest(value):
    return hashlib.sha256(value.encode()).hexdigest()


def _b64(data):
    return base64.urlsafe_b64encode(data).decode().rstrip('=')


def pack_string(s):
    if s.startswith('#'):
        return '#' + s
    if HEX64.fullmatch(s):
        return '#' + _b64(bytes.fromhex(s))
    if UUID.fullmatch(s):
        return '#' + _b64(bytes.fromhex(s.replace('-', '')))
    return s


def pack(value):
    if isinstance(value, str):
        return pack_string(value)
    if isinstance(value, dict):
        return {pack_string(k): pack(v) for k, v in value.items()}
    if isinstance(value, list):
        return [pack(v) for v in value]
    return value


def stored_hash(full_hex):
    return _b64(bytes.fromhex(full_hex[:32]))


# Registered defaults: op type -> position -> {key: default}.
SCHEDULE = dict.fromkeys(['dueDate', 'dueMaxDays', 'dueMinDays', 'dueTime', 'recurrence',
                          'scheduledDate', 'scheduledTime', 'startDate', 'startTime', 'timeZone'])
PLAYTHROUGH = dict(finished=None, goal=None, level=None, minutes=None, platform=None, slots=[],
                   started=None, verdict=None, watchers=[], **{'with': None})
CONTAINERS = ['food.container.add/1', 'food.container.add/2', 'food.container.add/3',
              'food.container.edit/1', 'food.container.remove/1', 'food.container.restore/1']
FOOD = CONTAINERS + ['food.container.undo/1', 'food.container.link/1', 'food.product.edit/1',
                     'food.product.edit/2', 'food.product.edit/3', 'food.product.merge/1',
                     'food.purchase.record/1']
_SPEC = [
    (['tasks.task.create/1', 'tasks.task.update/1'], '.values.schedule', SCHEDULE),
    (['tasks.task.create/1'], '.values', dict(description='')),
    (['tasks.task.complete/3'], '.values.successor', dict(description='')),
    (['tasks.task.complete/3'], '.values.successor.schedule', SCHEDULE),
    (FOOD, '.', dict(creationBasis={})),
    (CONTAINERS, '.values', dict(contents=None, createdAt=None, fields=[], observedDeletes=[],
                                 observedEdits=[])),
    (CONTAINERS, '.values.details', dict(brand='', estimated=None, expiry=None, location='',
                                         retention='', size='')),
    (['food.container.add/2', 'food.container.add/3', 'food.container.edit/1'], '.values.details',
     dict(brand='', estimated=False, expiry=None, location='', retention='', size='')),
    (['food.container.add/2', 'food.container.add/3'], '.values.contents',
     dict(denominator=1, numerator=1, unit=None)),
    (['media.entry.import/2'], '.', dict(addons={}, auto={}, manual={}, notes=[], owned=[],
                                         playthroughs=[])),
    (['media.entry.import/2'], '.values', dict(addonOf=None, partOf=None)),
    (['media.entry.import/2'], '.notes[]', dict(date=None, playthrough=None)),
    (['media.entry.import/2'], '.owned[]', dict(via=None)),
    (['media.entry.import/2'], '.playthroughs[]', PLAYTHROUGH),
    (['media.entry.edit/2'], '.values', dict(addonOf=None, partOf=None)),
    (['media.list.edit/2'], '.', dict(values={})),
    (['media.list.edit/2'], '.members[]', dict(excluded=False, **{'in': True})),
    (['media.playthrough.edit/2'], '.playthrough', PLAYTHROUGH),
    (['media.run.edit/2'], '.values', dict(goal=None)),
]
RULES = {}
for types, path, defaults in _SPEC:
    for t in types:
        for prefix in ('', 'history.'):
            RULES.setdefault(prefix + t, {})[path] = defaults


class _Exact(Exception):
    pass


def _child(path, key):
    return '.' + key if path == '.' else f'{path}.{key}'


def _is_default(value, default):
    if isinstance(default, bool) or default is None:
        return value is default
    return type(value) is type(default) and value == default


def _slim(rules, path, v):
    if isinstance(v, dict):
        d = rules.get(path)
        if d is not None and any(k not in v for k in d):
            raise _Exact
        return {k: _slim(rules, _child(path, k), x) for k, x in v.items()
                if d is None or k not in d or not _is_default(x, d[k])}
    if isinstance(v, list):
        return [_slim(rules, path + '[]', x) for x in v]
    return v


def _expand(rules, path, v):
    if isinstance(v, dict):
        out = {k: _expand(rules, _child(path, k), x) for k, x in v.items()}
        for k, x in (rules.get(path) or {}).items():
            out.setdefault(k, json.loads(json.dumps(x)))
        return out
    if isinstance(v, list):
        return [_expand(rules, path + '[]', x) for x in v]
    return v


def wire_value(op_type, value):
    """('value', slim) or ('exact', value), both packed."""
    rules = RULES.get(op_type)
    if rules is None:
        return 'value', pack(value)
    try:
        slim = _slim(rules, '.', value)
    except _Exact:
        return 'exact', pack(value)
    if canonical(_expand(rules, '.', slim)) != canonical(value):
        return 'exact', pack(value)
    return 'value', pack(slim)


def sealed_op(op, kind, space, writer, logical, prior, prev_clock):
    """Wire op of a converted record: anchors only where not derivable.
    Returns (wire op, this op's clock as int)."""
    op_type = f"{kind}{op['module']}.{op['operation']['family']}/{op['operation']['revision']}"
    key, value = wire_value(op_type, op['value'])
    o = {'type': op_type, key: value}
    clock = int(op['clock'])
    step = clock - prev_clock
    o['clock'] = step if abs(step) <= MAX_SAFE else op['clock']
    if op['subject'] != space:
        o['subject'] = pack_string(op['subject'])
    if op['identity'] != dict(writer=writer, sequence=logical + 1):
        o['id'] = dict(writer=pack_string(op['identity']['writer']),
                       sequence=op['identity']['sequence'])
    if op['author'] != writer:
        o['author'] = pack_string(op['author'])
    if op['predecessor'] != prior:
        o['predecessor'] = pack_string(op['predecessor'])
    if op['referenceHash'] != op['contentHash']:
        o['referenceHash'] = pack_string(op['referenceHash'])
    return o, clock


def record_line(previous, body):
    """(line, full hash) of a v6 record body (without hash)."""
    full = digest('tandemlog:app-action:v6\n' + previous + '\n' + canonical(body))
    return canonical(dict(body, hash=stored_hash(full))), full
