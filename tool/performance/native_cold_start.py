"""Native cold start to first list: the `native.coldStart.firstList` gate case.

`measure` builds the Linux release bundle from a clean checkout of the bound
source and runs it under the caller's X display on a fresh synthetic workspace
(mixed Task and Food history and a Media library from several devices; each start
must load exactly the fixture's Food and Media, checked from the app's
TANDEMLOG_FOOD and TANDEMLOG_MEDIA lines, which are printed after the measured
frame, and warm start must reach its first list with every Media action unread), on the registered reference host (its environment must match the registration): one strict first launch (reported, not budgeted), then warm
repeat starts, each after a verified normal close that sealed the warm proofs,
then starts that each follow a SIGKILL while the list was on screen (how Android
ends an app). Both kinds must reuse the proofs and meet the same budget.
A sample is `process_ms` from the app's own `TANDEMLOG_FIRST_LIST` line: process
start to the first frame that shows the task list. The result binds the relevant
source identity and the host registration, so a source or host change needs a
fresh measurement. Like the reference qualification, the samples rest on the
trusted executor; the hashes bind what was measured, they don't prove it ran.

`verify` is the required check: the committed result must match the current
relevant source, its median is recomputed from the samples, and that median must
be within the committed budget. Missing, stale or over budget fails.
"""
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import statistics
import sys

TOOL = Path(__file__).resolve().parent
sys.path[:0] = [str(TOOL), str(TOOL.parent)]

from reference_receipt import (PROFILE, check_environment, fingerprint, profile, recorded_identity,  # noqa: E402
                               source_identity)

BUDGET = 'tool/performance/native-cold-start-v1.json'
RESULT = 'evidence/native-cold-start/current/result.json'
CASE = 'native.coldStart.firstList'
FIRST_LIST = re.compile(r'^TANDEMLOG_FIRST_LIST at=\S+ ms=(\d+) process_ms=(\d+) ', re.M)
FOOD = re.compile(r'^TANDEMLOG_FOOD (\{.*\})$', re.M)
MEDIA = re.compile(r'^TANDEMLOG_MEDIA (\{.*\})$', re.M)
MEDIA_COUNTS = ('operations', 'entries', 'lists')
FOOD_COUNTS = ('activeContainers', 'groups', 'products', 'purchases')


class GateError(Exception):
    pass


def need(condition, message):
    if not condition:
        raise GateError(message)


def read_budget(repo):
    budget = json.loads((Path(repo) / BUDGET).read_text())
    need(budget.get('case') == CASE and type(budget.get('medianMs')) is int and budget['medianMs'] > 0,
         'Native cold-start budget file is malformed')
    shape = budget.get('shape', {})
    need(type(shape.get('tasks')) is int and type(shape.get('warmStarts')) is int and shape['warmStarts'] >= 3,
         'Native cold-start shape is malformed')
    # A start after anything but Home once took 20 s on a phone while a gate that
    # always closed the app normally stayed green (2026-12-26).
    need(type(shape.get('startsAfterKill')) is int and shape['startsAfterKill'] >= 3,
         'Native cold-start shape needs starts after a kill')
    # The workload is mixed Task and Food history from several devices: a
    # Task-only fixture would leave Food's share of the open unmeasured.
    history = shape.get('history')
    need(isinstance(history, dict) and history and all(type(v) is int and v >= 0 for v in history.values()) and
         history.get('peers', 0) >= 1 and history.get('foodAdds', 0) > 0,
         'Native cold-start shape needs its mixed Task and Food history')
    # Media once grew the start from 1.3 to 3.1 s on a phone while a fixture
    # without it stayed green (request 2026-12-25).
    need(history.get('mediaEntries', 0) >= 8000 and history.get('mediaLists', 0) > 0 and
         history.get('mediaUpdates', 0) > 0, 'Native cold-start shape needs Media at a real library\'s size')
    return budget


def first_list(log_text):
    """(ms since app state start, ms since process start) from one run's output."""
    found = FIRST_LIST.findall(log_text)
    need(len(found) == 1, 'Run output needs exactly one TANDEMLOG_FIRST_LIST line')
    return int(found[0][0]), int(found[0][1])


def food_loaded(log_text):
    """The Food counts the measured process loaded, printed after its first list."""
    found = FOOD.findall(log_text)
    need(len(found) == 1, 'Run output needs exactly one TANDEMLOG_FOOD line')
    food = json.loads(found[0])
    need(isinstance(food, dict) and all(type(food.get(k)) is int for k in FOOD_COUNTS), 'Malformed TANDEMLOG_FOOD line')
    return {k: food[k] for k in FOOD_COUNTS}


def media_loaded(log_text):
    """The Media counts the measured process loaded after its first list, and
    what of them was still unread when that list showed."""
    found = MEDIA.findall(log_text)
    need(len(found) == 1, 'Run output needs exactly one TANDEMLOG_MEDIA line')
    media = json.loads(found[0])
    need(isinstance(media, dict) and
         all(type(media.get(k)) is int for k in (*MEDIA_COUNTS, 'actionsAtFirstList', 'unreadAtFirstList', 'ms')) and
         type(media.get('readAtFirstList')) is bool, 'Malformed TANDEMLOG_MEDIA line')
    return media


def judge(budget, result):
    """Recompute the decision from the retained samples; never trust `passed`."""
    need(result.get('case') == CASE, 'Result is for another case')
    need(result.get('budgetMs') == budget['medianMs'] and result.get('shape') == budget['shape'],
         'Result was measured under another budget or shape')
    warm = result.get('warmStarts')
    need(isinstance(warm, list) and len(warm) == budget['shape']['warmStarts'], 'Warm start count differs')
    killed = result.get('startsAfterKill')
    need(isinstance(killed, list) and len(killed) == budget['shape']['startsAfterKill'], 'Count of starts after a kill differs')
    expected = (result.get('fixture') or {}).get('food') or {}
    media = (result.get('fixture') or {}).get('media') or {}
    need(all(type(media.get(k)) is int and media[k] > 0 for k in MEDIA_COUNTS), 'Result fixture has no Media workload')
    need(result['fixture'].get('workload') == 'mixed-v3' and all(type(expected.get(k)) is int and expected[k] > 0
                                                                  for k in FOOD_COUNTS),
         'Result fixture has no Food workload')
    for run in [result.get('strictFirstLaunch') or {}, *warm, *killed]:
        need(run.get('food') == expected, 'A measured start did not load the fixture\'s Food')
        got = run.get('media') or {}
        need({k: got.get(k) for k in MEDIA_COUNTS} == media, 'A measured start did not load the fixture\'s Media')
    for run in [*warm, *killed]:
        # Not judged for the strict first launch, which decodes everything.
        got = run['media']
        need(got.get('readAtFirstList') is False and got.get('unreadAtFirstList') == got.get('actionsAtFirstList') and
             (got.get('actionsAtFirstList') or 0) > 0, 'A warm start read Media before its first list')
        need(type(run.get('processMs')) is int and run['processMs'] > 0, 'Warm sample is missing')
    need(all(run.get('cleanWitnessVerified') is True for run in warm), 'A warm start did not reuse the sealed warm proofs')
    need(all(run.get('previousKilled') is True and run.get('proofsReused') is True for run in killed),
         'A start after a kill did not reuse the warm proofs')
    median = statistics.median(run['processMs'] for run in warm)
    after_kill = statistics.median(run['processMs'] for run in killed)
    return {'case': CASE, 'medianMs': median, 'budgetMs': budget['medianMs'],
            'afterKillMedianMs': after_kill,
            'passed': median <= budget['medianMs'] and after_kill <= budget['medianMs'],
            'samplesMs': [run['processMs'] for run in warm],
            'afterKillSamplesMs': [run['processMs'] for run in killed],
            'strictFirstLaunchMs': (result.get('strictFirstLaunch') or {}).get('processMs')}


def verify(repo, path=None):
    repo = Path(repo)
    file = Path(path) if path else repo / RESULT
    need(file.is_file(), f'No native cold-start result at {RESULT}; measure this source on the reference host')
    result = json.loads(file.read_text())
    need(isinstance(result.get('relevantSource'), dict) and isinstance(result.get('sourceRevision'), str),
         'Native cold-start result has no source binding')
    current, committed = recorded_identity(repo, result.get('relevantSource'), result.get('sourceRevision'))
    need(result.get('relevantSource') == current == committed,
         'Native cold-start result is for other source; measure this source')
    need(result.get('hostProfileSHA256') == digest(repo / PROFILE),
         'Native cold-start result is not from the registered reference host')
    check_environment(result.get('host'), profile(repo))
    decision = judge(read_budget(repo), result)
    need(decision['passed'], f"{CASE}: median {decision['medianMs']} ms, after a kill {decision['afterKillMedianMs']} ms, budget "
                             f"{decision['budgetMs']} ms (samples {decision['samplesMs']}, {decision['afterKillSamplesMs']})")
    return decision


def digest(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()


def measure(repo, workspace, output, xdotool):
    import subprocess
    from measure_startup import inspect_stopped_witness, launch, seed_fixture, verify_loaded
    repo, root = Path(repo).resolve(), Path(workspace).resolve()
    budget = read_budget(repo)
    host = fingerprint(root.parent)
    check_environment(host, profile(repo))
    dirty = subprocess.check_output(['git', '-C', str(repo), 'status', '--porcelain', '--untracked-files=no'],
                                    text=True).splitlines()
    need(not [line for line in dirty if not line[3:].startswith(('evidence/', 'design/'))],
         'measure needs a clean checkout: the bundle must come from the bound source')
    root.mkdir(parents=True)
    with (root / 'build.log').open('w') as log:
        need(subprocess.run(['flutter', 'build', 'linux', '--release'], cwd=repo, stdout=log,
                            stderr=subprocess.STDOUT).returncode == 0, 'Release build failed; see build.log')
    binary = repo / 'build/linux/x64/release/bundle/tandemlog'
    tasks, warm_starts = budget['shape']['tasks'], budget['shape']['warmStarts']
    diagnostics = root / 'diagnostics'
    diagnostics.mkdir(parents=True, exist_ok=True)
    library = str(Path(binary).resolve().parent / 'lib/libtandemlog_text.so')
    folder, profile_dir, receipt = seed_fixture(root, tasks, library, budget['shape']['history'])
    load_before = os.getloadavg()
    after_kill = budget['shape']['startsAfterKill']
    runs, previous = [], None
    for i in range(warm_starts + 1 + after_kill):
        before = inspect_stopped_witness(profile_dir, folder)
        status = launch(binary, profile_dir, diagnostics, i + 1, xdotool=xdotool, follow='TANDEMLOG_MEDIA ',
                        # The last warm start is killed, and so is every one after it but the last.
                        close_mode='kill' if warm_starts <= i < warm_starts + after_kill else 'normal')
        status['witnessBeforeLaunch'] = before
        status['previousNormalExitVerified'] = bool(previous and previous['shutdown']['normalExitVerified'])
        verify_loaded(profile_dir, folder, tasks, status, i > 0)
        log = (diagnostics / f'run-{i + 1}.stdout-stderr.log').read_text(errors='replace')
        app_ms, process_ms = first_list(log)
        food = food_loaded(log)
        need(food == receipt['food'], f'Run {i + 1} loaded other Food than the fixture: {food}')
        runs.append({'run': i + 1, 'processMs': process_ms, 'appMs': app_ms, 'food': food,
                     'media': media_loaded(log),
                     'externalMs': status.get('external_ms'),
                     'cleanWitnessVerified': status.get('cleanWitnessVerified', False),
                     'previousKilled': bool(previous and previous['shutdown'].get('killedInFront')),
                     'proofsReused': all((status.get('startupCacheCounters') or {}).get(k, 0) > 0
                                         for k in ('warmTaskProjectionReuses', 'decodedCacheReuses'))})
        previous = status
    result = {'schemaVersion': 1, 'case': CASE, 'budgetMs': budget['medianMs'], 'shape': budget['shape'],
              'sourceRevision': subprocess.check_output(['git', '-C', str(repo), 'rev-parse', 'HEAD'], text=True).strip(),
              'relevantSource': source_identity(repo), 'binarySHA256': digest(binary),
              'appSHA256': digest(binary.parent / 'lib/libapp.so'),
              'hostProfileSHA256': digest(repo / PROFILE), 'host': host,
              'platform': budget['platform'], 'fixture': receipt,
              # No quiet-host controller here: the 1-minute load is recorded, not judged.
              'loadAverage1m': {'before': load_before[0], 'after': os.getloadavg()[0]},
              'strictFirstLaunch': runs[0], 'warmStarts': runs[1:warm_starts + 1],
              'startsAfterKill': runs[warm_starts + 1:]}
    result['decision'] = judge(budget, result)
    Path(output).parent.mkdir(parents=True, exist_ok=True)
    Path(output).write_text(json.dumps(result, indent=2) + '\n')
    return result['decision']


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument('mode', choices=('measure', 'verify'))
    parser.add_argument('--repo', type=Path, required=True)
    parser.add_argument('--workspace', type=Path, help='measure: fresh disposable directory; never a real profile')
    parser.add_argument('--output', type=Path, help='measure: result file to write')
    parser.add_argument('--result', type=Path, help='verify: result file (default: the committed evidence)')
    parser.add_argument('--xdotool', default='xdotool')
    args = parser.parse_args()
    try:
        if args.mode == 'measure':
            need(args.workspace and args.output, 'measure needs --workspace and --output')
            need(not args.workspace.exists(), 'measure needs a fresh workspace')
            decision = measure(args.repo, args.workspace, args.output, args.xdotool)
        else:
            decision = verify(args.repo, args.result)
    except (GateError, ValueError) as error:
        print(f'::error title=Native cold start::{error}', file=sys.stderr)
        sys.exit(1)
    print(json.dumps(decision, indent=2))
    if not decision['passed']:
        sys.exit(1)


if __name__ == '__main__':
    main()
