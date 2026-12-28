# Controlled reference qualification — operating protocol

Implements [ADR0033](decisions/0033-controlled-reference-performance.md) under the
[gate rule](performance-gate.md#the-gate-rule-request-2026-10-31). The sections before
[History](#history) are the current procedure. History keeps earlier rules, overrides,
controller revisions and per-release outcomes; none of it is a step to follow.

## What is pinned now

The current schema-v2 registration is in `tool/performance/reference-host-v1.json`
(the filename is retained for controller compatibility) and checked by
`reference_receipt.py`:

- **Host:** Bender, the household server (i5-12600KF, x86_64, 16 logical CPUs, ext4
  measurement path). Its registered `hostId` is `farnsworth`, the machine's name until
  2026-11-08. The id is a constant in the verifier and its tests, not a different
  machine. There is no hardware multiplier (`hardwareMultiplier: 1`).
- **Runtime observations:** kernel and Python versions are recorded in every result
  and reference binding, not pinned (request, 2026-11-12). CPU model, architecture,
  logical CPU count and measurement filesystem still match exactly. An OS/runtime
  update may produce a slower or failed benchmark instead of blocking it up front.
  Historical schema-v1 registrations/receipts retain their exact version checks;
  no old receipt is rewritten. The runner and verifier require both runtime versions
  to be present and consistent in each new receipt.
- **Caps:** 6 GiB memory, no swap, 200% CPU, 128 tasks.
  Input validation also runs within the separate fixed 128 MiB manager cap.
  Dirty/untracked Git scans must be scoped to the recorded identity inputs before
  Git reads files, not filtered only afterwards: hashing unrelated retained videos
  in a fresh checkout can exhaust that manager without launching any workload.
  V3 uses literal closure paths plus tooling/native/lockfile; older schemes retain
  their original exclusions. This changes neither identity meaning nor budgets.
- **Limits:** `limits-v1.json` SHA-256
  `7aca6d0442f2bf8fd464bb3b649231f628f917d0f9be2022846f2b79dd8e86ce`, also pinned in
  `validate.yml`. It retains the one-sample automatic-confirmation rule and every
  existing budget, adding four Keeps for labels at the existing Food edit/undo limits
  and six prospective `media.*` labels (2026.12.1-rc.1), plus `media.notes.save` and
  `.undo` (rc.7, 15ms/20ms like Start/Undo), `media.view.listGroups` (8ms/12ms) and
  `media.list.moveGroup` with `.undo` (15ms/20ms) (rc.13), and `food.filter.tag`
  (10ms/15ms) and `food.product.renameTag` with `.undo` (50ms/75ms) (rc.17).
- **Toolchain and libraries:** Dart 3.13.7 `dart`/`gen_snapshot`, `libtandemlog_text.so`
  and `libsqlite3.so` by hash (`toolHashes`; libraries/dependencies re-registered 2026-11-15, see
  `libraryReregistration`), plus the lockfile, package contract and compiled-dependency
  inventory. A native or dependency change needs new provenance review and
  re-registration before a request. Do not modify binaries or package roots to get a pass.
- **Controller:** r8, SHA-256
  `b51d87b2a24bed62fc6abc8acd92d12919eaea58bde56fa92fb25d40902703ae`, with its pressure
  module `f67076216c21ae898dd0728132bbbfe388af307b8734c056f0ab5d05b7797e10`. The
  controller source is private; only its hash is published. r8 admits the household's
  idle `vex-adb.service` ADB server, so qualification does not stop it
  ([history](#controller-r8-the-owned-adb-server-stays-up-2026-11-02)).
- **Memory accounting:** the controller checks the running kernel, not its release
  ([why](#arc-accounting-checked-at-run-time-2026-12-23)). A kernel update needs no
  review; "Kernel ARC accounting needs review" does. The ZFS version and `arc_os.c`
  hash stay pinned, so a ZFS update still needs one.

## Required roles

- Hosted Linux/Windows/Android correctness/build/native checks remain required.
  Hosted AOT uses `--hosted-advisory`, strict physical caps and all 267 metrics across
  all 3 shapes. Correctness, replay, integrity, coverage, source/tool/fixture drift,
  invalid growth contracts and incomplete child cleanup remain fatal. Only timing
  comparisons become advisory; every raw miss/log remains. No timing rerun.
- Bender runs the **same** uninstrumented enforcing harness, without
  measure-only/advisory/diagnostic flags. Absolute and both growth-rule sets decide
  under the [gate rule](performance-gate.md#the-gate-rule-request-2026-10-31): one sample,
  no warmups, one automatic rerun of first-pass misses inside the invocation, and a
  run fails only when the same label misses twice. Never retry-until-pass.
- Hosted `reference-performance` independently verifies the committed bundle.
  Missing or stale data fails; passing hosted timing never substitutes for it.
  `releaseGateAccepted` in the standalone result means only its AOT scope, not
  owner-signed/native-visible/release/live acceptance.

## When a fresh qualification is needed

A bundle qualifies the relevant-source identity its request recorded, and the request
commit must remain an ancestor. New requests use v3 (request, 2026-11-12): only benchmark-compiled
Dart code (transitive import/export/part closure, including conditional alternatives),
`tool/performance/`, `pubspec.lock` and the native engine (`native/`) void a qualification.
Tests outside that closure, workflows, platform packaging, docs and unrelated app code
do not. Budgets, CPU, caps and filesystem pins are unchanged; kernel/Python are recorded
rather than pinned under schema-v2 registration.
Stable version renames therefore retain a v3 qualification. Old receipts still use
their original rules. Keep release branches linear (rebase, never merge).

### Relevant-source identity schemes

Source inventories read literal Git blobs through one `cat-file --batch` process
per identity check,requesting each distinct object ID once even when paths share
content. The verifier checks ordered object IDs,blob type,size,content hash and
exact framing/completeness;duplicate inventory paths or protocol responses fail.
Worktree dirty/untracked,regular-file and literal-byte checks remain unchanged.
This transport preserves historical identity schemes and receipt bytes.

The request records its identity scheme inside `relevantSource`,so the nine
controller fields are unchanged. A receipt is always verified under the scheme it
recorded;old receipts are never reinterpreted.

- `relevant-source-v3` (new requests): the inputs listed above, pinned literally.
  The Dart closure is derived from the request's committed source, not a manually
  maintained directory allowlist. Dirty/untracked relevant files still reject a run.
  Third-party Dart packages are bound by the lockfile. Changing an import changes
  its importing source and brings the newly reachable files into the identity.
- `relevant-source-v1` (no `scheme` field):every relevant file's literal bytes.
  All receipts issued before this change,including the stable101 owner override,
  are v1 and keep exactly that meaning.
- `relevant-source-v2` (`scheme: relevant-source-v2`,historical requests):the same files,except that two release-version carriers are pinned
  version-free and marked `normalized`:
  - `pubspec.yaml`:only a single top-level `version: <value>` line
    (`[0-9A-Za-z.+~-]`,no comment) is replaced. Any other byte,dependency,flag,
    comment or a second/malformed version line changes the identity;
  - `packaging/linux/com.reddraggone9.tandemlog.metainfo.xml`:only one
    `<releases>` list made solely of `<release version date type/>` entries
    (stable/development) is dropped. Anything else in the file,or any other
    release markup,changes the identity.

  Neither value reaches the benchmark:`lib/` does not read the version and the
  metainfo is not compiled. A stable rename of an already qualified RC (`version:`
  change plus the matching AppStream release list that
  `test_linux_flatpak_metadata.py` requires) therefore keeps its qualification.
  The verifier still requires the result's pubspec pin/seal to equal the literal
  bytes at the request's own revision. Actual history:RC.5 `be93df2`,stable
  `d494d9b` and `dfb2260` have three v1 identities and one v2 identity.

## Procedure

Run it once per qualifying source. Each step either passes or stops; a stop is
retained as evidence, never retried on unchanged source.

1. **Prepare the source.** Check out the exact commit detached and clean, as the
   lab user, outside the controller/request/output paths, with the registered pub
   cache in `.dart_tool/package_config.json` (the package contract must match the
   registration), then make it read-only. Dirty, untracked or nonliteral relevant
   source is refused.
2. **Fingerprint.** `reference_receipt.py fingerprint --repo "$qualification_source"
   --output "$output_parent"` must match the registered CPU/architecture/count and
   filesystem. Kernel/Python are observations, not equality requirements. If a pinned
   field differs, refresh the registration first (see [What is pinned now](#what-is-pinned-now)).
3. **Request.**

   ```bash
   python3 tool/performance/reference_receipt.py request \
     --repo "$qualification_source" --controller "$reviewed_controller" \
     --output "$qualification_request"
   ```

   The request binds a fresh nonce/UTC time, exact source commit and all relevant
   tracked file bytes/modes, host-profile hash and controller path/hash. The actual
   controller bytes, environment, caps and source/request pins are rechecked during
   measurement.
4. **Wait for a quiet host, then launch once.** The private quiet-admission check wants
   120 continuous seconds with 1-minute load below 1, CPU PSI avg10 about 0, and no
   build, test, emulator, benchmark or lab unit running. Never lower these checks to get
   a run admitted. The private launcher then plans, starts the r8 manager and runs, inside
   its bounded unprivileged workload unit with its curated environment:

   ```bash
   /usr/bin/python3 "$qualification_source/tool/performance/run_gate.py" \
     --repo "$qualification_source" --dart "$reviewed_dart" \
     --native-library "$reviewed_native" --sqlite-library "$reviewed_sqlite" \
     --expected-limits-sha256 7aca6d0442f2bf8fd464bb3b649231f628f917d0f9be2022846f2b79dd8e86ce \
     --reference-request "$qualification_request" --output "$qualification_run"
   ```

   No `--measure-only`, `--hosted-advisory` or `--diagnose-costs`. Do not set SQLite
   LD_PRELOAD on the manager/shell; the driver applies it to actual Dart/AOT children.
   The fresh output must not exist. All 3 shapes retain identical current state and
   initial prefixes, their module-specific history growth, all 267 labels, one sample
   and no warmups, first-use fixtures and complete replay/prefix/native-owner
   assertions. Reruns follow the gate rule inside this invocation; nothing is
   discarded as an outlier. No foreground window is needed.
5. **Finalize and map cleanup.** After the manager exits, run its `finalize` mode within
   the original deadline, then map the controller's actual readbacks into
   `cleanup.json` (format below).
6. **Seal.**

   ```bash
   python3 "$qualification_source/tool/performance/reference_receipt.py" seal \
     --repo "$qualification_source" --request "$qualification_request" \
     --run "$qualification_run" --cleanup "$qualification_cleanup" \
     --output "$qualification_bundle"
   ```

   The exporter rechecks the executable hash/execute bit and all actual generated
   canonical fixture bytes, then retains the request, complete report, compile/generation/
   attempt and rerun logs, fixture manifests, cleanup and exact member hashes. It does not
   export personal data or the executable/canonical workspaces. Original raw run output
   stays with the local executor. A partial or failed export remains evidence, not
   qualification.
7. **Commit and verify.** Rename the previous `evidence/reference-performance/current/`
   to `retained-<first 8 hex of its requestId>`, put the new bundle at `current/` in an
   evidence-only commit (it keeps the relevant identity), and run
   `python3 tool/performance/reference_receipt.py verify --repo .` before pushing. Logs
   are tracked (`evidence/**/*.log`). Then run one exact relevant-source CI. If source
   changes while qualification/CI runs, retain the old evidence and prepare the next
   genuine source-bound request.

### Cleanup mapping

After the actual controller has stopped/queried its owned units and processes,
the local executor maps its original verified receipts into `cleanup.json`:

```json
{
  "requestId": "EXACT_REQUEST_NONCE",
  "controllerSHA256": "EXACT_REGISTERED_REVIEWED_CONTROLLER_HASH",
  "ownedUnitsInactive": true,
  "ownedProcessesAbsent": true,
  "inputPinsUnchanged": true,
  "withinDeadline": true,
  "activeProcesses": 0,
  "workloadSwapBytes": 0,
  "oomKills": 0,
  "completedAtUTC": "ACTUAL_UTC",
  "deadlineUTC": "ORIGINAL_ACTUAL_UTC",
  "errors": []
}
```

These fields must come from actual manager/process/cgroup/pressure readbacks,
not assertions filled by hand to satisfy a parser. Preserve the original
controller logs and failed/uncertain cleanup. Mapping uses the existing verified
manager controls; it must not suppress a stop/query error or relaunch uncertain work.
This is an explicit trusted-executor attestation, not a claim that a hash proves
physical execution; no signing key is needed.

## Controller and lab requirements

The per-request manager adaptation must preserve:

| Control | Required |
| --- | --- |
| Ownership | existing verified lab UID/GID1002,unique transient manager/workload units |
| Memory / swap / CPU / pids | 6GiB /0 /200% /128 |
| Manager settings | RuntimeMax1500s,TimeoutStop1s,StartLimitBurst1,StartLimitIntervalinfinity,Restartno,KillModecontrol-group,OOMPolicykill |
| Workload settings | RuntimeMax1500s,TimeoutStop19s,Restartno,KillModecontrol-group,OOMPolicykill;BindsTo+After exact nonce manager |
| Outer qualification bound | **one invocation,25minutes from PID1 manager activation**,plus one shared20s termination cleanup (19s workload+1s manager);no external retry/extension |
| Pressure | corrected ARC-aware stable preflight and genuine-pressure checks;global swap allocation alone is not swapping proof |
| Concurrency | no emulator,app,other benchmark or build/test load;never kill unrelated work |
| Cleanup | unconditional exact-unit stop/query,MainPID0,owned processes absent;preserve timeout/errors |

The existing management route must start the nonce manager with
`systemd-run --wait --pipe --service-type=exec`,the manager settings
above,and a clean environment running `/usr/bin/python3 -I -B` on the privately
reviewed controller. Keep the existing supervised10second heartbeat stream open;
EOF or35seconds without valid heartbeat cancels. Do not use a finite stdin pipe.
After the manager exits,invoke its `finalize` mode separately through existing
management access,with the same six path arguments and a finite timeout fitting
the **original** activation+1520second deadline. Finalize can only read status and
write evidence;it cannot launch units. Do not overwrite a failed finalization,
reuse a claimed request or restart an uncertain invocation.

The real workload completes its source/report/child checks,then remains alive
at the explicit work-complete/pre-exit boundary. The manager reads actual live
cgroup counters and publishes a hash-bound ACK; the original worker verifies it
and exits normally. Captured counters do not substitute for original normal exit
or independent post-exit unit/process/cgroup/deadline verification. Missing
capture/ACK,failed/collected/default status or missing cleanup refuses qualification.
Public verification requires this boundary attestation and original group
absence for compile,generation and every measured attempt.

Keep the reviewed controller bytes stable across candidates:read the exact
source/nonce from the reviewed per-run request and verify them,with fixed bounds
in code. Do not embed the qualified Git commit inside controller source:the
profile itself pins that controller hash,which would otherwise create a circular
commit/hash dependency. Changing the controller means a new hash, review and
re-registration. Unknown registration or material drift fails. Do not merely
rename a host.

## How long it takes

The measurement is short. A full single-sample pass takes about 3.4 minutes under
the caps, and the invocation, family reruns included, must finish within its
25-minute bound. q16 (request `c9c2df01…`, build 115 and stable 116) measured from
12:44 to 12:49 CST on 2026-11-07 with two automatic reruns. Waiting for quiet
admission is what costs wall time: that request was issued at 2026-11-06 00:49 UTC,
its first admission attempts timed out on a busy host, and it ran about 42 hours
later, once background work had been paused for it.

## Hosted verification

```bash
python3 tool/performance/reference_receipt.py verify --repo "$checkout"
```

The required read-only job verifies request/commit ancestry/current identity,
host/controller/SDK/dependencies/package roots/seals/import closure,caps,all input
and log hashes,each registered sample/order/summary,both growth contracts/limits,
the rerun plan and judgments recomputed from retained samples,and complete cleanup. Historical,
advisory,instrumented,missing,mismatched,incomplete or over-budget results fail.
It reads only `current/`; a first-pass miss that passed its rerun prints a CI warning.
Documentation changes cannot rewrite original failed statuses. Missing
qualification means blocked, not permission to disable the job or reuse old
measure-only passes.

All ordinary platform/correctness jobs remain hosted. Foreground/native-visible,
physical-device, signing/candidate/release and live gates remain separate; a
qualification authorizes none of them.

The RC117 registration adds four Keeps for labels using the existing Food edit/undo
budgets and growth limits; no existing budget or resource control changed. The
controller differs only in its limits digest.

The 2026.12.1-rc.1 registration adds the six prospective `media.*` labels with
budgets declared before their first measurement; no existing budget, bound or
resource control changed. Its controller (`1c9c57a7…`) differs from `ce07993d…`
only in the limits digest it pins.

The 2026.12.1-rc.7 registration adds the prospective `media.notes.save` and
`media.notes.save.undo` labels (15ms/20ms, ordinary growth, like Start/Undo) with
budgets declared before their first measurement; no existing budget, bound or
resource control changed. Its controller (`aab7b8c3…`) differs from `185763b4…`
only in the limits digest it pins (`51b27a41…`); the reviewed kernel set and the
pressure module are unchanged. Its successor (`3a4b04cd…`, 2026-12-20) only adds the
reviewed kernel 7.3.9-arch1-1 ([refresh](#arc-accounting-kernel-refresh-2026-12-20)).

The 2026.12.1-rc.13 registration adds the prospective `media.view.listGroups`,
`media.list.moveGroup` and `media.list.moveGroup.undo` labels with budgets declared
before their first measurement; no existing budget, bound or resource control
changed. Its controller (`6c39ea3a…`) differs from `3a4b04cd…` only in the limits
digest it pins (`db8b0911…`).

## History

Nothing below is a current step. Every sealed result keeps the meaning of the rules
in force at its own commit.

### Preamble before controller r8

Implements [ADR0033](decisions/0033-controlled-reference-performance.md). No
hardware multiplier. `limits-v1.json` SHA256 is
`142b4e4f9cb15f2ab064ee0bcd83f9102035821e9d65245c87e1813f9e3673a8`, which differs
from `553896b3…` only in the [gate rule](performance-gate.md#the-gate-rule-request-2026-10-31)
fields (`gateRule`, `gateRuleSource`, `warmups: 0`, `samples: 1`); every budget number is
unchanged. The next-release 257-label inventory added only Activity derivation (15ms median,
30ms maximum) to the previous bounds.
Controller re-registration `327a1712ac00dedc8a1c528292150894dde032151c90a7579ab4df994c7cee53`
changes only its hard-coded limits digest from `3ac194c9…`; the controller reads no sample
count and has no rerun logic of its own. It is staged privately beside its unchanged pressure
module, with a launcher changed only in its controller path and hash. Independent review of
that staging is required before any request.
No qualification is implied by this registration.
The implementation is not qualified until host/controller registration,a fresh
reference receipt and exact-source hosted CI all pass. Do not promote old samples.

### One-shot execution authority and registration

Parent coordinates the existing authorized local executor. Use the existing
reviewed manager/unprivileged lab route and corrected pressure controller. No
new persistent runner,network listener,SSH key,sudo rule,service or security/power
change is implied. Cloud is the sole repository writer;local source is immutable.

`tool/performance/reference-host-v1.json` registers the reported i5-12600KF,
x86_64,kernel7.2.11-arch1-1,16logical CPUs,Python3.14.8 and ext4 measurement path,
plus exact SDK/native/SQLite/dependency/lock/limits pins. The registration came
from the parent's read-only collection,not a cloud host probe. The reviewed
controller with the reviewed held-worker completion protocol and admission-ordering corrections is registered by SHA256
`0174e5cb313275afa671292ec2a71411c1a0f69d021afa6a188e72c70125d4d3`.
For the Food-products244-label inventory,the controller differs from R7 only in its hard-coded limits digest (now the registered894f3af1…);existing232-label action budgets and all lifetime/resource controls remain unchanged. The old controller/request remain retained and were never launched.
The combined Food Move some + Agent CLI and 300-writer refresh256-label inventory (2026-10-29) uses limits335cdc94… (superseding fb8dd13a… and branch-local inventories). The controller is re-registered as SHA256 `1780871bed8ff20438569f93b929ed6e0229af0f985579d3765e31bb9584f8a5`: its sole byte change from the registered0174e5cb… controller is the hard-coded limits digest. Pressure, admission, lifetime/resource/cleanup controls and every existing budget remain unchanged. Original controller and failed/advisory results are retained.
Its adjacent pressure module remains SHA256
`f67076216c21ae898dd0728132bbbfe388af307b8734c056f0ab5d05b7797e10`.
The source and original host fault evidence were reviewed privately;registration
publishes only the required hash,not the private controller source or bundle.
Unknown/pending registration or material drift fails. Do not merely rename a host.

2026-10-27 library re-registration (2026.10.8 line): `libtandemlog_text.so`
`c9b95cae…` (pinned Rust 1.99.0, locked offline build from a clean checkout of
`b6c54c7`, reproduced byte-identically) and `libsqlite3.so` `d3d1eac2…` (sqlite3
3.8.0 hook asset, SQLite 3.54.1, hash-verified), with the lockfile and compiled
dependency inventory taken from a non-qualifying measure-only run of that source
under the reference caps. Host, controller, caps, package contract and limits are
unchanged. Earlier receipts keep their original pins.

Keep the reviewed controller bytes stable across candidates:read the exact
source/nonce from the reviewed per-run request and verify them,with fixed bounds
in code. Do not embed the forthcoming Git commit inside controller source:the
profile itself pins that controller hash,which would otherwise create a circular
commit/hash dependency. This is one existing-manager adapter,not a request daemon
or permission to accept jobs from untrusted callers.


The invocation contains any automatic family reruns within that25minute bound;a full
pass took about 3.4 minutes under these caps (earlier receipts' seven repetitions took about
12),so even rerunning every family fits. If it cannot finish,the result fails and is retained. Future
execution is coordinated through parent after tooling/registration review;these
commands do not launch anything on their own. No foreground window is needed.

Revision1 was not registered:its independent workload could survive abrupt
manager death. Revision2 binds the workload lifetime to the exact manager and
prevents restart,with a deadline anchored to PID1 activation and one shared
19+1second stop window. Privately reviewed synthetic PID1 fault evidence covers
SIGKILL with a stubborn workload,manager timeout and accepted-but-unobserved
launch;all six owned units ended inactive/failed with MainPID0 and empty/absent
cgroups. This establishes those lifecycle cases,not actual root-controller plus
benchmark integration or performance acceptance. Missing invocation/result,
counters,cleanup or deadline evidence still refuses qualification.

The later terminal-evidence correction preserves terminal status before cgroup
reads,refuses collected-unit defaults and missing final counters,and queries
inactivity before trying to stop an unloaded unit. It preserves the same lifetime,
pressure and deadline controls. Private review verified45host controls and six
synthetic manager/terminal fault cases;no performance qualification follows from
these controls. Registration replaces the expected controller hash only:it does
not install host files,create another request,reuse a consumed request or authorize
another invocation. Private source/raw evidence remain outside the public repo.

The R7 registration follows an independently reviewed actual four-case proof:
normal success, original exit7 with captured counters, normal exit0 without
capture, and exact manager SIGKILL with a TERM-resistant descendant. All106
current-source host controls passed without skips. Descendants were contained
in19.118s; independent original-clock cleanup completed in150.344s of the240s
synthetic-proof bound. [Sanitized registration evidence](../evidence/rc4-cloud-attribution-20261024/reference-controller-r7-proof.json)
publishes hashes and outcomes only. Private controller source and raw host
artifacts remain private; prior failed controls/qualification remain retained.
These synthetic cases validate the controller,not actual benchmark acceptance.

The real workload completes its source/report/child checks,then remains alive
at the explicit work-complete/pre-exit boundary. The manager reads actual live
cgroup counters and publishes a hash-bound ACK; the original worker verifies it
and exits normally. Captured counters do not substitute for original normal exit
or independent post-exit unit/process/cgroup/deadline verification. Missing
capture/ACK,failed/collected/default status or missing cleanup refuses qualification.
Public verification now requires this boundary attestation and original group
absence for compile,generation and every measured attempt. A bounded reap wait
uses the original stage deadline; live/zombie residue is not ignored. A reaped

### Fresh request and immutable inputs

Prepare a detached clean checkout at the requested policy/source commit using
the existing reviewed SDK/locked packages. Controller,request and outputs stay
outside the immutable measured tree. No user workspace/profile/import argument
exists;the harness generates its public synthetic data once and seals it.

Use exact Dart3.13.4/gen_snapshot,reviewed native text/SQLite binaries and the
registered dependency inventory/package-language contract. Existing034a native
artifacts may be reused for this policy-only change because native/runtime source
has not changed;future native/dependency changes require new provenance review
and registration. Do not modify binaries or package roots to get a pass.

After the parent has reviewed the bounded controller adaptation and its hash:


### Results under earlier rules

Before 2026-10-31 each result took two warmups and five samples, and medians and maxima both
decided. Three routes around a timing failure existed; the
[gate rule](performance-gate.md#the-gate-rule-request-2026-10-31) replaced all of them for new
qualifications, and their code was removed from the tree at that point:

- **Noise retry** (ADR0032): at most one full-suite rerun inside the invocation with recorded
  external CPU pressure overlapping every failing process.
- **Official rerun** (request, 2026-10-26): exactly one fresh qualification of unchanged source after
  a recorded diagnostic failed to reproduce any failing label; a failed rerun counted as
  repeatable. Bundles carry `official-rerun.json` and `prior-gate-result.json`.
- **Borderline** (request, 2026-10-27; absolute misses 2026-10-28): a miss within 5% of its bound on
  an identity that already held a passing qualification. q9/q10/q11 measured the same
  `sync.peerTask.whileFood.storageAdmission` growth at 99.8%/96.3%/101.6% of its bound on
  identical product code. No borderline bundle was ever sealed.
- **Disk-stall resample** (request, 2026-10-28): one label resample when durable-append time
  accounted for the overrun and CPU time fit the bound (RC.2 q1:
  `dense-food:food.product.merge.undo` 25.494ms against 20ms, 17.573ms of it append).

Every sealed result keeps its original meaning and verifies with the tooling of its own commit,
because the relevant-source identity includes `tool/performance/`: a newer verifier could never
accept an old bundle as current anyway, and the bytes that define its meaning are the bytes in
its commit. At a commit carrying the bundle:

```bash
git worktree add --detach "$dir" "$commit" && python3 "$dir/tool/performance/reference_receipt.py" verify --repo "$dir"
```

Verified on 2026-10-31 with that exact command: `v2026.10.7` (owner override, q11), `v2026.10.9-rc.1`
(owner override, q5), `v2026.10.8` (`9b29fa84`), `v2026.10.9` (`df710a4c`), `v2026.10.10`
(`50a8ca56`) and `436a689` (official rerun `8993c1aa`). `tool/test_reference_history.py` repeats this
where history is available. The retained directories under `evidence/reference-performance/` stay
in the tree as records; at this source, `verify` reads only `current/`.

The last full text of these rules is `design/performance-reference-qualification.md` at `9b06f97`.

### Release-owner override — stable 2026.10.7+101 only

The q10 qualification of `dfb2260` failed one task-own-history growth timing;its
single official rerun q11 failed a different one
(`sync.peerTask.whileFood.storageAdmission` large median 27.997ms > bound
27.5675ms). Under the rule above that is a repeatable failure. The household
accepted `dfb2260` for stable 2026.10.7+101 on 2026-10-27 14:56 CDT
despite it. **The qualification remains failed**;budgets,limits,coverage and
the rerun limit are unchanged,and nothing is relabelled passed.

`evidence/reference-performance/owner-override-stable101/` retains the q11
request,official-rerun authorization,q10 prior result,raw q11 result,logs,
fixture manifests and failed-workload cleanup,plus `override.json`. At that
release's own commit,`reference_receipt.py verify` runs its `owner_override.py`
instead of the qualification verifier and reports
`OWNER_OVERRIDE_ACCEPTED_NOT_QUALIFIED` with `referencePerformanceQualified:false`
and a CI warning. It refuses unless:

- `pubspec.yaml` is exactly `2026.10.7+101`,`dfb2260` is an ancestor and the
  q11 request's relevant source equals `dfb2260`'s committed identity;
- current relevant source equals that identity except the three reviewed policy
  files,whose exact bytes/modes `override.json` pins (no removals);
- the retained result is bound to the request,in its original failure state
  (`correctnessAccepted:false`,no success flags,timing-limit error) and every
  pin,seal,import,toolchain,fixture contract,absolute evaluation,growth
  evaluation,binding and log is recomputed from retained bytes;all executions
  exited0 with groups absent;retry was ineligible;
- the recomputed failure set and measurements equal exactly the owner-accepted
  label,the q11 rerun authorization recomputes from the retained q10 failure,
  and cleanup differs from success only by the failed-workload capture refusal.

Any other version,product/tool byte,mode,failure,fixture or correctness change
refuses. Future releases need a fresh passing qualification;the override is not
a precedent. It accepts no native-visible,signing,candidate,release or live gate.

`verify` routes to the override only while `pubspec.yaml` is exactly that release;
at any other version the directory is retained history and the ordinary verifier
(plus any borderline bundle) runs. The override stays v1-identity bound. The
historical borderline rule covered this kind of case without an owner exception:under
identity v2,q9's pass covers `dfb2260`,and q11 recomputed as borderline under that historical rule. A future override
would need new code for the current result shape;`owner_override.py` left the tree with the
rules it validated and remains in these releases' commits.

### Release-owner override — prerelease 2026.10.9-rc.1+104 only

The q4 qualification of `634cd9c` (request `ed8ff0a6`) failed three timing
maxima: dense-food `food.product.edit.undo` (21.763ms > 20ms) and the
food-own-history growth maxima for `food.product.edit.undo` and
`task.complete.checklistConfirm` (54.2ms > 48.0ms). Two measure-only diagnostics
did not reproduce them, so its single official rerun q5 (request `1f0dd03d`) ran
and failed a different label: food-own-history growth maximum for
`food.details.1` (15.363ms > 11.5674ms; median within bound). Under the rerun rule
that is a repeatable failure. Separate profiling attributed every failing sample
to one durable append whose fsync coincided with a ~10ms NVMe preflush+FUA
journal-commit outlier, with normal CPU time; a source-free fsync probe on the
same filesystem showed the same outliers at the same rate. The household
accepted `634cd9c` for this prerelease only on 2026-10-28 16:14 CDT. **Both
qualifications remain failed**;budgets,limits,coverage and the rerun limit are
unchanged.

`evidence/reference-performance/owner-override-food-rc1/` retains the q5 request,
official-rerun authorization,q4 prior result,raw q5 result,logs,fixture
manifests and failed-workload cleanup,plus `override.json`. It uses the same
verifier as stable101 (`FOOD_RC1_POLICY` in `owner_override.py`),bound to the
request's recorded `relevant-source-v2` identity;the permitted delta is the same
three reviewed policy files plus `.gitattributes`,which only keeps the frozen
`test/fixtures/food-products/` operations literal in Windows checkouts (their
SHA-256 pin failed under autocrlf in CI 40771007898). `verify` routes to it only while `pubspec.yaml` is
exactly `2026.10.9-rc.1+104`. It is not a precedent and accepts no native-visible,
signing,candidate,release or live gate. The I/O-attribution gate rule proposed by
the profiling report is a separate change needing the household's approval.

### Hosted consumption and Vex cutover (2026-10-26)

For Vex: fetch the pushed checkpoint,read the current request/profile/receipt and
verify them before relying on a pass. Missing qualification means blocked,not
permission to disable the job or reuse the old3measure-only passes. Coordinate
one product writer and owned process cleanup. Hard cloud stop-write remains
Oct26 13:00UTC;explicit ownership handoff is separate. Foreground/native-visible,
physical-device,signing/candidate/editorial/release/live-cutover gates remain open
under their existing qualifications. The policy transition authorizes none of
those operations or new persistent infrastructure.

### Activity release qualification outcomes — 2026-10-31

Relevant source `597476b6` (source `22baa2c`) is qualified by q3 request
`8993c1aaa0b86d74a92b80eb91f5b8df`, the single authorized official rerun
of q2 `fc5bfcbc`. q2's `food-own-history:scaling:food.details.1` miss was
13.66 ms unexplained on-CPU; eight diagnostic attempts (40 measured samples)
did not reproduce it. The diagnostic b7 separately observed an unattributed
`food.restore.1.undo` 14.8 ms sample. Disk stalls occurred in three of eight quiet
diagnostic attempts. q3 passed all 257 labels and both growth-rule sets; its
same-family `food.details.1` maximum was 9.387 ms, below the unchanged bound.
These isolated observations are retained, not relabelled as reproduced causes;
q2 remains failed. q1, q2, q3 and diagnostic originals remain retained by the
executor. No further qualification of this unchanged identity is authorized.

Source `9b06f97` (identity `9f7ccc24`) failed both tries under those rules: q4 `15e16069` and its
official rerun q5 `1055af47`, on maxima only (for example q5's effective
`food.product.bulkEdit.undo` 23.869ms against 20ms; its median 11.278ms passed). Both remain failed
and unsealed, with their causal diagnoses retained by the executor. Those results led to the gate
rule; a later qualification of changed source under it does not relabel them.

Source `ccbac1e` (identity `59c446d5`) is qualified by q6 request `eaab6c53cfdd16af1cb104dbdfe4634a`,
the first qualification under `single-sample-confirm-v1`. Eight of 771 first-pass labels missed: `dense-2:writer300.refresh.tasks.unchanged`,
`dense-food:agent.write.taskComplete` (504.287ms against 500) and six `food-own-history` growth labels on the
dense-food large side. All eight cleared their one fresh-process rerun, so no label failed twice.
`dense-food:agent.write.textEdit` passed first (495.931ms) and went over in a rerun (510.526ms); the rule records
that and does not judge it. The dense-food agent writes have almost no margin against 500ms and a repeat could
fail with no code change; the six growth misses remain unexplained. The earlier q3 bundle is kept as `retained-8993c1aa`.

Follow-on profiling (2026-10-31, diagnostic only, not qualification) measured about 340ms of a dense-food agent
write in history open and 120ms in close. Verifying the decode cache was 161ms, hashing and parsing serially in one
isolate, so they now overlap. Alternating control/change, nine fresh processes each on the reference path's
filesystem: `agent.write.taskComplete` 496.5 to 451.2ms, `textEdit` 492.1 to 442.9ms, `textEditUndo` 494.3 to
439.6ms, `coldOpenTasksList` 377.4 to 331.1ms. Budgets are unchanged and this source has no qualification yet.

### Controller r8: the owned ADB server stays up (2026-11-02)

Earlier qualifications stopped the household's `vex-adb.service` because the
controller refused any `adb` process; stopping it drops device connections other
work relies on, so it is no longer stopped. Controller r8 (SHA256
`f5e6262ee5c4665e1a5cf3b30728165f21651471b33eea79150c8090d78a8645`) differs from
r7 only in `busy_processes`: it admits exactly the uid-1000 `adb` server in the
`vex-adb.service` cgroup while it uses at most 5% of a CPU between preflight
checks, plus that unit's once-a-minute idle probe client. Any other `adb`
process, a restarted server or a busy one still refuses. The private run
coordinator also records the server's CPU across the whole run and refuses to
seal if it averaged above the same threshold. Budgets, caps, lifetime, cleanup
and limits are unchanged; the launcher changes only its controller path and hash.
Independent review READY-WITH-CHANGES, all P2 findings applied.

The host registration refresh at the same time records routine OS updates on the
same hardware (kernel 7.2.11 → 7.2.14, Python 3.14.8 → 3.14.9). The controller's
ARC-accounting kernel pin moves with it after review: the ZFS module version,
`arc_os.c` source hash and `zfs_arc_pc_percent` are unchanged. It does not
reuse any earlier qualification; the next release is qualified fresh.

Next release 2026.11.0-rc.1 qualified on 2026-11-03 under `single-sample-confirm-v1`
with controller r8 and the owned ADB server running throughout: request
`af39a18aaffb70002083cac38be29cc1`, source `1a1512fbb526670b82b9594ee4d02fa4e2d5a6d7`,
relevant identity `fd2ce0680af2bb6fc53a17dfecfa4301a16f135b7a098097e60f7519e3033de4`.
Zero first-pass misses, no reruns, absolute and both growth budgets passed, cleanup
clean (no swap or OOM, within deadline). The ADB server used no CPU during the run.
The previous current evidence is retained as `retained-eaab6c53`. An earlier
request for this release, `60ce0150…`, was set aside unclaimed when the
controller's kernel pin refused its plan.

The 2026-11-03 qualification above was superseded before publication by the
Activity log changes. Request `72e2e805…` (source `ba0fe52`) stopped on a benchmark
correctness check: the benchmark still expected one Activity row per published
record after shared-text setup records lost their row. The benchmark was
corrected in `3a8a4e3` and the release requalified fresh: request
`95200e0522640002436a40a8a7646c15`, source `3a8a4e3a825f35e964ef23f3f34feff18961626d`,
relevant identity `a9e52ca92f2615973f9601077a98fe3c6608bd30be691ff9cda6dcfc2084ce9e`,
controller r8 with the owned ADB server running and idle. Five first-pass misses
each passed their automatic rerun; absolute and both growth budgets passed and
cleanup was clean. The `af39a18a…` evidence is retained as `retained-af39a18a`.
Its logs were left out of `05e49ee` because `*.log` was ignored; `b079b58` tracked
them and now keeps `evidence/**/*.log` tracked.

Before publication, the Android upgrade lab showed captured tasks named twice
("×2") in the Activity log, so candidate 41607232219 (build 111, source
`b58c83e`) was set aside unpublished. The naming fix and a restored Food row
separator moved the release to build 112, qualified fresh: request
`c25d35706deba19dac4f5c2e5d5674ef`, source `a2fc34c416def733a1a47a59742478967c9c9f6f`,
relevant identity `575e58dbe602a0e4f6864b4ac14081ca7eecc48796a7dada5d9ba093f004350d`,
controller r8 with the owned ADB server running and idle. Zero first-pass misses,
no reruns; absolute and both growth budgets passed and cleanup was clean. The
`95200e05…` evidence is retained as `retained-95200e05`.
Candidate 41614823156 for that source stopped at the hosted format gate (the
separator change was unformatted), so the formatted source was qualified again:
request `cb7d62b797686801d6ae3e134ee29970`, source
`3e5dd7b711af69ed83c14c80fda64bd8f968eefd`, relevant identity
`bb13fac9d30404c7792515434a30337679f2fef20279c4a4bb1d9957abee3182`, zero
first-pass misses, clean cleanup, owned ADB server idle. The `c25d3570…`
evidence is retained as `retained-c25d3570`.
Candidate 41617981312 for that source failed one native workflow twice on
hosted runners (also in push CI 41607225122): when the bulk editor noticed a
peer change before Save, Save was disabled with its reason scrolled out of
view. The fix (`c1e1b6f`) was qualified fresh: request
`9d82e5c2f25c7821adf94be3d5cdf88f`, source `c1e1b6fe47d2a1fd80a6224c5dde2430272cea72`,
relevant identity `a579f22937c2b31332db9243f9f8ebf4b80afa9e7c4f955e727bf4908380a897`.
Three first-pass misses each passed their automatic rerun; budgets passed,
cleanup clean, owned ADB server idle. The `cb7d62b7…` evidence is retained as
`retained-cb7d62b7`.
The history-store release (build 114) qualified on request
`c592d2cafd07ff9a6731f5dd6838a9c2` (source `6159798`); the `9d82e5c2…` evidence
is retained as `retained-9d82e5c2`. Its candidate 42090789708 failed hosted
Linux close checks (a renderer finalized while the engine still had raster
work), so the native runner repair `0b9aaf1` was qualified fresh: request
`08e1623dfb12583650a64cbda4fdff3f`, source `0b9aaf18851458dbb8086c9d86e46bc71b25a8ff`,
relevant identity `b33da461fc94189b9282a79be4b8433d3124c31aca872edd837a320033eb7926`,
controller r8 with the owned ADB server running and idle. Four first-pass misses
each passed their automatic rerun; absolute and both growth budgets passed and
cleanup was clean. The `c592d2ca…` evidence is retained as `retained-c592d2ca`.

Build 115's final source qualified fresh on q16, request
`c9c2df012673fb5491d154903d519f85`, relevant identity
`ef4644c840128b9a1fc160ffee2fd4e33e968b7977cb1fc6f2046d4f858a313e`.
The q14 `08e1623d…` bundle is retained as `retained-08e1623d`.
The enforcing run on 2026-11-07 12:44–12:49 CST passed correctness,
absolute latency and both history-growth budgets, with clean cleanup and the
same owned ADB server idle throughout. Two first-pass growth misses
(`food-own-history:scaling:agent.write.purchaseImport2` and
`food-own-history:scaling:converted.task.reopen.withChecklist`) each passed
the gate's automatic same-label confirmation; no manual rerun was performed.

### ARC accounting kernel refresh (2026-11-14)

The exact kernel guard moves from 7.2.14-arch1-1 to 7.3.4-arch1-1 after
review of upstream accounting implementations. `si_mem_available()` and
`fs/proc/meminfo.c` are unchanged. The vmstat changes add counters without
renaming pswpin/pswpout; PSI changes only the zero IRQ-delta early return.
The same ZFS 2.4.4.r10.geb011f2aff-1 module and arc_os.c hash remain required,
with zfs_arc_pc_percent=0. Independent source and live-sysfs review found that
small linear ZIO data buffers can use reclaim-accounted slab already included
in MemAvailable. The controller therefore grants **zero additional ARC credit**;
effective availability equals raw MemAvailable. This removes possible double
counting conservatively. Pressure thresholds, admission, resource, timing and
cleanup bounds remain unchanged. The revision changes the kernel pin and extra
ARC credit only; its new registered SHA256 is
`4bf208fedb8033115888def45fe190a95febcbaecf2f76f55d3a4354244a36ba`. Prior controller and receipts are retained.

No stored timing baseline is imported: absolute limits remain fixed, and both
growth comparisons use shapes measured within the same fresh invocation.
The kernel update therefore needs fresh qualification, not new calibration or
looser limits. The preflight-refused q19 had no sample; it remains immutable,
and the new controller registration requires a fresh request.

### ARC accounting kernel refresh (2026-11-23)

The exact kernel guard moves from 7.3.4-arch1-1 to 7.3.5-arch1-1. The upstream
7.3.4→7.3.5 incremental patch (kernel.org sha256 `3525ae46…67bf`) leaves
`si_mem_available()` (`mm/show_mem.c`), `fs/proc/meminfo.c`, `mm/vmstat.c` and
`kernel/sched/psi.c` untouched; its `mm/` changes are allocation-policy and
fault fixes (atomic reserve access, costly `__GFP_NORETRY` slowpath, MGLRU tier
bounds), not counter or watermark semantics. The Arch delta adds no accounting
change. ZFS 2.4.4.r10.geb011f2aff-1, the arc_os.c hash and zfs_arc_pc_percent=0
are unchanged. The revision changes only that literal; zero extra ARC credit,
thresholds and every bound stay as before. New registered SHA256
`d3a975d2e91c4ef2c78db59ee420d848940322e923bc79f267321a26d01b6ef6`; the prior controller and receipts are retained.
As in 2026-11-14, a kernel change needs fresh qualification, not calibration.

### Text engine and ARC accounting refresh (2026-12-07)

**Kernel 7.3.5-arch1-1 → 7.3.6-arch1-2.** The kernel.org incremental patch
7.3.5→7.3.6 (sha256 `f9738464…34de5`, autosigner signature verified) leaves
`mm/show_mem.c`, `fs/proc/meminfo.c`, `mm/vmstat.c` and `kernel/sched/psi.c`
untouched. Its `mm/` changes are fixes (hugetlb PMD sharing, shmem swapoff
eviction hold, slub freepointer init, GUP/mlock/mprotect/VMA flag cleanup), not
counter or watermark semantics; the cgroup change makes the offline-css drain
interruptible. The Arch delta is the same three commits as 7.3.5-arch1; `-2` is a
package rebuild.

**ZFS.** The loaded module is still 2.4.4.r10.geb011f2aff-1, while the installed
DKMS package (and the only source tree on disk) is 2.4.5.r0.g443d76f014-2, loaded at
the next boot. Its `arc_os.c` differs from 2.4.4's only by
`current_is_kswapd()` → `current_is_reclaim_thread()`, which on Linux returns
`current_is_kswapd()`. The controller therefore accepts exactly these two module
versions and requires every installed `arc_os.c` to have one of the two reviewed
hashes (2.4.4 `903cc02a…` from upstream eb011f2aff, 2.4.5 `90aea5bd…`).
The loaded version is not tied to its own source hash (2.4.4 is loaded while
only the 2.4.5 tree is on disk); any other loaded version is still refused.
`zfs_arc_pc_percent=0`, zero extra ARC credit, thresholds and every bound are
unchanged. New registered SHA256 `ce07993d13b38b4de9c5ac34f473ed257ce41b8e30e18ed6312bb1243ef4dde5`; prior controller and receipts
are retained.

**Text engine.** serde_json 1.0.154 → 1.0.157 (RUSTSEC-2026-0649/0650, reviewed in
[dependencies](dependencies.md)) changes the production `libtandemlog_text.so`.
The library rebuilt with `tool/build_text_engine.py` (Rust 1.99.0, `--locked`) is
registered as `073419af815d980947d5be9e9cc21ee48ee6425c78e055d3a246e49e76d32201`. Dart, gen_snapshot, SQLite, lockfile,
compiled inventory, package contract, budgets and caps are unchanged. Registration
is not a qualification; the release source is qualified afresh.

### ARC accounting kernel refresh (2026-12-13)

**Kernel 7.3.6-arch1-2 → 7.3.8-arch1-1.** The kernel.org incremental patches 7.3.6→7.3.7
(sha256 `65dc1e5e…ff530`) and 7.3.7→7.3.8 (`21be144e…82308`), both matching the
autosigner-signed sums, leave `mm/show_mem.c`, `fs/proc/meminfo.c`, `mm/vmstat.c`,
`kernel/sched/psi.c`, `mm/memcontrol.c`, `mm/vmscan.c` and `mm/shrinker.c` untouched.
Their `mm/page_alloc.c` and `mmzone.h` changes close memory-hotplug zonelist races and
fix a buddy-merge tail; free-page counting, watermarks and reserves are unchanged.
`pagetable_free()` now runs the page-table destructor (a `PageTables` counter fix, not an
input of `MemAvailable` or of the controller). `mm/migrate.c` now moves two per-node
counters with a migrated page (not `MemAvailable` inputs; the host has one node); the
folio refcount limits, slub, rmap and other `mm/` and cgroup changes are fixes, not
counter, PSI or limit semantics, and `cpu.max` enforcement is untouched. The one
scheduler change with effect, children inheriting a parent cgroup's `cpu.idle`, is
inert here: no cgroup on the host sets it. Build config differs only by one removed
USB driver and a log-prefix option. The Arch delta is the same three commits as
7.3.6-arch1, on kernel.org's v7.3.8 tag. ZFS 2.4.5 (module, `arc_os.c` hash,
`zfs_arc_pc_percent=0`) is unchanged.

The controller now accepts the reviewed kernel releases as a set (7.3.6-arch1-2 and
7.3.8-arch1-1) instead of one string, so a rollback to the previous reviewed kernel
stays admitted; any other release still refuses. Nothing else changed: thresholds,
bounds, limits digest and pressure module are as before. New registered SHA256
`185763b49bea5c049f5a4bca4e7967641b0afa87d885f42c9339c9d277ab8079`; prior controller
and receipts are retained. Registration is not a qualification.

### ARC accounting kernel refresh (2026-12-20)

**Kernel 7.3.8-arch1-1 → 7.3.9-arch1-1.** The kernel.org incremental patch 7.3.8→7.3.9
(sha256 `d4607459…265f2`, matching the autosigner-signed sums) leaves `mm/show_mem.c`,
`fs/proc/meminfo.c`, `mm/vmstat.c`, `kernel/sched/psi.c`, `mm/page_alloc.c`, `mmzone.h`,
`mm/shrinker.c` and `mm/workingset.c` untouched. In `mm/memcontrol.c` an object-cgroup
refill without a per-CPU stock now also returns the leftover sub-page bytes (a slab
charge fix); `mm/vmscan.c` flushes deferred TLB entries for a dirty folio earlier and
moves every MGLRU generation on reparenting; `mm/swapfile.c` publishes a swap cluster's
tables under its lock and backs off on a stale reclaimer. None of these changes
`MemAvailable`, vmstat, PSI or how `memory.max`, `memory.swap.max`, `cpu.max` or
`pids.max` are enforced. `cgroup_parse_float` (used by `cpu.uclamp.*`, not by those
integer files) now rounds correctly; `kernel/fork.c` reorders error paths and
`mmdrop_async` moves to the per-VMA lock path (a use-after-free fix). Other `mm/`
changes are fixes; the new counters (THP/mTHP fallback, migration failures) are not
read by the controller. Hugetlb pages copied at fork are now charged to the parent's
memory cgroup (inert: the host has no huge pages). Outside `mm/`, joining a user
namespace from a chroot needs `CAP_SYS_CHROOT` (the controller uses no namespaces) and
a kernfs race on cgroup files is fixed. sched_ext is disabled on the host. The Arch delta is the same three commits
on kernel.org's v7.3.9 tag; the build config differs by one sensor driver built as a
module. ZFS 2.4.5 (module, `arc_os.c` hash, `zfs_arc_pc_percent=0`) is unchanged.

The controller adds 7.3.9-arch1-1 to the reviewed kernel set (7.3.6-arch1-2 and
7.3.8-arch1-1 stay, so a rollback stays admitted); nothing else changed: thresholds,
bounds, limits digest and pressure module are as before. New registered SHA256
`3a4b04cd98a35e0dcd2e7a0ad249c4639e60cbcdca1bdba300868af8870c9a52`; prior controller and receipts are retained. Registration is not a
qualification.

### ARC accounting checked at run time (2026-12-23)

Every kernel update refused the next qualification until its patch was reviewed and a
new controller hash registered. Five reviews (7.3.4 to 7.3.9) found no accounting
change. The controller now checks on the running kernel what those reviews checked by
hand, and records the release instead of comparing it, as receipts have since 2026-11-12:

- `MemAvailable` still equals the reviewed `si_mem_available()` formula, recomputed from
  `/proc/meminfo` and `/proc/zoneinfo`: free pages less the reserve, plus file LRU and
  reclaimable slab, each less the smaller of its half and the low watermarks. Small
  linear ARC buffers are already in reclaimable slab, so the ARC still gets zero extra
  credit. A kernel that counted more pages inside one of these terms would still agree.
  The median of 25 paired reads over one second must agree within 1 MiB (admission needs
  8 GiB). Single pairs differ because the counters move between two reads.
- The `meminfo`, `zoneinfo`, `vmstat` and memory PSI fields it reads exist under the
  reviewed names, units and format.
- As before: a reviewed ZFS version, every installed `arc_os.c` with a reviewed hash, and
  `zfs_arc_pc_percent=0`.

A mismatch refuses before any workload with "Kernel ARC accounting needs review". The
release, ZFS version and differences are written to `arc-accounting.json` beside the
controller's other receipts. Not checked at run time: a change in how the kernel enforces
the cgroup caps or defines a memory stall. The caps are read back from the workload's
cgroup in every run.

Pressure thresholds, admission, caps, lifetime and cleanup are unchanged. New registered
SHA256 `b51d87b2a24bed62fc6abc8acd92d12919eaea58bde56fa92fb25d40902703ae`; the prior controller (`6c39ea3a…`) and all receipts are retained
and keep their own rules. Registration is not a qualification.

### Dependency registration refresh (2026-11-15)

Reviewed crypto 3.0.8 and sqlite3 3.9.1 now bind the current lockfile and
compiled dependency/SDK inventory in the host profile. The exact Linux SQLite
asset SHA256 is `0a65852703763619a7a34633b4959b3b86c4103804a4dfe4e8b27b5de1c0647b`;
its SQLite engine remains 3.54.1. Dart/gen_snapshot and the production text
engine hashes, package contract/names, budgets, caps, controller and identity
policy are unchanged. Inventory was derived with the runner/receipt functions
in isolated compile-only preparation, without measuring or qualifying a workload.
This registration is not a qualification: wait for other CI to be green before
a fresh controlled request; retained receipts are not rewritten.

### Dependency registration refresh (2026-12-12)

The reviewed `markdown` 7.4.0 dependency ([dependencies.md](dependencies.md))
adds one package to the lock. The host profile now binds the new lockfile
(`c3d65707…`), package names (plus `markdown`), package contract
(`31d7a3c7…`) and compiled dependency/SDK inventory (5,383 files,
`bc08539a…`). The inventory and contract were derived with the runner's own
`create_owned_source_fork`/`compiled_inventory`/`package_contract` functions
without compiling or measuring; the same derivation on the 2026.12.1-rc.2
qualified source reproduced the previous registration exactly. Dart,
gen_snapshot, text engine, SQLite, controller, caps, limits and budgets are
unchanged. Not a qualification; the release source is qualified afresh.

### Dependency registration refresh (2026-12-22)

The reviewed sqlite3 3.9.3 and uuid 4.7.0 ([dependencies.md](dependencies.md))
change the lockfile (`99f78b3b…`) and the compiled dependency/SDK inventory
(5,387 files, `fdeedd44…`), derived as on 2026-12-12; the same derivation on
the 2026.12.1-rc.13 packages reproduced the previous registration exactly. The
Linux SQLite library is the same file as before. Package names, contract,
Dart, gen_snapshot, text engine, controller, caps, limits and budgets are
unchanged. Not a qualification; the release source is qualified afresh.


### Toolchain and dependency registration refresh (2026-12-28)

Flutter 3.47.9 / Dart 3.13.7, sqlite3 3.9.4 and path_provider 2.1.7
([dependencies.md](dependencies.md)) change the registered `dart` (`01e869e4…`),
`gen_snapshot` (`f1f382c4…`), `libsqlite3.so` (`502460c7…`, SQLite 3.55.0), the
lockfile (`262406b3…`), the compiled dependency/SDK inventory (5,389 files,
`1b8fee42…`) and the package contract (`1ae8b163…`; only path_provider's language
version, 3.10 to 3.13). Derived as on 2026-12-12; the same derivation on the
2026.12.3-rc.1 checkout and its toolchain reproduced the previous registration
exactly. Package names, text engine, controller, caps, limits and budgets are
unchanged. Not a qualification; the release source is qualified afresh.

### Prepared package cache metadata

Before preparing an immutable reference checkout, use the canonical host cache
for the prepared Flutter environment (`PUB_CACHE` is the engineering account's `~/.pub-cache` on
the registered Bender host). Check that `.dart_tool/package_config.json` records that
same `pubCache` URI, matching the pinned controller environment. Matching package
source bytes alone is insufficient: Dart's native-assets preparation checks the
metadata and may attempt a Pub rewrite even with explicit `--packages`. A stale
alternate cache URI causes an AOT compile failure on the intentionally read-only
source before measurement. Preserve that failed invocation, correct preparation,
and use a fresh request; never make the sealed source writable or relabel the
failure as a performance measurement.


### Independent host copy admissions

The host media/music quiet fence does not by itself fence every system copy
producer. On Bender, inspect the backup timer as well as active backup/cold-copy
writers. Save exact original timer/service state, prevent new backup admissions,
and checkpoint an active restartable copy with a verified kernel freeze rather
than killing its writer. Arm independent bounded restoration first; restore the
original timer state and thaw/read back every owned checkpoint in `finally`.
Freezing only a currently existing cgroup is insufficient when a timer can admit
a new writer during continuous quiet grace. A naturally finished copy unit is
not an error or something to recreate. The admission helper excludes an rsync
only when its actual kernel cgroup receipt says frozen1; missing evidence stays
blocked. None of this changes controller limits, timing samples or budgets.
