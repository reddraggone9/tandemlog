> Archived verbatim from `design/status.md` at commit `c494196` (2026-11-12). Historical log, not current status: see [current status](../status.md).
> Relative links below were written for `design/`; resolve them from there (or open this text at `c494196:design/status.md`).

# Development status

## Stable 2026.11.1/build116 published — 2026-11-07

[Stable2026.11.1](https://github.com/reddraggone9/tandemlog/releases/tag/v2026.11.1) is immutable Latest, published15:53 CST from `ef71b880`. The household accepted RC115 on a phone at15:19 CST. Version/docs-only promotion reuses sealed q16 after identity verification, without a new benchmark or override. Signed candidate42415487006 and CI42415472687 passed first attempt. Exact Android and GTK115→116 retained-lab upgrades, independent reviews and four-asset anonymous public verification pass; all51 prior releases/tags unchanged. [Receipts and platform qualifications](../../evidence/stable-2026.11.1/README.md).

## Stable 2026.11.0/build113 published — 2026-11-03

[Stable 2026.11.0](https://github.com/reddraggone9/tandemlog/releases/tag/v2026.11.0) is immutable Latest, published 2026-11-03T13:29:56Z (07:29 CST) from exact `b363a13`. The household accepted 2026.11.0-rc.1 at 06:51 CST. Version metadata and documentation changed only; reference q12 `9d82e5c2` stays valid, with no performance rerun or override. Candidate 41639486016 and push CI 41639469591 passed on attempt 1. Android and GTK RC 112→113 in-place upgrades pass on the retained synthetic labs. [Receipts](../../evidence/stable-2026.11.0/README.md).

## Stable 2026.10.11/build110 published — 2026-11-02

[Stable 2026.10.11](https://github.com/reddraggone9/tandemlog/releases/tag/v2026.10.11) is immutable Latest, published 2026-11-03T04:38:18Z (11-02 22:38 CST) from exact `d52a81d`. The household accepted 2026.10.11-rc.1 at 22:00 CST. Version metadata and documentation changed only; reference q6 `eaab6c53` stays valid, with no performance rerun or override. Candidate 41575738097 passed on attempt 1; push CI 41575733635 failed only the diagnostic Linux disposal step with the known intermittent quit-time abort and was not rerun. Android and GTK RC 109→110 in-place upgrades pass on the retained synthetic labs; anonymous public verification passes. [Receipts, deviation and limits](../../evidence/stable-2026.10.11/README.md).

## Stable 2026.10.10/build108 published — 2026-10-30

[Stable 2026.10.10](https://github.com/reddraggone9/tandemlog/releases/tag/v2026.10.10) is immutable Latest, published 19:10:10Z (14:10 CDT) from exact `12b9f03`. The household accepted 2026.10.10-rc.1 at 13:21 CDT. Version metadata and documentation changed only; reference `50a8ca56` stays valid, with no performance rerun or override. CI 41106541492 and candidate 41106539516 passed on attempt 1. Android 106→108, Android RC 107→108 and GTK 106→108 upgrades pass on synthetic labs; anonymous public verification passes. [Receipts and limits](../../evidence/stable-2026.10.10/README.md).

## Stable 2026.10.9/build106 published — 2026-10-29

[Stable 2026.10.9](https://github.com/reddraggone9/tandemlog/releases/tag/v2026.10.9) is immutable Latest, published 16:54:16Z (11:54 CDT) from exact `b6dbe70`. The household explicitly accepted RC.2 for stable. Only version metadata/documentation changed; qualified q3 `df710a4c` remains valid, with no performance rerun or override. Strict AppStream ordering required removing same-base superseded RC rows. Corrected automatic CI40904687047 passes; candidate40904707689 attempt2 passes after the one diagnosed SDK-download infrastructure retry. Exact Android103/105→106 and GTK Flatpak103→106 synthetic native upgrades pass, including identity/SAF/task/history continuity, minimums/Running low and cold persistence. All native runtimes cleaned up. Four original assets were verified in draft and anonymously after publication; reviewed notes/tag/source/Latest match, all43 prior releases/tags unchanged. [Receipts, failed-attempt attribution and platform limits](../../evidence/stable-2026.10.9/README.md). No owner-device install or live-data operation. Food selection/Move some follow-ups remain next-release scope.

## Food RC.2 published — 2026-10-28

[2026.10.9-rc.2/build105](https://github.com/reddraggone9/tandemlog/releases/tag/v2026.10.9-rc.2) is an immutable prerelease, not Latest, from `bf266e6` (relevant source `4a34046`). It includes pane stability, Running low view/count/dot, row layout/store-link menus and the bounded Windows owned-copy test timeout. The household's standing disk-stall resample rule is implemented with unchanged budgets; q3 `df710a4c` passed with zero resamples/reruns, without RC.1's override. Original CI40814756221, signed candidate40817088690 and promotion40820223599 each passed once. Both exact-APK Android upgrade paths (stable103→105 and RC.1_104→105) passed on isolated API30 synthetic AVDs, including minimums/Running low, cold reopen and append-only history. Anonymous verification passed all four assets and retained all42 prior releases/tags; stable2026.10.8 remains Latest. [Release evidence](../../evidence/prerelease-2026.10.9-rc.2/README.md). The [original q1 blocker](../../evidence/food-rc2-20261028/reference-blocker.json) retains its original failure; it is not the final qualification. No live data or physical owner-device install was performed.


## Stable 2026.10.8 — 2026-10-28

Published and Latest: version-only promotion of accepted RC.1 (same unified workspace format as 2026.10.7, no conversion). See [releases](release-history.md#published-stable-2026108build103--2026-10-28).

The dated entries below retain their original source-specific outcomes, not current publication authority.

## Stable 2026.10.7 preparation — 2026-10-27 (published 2026-10-27 as Latest; superseded)

The household explicitly accepted RC.5 for stable and authorized the coordinated unified cutover at09:31CDT, including the minor UX regressions observed in the trial. Stable build101 changes only display/build metadata from accepted RC.5/mainbe93df2; new fixes are out of scope. [Candidate receipt](../../evidence/stable-2026.10.7/README.md) records the verbatim acceptance and gate status. Fresh reference qualification, the full signed-candidate matrix, exact native acceptance and independent stable editorial review are pending.

**Latest is held for the offline cutover window.** The unified-only client cannot read the old live workspace and does not convert it. Obtainium follows Latest; promoting beforehand could auto-update the live phone into an unusable workspace. Private snapshot/copy inventory, mapping and conversion/replay are preparation only. No real canonical/profile/Syncthing changes or stable publication have occurred.


## Reference-host performance transition — 2026-10-25

The household approved [ADR0033](../decisions/0033-controlled-reference-performance.md):unchanged
absolute/growth budgets qualify on controlled Farnsworth;hosted correctness,
replay,integrity/source/fixture/completeness remain mandatory and timing advisory.
No multipliers or budget changes. Tested tooling passes1515units/196tools,
analysis/format;reviewed controller registration,fresh enforcing reference receipt
and one exact-sourceCI remain pending. Missing/stale qualification fails closed.
[Operating protocol](../performance-reference-qualification.md) and
[validation/checkpoint](../../evidence/rc4-cloud-attribution-20261024/reference-policy-transition.json).
Earlier failures/measure-only observations retain their status. Runtime product
remains034a57d;no foreground,release,live or persistent-access change.

## RC4 latency repair checkpoint - 2026-10-24

The [cloud attribution checkpoint](../../evidence/rc4-cloud-attribution-20261024/README.md)
records the verified source-only handoff, optional API/queue/provider/native
diagnostics, bounded exact-row snapshot representation reuse, and skipped Task
sorting after unchanged canonical-set proof. Full local units passed1500 cases;
the final targeted set passed120, tooling166 and Windows harness controls20.
Linux release diagnostics pass restoration, fresh replay, canonical byte checks
and normal process exit on all three realistic synthetic shapes. Timings still
fail limits; no release or native visible-response acceptance is claimed.
Windows hardware/full-action validation remains pending separately. Budgets,
rejected-Save/continued-typing, peer-change and tail-cleanup guarantees remain.

The final uninstrumented timing recheck passed correctness on all three shapes,
retained absolute/paired timing failures and used zero retries. Exact development
CI remains separately associated with the pushed source; earlier failed samples
remain retained in the checkpoint.
No release, production conversion, signing or dependency change is included.

Exact-source CI40124976992 on cb1ea0e passed Windows/Android, Linux1500 units,
166 tools and the release build/payload, then failed normal Linux startup close
with SIGSEGV. The enforcing AOT job failed absolute and paired timing with no
eligible retry. Packaging/later native Linux checks were therefore not completed.
A separate bounded Linux GDB diagnostic captures native-close evidence without
altering the required gates or retrying the unchanged performance experiment.
That diagnostic40126806083 completed three clean GDB closes and preserved the
exact bundle; it did not reproduce or clear the original SIGSEGV. No crash
workaround or SDK change was made without an identifying stack. Current local
tooling passes168 cases. Timing acceptance and the native close failure remain
open, with [resumable evidence](../../evidence/rc4-cloud-attribution-20261024/README.md).

The next bounded repair caches two immutable identity-string representations.
Local1500 units,170 tools, analysis and formatting pass; the existing narrow peer
scenario preserves correctness/replay on all three sealed shapes and observes
peer-Food medians6.159/10.412/9.654ms. These are not full-gate or visible-response
acceptance. [Exact cost/failure synthesis](../../evidence/rc4-cloud-attribution-20261024/followup-identity-analysis.md)
separates retained absolute/paired misses, observed change and remaining gaps.
An original-source close diagnostic now uses cb1ea0e, matching native/package
setup and the unchanged startup harness, with post-fault core/stack capture.
It performs no timing retry; raw cores are excluded from uploaded artifacts.

The identity-repair exact CI40129495617 passed Windows/Android and all Linux
unit/build checks, but Linux normal close again crashed. Its enforcing AOT run
passed correctness/232 metrics across all three shapes, with39 absolute failures
and one paired Food-history maximum failure; Task-history pairing passed.
Zero timing retries were used. The corrected full-prefix original-source control
40132695520 closed normally and produced no core, leaving the observed crash
unresolved. No native lifetime workaround is inferred from clean controls.

The next proof-encoding repair retains the same row/ready-ID digest bytes while
avoiding a full intermediate JSON string. Component and same-fixture startup
probes preserve correctness/replay and observe lower warm proof/total medians;
cold startup did not improve. Focused29 tests,171 tooling checks, analysis and
formatting pass. Full current units pass1502 cases in6m28s; exact-commit CI is
required next.
The actual Linux CI startup step now prepares bounded post-fault stack capture
on the repair branch, retaining its original launch, failure status and raw-core
exclusion. All budgets and native/hardware acceptance qualifications remain.

Exact6a0acdd CI40134281681 passed Windows/Android and Linux startup, normal
close and package/lifecycle checks; its Linux native suite remains active.
Enforcing correctness passes232 metrics on all shapes, but timing fails202
absolute and123 paired checks with zero eligible retries. The AMD host differs
from the previous run. Large append/non-CPU tails remain unexplained; the local
syscall control did not reproduce them. No earlier failure is waived.

The next [ordering repair](../../evidence/rc4-cloud-attribution-20261024/followup-order-analysis.md)
replaces repeated growing-List membership scans with a temporary placed-ID Set,
retaining every move/seed/fallback result and storage guard. Full1504 units,
171 tools, analysis and formatting pass. Both existing checklist families on all
three sealed shapes pass source-frozen correctness/replay. Fresh exact-source
CI remains required; budgets and held native/hardware acceptance are unchanged.

The native Session Undo failure now has a deterministic reproduction: a rebuilt
Undo toolbar remains disabled after Cancel releases the editor-close flag.
Rebuilding on guard acquisition/release restores the intended readiness. Cancel
still preserves notes, Undo identity and canonical bytes; subsequent Discard
writes exactly one Undo. Full1505 units,12 focused route/exit checks and the
original native case pass locally. [Evidence](../../evidence/rc4-cloud-attribution-20261024/undo-cancel-rendered-readiness.json).
Exact CI40139838647 remains on the preceding732ddac source: enforcing correctness
passes but10 absolute maxima and9 paired checks fail; no retry or acceptance.
Cloud remains sole writer until coordinated cutover, with hard stop2026-10-26
13:00 UTC. [Configuration locations](../../evidence/rc4-cloud-attribution-20261024/configuration-locations-vex.md)
contain no secret values. No release or live change is authorized.

## Latest development result - 2026-10-21

[Current acceptance](../../evidence/coordinated-cutover-build99/README.md) records source0acfb3b and CI39633973437: all three jobs green,203 native Linux cases passed,1314 current unit/host cases,89 tooling checks and8 external-copy controls. Exact original-payload GTK Save/peer-while-Food/restart and200-percent Light/Dark checks passed. Android06 independently accepted the affected source243d253 debug-APK modal/restart flows; earlier source-specific peer/tail coverage retains its attribution. All temporary labs stopped with settings restoration and independent process checks. Local desktop and Android demonstrations retain their exact source labels.

This completes the scoped development/native validation, not release or live-cutover approval. Actual physical-writer mapping and a fresh frozen real-copy conversion/replay remain prerequisites. No production data/profile, published release, Latest stable or held dependency changed. The following entries preserve the chronology and qualifications of earlier trials.

[ADR0031](../decisions/0031-coordinated-unified-cutover.md) is the approved scope: unified-only action histories, external historical normalization, required operation revisions on persistence and memory-only unfinished-save intent. Known older local profiles retain simple settings and reset other private state.

Development version2026.10.7-rc.4/build99 is not published. The client passed1308 current unit/host tests,86 tooling checks, both analyzers, formatting/version/whitespace gates and8 converter copy/continuation cases. Separate controls passed260 frozen historical cases and32 historical native/Food cases. The compiled native profile CLI passed three actual lease/WAL process-death scenarios. Windows hosted unit/build/installer checks and Android debug build/payload checks passed.

The exact original source5ede6c4 debug APK now has qualified Android11/API30 x86_64 native functional evidence: capture, Save/Undo/repeated Save, draft/Discard, first-use timezone revision2, cold reopen, incoming native text while Food and actual SAF incomplete-tail cleanup. A fresh replacement passed separate original-settings readback and terminal cleanup; the first trial's missed readback remains unwaived. Both themes and200% editor text were visually checked. See [runtime QA](../runtime-qa.md) for exact attribution and limits. A separate Android99-03 media-only lab recorded verified OS tap indicators and native keyboard input, passed independent media/restoration/cleanup review and stopped. Its local demo remains bound to the original5ede debug APK. GTK acceptance remains pending; independent source/evidence review found no must-fix findings before the focused corrections below.

The binding correction let [CI39573900955](https://github.com/reddraggone9/tandemlog/actions/runs/39573900955) execute actual native Linux cases:141 passed and17 failed before its35-minute timeout, leaving the suite incomplete and no Linux package. Windows and Android jobs passed. That failed trial remains retained. Review separated obsolete provider/separate-store/enrollment/recovery fixtures from two confirmed product defects: audit counts included previously admitted Task events, and a pending checklist modal could hide the common recovery control.

The focused corrections keep exact receipts in memory for the current session, with no durable unfinished-save intent or restart replay. Three host modal cases assert exact before-write retry, no additional append after lost acknowledgement, and no write on changed-workspace refusal; the audit case asserts unchanged/incoming/repeated counts. Independent review found no remaining must-fix issue. The current gate passed1308 unit/host tests and86 tooling checks, with clean analysis/format/version/whitespace and matching source hashes. These are host checks. A fresh exact-source hosted run, affected native workflows and GTK/manual acceptance remain required; original Android evidence does not validate these new product fixes. The required native CI step now follows packaging/upload for diagnostic availability and has a finite50-minute limit within its90-minute job.

Historical-to-physical writer mapping remains incomplete. Full profile export is not required: retain installation identity, workspace selection and accepted canonical originals; reset other local state as approved. No live conversion, actual profile reset or release is authorized. Dependency holds, published build98 and stable Latest remain unchanged. Earlier entries retain their original source/build attribution.

The next hosted run, [CI39592287800](https://github.com/reddraggone9/tandemlog/actions/runs/39592287800), passed Windows and Android and the Linux unit suite, then stopped in installed-Flatpak QA before native workflows. Its synthetic initializer correctly refused a measured profile outside the test workspace. The QA harness now stages a fresh, closed settings-only database inside that workspace and places it at the actual default sandbox profile without overriding profile discovery or adding filesystem grants. All89 tooling checks, a real Dart initializer run with the default profile outside the seed workspace, and production native replay passed; writer/settings and canonical bytes match. This changes QA only; product/APK build inputs are unchanged. A fresh hosted lifecycle/native run remains required. The failed run and diagnostic attempts retain their original attribution.

[CI39599026628](https://github.com/reddraggone9/tandemlog/actions/runs/39599026628) passed Windows, Android, Linux unit/build/payload and installed-Flatpak lifecycle checks. Native Linux reached185 passes and6 failures, then its50-minute cap during preparation of the1001-task layout fixture, before the first frame. Independent review found one real diagnostics regression (missing physical file/record/byte location), two ambiguous Food Retry selectors, two missing explicit shared-read recovery steps and an obsolete no-enrollment assertion. These failed cases and the timeout remain unwaived until a fresh native run. The layout fixture retains1000 open tasks, one completed task and six viewport/text-scale samples, using bounded production capture batches. The integration binding now has an actual three-minute per-case timeout as well as the outer job bound.

Android99-05 independently verified peer admission while Food, actual incoming Title/Notes, owner-only partial-tail cleanup with one create/move action, cold restart and separate settings/process cleanup on the exact e73440f debug APK. It also exposed a blocked pre-append checklist modal after repair. The focused modal fix admits the repaired shared history on explicit Save before retaining the existing identity and same-session receipt safeguards. Its full host gate passed1310 tests and89 tooling checks; new physical-location/UTF-8/tail regressions pass. Current-source native modal and GTK checks remain required. No durable unfinished-save intent or restart retry was introduced.

[CI39611408787](https://github.com/reddraggone9/tandemlog/actions/runs/39611408787) passed Windows, Android and Linux package/lifecycle gates. Native Linux finished with189 passes and14 reported failures: two remaining fixtures and the large header case's three-minute timeout caused eleven subsequent harness failures. Physical corruption-location assertions and the earlier recovery/enrollment cases passed. The recovery Settings helper now uses the existing recovery control while preserving the invalid history, and Food Retry checks the unchanged writer prefix plus the exact reserved suffix. Header setup uses one bounded1001-task production action, retains1000 open/one completed tasks and all six layout samples, and keeps the per-case/outer bounds. Its local UI waits reserve shutdown time, and failure cleanup checks the actual app connection is closed before deleting the fixture. Native-engine setup/completion/fresh-profile replay measured34 seconds; fresh hosted UI verification remains required. These follow-ups change QA only; Android06's exact243d253 APK evidence retains that attribution.

[CI39623398386](https://github.com/reddraggone9/tandemlog/actions/runs/39623398386), source2fab629, completed201 native passes and two assertions without timeout/cascade. The full1001-task header case passed all six samples and verified profile shutdown; uncertain Food Retry passed. The integrity fixture now retains the disabled-check assertion while corruption fences the workspace, restores only its injected suffix, explicitly retries read admission, and retains queued-check/profile-lease coverage. The future-task Notes fixture waits for successful editor closure before its unchanged independent canonical assertion. That async-race diagnosis still requires a fresh native result. These corrections remain QA-only; Android06 retains source243d253 attribution and accepted cleanup. GTK manual acceptance remains pending.

# Experimental 2026.10.7-rc.3/build98 - accepted and published

[RC.3](https://github.com/reddraggone9/tandemlog/releases/tag/v2026.10.7-rc.3) is published from accepted source `5358967e9c3c97dabd914acd5ca59fd5f15317c3`. [Acceptance and public receipts](../../evidence/prerelease-2026.10.7-rc.3/publication/README.md) bind successful signed candidate39454347693 and promotion39488138047 to the original three installers without rebuilding. Exact native GTK Save/peer incoming-while-Food and owner-APK Android workflows, canonical audits, visible-input media and separate editorial review completed. Android01's failed independent cleanup remains unwaived; a fresh distinct Android02 completed guided/native-IME and independent settings-restoration/cleanup acceptance. All labs stopped.

Anonymous public downloads match the exact accepted bytes; owner APK signature/package/version/build98 and actual notes/tag/source verify. Prerelease=true and stable2026.10.6 remains Latest; all35 prior releases/assets/tag refs are preserved. Windows manual-GUI waiver, manual extracted GTK versus hosted Flatpak and API30/x86_64 qualifications remain explicit. SQLite/Gradle/AGP/Base64 holds remain. No production migration or stable promotion occurred. Earlier entries below retain their original source/build attribution.

# App-owned workspace upgrade — RC.3/build97 preparation

The approved guided upgrade and Food calendar validation fix remain under
candidate preparation. Build96 keeps the upgrade title, warnings, installation-ID
labels and help readable in a shared scroller. Actual Linux GTK checks confirmed
both themes and enlarged text; signed Android checks and independent canonical
replay accepted the solo upgrade, Food Add/Undo and five-task submission with
their explicit observation limits.

Actual Android320dp/200% testing then reproduced an empty installation-ID field
whose caret remained below the viewport after the keyboard appeared. Build97
reveals the current caret and visual text line after the dialog viewport changes
or another ID field gains focus with the keyboard open. Ordinary scrolling
continues to allow reading the help without moving focus or changing the draft.

The four empty-field regressions fail on96 and pass on97. A whole-field reveal
also fails four oversized-field controls; the current-line implementation passes
all20 layout cases and32 affected upgrade tests with clean analysis. Build97's
full checks, exact candidate artifacts, native acceptance and independent final
review remain required before publication. Earlier94/96 native observations
retain their original source attribution; production conversion remains outside
this trial.

# Unified writer trials and input refinements - 2026.10.7-rc.2/build91 published experimental

[RC.2](https://github.com/reddraggone9/tandemlog/releases/tag/v2026.10.7-rc.2)
uses accepted source `7b4ffba164207f4a029e3fda2e37c3559b436d61`.
[Candidate acceptance](../../evidence/prerelease-2026.10.7-rc.2/candidate91/README.md)
records exact owner86-to91 upgrade, affected v3/v4 and fresh native workflows,
preservation, read-only replay, demonstrations and independent reviews.
[Public receipts](../../evidence/prerelease-2026.10.7-rc.2/publication/README.md)
bind signed candidate39125969801 and promotion39137679534 to anonymous original
installer bytes, owner APK identity/build91/native payload, exact notes/tag/source
and all34 previous releases/assets/tag refs preserved. Stable2026.10.6/build85
remains Latest. Production conversion and stable promotion remain held.

The local schema3-to4 upgrade is forward-only: stable/build85 and RC.1/build86
cannot reopen that upgraded profile. Existing v3 shared workspaces stay v3.
Unified v4 activation is restricted to disposable trials; writer adoption remains
deferred. Windows manual-GUI waiver, API30/x86_64, GTK versus hosted Flatpak,
first-user inline-footer and visible-input media qualifications remain explicit
in the candidate receipt. Settings restored and temporary native processes stopped.

# Field help and validation - 2026.10.7-rc.1/build86 published experimental

[RC.1](https://github.com/reddraggone9/tandemlog/releases/tag/v2026.10.7-rc.1) is published from exact accepted source `ad79bda0abc9ad5a72ec3dc92da29f1cb8f3c586`.
Signed candidate 39061411870, push 39061383511 and
[promotion 39068954432](https://github.com/reddraggone9/tandemlog/actions/runs/39068954432)
passed all required jobs. [Candidate acceptance](../../evidence/prerelease-2026.10.7-rc.1/candidate86/README.md)
records exact native stable85-to86 upgrade, affected desktop/Android workflows,
canonical/settings/text-state preservation, read-only replay, actual demonstrations
and independent review. [Public receipts](../../evidence/prerelease-2026.10.7-rc.1/publication/README.md)
verify anonymous original installer bytes, owner APK identity/build 86/native
payload, reviewed notes/tag/source and all 33 prior releases/assets/tag refs unchanged.
Stable2026.10.6/build 85 remains Latest. Settings restored, temporary native processes
stopped and SDK test link absent. Windows manual-GUI waiver, API30 x86_64 and
GTK-versus-hosted-Flatpak qualifications remain explicit. No stable promotion,
production operation or dependency change occurred.

# Stable2026.10.6/build85 - published Latest

[Stable2026.10.6](https://github.com/reddraggone9/tandemlog/releases/tag/v2026.10.6) is Latest from accepted source `1a00c8de432407d4e58d7278ac90d62f1cdbace4`. Candidate38825977292, push38825971226 and [promotion38837831145](https://github.com/reddraggone9/tandemlog/actions/runs/38837831145) pass all required jobs. [Public receipts](../../evidence/stable-2026.10.6/publication/README.md) verify the three exact original installers through anonymous downloads, owner APK identity/build85/native payload, reviewed notes/tag/source/Latest and all32 prior releases/assets plus every prior tag ref preserved. Exact native acceptance and independent final source/artifact/media/editorial/privacy reviews preceded authorized publication; independent public-byte review accepts. Original settings restored, temporary processes stopped and SDK test link absent. Windows manual-GUI waiver, Android API30 x86_64/simulated-wide and manual GTK versus hosted Flatpak qualifications remain explicit. No production or dependency operation occurred. Historical entries below retain their publication-time attribution.

# Responsive Food pane - 2026.10.6-rc.1/build84 published experimental

[RC.1](https://github.com/reddraggone9/tandemlog/releases/tag/v2026.10.6-rc.1) is published from accepted source `09d631ce073a4fd42e42c9baafd2a79ac3364845` after parent authorization. Candidate38806622314, push38806622781 and [promotion38819962767](https://github.com/reddraggone9/tandemlog/actions/runs/38819962767) pass all required jobs. [Public receipts](../../evidence/prerelease-2026.10.6-rc.1/publication/README.md) verify anonymous original installer bytes, APK identity/build84/native payload, exact reviewed notes/tag/source and all31 prior releases/assets/tag objects unchanged. Stable2026.10.5/build81 remains Latest. Native LinuxGTK/Android acceptance, preservation/replay, actual demonstrations and independent final/editorial/privacy reviews preceded publication; post-publication review accepts the public receipt. Settings restored, temporary native processes stopped and test link absent. WindowsGUI-waiver/API30/simulated-wide and GTK-versus-hosted-Flatpak qualifications remain explicit. No production operation, dependency change or stable promotion occurred. [ADR0025](../decisions/0025-food-responsive-editor-pane.md) records the approved scope.

# Stable 2026.10.5/build 81 - published Latest

[Stable 2026.10.5](https://github.com/reddraggone9/tandemlog/releases/tag/v2026.10.5) uses exact accepted source `bfb17ed71e0ed7953cc32c8f77a8907e7fdb337d` after the household accepted RC.4 and authorized stable shipping. Candidate38782112182, push 38782103745 and [promotion 38792894635](https://github.com/reddraggone9/tandemlog/actions/runs/38792894635) passed all required jobs. All 451 application/test/native/platform/dependency/workflow files match accepted RC.4; only stable metadata and release documentation changed. [Public receipts](../../evidence/stable-2026.10.5/publication/README.md) verify the three original installers without rebuilding, actual anonymous bytes, owner APK identity/build 81/ABIs/native payload, exact notes/tag/source/Latest and unchanged 30 prior releases/assets/tag refs. Exact LinuxGTK and retained Android 80-to81 native acceptance, preservation/replay, actual demonstrations, independent review and fresh quota completed before publication. Original settings restored, native processes stopped and test links absent. Windows hosted-lifecycle/manual-GUI-waiver, API 30 x86_64 and inherited 16 KiB runtime limits remain explicit. No production operation, dependency change or Food wide side-pane work occurred. Historical entries below retain their publication-time attribution.

# Task row feedback and visible drops RC.4/build80 — published experimental

[RC.4](https://github.com/reddraggone9/tandemlog/releases/tag/v2026.10.5-rc.4) uses exact accepted `3118b6122a4c70e5db4e2e0c68822bbcf8e3e583`. [ADR0023](../decisions/0023-shared-list-row-surfaces.md), [ADR0024](../decisions/0024-visible-task-drop-gaps.md) and [candidate evidence](../../evidence/prerelease-2026.10.5-rc.4/README.md) describe full-row Task body paint, shared inferred drop destinations, no-op writes and fresh guards. All five signed candidate38750707077 jobs and push38750708964 pass. Exact original artifacts, LinuxGTK/native Android79-to80 acceptance, preservation/replay, demonstrations and independent reviews completed before parent authorization. [Promotion38765033863](https://github.com/reddraggone9/tandemlog/actions/runs/38765033863) reused the three original installers without rebuilding. [Public receipts](../../evidence/prerelease-2026.10.5-rc.4/publication/README.md) verify anonymous bytes, owner APK identity/build80/ABIs, notes/tag/source and unchanged29 prior releases/assets/tag refs. Stable2026.10.4 remains Latest; WindowsGUI/API30/16KiB qualifications remain explicit. No production operation, dependency change or stable promotion occurred. Food wide side-pane editing stays deferred.

# Current status — 2026-10-15

## Published shared-row2026.10.5-rc.3/build79

[ADR0023](../decisions/0023-shared-list-row-surfaces.md) implements the approved shared compact surfaces and stable equivalent-position drag indicator. Build77 failed strict Flatpak version metadata; build78 corrected that metadata but exposed two body context-menu regressions and inactive-key geometry during native autoscroll. All three reproduced against unchanged78 and pass after the narrow79 correction. The lifecycle unit test has a controlled unsafe RED and exact restored GREEN; five drag-boundary and five Task body/control cases also pass. [Candidate preparation](../../evidence/prerelease-2026.10.5-rc.3/README.md) preserves attribution and remaining gates.

[RC3 is published](https://github.com/reddraggone9/tandemlog/releases/tag/v2026.10.5-rc.3) from exact accepted `f6407a0eb7f288fee7f7fb5f573227d442141f9c`. Candidate38682978068 and push38682977846 pass every job; Linux1073 unit/170 native, Windows1070/two skips and85 tooling checks pass. Exact owner-signed Android76-to79 upgrade, native LinuxGTK79, original artifacts, preservation and independent final/editorial reviews are accepted. [Promotion38691768854](https://github.com/reddraggone9/tandemlog/actions/runs/38691768854) copied the three originals without rebuilding. [Public receipts](../../evidence/prerelease-2026.10.5-rc.3/publication/README.md) verify anonymous installer bytes, APK signer/version/build79/ABIs, notes/tag/source and unchanged28 prior releases/assets/tag refs. Existing Windows GUI/API30 qualifications remain; stable2026.10.4 stays Latest. No production operation, dependency change or stable promotion is part of this scope.

## Published whole-container Food2026.10.5-rc.2/build76

[ADR 0022](../decisions/0022-food-whole-container-rows.md) is implemented and independently accepted at `fe3f7ca36b50772abfaded7238a02f38d8fe9c73`. [Candidate 38645229999](https://github.com/reddraggone9/tandemlog/actions/runs/38645229999) and [push CI 38645228787](https://github.com/reddraggone9/tandemlog/actions/runs/38645228787) pass all jobs: 1,068 app tests, 165 native integration tests, analyzer and installed desktop lifecycle checks. Actual Linux GTK and exact signed Android 75-to-76 upgrade acceptance cover whole-group editing, Add another cancellation, one/many Remove/Restore/Undo, themed/enlarged layouts, launcher icon refresh and protected navigation. Original synthetic canonical bytes, full replayed projections and existing local settings identity remain intact. Detailed native fixtures, captures and profile evidence remain private.

[RC.2 is published](https://github.com/reddraggone9/tandemlog/releases/tag/v2026.10.5-rc.2) under the household's standing RC permission. [Promotion38655311581](https://github.com/reddraggone9/tandemlog/actions/runs/38655311581) consumed the original candidate artifacts without rebuilding. [Public receipts](../../evidence/prerelease-2026.10.5-rc.2/publication/README.md) verify all three anonymous installer downloads, APK signer/version/build76/ABIs, exact notes/tag/source and all27 previous releases/assets/tag refs unchanged. Stable2026.10.4 remains Latest. The manual Windows GUI waiver remains qualified by fresh hosted installer lifecycle coverage. Historical empty force-stop Recents cards remain visible; actual warm shortcuts reuse the same live activity. No production operation, dependency change or stable promotion is included. Base64 stays pinned to0.22.1. Device settings were restored and temporary native processes stopped.

## Published experimental 2026.10.5-rc.1/build75

The approved following RC is [published](https://github.com/reddraggone9/tandemlog/releases/tag/v2026.10.5-rc.1). It adds guarded one-shot Tasks/checklist answers, shared platform icons, softer secondary metadata/notes, Add retention cleanup, Retained-only reasons in More filters…, device-local section memory and Android Tasks/Food shortcuts. [ADR 0021](../decisions/0021-local-sections-and-launcher-shortcuts.md) records the scope and boundaries. Stable 2026.10.4 remains Latest.

Exact candidate source `3a119905c6feaea4a3e2d9b4ef0544621fb3fcc4`, signed candidate 38352762992 and push CI 38352763378 passed all hosted gates. Linux passes 1,068 app and 83 tooling checks, Windows 1,065 app checks with two existing Linux-only skips, and native integration 165/165. Analyzer, formatting, affected checks and independent source/editorial review pass. The final two fixture corrections restore X11 geometry after screenshots and await actual editor completion before timed-save assertions; original behavioral and canonical checks remain.

Exact original Android/Windows/Flatpak acceptance completes the approved bounded scope. Native launcher destinations, both Recents process-death directions, fresh workspace/user readiness, newer navigation, protected drafts, selected-provider recovery, retention Add/Edit/Undo, dormant filters/search, user switching and themed/enlarged layouts were accepted. The final 21-case private ledger distinguishes deterministic native slow-save/failure timing and Save coalescing regression qualifications, optional malformed-preference injection, scoped visual/IME/recording evidence and the existing Windows manual GUI waiver. Detailed native files remain outside GitHub.

[Publication receipts](../../evidence/prerelease-2026.10.5-rc.1/publication/README.md) bind promotion 38380975046 and the three original installers, without rebuild, to the accepted source. Anonymous public downloads match every original size/SHA-256; the APK owner certificate, code 75, non-debuggable flag and three ABIs, exact reviewed notes and tag commit verify. Publication remains experimental; stable Latest is unchanged. The isolated native lab was restored and stopped with zero OOM growth under 6 GiB/2 CPUs/zero swap. No production operation was performed. Base64 remains pinned to 0.22.1; its separate optional investigation is not included.

## Published stable2026.10.4/build71

The household accepted RC3 and authorized its full stable release with audited PR8/PR9, then the disclosed bounded Gradle mitigation. Exact source `b8cdfc3941cf171fb6e89bbd19c24e33729799bc`, signed candidate38299989871 and push CI38299988681 passed every hosted gate. The original owner APK and Windows/Linux installers passed independent source/payload/notice/lifecycle review. [Accepted candidate](../../evidence/stable-2026.10.4/candidate71/README.md) records source-bound native preservation and limits. [Stable publication](../../evidence/stable-2026.10.4/publication/README.md) completed 2026-10-12T21:28:15Z through38310766986 as Latest, using the original three installers without rebuild; actual anonymous bytes/source/tag/notes/public APK signing and all25 prior releases/assets/tag refs verify.

Native prepared stable2026.10.3+56→71 and separate RC70→71 upgrades passed. Tasks/protected rows and canonical bytes are preserved; older stable adds the expected local Food schema/empty guard. Offline native text save/cold replay, Food add/remove/Undo, module isolation, actual SAF switch/return and normal/200% Gboard checks pass. Actual emulator runtime is Android11/API30. Broader unchanged RC70/earlier Food/storage/provider evidence retains its exact attribution; the applicable stable Windows GUI waiver remains qualified alongside fresh hosted installer lifecycle.

Both synthetic lab datasets are preserved, settings/adbd privilege restored and temporary processes stopped under 6 GiB/2 CPUs/zero swap, with no new OOM kills. Private Food/importer evidence remains external. Existing initialized histories upgrade normally; older uninitialized histories must complete the native stable2026.10.3 Settings setup after receiving full history. No live import/profile change or Food cutover occurred. [Build-security evidence](../../evidence/stable-2026.10.4/build-security/README.md) preserves the failed initial candidate and independently accepted29-case correction; toolchain pins are unchanged.

## Historical RC3/build68 replacement after reviewed native fixture corrections

Build66 candidate38165025596/sourcee6e26a1 is terminal FAILED: Windows tooling hits a synthetic SQLite connection cleanup error after1027 unit passes/two skips, Rust4 and107contracts; Linux completes155native passes/3 failures, without a deadline failure. The explicit-close fixture fix passes actual same-source automatic Windows CI. Build67 candidate38166126728/source3ae00be is terminal CANCELLED by root because both navigation-theme readiness failures and Retained whole-selection geometry are confirmed shared source; its preflight passes and all downstream jobs are cancelled. No eligible signed APK exists from either run.

Build68 changes only two test fixtures and monotonic version code68. Navigation awaits bounded actual Tasks/dialog readiness after Discard; original draft guards and canonical checks stay intact. Retained asserts every visible ASCII fixture character with unchanged0.5px tolerance, adds vertical bounds and keeps row/card/behavior checks; build68 hosted diagnostics now observe the excess whole-range selection at SPACEoffset13, with every nonspace fixture character within bounds. Failed66 exact character offset was not logged and remains unproven. Actual local reproduction fails both navigation cases; corrected native light/Retained pass and separate same-source dark rerun passes after an explicitly retained X11 capture failure. Four widget cases, clean analysis/formatting and79tool tests pass. Independent architecture/native and correctness reviews accept the narrow corrections. Production/UI/native/platform/dependency/pipeline and release notes/media remain unchanged relative to frozen build67. All83 bound inputs include the previously omitted navigation fixture.

Full [candidate38169726969](https://github.com/reddraggone9/tandemlog/actions/runs/38169726969) at exact `8c6ee23c78232094715b9bf79f9d3be54b3b522a` completed all five required jobs successfully at20:47:25UTC. Linux passes1030 unit tests and158 native workflows; Windows passes1027 units with two platform skips. Both pass4 Rust tests,107 native contracts and79 tooling checks. Independent review verifies all three original archives,14 actual members, desktop installed lifecycles and the pinned owner-signed APK. Frozen482source/83input/193evidence and final-range editorial reviews pass. [Exact APK handoff](food-rc3-native-acceptance.md) binds code68 and hash `19bfdaa8052c8522cc5e142bdcd2e92a7ee13ea81705714b7e87b63c85c58f0c`. Parent installed Android acceptance, fresh quota and publication clearance remain pending. No RC3 publication, stable promotion or live-data operation occurs. [Full receipts](../../evidence/toolbar-2026.10.4-rc.3/README.md) preserve failures and qualified passing evidence.

## Earlier approved RC3 batch

The approved batch includes shared Tasks/Food toolbar geometry, colors, wide
Undo labels and active-filter dots; inclusive all-status Food search with a
sticky Deleted section; free-text Brand/Location suggestions, multiple-value
filters and exact-container bulk editing; aligned date-field insets; and denser
expanded contents rows while retaining lower overflow and stable header controls.
The household additionally removed the RC-only unspecified contents state: new/imported
containers default Full, explicit fractions/amounts remain exact, and all-null
historical payloads fail decoding without rewritten hashes. A fresh independent
Full import vector complements the unchanged old rejection fixture.

Genuine empty workspace creation initializes shared text automatically before
returning. Existing initialized production roots replay normally. The obsolete
Settings setup tile/dialog is removed; existing uninitialized directories are
rejected without silently adopting their history. Checked baseline math/readers
and explicitly named historical fixture helpers retain required production
replay/integrity coverage. A fresh trial importer must use the current admitted
TaskStore with native engine and creation initialization before Food import.

The focused Food/toolbar/date batch passes120 checks and cross-module checks98;
independent205-container host Undo, eight-case initializer and12-case Full-vector
gates pass. Source/UX review accepts the settled60-file inventory. Actual Linux
GTK refinements pass7/7; the affected batch passes25 with three fixture failures
closed by a reviewed3/3 targeted rerun. Final analysis is clean.
[Toolbar/Food evidence](../../evidence/toolbar-2026.10.4-rc.3/README.md) binds settled source,
scoped native attribution and matched synthetic Before/After pixels. The final native Linux recording and genuine wide-dark recapture pass. First
candidate38152037169/source16cb07d failed nine obsolete unit expectations before
owner signing. Two fixture-only corrections reproduce9 failures then pass16
checks with clean analysis and independent acceptance; original60 source hashes
and all application code remain unchanged. The targeted native editor matrix passes12 variants in4:45; replacement signed
candidate38153414378/source1bd746e is also held: a global native Undo finder matches both wide toolbar and Snackbar, then Linux reaches its40-minute deadline. The scoped Snackbar fixture passes its actual native case in25 seconds; independent review accepts that correction and a Linux-only55-minute allowance retaining all gates. Build65 candidate38156985011/source3c162347105bbd01f55ef09652d29c397d013e01 later failed Linux startup smoke and signing was skipped. Fixture-only seeder initialization and diagnostic retention plus the approved current UI corrections supersede it in build66; fresh signed artifacts and Android acceptance remain pending; current frozen build66 editorial review passes. Historical editorial approval covers only the unchanged notes/media through build65. Any old null-contents
or uninitialized throwaway trial needs a separately coordinated fresh path and
identity; the cloud does not delete/reset it or touch live data. No RC2 republish,
stable promotion or dependency upgrade is included.

## Published RC2/build64 — exact native acceptance complete

Source71045e5021f9dee821bc24ea1c118158f029fd83, candidate38133887765,
APKc5e6aff8cb25c0b6a67a8fce79aaabd000be352d891fc11025d7b20efcca117f
(67,000,993 bytes) passed exact parent Android acceptance: Tasks/Food calendars at
normal and320dp/200% both themes, day10/15/17 semantics/readability, selected17
physical rotation/return/OK/Save, actual SAF child switch/return clearing workspace
Undo, and cold new-v2 UI replay without canonical appends. Settings restored and
lab stopped; no remaining native blocker. Broad62 Android passes retain exact
7ae1437 attribution. Current64 Windows/Linux originals, payloads and installed
lifecycles independently pass; earlierRC1+57 Windows hash is historical only.

Full hosted source gates pass970 Linux units/143 native flows and967 Windows
units/two skips, plus Rust/contracts/tooling/build/owner signing. Parent cleared
publication from the exact64 binaries without rebuild.
[RC2/build64](https://github.com/reddraggone9/tandemlog/releases/tag/v2026.10.4-rc.2) published2026-10-11T12:37:41Z through
normal promotion38139953180 using reviewed docs dispatch445f608. Actual public
installer bytes, tag/source, approved notes and owner APK signer/version pass;
stable2026.10.3 remains Latest and all23 prior releases/assets/notes/tag refs
remain unchanged. [Publication receipts](../../evidence/food-2026.10.4-rc.2/candidate/build64/publication/README.md)
retain exact identities, native attribution and existing qualifications.
No stable promotion, live import, deletion or new feature is authorized.


## Historical shared calendar preparation — build62/63 held

Actual build62 Android acceptance at320dp/200% found wrapped and clipped
two-digit calendar days. The same uncustomized picker reproduces the defect in
Tasks on native Linux. Released stable56 used the same picker call and pinned
Flutter SDK; old Tasks Android runtime was not inspected. This is shared picker
behavior, rather than a Food-specific fork.

The bounded correction fits localized day typography to the pinned Material3
portrait grid's width and height, using actual font metrics. It retains the user's
TextScaler, full-date semantics, selection and full-cell tap geometry. Normal
typography remains unchanged when it fits. Tests cover current default actions,
English labels, both themes,320/390×640 and100/200% text; arbitrary custom themes,
other fonts/locales and landscape are not universally attested. No SDK upgrade,
canonical-format change or live data operation is involved.

Parent reported build62 passes for synthetic upgrade preservation, Task hit areas
with Gboard, Search/Add clearing, expiration validation/colors, grouped/repeated
Food Undo and newer peer preservation, legacy certainty, account continuity and
Task/Food Undo isolation. These remain attributed to build62. SAF child switching/
return with workspace-cleared Undo and final cold UI replay of new v2 fixtures
remain pending, alongside exact replacement-APK shared picker acceptance. Build62
cannot be published. Build64 requires normal complete hosted candidate gates and
fresh exact-artifact verification; unrelated Android workflows need not be rerun.

Build63 candidate38132007787 was cancelled before owner signing after an actual
resize regression reset the pending date. Its static checks remain historical and
ineligible. Build64 keeps the picker wrapper stable and returns the chosen date
to the mounted controller owner when responsive layout replaces the opening field.
All26 focused and14 Linux native checks pass, including selected17 across resize/
rotation and disposal protection. Independent scoped review accepts this source;
complete hosted/artifact and exact Android gates remain pending.

## Prior complete build62 — successful hosted gates; Android calendar HOLD

The approved batch includes the existing-toolbar Tasks/Food dropdown, date-only
Food interface and short-title Tasks Inbox hit-area fix, plus default full-width
Task Search with an explicit Add toggle, combined Food Stock/Inbox, calendar-date
expiration colors, Food Filter/account-menu parity, required manual expiration
through the shared Tasks date input, a50-action selective Food Undo stack, stable
expanded group-control geometry and the reviewed Flatpak catalog/private-profile
fixes. Search/Add explicitly
clears the outgoing value while preserving chosen Task filters; an already
submitted uncertain capture blocks switching until its original write is resolved.
Undated retained food stays exclusively Retained; search never duplicates active
items or mixes them with Deleted. These choices are recorded in ADR0016/0017/0018
and the Flatpak update to ADR0013. No private-profile reset or migration is run.

The complete source `7ae14371fa0b734599fcdbb184d93376b8898a2a` passes all five signed-candidate jobs in
[run38121211371](https://github.com/reddraggone9/tandemlog/actions/runs/38121211371) and
all three push CI38121201969 jobs. Linux956 units/129 native flows/107 contracts/
Rust4/74 tooling checks and Windows953 units/two platform skips/107 contracts/
Rust4/74 tooling checks with four platform skips pass. Analysis/formatting are clean.
Both original installed desktop lifecycles and Linux's actual installed catalog,
private default XDG profile and one permanent database pass. Independent and root
verification accept all three original archives and14 members, including the
owner-signed APK artifact11696122674/code62,
SHA256 `fe63572d1808a190a1b6bea228280d57f7342ae6c81247c6d353b84b84a94452`.
[Exact native handoff](../../evidence/food-2026.10.4-rc.2/candidate/build62/README.md)
records original evidence and the subsequent Android calendar HOLD.

The cancelled intermediate build61 and failed d38/43df attempts remain ineligible.
Isolated audited-tool extraction, byte-preserving frozen-fixture checkout and
canonical catalog report paths repair hosted gates without changing final app code.
Food Undo's new inverse format and older-reader/protected-receipt boundary remain
explicit in ADR0018 and the handoff. Local956 units/13 affected native flows and
independent source/architecture/UX/notes/media reviews retain source attribution.
No RC2 publication, stable promotion, import, reset or live data migration occurred.
RC1/build60 remains published; stable2026.10.3/build56 remains Latest. Parent exact
Android acceptance and fresh private publication clearance are still required.
Parent accepted the pre-existing Flutter/SQLite RELRO guidance discrepancy as
an unchanged-library limitation, not a new RC2 gate. Exact
baseline APK comparisons show all affected libraries unchanged from stable56
and RC1/60, with no established runtime failure. Bounded UI QA remains unaffected;
no new gate or dependency upgrade was introduced.

## Food inventory — durable source checkpoint

Build60 is the current bounded replacement after build59 Android acceptance
passed all twelve Add/Edit Gboard cases but found an inaccessible Inbox at320dp/
200% in both themes. Keyboard-dismissed native swipes could not reveal the saved
blank-expiry container because fixed guidance exhausted the row viewport.
Build59 remains blocked from publication. Its stable56 upgrade, eighteen prior
Task tables/nine physical containers, navigation, blank-date native replay and
valid-date canonical replay passed at source755/APK689bd; final valid-date native
UI replay was deferred. The [current native handoff](food-native-acceptance.md)
records minimal affected replacement checks and source-qualified reuse.

The Food title stays fixed; view controls, search, retention filters, page errors
and Inbox guidance share one lazy row scroller. A fixed-controls search-IME probe
also reproduced110px overflow at200%, motivating the same bounded reflow.
Forty focused widget cases pass: all four views, both themes,100/200% text,
long errors, eight empty views, actual vertical swipes, guidance/error glyph
endpoints, Retained filter/expansion and Deleted Restore identity. Native GTK passes the40-case matrix and production save/restart/Restore in4:08;
eight density variants pass. The synthetic matrix excerpt has a visible pointer.
[Source-bound evidence](../../evidence/food-2026.10.4-rc.1/native/inbox-build60/README.md)
is frozen; independent architecture/UX/media/source/editorial reviews accept it.
Executable source `3d671c20c6a1f6bdc2a2082f9a00e820c34b8050` passed
[signed candidate38085381679](https://github.com/reddraggone9/tandemlog/actions/runs/38085381679)
and push CI38085382087:878 Linux units/95 native cases and875 Windows units/two
platform skips,107 contracts/57 policy tests. [Original artifact handoff](../../evidence/food-2026.10.4-rc.1/candidate/build60/artifacts/manifest.json)
verifies all three archives/14 members, both desktop installed lifecycles and
owner APK artifact11681994515/code60/SHA256
`2b378fec198a1a51c5aa8027de0073bcde523a794c373c2a4da16c4c7f6b53db`.
The parent's exact Android60 affected native checks and publication clearance
now passed. Independent final readiness accepts exact Food RC publication
without rebuilding; [readiness](../../evidence/food-2026.10.4-rc.1/candidate/build60/publication/accepted-native-readiness.json) records native acceptance and original59 attribution.
[Food2026.10.4-rc.1/build60](https://github.com/reddraggone9/tandemlog/releases/tag/v2026.10.4-rc.1)
is now published as an experimental prerelease through promotion38090188028,
using exact accepted binaries without rebuilding. Independent/root public
byte/signature/version/notes/tag checks pass; all22 prior releases remain unchanged.
[Public closure](../../evidence/food-2026.10.4-rc.1/candidate/build60/publication/root-public-verification.json)
records identities. Stable2026.10.3/build56 remains Latest;58/59 were not published.
No live inventory import or stable promotion occurred.
No domain/storage/host inset/dependency or live-data changes are included.

### Historical build58/59 checkpoints

RC preparation proceeds under the existing Food authorization and quota
override. Build58 source `432784d0181af5b97fd89bfb3ef8d5c83212f92e` passed
its hosted candidate and exact artifact gates, but focused Android acceptance
found a further blocking layout defect: at320dp/200% with Gboard open, even the
two-line Edit1 title left no field viewport. Build58 will not be published.
Its successful stable56 upgrade, invalid-date rejection, blank-date Inbox Save,
valid-date cold replay and preserved Tasks/settings/container checks remain
attributed to build58; its incomplete field workflows remain open.

Replacement2026.10.4-rc.1/build59 puts title and fields in one constrained
scrollable viewport above the actions. Dirty-close confirmation also scrolls;
the obscured page no longer shrinks for a modal keyboard, and focused input is
revealed after the dialog inset animation resizes its viewport. Font sizes,
full edited-target counts, controllers and durable command behavior are retained.
Initial build59 source is `87e8b321ea76623e5ef5b8c532d69a3895300e65`.
[Signed candidate38073185907](https://github.com/reddraggone9/tandemlog/actions/runs/38073185907)
and push CI38073186249 failed with92 native passes and two bulk-edit warning
visibility failures. Owner signing was skipped; no build59 release APK was issued.
The Food matrix passed, but the root Scaffold inset rule also affected Tasks.
The corrected rule restores Task resizing while retaining Food's modal handling.
The unchanged four bulk native cases reproduce two RED failures and now pass
four GREEN cases; complete draft, focus, selection and canonical assertions remain.
Linux's budget increases from30 to40 minutes based on the measured28-minute
preparation/native duration and required packaging tail, with every gate retained.
Corrected executable source is `75557b100bdb17aeb76deb41fad646d95a9cc898`.
[Fresh candidate38076112442](https://github.com/reddraggone9/tandemlog/actions/runs/38076112442)
and push CI38076106828 passed every hosted gate. Linux838 unit/94 native cases
and Windows835 unit cases pass; both exact desktop installed lifecycles pass.
[Original artifact verification](../../evidence/food-2026.10.4-rc.1/candidate/build59/task-inset-correction/artifacts/manifest.json)
accepts the three new archives and14 original members. Android artifact11679079347
contains APK SHA256 `689bd84c27d20eb52ed7a50d1dabc30f304d2ae402c83ab885eae677740fda51`.
Owner signer/package/version59/native-payload checks pass; exact parent Android
Gboard/editor acceptance passed; the Inbox blocker above prevents publication.
Independent code, UX/pixels, demo and
actual-range editorial reviews accept the scoped correction. The recorded native
GTK matrix passes twelve combinations with120 actual captures; final12 widget
cases pass the later assertion-only glyph guard. Both themes,100/200% text,
Add/Edit1/Edit100, keyboard transitions, focused fields, full helper/error,
Cancel/route Back/Keep editing and valid Save are covered. [Bound evidence](../../evidence/food-2026.10.4-rc.1/native/keyboard-build59/README.md)
retains executed-fixture and platform qualifications.
The [corrected-source native rerun](../../evidence/food-2026.10.4-rc.1/native/task-keyboard-build59/README.md)
passes production Food Save/restart/restore and all twelve editor combinations
in5:38, including the final glyph-box assertion; its source and120 captures are
bound separately from the original checkpoint. Build59 actual editor acceptance passed with the separate Inbox blocker above;
simulated GTK metrics are not Gboard acceptance. Windows manual GUI remains RC-waived; both exact hosted installed
lifecycle proofs passed. The [current handoff](food-native-acceptance.md)
records that scope. Stable2026.10.3/build56 remains Latest. Food stable promotion
requires the household's approval; publication also awaits the parent's fresh private quota
snapshot. Bazaar title and Flatpak data-path feedback are queued for the next
release, outside this keyboard-layout correction.

The bounded [Food import contract v1](../food-import-contract.md) is public for
parallel private staging; its generic implementation has55 focused passes and
accepted architecture/security review. Empty-inventory acceptance does not
depend on live cutover. Private source rows, live import and deletion remain
outside this work.

Collapsed stock omits the redundant quantity only for one known-full,
conflict-free container; unknown, partial, multiple and mixed summaries remain.
Inspect retains explicit physical details. Five focused UI cases and the complete
preview widget suite pass. Disabled repeat vectors now composite opacity once;
the regression first reproduced157/255 overlap alpha and now passes the38%
bound. Native Linux pixels pass both themes and normal/200% text. Fresh synthetic
density keeps64px normal rows/10 complete groups,136px narrow enlarged rows/3
groups and104px wide enlarged rows/5 groups, with48px actions. "Sample Foods"
is the fixture brand and "Freezer" is the location; real metadata is unchanged.
Earlier presentation evidence remains attributed to its original build57 source.
Relevant semantics, keyboard, enlarged text, focus and readable labels
are the bounded scope; optional broad assistive-technology/audio work is not a
release gate.

The household authorized starting food now and explicitly overrode feature-start and
publication quota thresholds for this food release only. The accepted
[scope and storage boundary](../decisions/0014-food-inventory.md) preserve task v3
and the app-wide local DB. A pure physical-container model and synthetic working
preview cover expiry grouping, Inbox, retention, partial contents and observed
removal/Restore. Independent reviews and actual narrow/wide Linux evidence are
tracked in the [first-slice checkpoint](../../evidence/food-inventory-first-slice/README.md).
Production Food streams, schema3 recovery authority and Tasks/Food navigation are
implemented in the separate feature worktree. The configured full unit suite
passes788 tests, with53 final focused core passes; independent recovery/isolation
core review ACCEPTS its scoped source. The full existing Linux Tasks native
suite passes87/87. Five actual Linux production flows pass, covering Add, removal,
restart, Restore, Tasks remaining writable when Food is unavailable, and no queued append after
shared authority loss. Guarded read-only Retry retains drafts and resumes only
after exact restored admission; lost guards remain blocked. A denser12-group
native fixture measures64px normal rows
and10 fully visible groups in both narrow and wide layouts, with48px actions;
matched Before/After, both themes and200% text are in the
[durable checkpoint evidence](../../evidence/food-inventory-durable/README.md).
Inspect keyboard/Back access passes across both viewports and normal/enlarged
text with full container state unchanged. Broader visual/native acceptance,
private import cutover, exact Windows/Android candidate acceptance and publication remain open. No live data is imported.
The first-slice media remains historical evidence for its original commit.

## Stable2026.10.3 — combined storage and dependency release published

The household authorized the combined storage migration and reviewed Android dependency maintenance. [Stable2026.10.3/build56](https://github.com/reddraggone9/tandemlog/releases/tag/v2026.10.3) published2026-10-10T00:21:08Z and is Latest. One private local DB now owns preferences, guards, pending receipts and scoped workspace projections, with verified legacy capture, durable activation and resumable allowlist cleanup. Released v3 canonical bytes and meanings remain unchanged. Android dependencies use the accepted AGP9.2.1/Gradle9.4.1/Kotlin2.4.20 source review.

Successful candidate37995721678 at exact source `76c5dd5cb7eedb09d2d4b62f737d429e1abab7d9` supplied all three original installers. Promotion38008637367 used trusted notes dispatch `0ae5e66115e10f6a9c355086248ff01becddc423` without rebuilding. Independent final native/artifact and post-publication reviews ACCEPT with no must-fix. Actual anonymous public bytes, owner APK signing/package/version, source/tag/notes/Latest and preservation of all21 prior releases verify. [Final receipts](../../evidence/stable-2026.10.3/README.md) retain exact identity, native evidence origins and runtime limits; [native handoff](local-db-native-acceptance.md) records the completed gates. The fixture Save finding was resolved by controlled file-owner reversal on the unchanged production APK; no appfix or waiver was used. Fresh parent publication quota clearance passed at2026-10-10T00:08:00Z. No live-data operation occurred. Food is now in the separate first-slice milestone above; the minor icon seam remains queued.

## Stable2026.10.2 — official release published

The household explicitly accepted RC7 for the next official release on2026-10-09.
Stable policy requires a separately built stable-name candidate, so version
2026.10.2/build53 changes only embedded release metadata from accepted RC7/build52.
Application/domain/storage/native/platform/dependency/test/workflow source is
unchanged. RC7 behavior and native acceptance are reused with their exact source
attribution; fresh stable APK identity/upgrade/native gates remain required.
The parent supplied fresh publication-threshold clearance at16:34:51UTC.
Full stable candidate and bounded new stable-native acceptance passed.
[Official stable2026.10.2](https://github.com/reddraggone9/tandemlog/releases/tag/v2026.10.2)
published2026-10-09T17:31:53Z and was Latest at publication; RC7 and all20 prior releases' notes,
metadata and asset identities are preserved.
Candidate37960853538 and pushCI37960786048 completed successfully at exact stable source687163b;
independent source/notes/README/media preparation review passes with no must-fix.
Owner-signed Android artifact11632728225 passed parent's36 bounded native checks,
reusing56 RC7 behavioral checks. Actual ZIP matched; accepted new stable APK
SHA256 is`b825c02c7214109a87d70643fa83985c1d9101d112fb9f593e19991119ae8ecd`.
Upgrade retained all four synthetic profiles' settings/identities/canonical
history/full task/order/text state; cold replay and SAF continuity passed.
Cloud archive materialization returnedHTTP403; actual native bytes/device
evidence belongs to parent. Fresh17:25:54UTC publication clearance passed.
Independent prepublication review passed. Promotion37966878729 at dispatch13d3ce4
used exact accepted candidate687163b artifacts without rebuilding. Actual hosted
archive digests/inventory/portable members/desktop lifecycle/accepted APK and
all three strict checksum gates passed before creation. Anonymous public
Windows/Linux/Android byte hashes, stable tag/source and owner-signed APK identity
were verified; [public receipt](../../evidence/stable-2026.10.2/public-download-verification.json)
and independent final review retain the evidence and accurate runtime origins.

The [stable preparation record](../../evidence/stable-2026.10.2/README.md) binds code
equivalence, applicable existing evidence, explicit approval, notes/media review
and required gates. README now describes the accepted checklist and shared-text
workflows. No feature/dependency/storage change or live synced data operation is
part of this metadata-only preparation.

## Compact checklist disclosure — RC7 published

The household approved the disclosure-specific compact target on2026-10-09. The footer is
28px at normal text, growing to48px at200%, with minimum width48; other task and
checklist controls retain48px targets. The count has6px clearance below, matching
ordinary secondary text, and a tighter13px arrow/count column offset. Its glyph
edge and2px line gap remain aligned with the task title. Pressed feedback is a
centered short rounded rectangle, painted independently of the disjoint target.

[Focused actual Linux evidence and independent implementation review](../../evidence/disclosure-layout/README.md)
pass normal/enlarged desktop and narrow, with/without secondary text,
expanded/collapsed, lower-corner activation, semantics and Space/Enter. The
retained responsive workflow and analysis also pass. Independent review found
and verified the correction of clipped/faint left ink in an earlier compact
attempt. Historical partial reds/reviews remain preserved. This source is
2026.10.2-rc.7/build52. [Signed candidate37945597400 and pushCI37945597874](../../evidence/rc7-candidate/README.md)
are terminal green at exact source74afbe2, including647 Linux application tests
and all87 native flows. Signed artifact11626160033 is available, but cloud
materialization returnedHTTP403. Parent subsequently verified actual APK
identity/bytes and accepted56 bounded Android checks against SHA256
`bb8f0c8abedeee8846bc5a800fb1dfdcc69b7f12e13b5c5137217e3ffdf3478d`.
[Exact native attestation](../../evidence/rc7-candidate/native-acceptance-attestation.json)
records the cosmetic Show Touches recording limit and fresh publication quota
clearance. [Preview2026.10.2-rc.7](https://github.com/reddraggone9/tandemlog/releases/tag/v2026.10.2-rc.7)
was published by successful promotion37956467233 from trusted dispatch098e14f,
reusing the accepted candidate without rebuilding. [Public verification receipt](../../evidence/rc7-candidate/public-download-verification.json)
records exact anonymous installer bytes, public APK signature/build/native payload,
reviewed notes and source/tag. Exactly three versioned installers are public;
prerelease=true/latest=false. Stable2026.10.1 remains Latest and all19 prior
release/asset identities are unchanged.
[Independent final release review](../../evidence/rc7-candidate/independent-post-publication-review.json)
accepts actual bytes, signature, metadata and hosted gate order with no must-fix
findings.
[Independent notes/media review](../../evidence/rc7-editorial/independent-editorial-review.json)
accepts the two concise changes and immutable Before/After images. Published RC6 and
stable Latest2026.10.1 are unchanged. No storage migration or live synced data
change is included.

Candidate build51 at`aaf06bd` failed the full native suite with86 passed and one
new coverage assertion failing by0.000003815px in float path bounds. All preceding
application/contract/policy checks, Windows and Android debug passed; Linux
release and owner-signed APK were skipped. Replacement build52 changes only that
test's inequalities to use the existing0.01px geometry tolerance and advances
the build counter. Production UI and reviewed RC7 notes/images/demo are
unchanged; media remains attributed to actual build51 debug source. The focused
replacement flow passes1/0 in19s with clean analysis. [Independent correction review](../../evidence/rc7-candidate/independent-build52-correction-review.json)
accepts the bounded fix; the replacement full hosted candidate now passes.
Parent exact actual-byte Android acceptance and retained actual hosted publication
gates now pass; all three public installer downloads are verified.

## Checklist controls follow-up — RC6 published

Preview [2026.10.2-rc.6](https://github.com/reddraggone9/tandemlog/releases/tag/v2026.10.2-rc.6)
build50 is published from `2aa46be9043251c8ed4e21b2ad00d41aa054dffc`.
Stable2026.10.1 remains Latest. The follow-up starts from RC5/build48 source
`bc1fc99db53ef0ff9b9ad281ddefed4ea3bf234b`. The household approved it on2026-10-09:
remove the child-handle long-hold tooltip, match parent/child reorder icons and
trailing columns, hide Add checklist whenever items exist (including incoming
changes while a menu is open), and use full content-width narrow rows/dividers.
The toolbar action directly collapses shown checklists if any is open, otherwise
expands them; its icon and accessible tooltip describe the next action. Disclosure
content aligns with the title column and its line gap, retaining separate48px
body/disclosure touch targets. Expansion remains a local cache preference.

The reviewed UI source is `c8596f22fd56ce0b73c74e1e5010337556b269e1`.
Six affected actual native Linux flows and23 focused
widget tests pass with clean analysis; source and final notes/media review are
accepted. The18.1-second pointer-visible demo covers held drag/Undo, menus,
direct display actions and narrow layout. [Candidate37887365667](https://github.com/reddraggone9/tandemlog/actions/runs/37887365667)
failed its full Linux native workflow with80 passing and6 failing flows; no signed
build49 APK was produced. Gesture setup aligned row controls beneath pinned
headings. A reviewed test-only correction centres those targets and retains all
workflow assertions, with an explicit hit-test guard. All six formerly failing
flows pass locally in2m48s with clean analysis. Replacement RC6 build50 keeps the
production UI unchanged. Exact replacement source is
`2aa46be9043251c8ed4e21b2ad00d41aa054dffc`; [candidate37889870105](https://github.com/reddraggone9/tandemlog/actions/runs/37889870105)
and pushCI37889858764 completed successfully, including all86 native Linux
flows and owner-signed Android production. [Replacement editorial review](../../evidence/rc6-editorial/editorial-review-build50.json)
accepts unchanged notes and source-attributed media through this exact range.
The signed Android archive is artifact11599236271, ZIP SHA256
`13e77d1f113532bb7e15f3241de3c40aa6838a3dcd7a0d3f7081ccc223989e23`.
Direct cloud candidate-archive download/materialization returned HTTP403. The
reviewed trusted publication job retained all actual archive digest, inventory,
Windows portable member, installed-desktop lifecycle and installer checksum gates
before creating the release; those gates passed. The parent/local worker supplied
[51-check signed Android acceptance](../../evidence/rc6-candidate/native-acceptance-attestation.json)
on the exact candidate APK, reusing unaffected RC5 coverage. The affected demo
includes a1.395-second stationary hold, drag and Undo. Fresh quota cleared the
publication threshold before dispatch.

[Promotion37896129554](https://github.com/reddraggone9/tandemlog/actions/runs/37896129554)
completed successfully, publishing the exact candidate bytes without rebuilding.
The release was published at2026-10-09T06:56:07Z. RC6 is a non-draft prerelease
with exactly three installers
and latest=false. All three public installers were downloaded anonymously and
hashed here; the actual APK also passed official signature/identity checks and
native payload/notices verification. Its SHA256 is
`4134fcc571d4f90c2d980b0f95d8087d586638c257216ae6ddad252f0448a30a`.
[Final receipts](../../evidence/rc6-candidate/README.md) bind these checks and the
independent acceptance of public bytes, exact tag/source, reviewed notes and three
immutable images. All18 prior releases remain unchanged and stable2026.10.1 is
still Latest. Device-runtime acceptance is attributed to the parent/local worker;
this cloud worker did not rerun it.
Broader local-storage consolidation stays queued for the next full release,
requiring inventory and migration review. See [ADR0011](../decisions/0011-one-level-checklists.md).


## Isolated checklist implementation checkpoint

The household approved starting checklist implementation on a separate worktree after the
shared-history redesign. `feature/one-level-checklists` starts from exact native
candidatec182385, leaving that candidate and the diagnostic performance branch
unchanged. Domain/additive persistence, native item text/receipts, observed-prefix
recurrence copies, scoped Undo protection, item editor UI and refreshed
unfinished-item completion warning are implemented. Exact checklist Windows/Android
artifacts and affected native acceptance remain pending; c182385 platform results
do not cover this new UI.
Independent storage/architecture/security/correctness findings were frozen before
their fixes; evidence and next gates are in [checklists](../../evidence/checklists/README.md).
Released scalar v3 fixtures, hashes/clocks/IDs, native vendor source and locks are
unchanged. No stable promotion or candidate publication was performed.

The shared-history prototype removes repeated inherited BLOB/packet arrays but
retains measured quadratic prefix CPU work. Its exact c182385 Windows/Android
acceptance remains incomplete; earlier hosted compile/tests are not complete
native acceptance. Previous text-integration checkpoints below are historical.

## Authorized text integration — isolated, unreleased

Second performance follow-up: a transaction-scoped actor index removes repeated
registry-table scans and duplicate inserts during edited-history reconstruction.
The same synthetic321-task/642-event cold rebuild improves from11.83s to7.77s;
views match the prior revision, canonical bytes are unchanged, and warm reopen
reads zero logs (4.64ms). A separate fresh320-occurrence sample confirms190.2ms
last completion (prior236.9ms),7.81s rebuild and4.48ms warm open. This remains a material open performance gate. The
profile separates native apply/restore (~2.07s) from repeated canonical decode
(~0.80s); recursive resolution and immutable proof/packet work still remain.
[Measured breakdown and method](../../evidence/production-text/recurring/README.md#transaction-scoped-actor-indexing-follow-up).
The pushed4027d13 full Linux/Windows/Android
[run37265261204](https://github.com/reddraggone9/tandemlog/actions/runs/37265261204)
passed. This follow-up has478 local app tests, clean analysis/format and a passing
bundled GTK recurring completion/edit/Save/Undo workflow; its hosted gates are
separate. No UI, canonical/cache schema, native payload, main adoption or
publication changed. Historical recompletion policy remains proposed.

Performance follow-up on the isolated branch: bounded immutable proof/record and
inspection reuse, verified SQLite ancestor checkpoints, atomic actor deltas and
shared transaction resolution reduce the original unchanged80 completion from
306.578ms to22.542ms and rebuild from3365.063ms to197.782ms. Edited80 gives60.469ms
last completion/932.279ms fresh-engine rebuild; edited320 gives236.885ms/11832.5ms.
All final workloads retain identical states/canonical bytes and zero-log warm
open (3.4–4.5ms). Long edited-history rebuild is still a material performance gate,
not satisfactory UI startup. [Raw method/size/memory evidence](../../evidence/production-text/recurring/README.md#bounded-performance-optimization)
separates these storage probes from the prior hosted release first-frame samples.
Final changed-source477 app tests and three affected bundled GTK flows pass.
Native1200×850 Dark screenshots were inspected; completion/child edit/Undo and
historical guard remain coherent. Full hosted gates for4027d13 passed; the newer follow-up gates are separate. No UI,
main/published release, signing or canonical/cache schema change is included.
The [historical mixed-lineage decision](historical-recurring-text-policy.md) remains
proposed; [Android QA instructions](android-text-preview-qa.md) identify the earlier
exact intermediate artifact and require final-package verification.


The household approved both completion-observed successor text union and the narrow Yrs
0.28.0 restoration patch on 2026-10-05. The branch now vendors the reviewed
67-file official crate with only the approved traversal change, integrity gates,
exact provenance and MIT notices. Repeated closed-editor Save/Undo no longer
blocks the tested path. No CRDT main adoption or release has occurred.

The actual adopted library passes 98 frozen native cases, four Rust cases,
36 tooling checks and four notice checks. The current hosted Windows suite passes
470 app cases with two platform skips, including the new real-store identity
contract and exact private-intent recovery regressions,
including closed-proof and three-writer delayed-head
regressions. Production-store tests cover offline parent completions,
child edits/private drafts before late arrivals, original actor ownership,
selective Undo, post-completion parent isolation, warm zero-log-read reopen and
exact cold-cache reconstruction. Bundled GTK completion → successor edit → Save
→ Undo passes; its native library hash matches the adopted build. Independent
review's pending/strict-command/closed-proof findings were fixed and regressed.
See [current evidence](../../evidence/production-text/recurring/README.md).

Independent native/store probes confirmed that a broader GTK whole-title
expectation was stale scalar LWW coverage: native `A → BC → DC → Undo = AD`
retains original character ownership and converges. The original real diagnostic
is retained; actual ownership and peer-append preservation replace that assertion,
with awkward whole-title Undo text documented. The corrected bundled GTK
aggregate passes all three flows; the final focused suite passes 35 cases after
affected-owner refresh optimization.
[Hosted rerun37257156550](https://github.com/reddraggone9/tandemlog/actions/runs/37257156550)
at `fd9f667` passes all targets:472 Linux app tests,470 Windows tests/two skips,
51 native GTK workflows, frozen native/Rust/tooling gates, three-ABI Android debug
packaging and installed Windows/Flatpak lifecycle checks.
The prior Linux50-pass/one-failure result was an obsolete pre-approval recurrence
guard, now replaced by a native passing historical mixed-lineage guard without
changing app logic. Exact signed Android installation and new behavior acceptance
remain required. Mixed historical scalar/new native
successor initialization stays an explicit compatibility limitation; no rebasing
or rewriting is attempted. Long-history affected-field replay/startup performance
and final native workflow coverage remain release gates. A bounded production
TaskStore/Dart AOT workload measures17.827ms first completion,316.287ms eightieth,
4.063ms warm open with zero log reads and3406.699ms full81-task cache rebuild.
States match and canonical bytes are unchanged; these are storage costs, not
user-perceived startup. This history scaling remains unresolved; see the linked
evidence and methodology. Hosted ten-task release process-to-loaded-frame samples
are642ms fresh SQLite and510ms warm, first frames330/264ms and zero warm canonical
reads. OS page caches are not flushed; these samples neither measure physical
presentation/first input nor resolve the recurring-lineage scaling problem.
Existing published
build45 remains parent/local-owned; its notes now retain one ordinary-width
comparison. The private checklist prototype stays paused.

Checklist clarification: an unpublished domain/storage prototype was implemented
on2026-10-04 and saved outside the repository at
`/workspace/toolchains/checklist-draft-20261004`. It has commands and tests, but no
current app integration, UI or release. It has not resumed under the household's new quota
and sequencing guard; the earlier model-draft reference must not be read as a
claim that no coding ever began.

## Prepared preview 2026.10.2-rc.3 build45 — narrower date/time layout

The corrected isolated branch reduces ordinary native Linux side-by-side limits
from 300 to 288px for single editing and 400 to 384px for bulk at 100% text.
At 130%, limits improve from 390 to 322px and 520 to 418px. This supersedes the
earlier enlarged-text-only proposal that raised ordinary limits. Values and ISO
hints remain readable; actual input proportions are 5:3 and targets are 48px.
No date-picker redesign, protocol/cache, dependency or signing change is included.

All 377 unit/widget tests pass; analysis and formatting are clean. Focused native
geometry and the production-app date/time workflow pass. Both themes/narrow and
enlarged-text evidence remain separate from Android acceptance. The final matched
images contain only centered Before/After labels; independent actual notes/media
review passes with verified immutable public image bytes. Historical direct-Time
media describes build43→44 and is excluded from the new build45 change narrative.
See the [reconciliation evidence](../../evidence/date-time-width-reconciliation/README.md).

Exact app source `5ac35da50acca69ab196a54312efc8ccef1452da` passes hosted
push CI37242660649 and signed candidate37243170201. Parent reports exact native
Android acceptance for APK SHA256
`625bee0e2fd1b51cd131f10004f696ebeff711e7b61fb0168851e2cda0d1e8aa`,
including actual Gboard editing. Rapid ADB replacement can move the focused field
out of view; physical-keyboard replacement remains unverified. Final immutable
Dark canvases/body/independent review are on main79a3201, with pixel-identical UI
crops and no binary rebuild. Publication is parent/local-owned and requires a
fresh quota check. No release was published by this production-text task.
Stable2026.10.1 is unchanged.

## Next preview2026.10.2-rc.2 build44 — editor refinement

Approved scope: always-visible blank Time inputs with the existing clear X,
and Tags/Assignee after scheduling in both editors. No domain, protocol3/cache13,
dependencies, signing/package or durable-data meaning changes. All376 app tests,
22 policy tests and analysis pass locally. The focused native precision/draft
flow passes across desktop/narrow/large-text geometry;16 native Linux screenshots
and a52.6-second demo were inspected. An older native helper was updated to
stable Time field keys; the original domain assertions pass in15s. Signed hosted candidate/all-platform
checks and exact affected Android acceptance are pending. Published43 and stable
2026.10.1 stay unchanged.

## Published preview 2026.10.2-rc.1 build43 — not Latest

Settings displays/copies only the running release name from the pinned Flutter
SDK's compiled `appBuildName`; no dependency or startup metadata query is added.
Start/Due date controls pair with compact optional-time controls, retaining the
separate editor keys/validation. All 374 app tests, 18 policy tests and analysis
pass locally. Two new production-app native Linux flows cover release-name
clipboard access and date/time precision, clearing, Cancel/Save, zone and draft
retention at 1200/390/320px and 100/200% text. A 16-shot actual native Linux pass
covers both themes, optional midnight and simulated keyboard geometry. The
final full native aggregate passes all 47 flows in 10m36s. Hosted candidate
[37208066354](https://github.com/reddraggone9/tandemlog/actions/runs/37208066354)
and push CI pass at exact app source `147a876d799e5832527177fa76c5fdf77c1827a6`:
374 Linux tests, 372 Windows tests/two platform skips, 18 policy tests, 47 native
Linux flows, and installed Windows/Flatpak lifecycle gates. The three downloaded
archives pass API hashes, CRC and internal checksums. The owner-signed APK is
nondebuggable, code43, with the retained package/certificate/three ABIs; exact
SHA256 `c4310d05da3d803782f94c0c99ca08b5e28d16af6a270fb103b70aa13996c14c`.
[Candidate receipt](../../evidence/2026.10.2-rc1-build43-candidate-verification.json).
Exact native Android affected-workflow acceptance passes. The exact accepted
artifacts are now published as [experimental2026.10.2-rc.1](https://github.com/reddraggone9/tandemlog/releases/tag/v2026.10.2-rc.1),
prerelease=true and not Latest. Public downloads, all three asset digests,
tag/source, owner APK signer/package/code43 verify; stable2026.10.1 remains Latest.
The reviewed 65-second desktop demo is delivered separately.

The proposed one-level checklist is not in this candidate. Its unpublished
model draft is preserved outside the repository while the household considers plain-text
collaborative merging for titles/notes, including Markdown source. This
investigation changes no protocol/history. Stable2026.10.1 remains Latest.

The bounded [test-first Yrs experiment](text-merge-prototype.md) remains isolated
from the app. Hardened native Linux/Windows each pass52 unique frozen/review-added
cases plus actual Dart FFI in37216546987. ARM64/x86_64 libraries cross-build;
the narrow plain-text admission issues reproduced earlier are fixed in the
adapter. Durable field routing, actors, legacy-writer admission and new-protocol
recovery remain proposals, not production behavior.

The separate synthetic [Flutter editor lab](../../experiments/yrs-spike/editor_lab/README.md)
passes ten local session/widget cases and one actual native Linux integration.
Composition is injected there; real Android OS-IME/runtime acceptance is pending.
The local debug APK packages both verified engine ABIs with a separate app
identity and no Tandemlog folder/storage access. Hosted lab37222225866 and full-app37222226067 pass all targets. The prior
strict-lock failure and corrected complete dependency graph are documented in
its results. Hosted read-only inspection37223995522 verifies the exact existing
APK hash, temporary debug signer, package/version and stripped native payloads.
[Android receipt](../../experiments/yrs-spike/evidence/editor-android-hosted-verification.json).
The exact lab artifact is handed off for real Android OS-IME/runtime tests;
these remain pending. Library large-package upload is blocked (HTTP401 before
transfer); the authorized GitHub artifact route is available. [Adoption options](text-merge-adoption-options.md)
separate the household's legacy-writer upgrade decision from engineering policies. No
production Rust bridge or protocol change is adopted.

Dependency PR automation/per-version review are implemented; no dependency
update is merged. Standing non-behavior stable approval retains every gate and
does not authorize stable publication of the changed date/version UI.

## Published stable 2026.10.1 build 42 — Latest

The household explicitly approved promoting the latest RC as stable. Build 42 changes only the display version/build metadata from accepted RC41; production code, dependencies, package/signing identity and frozen v3 histories remain unchanged. Stable notes list only the three user-facing improvements since 2026.10.0; expected interactions and QA assurances are omitted. Full candidate gates and bounded exact Android upgrade acceptance remain required before stable Latest promotion. No new features, live-data operations or future stable versions are authorized by this acceptance.

[Candidate 37202648731](https://github.com/reddraggone9/tandemlog/actions/runs/37202648731) and push CI 37202635308 pass all gates at exact source `da4859ea82f8b066ed701740c57cb9bcff1083ff`: 368 Linux tests, 366 Windows tests/2 skips, 18 policy tests, 45 native Linux flows and installed Windows/Flatpak lifecycle. All three downloaded archives pass API hashes/CRC/internal checksums. The owner-signed nondebuggable APK is stable 2026.10.1/code 42 with unchanged package/certificate/three ABIs; exact SHA256 `bd2f7097fde440f8b3850f75a1c99acdc734602ac9434e8f8b086d2d9823f908`. The source comparison confirms 165 tracked production/platform/tool/test files unchanged from RC41, including the frozen v3 fixtures. [Candidate receipt](../../evidence/stable-2026.10.1-build42-candidate-verification.json). The README is reviewed for current released workflows, with the household's concise sync explanation; future stable checklist reviews it for meaningful workflow changes. The coordinator reports exact native stable acceptance: in-place upgrade retains 52 synthetic tasks/logs/settings/writer/guards/SAF; edit/Undo/restart/integrity pass with only two expected receipts. Temporary services stop and the profile restores; live data is untouched. [Promotion37205170375](https://github.com/reddraggone9/tandemlog/actions/runs/37205170375) published [stable2026.10.1](https://github.com/reddraggone9/tandemlog/releases/tag/v2026.10.1), Latest/prerelease=false/draft=false, from those exact accepted artifacts without rebuilding. All three anonymous public downloads match candidate/GitHub hashes and sizes; downloaded APK signer/package/stable version/code42 and tag/compact approved notes verify. All12 previous releases remain unchanged. [Public receipt](../../evidence/stable-2026.10.1-build42-public-verification.json).

## Published experimental 2026.10.1-rc.1 build 41 — not Latest

Separate approved follow-up after stable publication: timed tasks precede date-only tasks within the same effective day, while scheduled override precedence/manual ties remain. Explicit midnight and date-only have separate reorder buckets. Title input grows from one visual line to two and normalizes new line breaks after composition; notes grow beyond three lines to a bounded scrolling area. Historical titles and canonical v3 data remain unchanged on unrelated edits. Intermediate build 40 passed all hosted gates but is held from publication because native visual review exposed a caret hidden after increasing text scale while editing long notes. The bounded correction preserves drafts, selection and IME composition; unrelated rebuilds preserve manual scrolling. Final build 41 local checks — 368 app tests, 18 policy tests, formatting/analysis and the native visual/caret rerun pass.

[Candidate 37179994243](https://github.com/reddraggone9/tandemlog/actions/runs/37179994243) and [push CI 37179970796](https://github.com/reddraggone9/tandemlog/actions/runs/37179970796) are green at exact source `eb17c6aa7f34bef7429f6d9fb0db25c652c5f3e9`: 368 Linux tests, 366 Windows tests/2 skips, 18 policy tests, 45 native Linux flows, installed Windows/Flatpak lifecycle and owner signing. All three downloaded artifacts pass API hashes, CRC and internal checksums. The APK is nondebuggable 2026.10.1-rc.1/code 41 with retained package/owner certificate/three ABIs; exact SHA256 `b7d35aec8641e77367629935d7d730b73574e54f384d9eef8bb96318c42ef658`. [Receipt](../../evidence/2026.10.1-rc1-build41-candidate-verification.json). The refreshed 33.6-second native Linux demo is delivered separately. The coordinator reports exact affected-scope API30/x86_64 acceptance: native clipboard normalization/caret, notes growth/internal scroll, 200% keyboard/action access, save/restart and no-write Cancel/Discard pass. Accepted unchanged upgrade/precision order/drag/Undo/historical-title flows complement this result; final integrity passes and temporary settings/services are restored. [Promotion 37185384722](https://github.com/reddraggone9/tandemlog/actions/runs/37185384722) published [experimental 2026.10.1-rc.1](https://github.com/reddraggone9/tandemlog/releases/tag/v2026.10.1-rc.1) from those accepted artifacts without rebuilding, at tag source `eb17c6aa7f34bef7429f6d9fb0db25c652c5f3e9`. All three anonymous public downloads match candidate hashes/GitHub digests/sizes; downloaded APK signer/package/version checks pass. Release is prerelease=true and not Latest. Stable 2026.10.0 remains Latest with its tag/metadata/assets unchanged, as do all prior previews. [Public receipt](../../evidence/2026.10.1-rc1-build41-public-verification.json). No stable 2026.10.1 is approved.

## Published first stable 2026.10.0 build39 — historical

The household approved first stable publication from accepted RC38 source `c3c1bd87`, with only necessary version/release changes. Build39 uses the stable embedded version and unchanged production code, protocol3/cache13/package/owner signer. [Candidate37174502075](https://github.com/reddraggone9/tandemlog/actions/runs/37174502075) and pushCI37174488229 are green at exact source `aacabf942122283731b5ea448a3800fe73ab63a2`. All358 Linux tests,356 Windows tests/2 skips,18 release tests,44 native Linux workflows and installed Windows/Flatpak lifecycle gates pass. All three downloaded archives/digests/CRC/internal checksums verify; official APK verification matches owner signer, package, stable version2026.10.0/code39/nondebuggable/three ABIs. Exact native Android acceptance passes: in-place RC upgrade retains SAF access/settings/writer/guards and the synthetic baseline; native append/completion Undo/integrity/restart pass. [Stable2026.10.0](https://github.com/reddraggone9/tandemlog/releases/tag/v2026.10.0) is now Latest, prerelease=false/draft=false. Promotion37176968099 reused accepted artifacts without rebuilding. All three anonymous downloads match candidate hashes/GitHub digests/sizes; public APK signer/version/package checks pass. Every prior RC release remains unchanged. [Public receipt](../../evidence/stable-2026.10.0-public-verification.json). [Receipt](../../evidence/stable-2026.10.0-candidate-verification.json). Frozen synthetic histories guard backward readability, hash bytes and task/Undo/order semantics from this release onward. The initial Windows gate correctly rejected Git-converted CRLF fixture bytes; byte-preserving attributes fix checkout, with production code and the frozen hashes unchanged. Tandemlog is now authoritative according to the household; no live data reset, deletion, repair or import is authorized by this release.


## Published 2026.10.0-rc.1 build38 — canonical v3 preview

[Experimental 2026.10.0-rc.1](https://github.com/reddraggone9/tandemlog/releases/tag/v2026.10.0-rc.1) is published, prerelease=true and not Latest. [Promotion37163085342](https://github.com/reddraggone9/tandemlog/actions/runs/37163085342) reused exact accepted [candidate37151096841](https://github.com/reddraggone9/tandemlog/actions/runs/37151096841) without rebuilding. Tag source is `c3c1bd87dc3495de6158e1913e1f3e1f8bdb6f2e`; Android code38 retains the owner certificate. All three anonymous public APK/EXE/Flatpak downloads match candidate hashes, GitHub digests and sizes. The downloaded APK passes official signer/package/version/nondebuggable/ABI checks. Approved compact notes match exactly, and RC9 metadata, notes, tag and assets remain unchanged. [Public receipt](../../evidence/calver-build38-public-verification.json).

Canonical v3 adds predecessor/self-hashes and Settings **Check data integrity**; installation-level writer checkpoints, Linux file/directory durability barriers and Android duplicate-name refusal tighten admission. Natural title/metadata wrapping and the compact Filter/account interface are retained. Cache13 is rebuildable. Existing v1/v2 canonical data is preserved but explicitly rejected; there is no automatic conversion, reset or deletion. The release notes disclose this test-data break. [Protocol](../storage-and-sync.md), [recovery limits](../recovery.md), [candidate receipt](../../evidence/calver-build38-candidate-verification.json).

All hosted targets pass:354 Linux app tests,352 Windows tests with2 platform skips,18 release-policy tests,44 native Linux flows and installed Windows/Flatpak lifecycle gates. Exact API30 acceptance covers v3 SAF arrival/growth/atomic replacement with draft preservation and one subsequent contiguous own append, restart, integrity refusal/recovery, wrapping, time/DST, recurring Undo, upcoming and filtered relative order. A separate production-store harness verifies older owned-writer backup refusal at a new path without changing either history/checkpoint, then writing after exact restoration. The private one-off contract independently verifies task/linked-note retention and restoration; generic export still refuses nonempty notes and is not a released feature.

Native Linux process-to-loaded-frame samples are675/580ms for10 tasks and1069/606ms for2000 tasks with fresh/warm caches; final hosted10-task samples are867/447ms. Warm processes read zero canonical logs. OS page caches remain warm; these are not phone/device cold-start or first-input measurements. [Methodology and raw phases](runtime-qa-history.md#calver-build38v3-final-local-validation--2026-10-03).

Wider physical-phone/API36/provider coverage and power-loss testing remain follow-ups. Markdown stays authoritative; stable publication and live cutover require separate acceptance and a new coordinated source freeze/window. Cloud work has not changed real source or live shared data.

## RC10 build37 in validation — not released

Desktop explicit Start selects `shared-data/` for new setup; saved selections stay exact and a populated legacy `data/` is recovered after settings reset. Search/Add refinements preserve drafts and Undo geometry. All assignee/status/upcoming/tag filters remain in one compact Filter dialog with active indicator/reset; active identity and Settings use the top-bar account menu. Raw captures now group in Inbox until a first saved edit/tag change; cancel, move and completion do not count as editing. Populated creations and recurrence successors start outside Inbox. Undo restores classification; drag cannot cross Inbox/date/time buckets. Tag-layout alternatives are comparison-only pending the household's choice.

Approved storage changes are integrated: one settings-root lease precedes preferences access, one settings-owned installation writer preserves the selected legacy UUID, Android directory notifications complement foreground polling, and cache 11 stores admitted-range hashes. Ordinary launch/resume/commands retain checkpoints and avoid historical reads for size/seek-capable folders. Unknown-size/nonseekable providers full-read. Same-length old-prefix rewrites can remain unseen until explicit full verification; the [accepted policy](android-reconciliation-review.md) states this tradeoff. Protocol v2 and canonical history remain unchanged.

All 284 app tests, 13 release-tool tests, formatting and static analysis pass. The focused storage suite passes 167 tests; native Inbox/profile flows pass three cases and the corrected compact Filter regression passes. The initial 42-flow aggregate passed 38; three older fixtures needed to identify organized tasks explicitly after Inbox became functional, and a fourth assertion needed the updated group/date/time message. All four corrected native regressions pass in47 seconds, retaining the original sticky-heading/drag/dirty-pane assertions. Native comparison screenshots and the reviewed Linux preview are delivered separately. The prior push `fdf4834` passed Windows/Android builds but failed one Linux test that wrongly required an IME composition session to survive menu focus; text/selection remain required and that affected native regression now passes. The first RC10 hosted run at `b091af5` then exposed a Windows-only selected-writer migration bug: native backslash directory listings did not match a constructed slash path. Lookup now uses the cache directory name; the existing Windows regression will gate the corrected source. All 15 focused identity/lock tests and analysis pass locally. The next Windows installer gate passed app tests/build but rejected the expected UUID addition to an obsolete preferences fixture. Installer QA now seeds current preferences and keeps strict unchanged-settings/canonical checks; all four native Linux lifecycle-checker phases and 13 release-tool tests pass. Fresh installed platform gates and exact signed Android provider/lifecycle acceptance remain pending. Published RC9 stays unchanged; no stable release or real-data cutover.

## Published RC9 build36 — combined header and stationary selection

The household approved one compact everyday header and replacing task entry with compact selection actions, rather than inserting another row. Wide layouts combine icon/title/count and Undo/Search/Filter/identity. Narrow layouts use icon Filter and an account avatar; omit counts that cannot fit, with enlarged/search layouts allowed a second row. Both status counts are measured so Open/Completed does not move controls. Task entry remains mounted above the scroll viewport, preserving a multiline draft; selection swaps into its same area. Narrow two-to-one selection remains selected until Edit or clear. The wide side editor remains available. Keyboard navigation now respects pinned headings, and the assignee field bounds long names. No domain, storage, clock, Undo, cache/protocol or signing change. [Rationale](../decisions/0005-session-undo-and-toolbar.md#combined-header-and-stationary-compact-selection--rc9).

227 application tests, 13 Python gates, analysis and formatting pass. Two new actual Linux workflows pass in 30 seconds excluding build at 390px/100% and 320px/200%, proving exact pressed-row/header/viewport/entry geometry, four-line draft/cursor preservation, keyboard metrics, range/last selection, Filter/Search/Settings, sticky headings/resize and unchanged canonical files. The first34-case aggregate exposed two tight-height defects in an intermediate enlarged header; both corrected error/editor cases subsequently pass. The final hosted aggregate now passes all 34 flows in527 seconds including build/launch; the intermediate failures remain recorded separately. Four native GTK visual flows pass with Light/Dark, 1200/390px and200% text; actual pixels and stationary selected rows were inspected. [Local receipt](../../evidence/rc9-header-local-verification.json). [Candidate37087766510](https://github.com/reddraggone9/tandemlog/actions/runs/37087766510) and [push CI37087750325](https://github.com/reddraggone9/tandemlog/actions/runs/37087750325) run at exact app source `cf44c463ab632b6594f8114bdc0caee81feb2db2`. The reviewed 49.15-second native Linux demo is delivered in Library `libfile_ed918c8cdf5c81918f597466be0e92ab` version26, with visible pointer and explicit platform/synthetic/clock/text-scale captions. All candidate/push gates pass, including installed Linux/Windows lifecycle checks. The exact owner-signed APK passes official signer/package/version/nondebuggable/ABI checks and is delivered in Library `libfile_4f031fe77e0c8191ae04e39f3fb6f2dc` version4; SHA256 `b83c744c252ca98485d3eded2d5503bfc4d7a9ec075e297772ee3cb3b84038f2`. [Candidate receipt](../../evidence/rc9-build36-candidate-verification.json). Exact build36 Android11/API30 acceptance passes 11 geometry cases in both themes at 100/200% text and 6 header interactions: scrolled sticky rows remain stationary through selection/clear, final deselection restores multiline draft/caret, Search/Filter/identity access works and no canonical events are written. Canonical files, writer and preferences are unchanged; temporary processes stop with no OOM. The50-second touches-visible Android demo is in Library `libfile_1d48f49b84bc8191af829bb6b69e552f` version0. [Experimental RC9](https://github.com/reddraggone9/tandemlog/releases/tag/v0.1.0-rc.9) is published from the exact accepted candidate without rebuilding; [promotion 37091940925](https://github.com/reddraggone9/tandemlog/actions/runs/37091940925) succeeds. Three public installer downloads, tag/source, exact notes, Android signer/version and prerelease/not-Latest behavior verify. RC8 metadata/notes/assets remain unchanged. [Public receipt](../../evidence/rc9-public-verification.json). Domain/storage/application clocks/schema/lock/signing pin are byte-identical to RC8; protocol 2/cache 9 remain. No stable publication or real-data cutover.

## Published RC8 build35 — conditional Undo and native checkbox focus

Exact build34 Android core acceptance passed, but the final release gate found a settled keyboard defect on ordinary tasks in Global Search: Space completes/reopens the still-visible task while focus leaves its checkbox. The Linux native regression confirms that the checkbox node survives regrouping; temporarily disabling its callback during a pending command releases primary focus. Build35 keeps the native control focusable and uses the existing synchronous busy guard to reject overlapping commands. It adds no focus restoration timer, row-key rewrite or storage change.

All 225 app tests, 13 Python gates, formatting, analysis and workflow lint pass. Three new actual Linux workflows pass in 20 seconds excluding build: regular tasks on Light wide/Dark narrow and a repeating task at 200% text. They cover both status directions in Search, remote date regrouping, exactly one completion from two overlapping callbacks, deliberate Tab staying elsewhere, and normal focus release when a task leaves the Open view. A 42-second separate native visual run captures 15 focus states; ordinary and repeating native focus halos were inspected. These cases join the full hosted suite, now 32 flows. [Focus receipt](../../evidence/rc8-build35-focus-verification.json). [Candidate 37041309886](https://github.com/reddraggone9/tandemlog/actions/runs/37041309886) and [push CI 37041218115](https://github.com/reddraggone9/tandemlog/actions/runs/37041218115) passed at source `7027851cc66b8681eb1c66f251f84f0bc740cbeb`, including all 32 native flows in 506 seconds with build/launch and installed desktop lifecycle gates. The 18.65-second pointer-visible native keyboard demo is delivered to Library `libfile_ed918c8cdf5c81918f597466be0e92ab` version25. Exact signed APK SHA256 `47d748968401533371219a0b0fa5dfb964c87a584296ed2f720497ad55de7f15` verifies and is delivered in Library `libfile_4f031fe77e0c8191ae04e39f3fb6f2dc` version3; [candidate receipt](../../evidence/rc8-build35-candidate-verification.json). Exact API30 Android recheck passed regular/recurring focus, rapid Space guard, deliberate Tab, both Undo behaviors and removed-row fallback. All 226 synthetic rows and writer settings were restored unchanged; emulator/ADB stopped, no OOM. [Experimental RC8](https://github.com/reddraggone9/tandemlog/releases/tag/v0.1.0-rc.8) is published from that exact candidate without rebuilding. [Promotion 37047766068](https://github.com/reddraggone9/tandemlog/actions/runs/37047766068) passed; tag/source, all three public installer bytes, owner-signed Android APK and approved notes independently verify. Prerelease=true, latest=false; no stable/latest release exists. RC7 assets/notes remain unchanged. **Upgrade every folder-sharing peer before using the new recurring-completion Undo.** [Public receipt](../../evidence/rc8-public-verification.json).

Domain, storage, clock, Undo and dependency lock bytes match reviewed pin `0547f4c`. The parent's private build34 refresh passed 47 Dart tests, 15 link checks, 285 recurrence comparisons, 12 restore checks and the copied 217-task rehearsal/projection. That runtime evidence remains applicable to build35's unchanged core; keep its precise pin rather than implying a new audit ran. No source/live data or stable cutover changes.

## Superseded RC8 build34 — conditional completion Undo and completed controls

The household clarified the intended distinction: checkbox Reopen retains a recurring successor, while true Undo of accidental completion retracts an untouched next-occurrence proposal. Independent successor history, supporting completion seeds and order dependencies conservatively preserve or restore it, including late arrival. New closed-schema `task.recurringCompletionUndone` records explicit intent; legacy Undo records retain their meaning. Protocol 2 remains, but every peer must update before using this new type. Cache 9 rebuilds supported older local projections without rewriting canonical bytes or replacing writer identity. [Schema](../schema.md#rc8-conditional-recurring-completion-undo).

Completed tasks now share the native ordinary checked checkbox; v6 arrows remain for open repeating tasks. Reopen no longer claims success after a failed command, and a surviving concurrent completion is explained. True Undo reports whether the next occurrence was retracted or protected. The independent broad Undo review found no other concrete persistence defect; capture Undo remains intentionally excluded.

All 225 application tests and 13 release-tool tests pass. The 21 new recurring-Undo tests cover cleanup, independent work/dependencies, late arrival/convergence, recompletion dates/position, exact partial receipts, cache 8→9 and historical fixtures. The exact RC7 decoder accepts the historical fixture and explicitly rejects the new event. All 29 native Linux workflows passed at build33 in 7m 46s, including failed-Reopen/retry, both Undo outcomes, completed checkbox appearance and preserved drafts.

A strengthened focus test then exposed that changing the completed control's wrapper disposed the native checkbox focus node. Build34 keeps that checkbox mounted and changes only its repeat overlay. The test passes with the same focused node and semantics; all 225 app tests, analysis/format and release-tool checks pass again, and the affected native Linux workflow passes in 12 seconds excluding build. Build33's hosted candidate/CI passed, but that intermediate build is superseded and will not publish.

Corrected source `0547f4cf3182fb0381c9b31425b205dee320250f` is pushed to main. [Signed candidate 37027539131](https://github.com/reddraggone9/tandemlog/actions/runs/37027539131) and [push CI 37027506551](https://github.com/reddraggone9/tandemlog/actions/runs/37027506551) passed from that exact source. The build34 hosted aggregate passes all 29 native Linux flows in 535 seconds including build/launch, and installed desktop lifecycle gates pass. The refreshed 32.05-second native Linux build34 demo is reviewed and delivered in Library `libfile_ed918c8cdf5c81918f597466be0e92ab` version24; the intermediate clip remains in version history. [Local evidence](../../evidence/rc8-local-verification.json). Exact owner-signed APK SHA256 `e2e26cb33c1ac6a2597057a3c024db7a25b493e16718ac2097bd81ed476b806b` is verified and delivered in Library `libfile_4f031fe77e0c8191ae04e39f3fb6f2dc` version2; [candidate receipt](../../evidence/rc8-build34-candidate-verification.json). Native Android core checks passed, but the settled Search keyboard-focus gate failed; build34 is superseded by build35. No RC8 publication, stable release or real-data cutover has occurred.

## Published RC7 — sticky headings, future-start cues and confirmed saves, build32

Approved UI scope: sticky date/Someday headings, clearer v6 repeat-checkbox geometry and future-only start hints. Stored task data, protocol2/cache8 and visibility rules remain unchanged. Intermediate build31 at `6d9726b6a68fd8e91a639216ac33d923ad619273` passed full hosted27-flow/platform gates; it is superseded because an independent review confirmed a false-save acknowledgment race.

Final build32 verifies exact event receipts after reconciliation. All13 new regressions failed before the fix and pass afterward, covering single edits, same-ID/different bytes, partial create/edit/delete/reopen/Undo and retries. All203 app tests,13 Python gates, analysis/format and workflow lint pass. A3-second actual native Linux production-editor/store regression retains title/notes after replacement and confirms exactly one edit on retry; a separate9-second Light wide100%/Dark narrow200% visual pass is readable and preserves the draft. Final [candidate37009157582](https://github.com/reddraggone9/tandemlog/actions/runs/37009157582) and [push CI37009157078](https://github.com/reddraggone9/tandemlog/actions/runs/37009157078) pass at app source `5d62b93f8154d71b9998683d9053e104dce16ae7`, including the configured28-flow native suite and installed desktop lifecycle. Exact native Android11/API30 acceptance passed in both themes100/200%;194 retained rows unchanged, touches verified in121.3-second demo Library `libfile_9af720403ba88191af387bb607bf2010`.

The33.35-second reviewed Linux sticky/v6/start-hints demo is in Library `libfile_ed918c8cdf5c81918f597466be0e92ab` version22. [UI evidence](../../evidence/rc7-native-ui-verification.json). Publication will expose only three versioned installers while retaining all internal checksum/signature/lifecycle gates; prior release assets remain untouched. Exact APK SHA256 `1a7ad7cb8fd8cd39a0af8b8d98aab5b4493176061aa4ad850313c3e4e4abaf80`; Library `libfile_4f031fe77e0c8191ae04e39f3fb6f2dc` version1. [Candidate receipt](../../evidence/rc7-build32-candidate-verification.json). Independent12-check synthetic restore/Undo/order rehearsal passes and has a relocated native bundle; exact private-package refresh remains blocked by supported Library transfer failures. [RC7](https://github.com/reddraggone9/tandemlog/releases/tag/v0.1.0-rc.7) is now published from the exact accepted candidate without rebuild; promotion37018242305 succeeded. All three versioned public installer downloads match candidate bytes; official downloaded-APK signer/version verification passes. Tag points to `5d62b93`, prerelease=true/latest=false, compact notes match dispatch8992b9c, and RC6 assets/notes remain unchanged. [Public verification](../../evidence/rc7-public-verification.json). [Independent readiness findings and conditional stable path](stable-readiness-review-2026-10-02.md) remain separate from RC7 and app-authoritative cutover approval. No real source/data changes.

## Published RC6 — approved repeat-checkbox v4, build30

The household approved shipping the v4 shape. The exact vector is centered over the native padded completion checkbox for repeating tasks in open, checked and unavailable states; separate repeat metadata is removed. This is a presentation-only change with the same protocol2/cache8/package and owner signer. [RC6](https://github.com/reddraggone9/tandemlog/releases/tag/v0.1.0-rc.6) is the published experimental preview, not Latest; RC5 remains intact. Local184 app tests,12 Python gates and analysis pass; all25 native Linux flows pass in7m01s. A separate83-second actual native visual pass captured26 Light/Dark screenshots at1200/390px and100/200% text, including hovered/focused, open/checked/unavailable and reopened controls. Inspected representative pixels show matched18px squares and unclipped tips; completion preserves selection, the guard writes no event, and history reopening retains the successor. [Candidate36966612040](https://github.com/reddraggone9/tandemlog/actions/runs/36966612040) and [push CI36966616831](https://github.com/reddraggone9/tandemlog/actions/runs/36966616831) both pass at source `5f615f536ad89eef835c828b77cdd200c08d4541`. All desktop/APK archives pass CRC/digest/checksum checks; installed desktop lifecycle reports pass. Official local apksigner/aapt revalidate owner pin, code30/nondebuggable/package/three ABIs. Exact APK SHA256 `1cb506157aaf295edc5a60b4e291dee39111b446f282d1a8d52617215bc383b5`; Library `libfile_4f031fe77e0c8191ae04e39f3fb6f2dc` version0. [Evidence](../../evidence/rc6-build30-candidate-verification.json). Reviewed32.25-second desktop demo: Library `libfile_ed918c8cdf5c81918f597466be0e92ab` version21. Exact signed build30 affected Android acceptance passed on native Android11/API30: both themes at100/200%,48dp target, guard explanation with zero writes, completion/reopen/Undo, selection/drag independence and restart. The193 test-fixture baseline entities remained identical, with one documented successor. [Promotion36972030651](https://github.com/reddraggone9/tandemlog/actions/runs/36972030651) published those exact accepted artifacts without rebuilding. All11 public downloads match candidate bytes/hash/size and owner certificate/code30; tag source is `5f615f536ad89eef835c828b77cdd200c08d4541`. [Public verification](../../evidence/rc6-public-verification.json). Native Android66.7-second touches-visible demo: Library `libfile_7b44e8dfa588819199a6228c4af94f7b`. No real source/data or stable cutover changes.


Historical RC5 preview: [v0.1.0-rc.5](https://github.com/reddraggone9/tandemlog/releases/tag/v0.1.0-rc.5), Android build29, source `b6bc029c4d5e30ccb791f0502173b16810811d68`. Public experimental prerelease, not Latest; stable0.1.0 and production cutover remain deferred. [Promotion36963075812](https://github.com/reddraggone9/tandemlog/actions/runs/36963075812) reused the exact native-accepted candidate36958983160 artifacts without rebuilding. Public tag and all11 uploaded downloads/checksums/signing identity verify; RC4 remains unchanged. [Public evidence](../../evidence/rc5-public-verification.json). **Upgrade every device sharing a folder before using Undo**: older readers reject `task.operationUndone`; preserve canonical history rather than deleting it.

## Published RC5 build29 — focused UX regressions

Build28 passed exact native Android core acceptance but remains unpublished while two observed UX defects are corrected. Build29 keeps the focused tag query visible through keyboard arrival and the dialog's later viewport shrink; deliberate scrolling away still dismisses suggestions. Android folder errors distinguish a missing canonical file, denied access and generic I/O, preserving partial progress, drafts and integrity checks. Protocol 2/cache 8/application ID/signing identity are unchanged.

All 182 app tests, 12 Python gates and clean analysis pass. The complete 25-flow native Linux suite passes in 7m02s; the strengthened popup flow covers initial empty-query opening, staged IME geometry, full later-tag selection, Done/reopening and unchanged canonical files at 100/200% text. The separate 70-second visual pass captures 22 Light/Dark screenshots at actual 1200/390px windows; inspected later-tag rows and error/draft states are readable at 200%. Keyboard and Android folder-adapter behavior are simulated on Linux; real Gboard/provider regression on the exact new signed APK remains required. The first hosted push/candidate failed a post-Done test assertion, so signing was skipped. The test left simulated IME metrics active after disposing the query and leaked them after failure. The focused no-window-manager Xvfb flow passes unchanged locally, then passes in20 seconds after adding bounded route/list readiness, explicit simulated-keyboard dismissal and unconditional cleanup. Production UI/transport code is unchanged; replacement hosted gates pass as recorded below. Reviewed 26.45-second demo: Library `libfile_ed918c8cdf5c81918f597466be0e92ab` version20.

Exact source `b6bc029c4d5e30ccb791f0502173b16810811d68`: [candidate36958983160](https://github.com/reddraggone9/tandemlog/actions/runs/36958983160) and [push CI36958982363](https://github.com/reddraggone9/tandemlog/actions/runs/36958982363) both pass. All182 app tests and25 native Linux flows pass on the hosted candidate; installed Windows/Linux lifecycle and release startup gates pass. Downloaded archive/CRC/member/asset checksums verify. Official apksigner/aapt confirm retained owner certificate, code29/nondebuggable/package/three ABIs/source. APK SHA256 `16e8bd00d916054eca3afac02779fbfb16206b0dc004504771535d7dabf1414b`, Android artifact11207378670, Library `libfile_60352131ee848191b695a64af079ccda` version0. [Evidence](../../evidence/rc5-build29-candidate-verification.json). Exact native Android affected regression passed: initial dropdown100/200%, readable errors/retry, Gboard capture, Undo189 entities and SAF restart; unchanged build28 core coverage applies. RC5 is published without rebuild; custom icon remains unapproved/unadopted. The saved CLI credentials recovered on the next turn without changes; normal dispatch and push worked after the earlier HTTP401.

## Superseded unpublished RC5 build28

Build 27 remains unpublished: exact native Android Gboard QA found deliberate Add silently blocked while composition was active, and visible tag results absent from the accessibility hierarchy. Build 28 finalizes explicit Add through the standard editor path while retaining Enter candidate safety; tag suggestions use an owned overlay entry outside the clipped query semantics viewport. Protocol 2/cache 8/signing identity remain unchanged. The new 10-second native Linux capture regression passes simulated composing ASCII/Unicode, candidate Enter, double callbacks, multiline/mobile action, empty/invalid drafts and failure/retry. This is not real Gboard acceptance. All 171 app tests, 12 Python checks, clean analysis/formatting and 25 native Linux flows (6m34s) pass. The 52-second visual run captured 16 both-theme screenshots at actual 1200/390px windows and 100/200% text; representative changed-flow pixels were inspected. Delta demo: Library `libfile_ed918c8cdf5c81918f597466be0e92ab` version19, 25.10 seconds. All hosted [candidate 36949182910](https://github.com/reddraggone9/tandemlog/actions/runs/36949182910) and push CI36949158719 gates pass at exact source `b501dc64766be078d327ae778c09952995acd84e`. Downloaded desktop/APK archives, install lifecycle reports, code28/nondebuggable/three ABIs/source and pinned owner certificate verify. APK SHA256 `551e60c00811a6668c28f73ce2ffc59d37b980540b0022441c1274354f08112c`, artifact11204325644, Library `libfile_d79725baf6808191866011380e33d70d` version0. [Evidence](../../evidence/rc5-build28-candidate-verification.json). Exact native Android core acceptance passed; the two remaining UX follow-ups are covered by the replacement build29 section above. No RC5 publication.

## Superseded unpublished RC5 build 27

Exact source `d7dd98124f2bab09b05c39ca7df4c8506fa37f08` passed [candidate 36942561444](https://github.com/reddraggone9/tandemlog/actions/runs/36942561444) and [push CI 36942516952](https://github.com/reddraggone9/tandemlog/actions/runs/36942516952), including native Linux workflows and installed Linux/Windows lifecycle gates. Downloaded Android/desktop archives pass independent digest/CRC/checksum checks; APK code 27/package/nondebuggable/ABIs and pinned owner certificate verify. APK SHA256 `f7dd093e894d064c1d524c2abe5d99c7b218a216ffcad55c397f7f3e829174a6`; Android artifact 11201391795. [Verification evidence](../../evidence/rc5-build27-candidate-verification.json). Exact native Android acceptance found the composition/accessibility blockers described above; no RC5 publication. The parent delivered the separate icon mockup through its supported route; the icon remains unapproved and unadopted.

Builds 25 and 26 remain superseded/unpublished following user feedback. Build 26 candidate 36940241522 at 0470077a5e4c5887f3667077b880657147b9b068 was deliberately canceled before signing/publication to include the fixed selection strip. The replacement keeps selection count/Clear Selection/Edit reachable above the scrolling task viewport wherever the side pane is unavailable, including narrow desktop. It adds below-first tag suggestions, guarded identical-date recurring completion, continuous single/bulk editing through drag, identity-stable Shift anchors and shared bulk persistence batching. No actor fields, history rewrite, canonical protocol or cache projection change. Exact new signed Android acceptance is required; build-25 evidence does not cover these changes.

All 171 app tests, 12 Python gates and analysis/formatting pass locally. The new 32-second narrow-layout selection/resize and 69-second expanded notice regressions pass. The complete 24-flow native suite passes in 6m57s. Twenty-two both-theme desktop/actual-narrow screenshots from the 49-second selection and 33-second delta visual runs were captured and representative pixels inspected. The 42.15-second pointer-visible demo is Library `libfile_ed918c8cdf5c81918f597466be0e92ab` version 18. Compact recurrence markers replace full list wording; the custom checkbox remains a separate unapproved proposal, with Library mockup upload blocked. Domain/storage/reference/fault, visual methodology and limitations are recorded in [runtime QA](../runtime-qa.md). [AOT batch measurements](../../evidence/rc5-batch-performance.json) show one append/cache commit per successful batch; native/frame/provider timing remains a separate measurement. Hosted candidate gates pass; exact native Android acceptance remains pending. Latest published RC4 and all real source/canonical folders remain untouched.

## Superseded unpublished RC5 build 25 — session Undo and toolbar

The household approved persistent top-bar Undo, bounded repeated session recovery, quiet editing/reorder, shared completion/deletion notices and fit-based full-name/avatar identity. The header-only change `4c8a013a24701a17c066dbcd4a315ab718dd7f85` passed hosted CI [36928124738](https://github.com/reddraggone9/tandemlog/actions/runs/36928124738). The broader candidate is build 25, not published. [Decision 0005](../decisions/0005-session-undo-and-toolbar.md) records named-operation conflict semantics and cache 8 compatibility. Actor attribution remains unimplemented; [stable readiness](stable-readiness.md) requires its deliberate review before 0.1.0.

All 153 local app tests, analysis, formatting and 12 Python gates passed during implementation. Independent persistence review found one failed-receipt ID-reuse bug, fixed by `(ID, raw)` pending deduplication and covered by exact-byte production-store/history regressions. Its nine targeted tests and 24 shuffled event-arrival checks pass. The new actual native Linux Undo workflow passed in 54 seconds: repeated toolbar/Ctrl+Z, text-focus task-history isolation, actual snackbar expiry, dirty-editor Cancel/Discard, deletion, newer remote writes and restart clearing. The final 105-second native visual run passed Light/Dark at 1200px/390px and 100/200% text; 15 synthetic screenshots were captured and representative desktop/narrow/draft/notice states inspected. The 37.55-second pointer-visible Library demo is `libfile_ed918c8cdf5c81918f597466be0e92ab` version16. Exact signed Android acceptance remains pending. All candidate platform/native Linux/installed desktop gates and owner signing passed. Candidate source `134c8b9e8006abaa07e596f4e91d32b0f2b8edd6`, run [36932940961](https://github.com/reddraggone9/tandemlog/actions/runs/36932940961); the subsequent docs/release-copy change does not rebuild or replace its artifacts. APK SHA256 `4e45cd58a3a6ea11bc3a3c65abd4d4431590d8f15dd41ae07a88747060c27334` independently matches package/code25/nondebuggable/ABIs/pinned owner certificate. Exact ZIP Library `libfile_a3e9d6f36928819184fcb519247882b3`; [download verification](../../evidence/rc5-build25-candidate-verification.json). [Workflow/docs CI 36933481048](https://github.com/reddraggone9/tandemlog/actions/runs/36933481048) passed all targets at `e53dd41042cf131988fef95660a0ec9488000eab`. The earlier push CI was superseded/cancelled by normal concurrency; candidate checks completed independently. No public RC5 release yet. Published RC4 and all user sources/canonical data remain untouched.

## Published RC4 build 24 — exact acceptance and downloads verified

Exact signed build 23 passed native Android tag-picker keyboard/results checks, selection transitions, draft guards, bulk tags, explicit mixed due clearing and unchanged discard hashes. It failed the phone editor gate: at API 30, 540×960 pixels/density 240, opening the keyboard left only the heading/footer and no usable form fields in both editors. Build 23 must not publish. The new actual-app native Linux regression reproduced an 8-logical-pixel form viewport with the matching dimensions/insets. The embedded editor now avoids subtracting the IME twice after Scaffold resize; title and form share a bounded scroll area. Caret/focus-only controller notifications also no longer mark untouched mixed fields for clearing. No canonical format/cache change. The new regression passes in 39 seconds through 100/130/200% single/bulk focus and repeated IME cycles with unchanged canonical bytes. The both-theme visual run passes in 96 seconds; 24 synthetic screenshots were inspected. All 142 generic app tests, 12 Python gates, formatting and analysis pass. [Full CI 36906794308](https://github.com/reddraggone9/tandemlog/actions/runs/36906794308) and [signed candidate 36906871648](https://github.com/reddraggone9/tandemlog/actions/runs/36906871648) passed all targets and installed desktop lifecycle gates at exact source `ded2eebc10eb1670658995cbc0c06b4676a5c583`. Downloaded APK/desktop archives passed independent CRC/digest/checksum/signing/package/version checks. Exact owner-signed APK SHA256 `eaf16ed555acc6bef637542133d907a7ee349434657cf6c7f64a7e5cdff57bda`, code 24, passed native Android API30 phone acceptance through 200% text. [Publication 36915456832](https://github.com/reddraggone9/tandemlog/actions/runs/36915456832) reused those exact artifacts; [public-download evidence](../../evidence/rc4-public-release-verification.json). [Verification evidence](../../evidence/rc4-build24-candidate-verification.json). No production changes follow that candidate.

## Superseded RC4 build 23 — Android editor gate failed

Exact build-22 native Android acceptance failed: at 540×960/density 240 with the keyboard open, the tag result could not be reached. The inspected native screenshot shows the query and keyboard but no visible result. A new native Linux regression at 360×640 logical pixels/1.5 density exposed a focus/toggle race: picker controls were outside the query field's tap region, so a control tap could unfocus/dismiss the dropdown before its own toggle. Controls now share the text-field region; collapse retains typing focus without reopening, and outside/Tab dismissal remains explicit. The previously failing regression passes, requiring tappable results, retained typing focus, nonzero bounded popup height and stable dialog rectangles for all/one/zero matches with the keyboard inset. All 141 app tests, 12 Python gates and analysis/formatting pass; three affected native workflows pass in 60 seconds. Ten Light/Dark native Linux screenshots and the refreshed 11.5-second pointer-visible regression clip were inspected, with simulated IME insets explicitly separate from Android evidence. Build 22 must not publish.

Exact build-23 source `b9e445da917e58fef18f4e8fe45607eda4eab090`: [full CI 36897514952](https://github.com/reddraggone9/tandemlog/actions/runs/36897514952) and [signed candidate 36897516356](https://github.com/reddraggone9/tandemlog/actions/runs/36897516356) passed all targets, the complete native Linux suite and installed desktop lifecycle gates. Downloaded artifacts passed independent CRC/digest/checksum and Android signing/package/version/nondebuggable/ABI checks. APK SHA256 `1c1eefd969e73a95a2266821320bc788474e0bdf36455ed3d48f6cf1f92ede32`, code 23, approved owner certificate. The exact package was tested on native Android; its tag-picker fix passed but the separate editor keyboard gate failed. It is superseded and cannot publish. [Verification evidence](../../evidence/rc4-build23-candidate-verification.json). The saved executor briefly disconnected after remote save and recovered in place; no checkout reset or canonical mutation occurred.

Approved: multi-tag chips, direct/side editing, protected drafts/live validation, mixed-field bulk edits, confirmed tombstones, equal-key bulk drag and actual Linux/Windows installers. [Decision 0004](../decisions/0004-editing-bulk-actions-and-installers.md) records behavior/compatibility. Superseded build-22 source `a742f3325dce0b8d2340ba893ab4ea58e3cef0b6`: [push CI 36885633090](https://github.com/reddraggone9/tandemlog/actions/runs/36885633090) and [signed candidate 36885656212](https://github.com/reddraggone9/tandemlog/actions/runs/36885656212) passed all targets, including formatting, analysis, 141 generic app tests, 12 Python packaging/release tests and the complete native Linux suite. Native hosted Linux and Windows installed lifecycle gates passed. Those green hosted gates did not establish Android UI acceptance; no RC4 release was published from build22.

The final build-22 native visual flow passed in 77 seconds, with 24 reviewed Light/Dark/desktop/narrow/200% screenshots and a 22.5-second pointer-visible desktop demo; the household accepted the corrected preview. Six focused native flows also passed, including dropdown geometry after keyboard metrics change, selection/draft guards and selected-block edge scrolling. Exact hosted Flatpak/Windows install, launch, replacement, uninstall with data preservation and reinstall gates are green. Cloud Flatpak execution remains blocked by read-only user-namespace mappings; hosted evidence is distinct from local loose-binary visual QA. Windows setup checks the separately installed C++ runtime without automating its terms/download/elevation; a prerequisite-missing clean-machine test and full manual Windows UI remain unperformed. [Runtime QA](runtime-qa-history.md#rc4-build-22-exact-candidate-handoff) records exact hashes, methodology and limitations. Stable cutover remains deferred.

## Published RC3 — compact filters, search and task parity

[Candidate 36809817199](https://github.com/reddraggone9/tandemlog/actions/runs/36809817199) and [push CI 36809817060](https://github.com/reddraggone9/tandemlog/actions/runs/36809817060) passed all targets. Publication [36812834339](https://github.com/reddraggone9/tandemlog/actions/runs/36812834339) reused those exact accepted artifacts without rebuilding. Native Android passed search across hidden categories, filter restoration/live updates, bounded tag picker, responsive layouts, occurrence editor, time-driven updates/drafts, restart, constrained drag/hidden ranks, actual stationary edge scrolling and rejected drops without events. Native Linux affected flows, both themes and enlarged/narrow visuals also passed. Windows hosted builds/tests and archives are verified; full interactive Windows QA remains unperformed.

The everyday header has one Filter surface with direct choices, nondefault indication and reset, plus top-bar identity/Settings. Search is directly accessible and temporarily pauses filters; clear restores them. Completed matches sit below open matches. Ordinary tags compose with assignee/status/upcoming; constrained drag reaches offscreen peers while retaining equal-effective-date/time and completion-section guards and hidden ranks. Day-group rows show localized times and either the occurrence override or base due; original dates/zones remain in the editor. Show upcoming defaults off. Known obsolete caches rebuild from valid logs with private backups and preserved identity/stream guards. See [runtime QA](../runtime-qa.md) and [task-based UX audit](ux-audit-rc3.md) for evidence and real-phone/provider/Windows limits.

The actual-renderer oracle passed 7,812 task/instant evaluations, including typed due bounds and clock-driven availability/order. Civil-day clamping retains precise time; pure view ticks preserve drafts and write no events. Earlier field-only rehearsals did not establish renderer parity. See [time-driven view plan](../time-driven-task-view.md).

Protocol v2 and the new application identifier deliberately require a new prerelease workspace. Markdown remains authoritative; test copies are disposable, but the sync folder path/share persists. Final fresh import requires coordinated stable cutover and approval. No live migration/deletion is authorized. The one-off tools remain outside the repository/release; rejected source-format provenance is absent. Stable compatibility starts at 0.1.0. See [ADR 0003](../decisions/0003-task-parity-and-prerelease-boundary.md). Published rc.2 remains unchanged.

## Current parity checkpoint

- Independently implemented recurrence matches 185 cases evaluated against pinned Obsidian Tasks 7.20.0 source, including all 37 observed forms. Schedule/zone/clock-helper tests pass.
- Native Linux parity scenario passed: invalid schedule preserves draft, corrected UTC schedule/tags save, manual move, recurring completion and history reopen preserve one successor. This is not Android coverage.
- The private data-only rehearsal passed independent semantic comparison for 217 tasks, production-store cache reopen, events-only export and canonical reimport. All 95 recurring tasks across 37 forms matched the pinned upstream oracle at three dates; completion retained history and created exactly one correctly ordered successor. Only 19 cosmetic lines differed, and private formatting guidance was delivered to the household. This evidence applies to the tested snapshot, not the actively edited source indefinitely. Source and live destination remained untouched.
- Event-ordering correction is implemented: the original wall-clock/causal scalar replaces the inappropriate pure Lamport counter, with exact string serialization, explicit protocol separation and a nonblocking skew warning. Hosted integrated checks and exact-APK native Android acceptance passed.

### Historical tool-boundary checkpoints

The superseded build-8 candidate 36785084105 passed all hosted Linux, Windows, Android and owner-signing gates. After the tool-boundary cleanup, local analysis/formatting, all 71 generic app tests and six Python release-gate tests pass. The external private project retains 21 one-off tests and its actual-app source pin verifies. Independent boundary review found no remaining migration-only runtime/schema/CI coupling. The refreshed 65-second native Linux feature demo passed and was visually inspected; final build-9 platform gates remain pending. Generic app regressions remain in app CI; one-off migration tests are retained in the external private project. Native desktop and Android feature demos follow the delivered formatting guidance. No test-folder replacement or live cutover is authorized.

The first hosted candidate passed Android compilation but found two failures: a Windows test launched the Unix Dart wrapper, and enlarged-font Linux filter selection changed tab height. The launcher now uses the SDK executable; selection no longer adds a width-changing checkmark. Both fixes retain their regression checks. Signing/publication remain gated by a fresh successful matrix.

## Historical implementation checkpoints

The sections below record earlier slices and their original limitations. Current scope is governed by ADR 0003 and the active candidate gates above.

## Implemented

Flutter/Dart task slice: dedicated folder selection, user creation/selection, Inbox capture, title/notes editing, completion/targeted undo, periodic/resume ingestion, visible errors. Canonical JSONL logs plus private SQLite cache; desktop path adapter and Android SAF bridge. Public experimental prerelease preparation is authorized; stable release remains deferred.

Persistence tests cover restart/cache rebuild, shuffled delivery, conflicting fields, concurrent completions, interrupted append, malformed/unknown input, replaced/missing streams, missing dependencies and manifest identity. Independent review found and prompted fixes for concurrent commands, preappend validation, closing during I/O, deferred undo references, folder-bound undo and capture retry identity. See [runtime evidence](../runtime-qa.md) for actual results; implementation does not imply target acceptance.

## Remaining acceptance gates

1. Broader Android real-phone/API 36/provider, permission-revocation and target startup acceptance. Native API 30 workflow, retained SAF/restart and replacement evidence now exists; real setup sync was also user-reported. Keep those specific results separate from exhaustive provider coverage.
2. Broader Windows manual folder-dialog/path/scaling and prerequisite-missing-machine acceptance. Exact RC4 hosted native installer lifecycle and visible launch passed; Linux remains the primary routine desktop visual QA target.
3. Broader interrupted/error interaction and accessibility review before daily use. Persisted drafts and explicit recovery UI are not implemented.

## Commands in this environment

Toolchains and caches are isolated under `/workspace/toolchains`; source `/workspace/toolchains/env.sh`. Flutter 3.47.5 stable, Dart 3.13.4. Linux GTK/build dependencies are rootless Debian packages. Native display is Xvfb `:99` with Openbox.

```sh
flutter analyze
flutter test
DISPLAY=:99 flutter test integration_test/task_flow_test.dart -d linux
flutter build linux --release
DISPLAY=:99 NO_AT_BRIDGE=1 python3 tool/measure_startup.py
flutter build apk --debug
adb devices
adb shell getprop sys.boot_completed
```

Android SDK License Agreement accepted with a household member's explicit approval; no unrelated component terms accepted. Installed platforms 35/36, build-tools 36, CMake 3.22.1, NDK 28.2.13676358, emulator 37.1.11 and AOSP API 36 x86_64 image. Installation evidence is `/workspace/toolchains/sdk-acceptance.txt`.

Java requires proxy configuration here. Maven Central returns HTTP 429; workspace-only Gradle initialization tries Google's public Maven Central mirror, Google Maven and the official Gradle plugin portal. These environment accommodations are not repository-wide dependency changes.

## Architecture review and bounded debt

Owner: next implementation session, reviewed with the household at M1 acceptance. Keep domain projection pure and adapters separate. Current compact store combines command orchestration and SQLite projection; extract a use-case layer only when a second domain or recovery workflow creates concrete pressure. No generalized event framework.

- Entire changed stream is read and prefix hashed; record sizes are validated after reading, but stream allocation is not bounded. Exit: add bounded/streaming reads and benchmark larger realistic histories before large-history mobile use. Android currently revalidates every poll because metadata reliability is unproven.
- All undo references are revalidated on ingestion. Exit: measure real histories, then index/restrict to newly resolved references without weakening correctness.
- Failed appends can be uncertain. In-session task capture retries retain identity, but drafts are not durable across termination. Exit: explicit recovery/draft UX before claiming interruption-safe drafts.
- RC4's hosted startup report includes D-Bus service output before its valid measurement JSON. The exact candidate measurements were independently parsed without changing the artifact. Impact: direct JSON consumers must reject or explicitly strip the known preamble. Owner: next CI maintenance session; exit: redirect only the measured child stdout, validate the complete report as JSON before upload, and retain daemon logs in CI output. No app behavior or performance gate is weakened.
- Exact RC3 SAF/restart and task workflows passed on accelerated API 30; real cross-device sync success is user-reported. Exact RC4 API30 phone/editor acceptance now passed; broader phone/provider coverage remains separate. Exit: runtime matrix plus real-device provider test. No broad-storage permission workaround.
- Private spaces, games, food and LLM ingestion remain deferred; do not couple their proposed contracts to current task implementation.

### Historical first-slice QA

Latest checks: 23 domain/storage tests passed after three independent review rounds; static analysis clean; native Linux debug integration and release build passed. [Startup measurements](runtime-qa-history.md#recorded-release-measurements) now include a controlled minimal-app comparison and a verified D-Bus session fix: 2,000-task loaded-frame startup is 908–1,091 ms with emulator paused. Target-device performance is still pending. Final native Linux demo is recorded/reviewed. Video and emulator ANR evidence were delivered through Library; private artifact identifiers are excluded from the public repository.

Android universal debug APK build passed in 26.0 seconds (first complete build: 262.0 seconds) after adding the matching workspace JDK and resolving repositories. No native Android app/SAF run is claimed until emulator/device acceptance succeeds.

Concrete performance cleanup: capture retry existence checks now query the indexed entity ID instead of decoding all cached rows for every line. Startup profiling found no warm-start N+1 query. Full rebuild projects each touched entity; the measured 2,000-task import is 212 ms with a correct desktop session, so larger restructuring remains evidence-driven.

A final targeted review also fixed reopen behavior when all canonical files disappeared: a known cached workspace now fails before any new manifest is created. Regression covers no mutation plus identity/projection recovery after restoring originals.

API 30 completed boot but System UI repeatedly stopped responding before Tandemlog installation; package installation failed with a broken pipe. API 36 never completed usable boot. Both software emulators were stopped after bounded diagnosis. Native Android/SAF verification requires a usable accelerated emulator or device. See [release procedure](../releases.md).

## Hosted validation and publication

[Full push CI](https://github.com/reddraggone9/tandemlog/actions/runs/36731215334) passed on all three targets: Linux format/analyze/integrity tests/native integration/release startup, Windows integrity tests/native release build, Android test APK build/signature verification. Final startup-gate strengthening separately requires a successful model-load marker, complete cached task projection and warm zero-log-read behavior. This gate is not visual QA.

[Candidate workflow](https://github.com/reddraggone9/tandemlog/actions/runs/36732068434) passed every gate and published [v0.1.0-rc.1](https://github.com/reddraggone9/tandemlog/releases/tag/v0.1.0-rc.1) from source `adacd395a19b94dbf4a2f00788e0ffd00a1497f0`. The tag resolves to that exact commit; GitHub confirms `prerelease=true`, `draft=false`, and the Latest endpoint returns 404 (no stable release). Normal main pushes and public experimental prereleases are approved; stable publication remains deferred.

Windows and Android CI artifacts uploaded successfully. This executor's direct download of temporary Actions artifact blobs returned HTTP 403; do not claim local inspection of those downloaded bundles. Release jobs perform their own checksum verification. Native Android/SAF and Windows interaction limits above remain in effect.

All three **public release** bundles were downloaded successfully and their SHA-256 checksums verified. Windows ZIP CRC integrity passed. Android APK signature verifies as Android Debug; version is `0.1.0-rc.1`, build 1, API 24 minimum/API 36 target, with `arm64-v8a`, `armeabi-v7a` and `x86_64`. Its SHA-256 is `c0aecfb70f54dadf36439e0168a83f64e87ccde8ee4ca888d61104750eec2ee7`. This does not establish Android runtime acceptance.

The downloaded Linux release ran locally under Xvfb, loaded all ten synthetic tasks and passed completion/undo visual inspection. Fresh/warm cache startup measured 781/705 ms locally and 371/314 ms on the hosted Linux runner; OS page caches were not flushed. Raw metrics and screenshots are in `evidence/startup-published-release-*` and `evidence/linux-published-*`. Earlier 2,000-task controlled measurements remain the larger workload evidence.

## rc2 revision in validation

Desktop explicit Start/default workspace, secondary chooser, inline first-user creation, locally persisted System/Light/Dark themes, compact task header, settings-only folder management and automatic foreground import are implemented. Desktop Enter/keypad Enter submits; Shift+Enter adds a task line. Android retains its SAF chooser and regular Enter newline. These are new rc2 behaviors, not claims about rc1. See [decision rationale](../decisions/0002-onboarding-and-everyday-interface.md).

Static analysis and all 28 unit/integrity tests pass. All five native workflow tests pass, including 390-pixel/200% text-scale coverage. Native release visual and keyboard checks pass; the updated demo and Android candidate are in external QA. Independent review found and fixed uncertain-capture identity reuse, first-user retry selection, and keypad Enter handling; final read-only review found no remaining concrete data-loss/duplication issue. No canonical schema migration is required; legacy local settings default to System.

rc1 now has successful external native Android evidence; [runtime QA](runtime-qa-history.md#android-rc1-device-worker-evidence) distinguishes it from the earlier cloud emulator limitation and from untested rc2 UI.

## CI efficiency

Documentation/evidence-only main pushes skip platform builds; executable/tooling/workflow changes, all PRs/manual runs and every release candidate retain full checks. See [release policy](../releases.md#ci). The earlier doc-only run 36733292643 completed successfully after slow runner setup; no application change was needed.

## rc2 build 3 follow-up

The household approved Open/Completed views with ordinary checked task rows; unchecking reopens. This is now implemented within the still-unpublished rc2, along with dark snackbar styling and removal of repeated Inbox badges. Build number advances from 2 to 3 to distinguish corrected APKs. The canonical event schema is unchanged. New targeted tests cover observed multiple completions, unseen concurrent completion, retry idempotence, restart and convergence. All 31 unit/integrity tests and five native workflows pass, including reopening and explicit 48×48 checkbox target assertions. Static analysis is clean. Final native release visual QA and all three hosted target gates passed for `20e4f3e5bb9032aed628ffee698fcc96c20bddca` ([CI](https://github.com/reddraggone9/tandemlog/actions/runs/36752532225)). The final Android build-3 APK has now been admitted to the accelerated device worker after earlier dispatch timeouts. Application source is frozen at `20e4f3e`; publication is on hold until that regression result arrives. The prematurely started candidate run 36753099020 was canceled before publication; the separate full CI above remains green. Stable remains deferred.

Future Inbox grouping/detail-based departure remains deferred; current stored state is retained and hidden. See [product behavior](../product-behavior.md#completed-tasks-and-capture-grouping).


## rc2 build 4 — settings correction

Application source `434771783eeba45499c30179b46794931bd3f342`, version `0.1.0-rc.2+4`, replaces the awkward segmented appearance control with a Theme/current-value row and standard radio choices. Description previews are one ellipsized line with whitespace normalized for display; titles and stored notes remain complete. No persistence/schema change.

Analyzer, all 31 unit/integrity tests and five native workflows pass locally. Linux release and x86_64 Android debug builds passed. The corrected APK and a 20-second native Linux settings/notes demo were delivered through Library. [Hosted build-4 validation](https://github.com/reddraggone9/tandemlog/actions/runs/36755315998) completed successfully on Linux, Windows and Android. Android build-3 validation is separate; build 4 needs the focused settings/notes recheck. Publication remains held pending that result and the signing decision in [release guidance](../releases.md#android-signing).


## Owner-signed candidate setup

The household authorized key generation/storage on Farnsworth with owner-only GitHub secret provisioning. Cloud changes prepare build 5 (UI unchanged from build 4), a fail-closed Gradle release-signing configuration, public signer pin and a staged candidate/publication workflow. The exact signed APK must be installed/tested before its hash is accepted for publication; no rebuild after acceptance. Debug QA stays independent. See [owner handoff and gates](../releases.md#android-signing). No private key/password is generated or transmitted by this cloud worker.

Validation of signing preparation: six release-gate tests and actionlint pass; an actual local `flutter build apk --release` fails with the explicit missing-signing error, while the subsequent x86_64 debug build succeeds without secrets. Independent review found no remaining blocking defect. Successful owner-signed build/certificate verification and native install/upgrade remain pending owner provisioning; these checks are not claimed from negative-path tests.


Owner key generation is confirmed on Farnsworth (RSA 3072, PKCS12, alias `tandemlog-release`); only its public certificate SHA-256 is pinned here: `0a39694089338ce29d9b5407a58d16b819621c9697e15830679a4fee24d49b2d`. Secret provisioning remains owner-pending. Android worker reports build-4 debug QA passed for settings/radio themes, one-line multiline-note previews, 130% text, capture/completion/Undo/reopen, persisted SAF access and external updates. Local debug build 3→4 upgraded successfully with the same cloud certificate; this does not establish public rc1 compatibility. Final owner-signed build-5 installation/launch smoke remains required.

[Signing-preparation CI](https://github.com/reddraggone9/tandemlog/actions/runs/36759005277) passed all Linux, Windows and Android jobs at `aa323d068c80085cc2c902680bd89be2f9c66c3a`, including six release-gate tests, domain/integrity tests and native Linux workflows. Android here is the secret-free debug validation build; this does not claim the pending owner-signed APK has been built or installed.


## Owner-signed candidate ready for native smoke

[Signed candidate run 36762053783](https://github.com/reddraggone9/tandemlog/actions/runs/36762053783) completed successfully from source `d89a7d99fabecd27993e81707e98e7f0a3a8227c`. All platform gates and the owner-signing job passed. The integration cannot list repository secret metadata (HTTP 403); the required-input checks and successful signing establish that all four owner inputs were supplied and usable, without the cloud agent reading their values.

The `android-release` artifact (ID `11118684574`) was downloaded through the supported GitHub connector, ZIP-CRC checked, and independently verified locally. APK SHA-256: `cd392117b91c8db8193fa164a45600032d6f6de055066f757aeb8cb8777be046`; owner certificate matches the pinned fingerprint, package `dev.tandemlog.tandemlog`, version `0.1.0-rc.2`, code 5, non-debuggable, API 24 minimum/API 36 target, ARMv7/arm64/x86_64. The exact artifact ZIP was delivered through Library for native installation/launch smoke. No public rc2 release has been created.

After successful native acceptance, publish from this candidate run using the exact APK SHA above. Do not rebuild or substitute another artifact. Preserve the external canonical folder across the required debug-to-owner-signature reinstall transition.


## Verified rc2 publication

[Publication run 36764934306](https://github.com/reddraggone9/tandemlog/actions/runs/36764934306) passed and published [v0.1.0-rc.2](https://github.com/reddraggone9/tandemlog/releases/tag/v0.1.0-rc.2) from candidate `36762053783` without rebuilding. Tag resolves to `d89a7d99fabecd27993e81707e98e7f0a3a8227c`; release is public, `prerelease=true`, and not Latest (Latest API returns 404; no stable release). rc1 is preserved.

All nine public assets were downloaded and compared with GitHub's SHA-256 digests; all three bundle checksum files match. Public Android APK is byte-identical to the native-accepted candidate and passes signer/version/non-debuggable/ABI checks. Windows ZIP CRC passed; no interactive Windows runtime claim is made. Downloaded Linux native release startup passed with ten synthetic tasks: 959 ms cache rebuild / 678 ms warm to loaded-frame marker, with complete cached rows and zero warm log reads. OS page caches were not flushed; this is a release-download smoke, not target cold-boot/input-latency acceptance. Evidence: `evidence/rc2-public-download-verification.json`, `evidence/startup-published-rc2.json`.

## Rc3 build-7 candidate handoff

[Candidate 36781661950](https://github.com/reddraggone9/tandemlog/actions/runs/36781661950) passed Linux, Windows, Android and owner-signing gates at source `46bcb5a981cd7c8d751a187dd463b898c316835f`. Downloaded archives/checksums passed; the exact hosted Linux bundle launched locally and its compiled migration tool passed byte-exact synthetic smoke. Signed APK SHA-256: `199da11842204cd0dcc9f4bb3abe006c64f03a3e40ec60dcad21961bccc6c340`, version 0.1.0-rc.3/code 7, package com.reddraggone9.tandemlog, non-debuggable and matching the pinned owner certificate. It was handed to the device worker through Library; no rc3 publication or live migration has occurred.


### Checklist recovery before preparation

Exact development source e73440f passed Android peer admission while Food was active and owner/non-owner incomplete-tail checks. A native checklist trial found that an explicit Save remained blocked after repaired history when failure happened before a receipt was prepared. The focused repair lets that modal Save request admission-only recovery before the existing identity and command checks. Two real native-engine host regressions cover creation and editing, including repeated refusal while corruption remains, preserved title/Notes, unchanged prior bytes and one committed action after repair. Existing receipt retry controls still pass. Exact-artifact native verification of this repair, full hosted native acceptance and GTK manual acceptance remain pending; the failed trial is retained. No release or live cutover is implied.
