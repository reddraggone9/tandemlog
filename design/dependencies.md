# Dependency inventory — 2026-10-04

First taken at app source `fa4b166a5fb2ea43fe44cd2c8117cc91993f3921` (`2026.10.2-rc.1+43`). The dependency, build-tool, Actions and resolved-graph tables match `pubspec.lock`, the Gradle files and workflows at 2026.11.1; the dated sections record each reviewed change since. Update a table in the same change that moves a pin.


## markdown 7.4.0 — 2026-12-12

New direct dependency for Media notes shown as formatted text
([media.md §11 "Notes as Markdown"](media.md)). Exact pin `7.4.0`; it adds
one package to the lock (its only dependency, `args` ^2.0.0, is already
resolved at 2.7.0 as a transitive). Pure Dart: no build hook, no native
payload, no platform plugin.

- Provenance: pub archive SHA-256
  `da4d5fb01371422ff394014df98687f37f6c1378ee7bbee858050bd3edb222f5`
  (published 2026-12-10, verified publisher `tools.dart.dev`, the Dart
  team; repository `dart-lang/tools`, `pkgs/markdown`). The archive equals
  tag `markdown-v7.4.0` (commit `38a3e384cbe0cba43c98755359d35f13f2639d38`)
  `pkgs/markdown` file for file except the unpublished `.gitignore`. Lock
  entry hash equals the reviewed archive.
- Source review: `lib/` imports only `dart:convert`, `dart:collection` and
  `dart:math`; no `dart:io`, FFI, isolates, process, file or network use
  (the `bin/` CLI is not imported by the app). The app uses the parser
  only (`Document.parseLines`); `HtmlRenderer` is not used. Inline HTML
  syntax is not enabled, so raw HTML reaches the app as text.
- 7.3.1 → 7.4.0 (32 `lib` files, ~1,500 changed lines): parsing fixes and
  hardening relevant to user-written notes: quadratic/exponential
  backtracking (long words, link reference runs, heading and table
  patterns), a `RangeError` in `LinkParser` on a trailing backslash or
  unclosed `<` at end of input, a non-advancing `BlockParser` assertion,
  recursion removed from HTML-block and nested inline parsing, autolinks no
  longer accept `<`, existing percent escapes kept in bare-URL links. Taken
  over 7.3.1 for those fixes; the app still falls back to plain text if
  parsing ever throws.
- Alternatives and reasons: media.md §11 "Notes as Markdown".
- Checks: `test/media_note_markdown_test.dart` (labels, link launch through
  a fake opener, unsafe schemes, raw HTML/images, layout, constructs in the
  imported notes), media tests and analyze. Hosted CI and native acceptance
  ride the next release candidate.

## Forked Flutter CalendarDatePicker — 2026-10-27

The household approved forking one Flutter framework file for the date-picker redesign
(2026-10-27). `lib/presentation/calendar_date_picker_fork.dart` carries
`packages/flutter/lib/src/material/calendar_date_picker.dart` from **Flutter
3.47.9**, framework revision `c197ca5199e9ee5661e865596c9c07294dfab51c`, git blob
`bce7bedec61a98a840e1aa7638db3e4219230b3c`. It is BSD-3 (Copyright 2014 The
Flutter Authors); the file header reproduces the full notice, and the app's
licence page already includes Flutter's framework licence. No package, native
payload or build hook is added.

- Local changes, listed in the file header: public `material.dart` imports;
  `CalendarDatePicker` renamed `CivilCalendarDatePicker`; the header becomes
  separate month and year menus with a day/month/year flow; the month and year
  bodies use the app's `CivilMonthGrid`/`CivilYearGrid`; the unused `YearPicker`
  is removed. Everything else, including the day grid, paging, keyboard focus and
  semantics, is upstream text at upstream's 100-column format
  (`// dart format width=100`).
- Upgrade procedure: whenever the Flutter pin changes, diff the new upstream file
  against the baseline blob above
  (`git -C <flutter> diff bce7bede <new-rev>:packages/flutter/lib/src/material/calendar_date_picker.dart`),
  port relevant fixes into the fork, then update the baseline revision/blob in the
  file header and here. `date_picker_header_test`, `fast_month_picker_test` and
  `civil_date_picker_layout_test` cover the forked behavior.

## sqlite3 3.8.0 replaces held PR13 — 2026-10-26

`sqlite3` 3.7.0 → **3.8.0** supersedes PR13 (3.7.1, held below): 3.8.0 bundles SQLite **3.54.1**, which fixes the 3.54.0 VDBE opcode-buffer overflow on 32-bit builds (shipped Android ARM32). Do not take 3.7.1; close PR13 unmerged once this change integrates. Only the `sqlite3` lock entry changes; no transitive, SDK-floor or runtime-dependency change (dev-only `ffigen` ^23).

- Provenance: pub archive SHA-256 `5340531ad17f386ae444873f643f281060b6238cc702edeee6b1e90bc4c6874e` (published 2026-10-23, verified publisher `simonbinder.eu`, unchanged). Its contents equal tag `sqlite3-3.8.0` at `cfdbb00c1a26858474cc5a94423b966a02246aef` except two unpublished example files. Release assets were uploaded by the repository's GitHub Actions.
- Source diff 3.7.0→3.8.0: no files added or removed and no binaries. `hook/build.dart` changes only the unused source-compilation fallback (hardening link flags; `-lm` on Linux). Download URL and hash verification (`lib/src/hook/compile/description.dart`) are unchanged; `asset_hashes.dart` moves to release `sqlite3-3.8.0`; the symbol list adds `sqlite3_next_stmt`/`sqlite3_stmt_busy`. Runtime fixes: closed-database guards (several calls now throw `StateError` after close), backup cleanup on cancellation, temp-directory free ordering, VFS `xClose` cleanup, changeset conflict exceptional return (abort), session `isIndirect`. No new network, process or file API use.
- Default assets for shipped targets match the package hashes and embed SQLite 3.54.1, source id `2026-10-16 14:45:20 555e07ef…`, which matches sqlite.org's chronology: arm Android `d0d6eeaf4fa1e833c9344dafce3f8cb00c952f633175e1ec224bd6d05fceecf3`; arm64 Android `3e6fb0d96f0848a42a023311b4ced7cfb58007ff6aadc7307b2ad5a44e1dc7d1`; x64 Android `3adb7821b2688ad1be4e9db3a08e51e066f91d1b958564c28cedccd1f18f48fd`; x64 Linux `d3d1eac2a4e0eb84f4e8d94d820e5963fddfd11aa95179ea215ddc3bc7bd1078`; x64 Windows `3a29878d0936510af0f563dfc7668c561c92f7ebe1d9fef95975f721dc01b590`.
- Local result: the hook-selected Linux x64 library reports `sqlite3_libversion()` 3.54.1 with the same source id and hash; the full Dart suite, analysis and formatting pass. Remaining gates: hosted all-platform CI, an Android ARM32 runtime check, and re-registration of the performance reference host's `libsqlite3.so` and compiled-dependency pins before the next reference qualification.

## Reviewed maintenance and holds — 2026-10-20

This entry supersedes older proposal inventories only for the three explicitly
reviewed updates below. Gradle, AGP and Base64 holds remain unchanged.

The isolated October20 integration applies PR12’s four actions/setup-java pin replacements from6.0.1 (`de7274f081f381c8f8158605e0321c36c376e2e6`) to6.1.0 (`b843ebf9b913146b38da2eaa7aeddf76074ae1ad`), retaining Node24, Temurin21 and existing workflow/signing permissions. Exact official source archives, all267 Git-tree members per version, shipped JS and the three changed runtime packages (brace-expansion5.0.12, fast-xml-parser5.11.1, undici6.29.0) passed scoped source review. Clearance covers the prebundled action only; the changed dev/native/compiler graph is not approved for npm installation or rebuilding. Existing upstream green checks are supporting evidence; repository static checks and exact-source hosted Android validation remain integration gates. PR12 is not automatically merged, and this maintenance authorizes no publication.

PR13 (`sqlite3` 3.7.0 → 3.7.1) is held after exact pub-source, native-hook, and platform-asset review. Its default native engine advances SQLite 3.53.4 to 3.54.0, which introduces a VDBE opcode-buffer overflow on affected 32-bit builds; the shipped Android ARM32 target is relevant. SQLite’s official report excludes 3.53.4 and 64-bit builds from this particular defect, and fixes it in 3.54.1. The published Dart package was still 3.7.1 at review time. Retain 3.7.0; reconsider a separately audited package containing the fix before dependency evaluation. Superseded by the 3.8.0 review above (2026-10-26). No changed package hook or native library was executed. [Official defect and fix](https://sqlite.org/bugs/info/2026-10-10T18:05:46Z), [SQLite 3.54.1](https://www.sqlite.org/releaselog/3_54_1.html).

Timezone0.11.2 is approved for its audited runtime/deserializer fixes only.
The app retains the exact0.11.1 embedded2025c database and private lookup for
all341 existing zone names. The four newly packaged names (CST6CDT, EST5EDT,
MST7MDT, PST8PDT) require the explicit workspace reader-floor activation in
[ADR0030](decisions/0030-required-time-zone-reader-capability.md).
[RC.3/build98 acceptance](../evidence/prerelease-2026.10.7-rc.3/publication/README.md)
completes that explicit compatibility outcome; the earlier interim refusal alone
was not completion. Permission is per workspace, with fixed
additional-name2026e tables and no silent normalization or existing-rule change.
A general2026e rules migration remains a separate design decision. This avoids
reinterpreting existing unversioned schedules: the new package also changes
effective rules for existing names, including Winnipeg and Vancouver.
Frozen old-reader and exact-data tests, license/provenance notices and ordinary
application checks are integration gates; native acceptance remains separate.


## Narrow Kotlin maintenance — 2026-10-08

The isolated remediation branch changes the main Android KGP request from 2.4.0 to 2.4.20, keeping AGP 9.1.0 and Gradle 9.3.1. [Per-version review and effective scope evidence](archive/kotlin-2.4.20-remediation.md) record the KAPT advisory, signed artifacts, bundled hooks/native payloads and retained older Flutter/subproject scopes. The proposal passes independent static review, targeted resolution, local native-backed source tests and all-platform first CI at ac20d4e. Hosted cold/warm Android builds at 45eb9e8 and independent actual artifact/selected-graph review pass; all-platform follow-up CI at 45eb9e8 also passes. Final integration, Android runtime ABI/UI/provider acceptance and publication remain separate. Compiled-source receipts are distinct from later evidence-only commits. The historical inventory below is not rewritten as a claim that every Kotlin scope has upgraded.

## Coordinated Android tooling integration — 2026-10-09

The independently reviewed [AGP/Gradle change](android-toolchain-maintenance.md)
was approved by the household and merged through PR #4 at `912a4a2`. It integrates AGP
9.2.1 with its required Gradle 9.4.1 and an official distribution checksum,
retaining Kotlin 2.4.20. Bot proposals AGP 9.4.1 and Gradle 9.8.0 remain held
outside the retained KGP's published fully supported range. Exact source,
transitive/native provenance, included Flutter Kotlin scope, local gates and
remaining acceptance are recorded there. The historical inventory below is
not a claim of release acceptance. Unpublished development candidate
2026.10.3/build54 requires the actual trusted-main release/R8 package and bounded
exact-artifact Android checks before any publication; signing policy is unchanged.

## Bounded action and URL-launcher patches — 2026-10-11

The isolated [per-version source review and smoke verification](archive/dependency-patches-2026-10-11.md)
proposes download-artifact8.0.2, upload-artifact7.0.2 and url_launcher6.3.3 on
current main. Native URL-launcher locks stay unchanged. Integration/publication
remain coordinated with active RC3; held AGP #1/Gradle #2 remain outside scope.
Historical inventory below is retained as its dated observation.

## Accepted stable2026.10.4 dependency maintenance — 2026-10-12

Audited PR8/PR9 are merged: download-artifact8.0.2, upload-artifact7.0.2, url_launcher6.3.3 with unchanged federated native locks, and serde_json1.0.154 with the otherwise unchanged47-package native graph. The signed stable71 candidate and actual native text/upgrade checks passed. [Candidate evidence](../evidence/stable-2026.10.4/candidate71/README.md) records original payload/notice bindings. [ADR0020](decisions/0020-build-dependency-repository-routing.md) records the approved bounded Gradle repository policy; Gradle9.4.1/AGP9.2.1/Kotlin2.4.20 pins remain. Held Gradle/AGP/base64 proposals are outside this release. Historical inventory below is retained with its original date.

## Direct application dependencies (current at 2026.11.1)

| Dependency | Declared | Resolved | Purpose |
|---|---|---|---|
| flutter | `sdk: flutter` | Flutter SDK 3.47.9 (lock placeholder 0.0.0) | UI, services and platform integration |
| sqlite3 | `3.9.4` | 3.9.4 | Local profile database (history store, projections); native asset hook bundling SQLite 3.55.0 |
| ffi | `^2.2.0` | 2.2.0 | Native POSIX/Windows durability calls |
| path_provider | `^2.1.5` | 2.1.7 | Per-user settings/cache directories |
| file_selector | `^1.0.4` | 1.1.0 | Desktop folder selection |
| crypto | `^3.0.8` | 3.0.8 | Canonical SHA-256 event chains and cache/settings identifiers |
| uuid | `^4.7.0` | 4.7.0 | Task/event/device identities |
| url_launcher | `^6.3.3` | 6.3.3 | Open task workspace in OS folder manager; Media link-outs and note links |
| markdown | `7.4.0` | 7.4.0 | Parse Media notes (CommonMark + GitHub task lists/tables/autolinks); rendering is app code |
| timezone | `0.11.2` | 0.11.2 | IANA zone interpretation for schedule/availability; bundled database 2026e |

## Direct development dependencies

| Dependency | Declared | Resolved | Purpose |
|---|---|---|---|
| flutter_test | `sdk: flutter` | Flutter SDK 3.47.9 (lock placeholder 0.0.0) | Widget and unit test harness |
| integration_test | `sdk: flutter` | Flutter SDK 3.47.9 (lock placeholder 0.0.0) | Native workflow tests |
| flutter_lints | `^6.0.0` | 6.0.0 | Static analysis rules |
| fake_async | `^1.3.3` | 1.3.3 | Controlled time in tests |

SDK constraints differ: manifest Dart `>=3.9.0 <4.0.0`; resolved graph Dart `>=3.13.0 <4.0.0`, Flutter `>=3.47.0`. Actual pinned toolchain is Flutter 3.47.9 / Dart 3.13.7. Manifest minimum alone does not describe this resolved build.

## Native dependencies and provenance

- SQLite is **3.55.0**, from the default `sqlite3` 3.9.4 precompiled hook. Hook release tag `sqlite3-3.9.4`; the five-target asset reviews are recorded below (latest 2026-12-28). The reference host registers the Linux library by hash (`tool/performance/reference-host-v1.json`).
- Default download: `https://github.com/simolus3/sqlite3.dart/releases/download/$RELEASE_TAG/$FILENAME`. Package `hook/build.dart` and `lib/src/hook/compile/description.dart` choose/download assets and validate hashes, including cached bytes. No app `hooks.user_defines` override exists. The source-compilation fallback's amalgamation is **not** evidence of the default bundled version.
- SQLCipher/OpenSSL/SQLite3 Multiple Ciphers entries exist upstream but the app does not select them; do not inventory those as shipped app dependencies.
- Native/platform transitive Dart packages are fully listed below. Of particular interest: `hooks` 2.2.0, `code_assets` 1.2.1, `native_toolchain_c` 0.19.3, `jni`/`jni_flutter` 1.0.3, `jni_util` 1.0.0, `objective_c` 9.5.0, and federated file/path/URL implementations. These can introduce executable build hooks or platform build behavior despite not being direct app entries.
- Linux runner CMake directly requires GTK3 via pkg-config; OS libraries and GTK transitives are system/runtime dependencies, not pub lock entries. Windows links the OS runner APIs and depends on the MSVC runtime selected by the actual CMake compiler. Installer verifies that prerequisite and points to Microsoft's redistributable; it does not bundle/download it. Android SAF folder integration is repository Kotlin/Android framework code, not a separate third-party sync library.

## Build and packaging dependencies

| Component | Current source selection | Pin/provenance and limits |
|---|---|---|
| Flutter | 3.47.9 stable | `.github/actions/setup-flutter/action.yml` clones official `flutter/flutter` tag and checks exact commit `c197ca5199e9ee5661e865596c9c07294dfab51c` |
| Flutter engine | `af7e796e161ae0bb1ff0758c71a7105418bd9ded` | `bin/internal/engine.version` in pinned SDK; observed engine artifact hash `ab598368592da0064197e2bc15c7f5b0a2c6bb1f` |
| Dart / DevTools | 3.13.7 / 2.60.0 | Bundled with pinned Flutter; SDK packages' 0.0.0 lock values are placeholders |
| Gradle wrapper | 9.9.4 `all.zip` | `android/gradle/wrapper/gradle-wrapper.properties` with official `distributionSha256Sum` `69da9326…` |
| Android Gradle Plugin | 9.4.1 | `android/settings.gradle.kts`; Google/MavenCentral/Gradle plugin repositories, no committed Gradle dependency lock or verification metadata found |
| Kotlin Android plugin | 2.5.0 | Same settings file; explicit declaration (application uses Flutter Gradle plugin rather than applying Kotlin plugin directly) |
| Flutter Gradle loader/plugin | loader 1.0.0; implementation from SDK | Included build at pinned SDK `packages/flutter_tools/gradle` |
| Android SDK | compile 36 / target 36 / min 24 | Inherited from pinned `FlutterExtension.kt`; app does not hardcode these |
| Android NDK | 28.2.13676358 (r28c) | Inherited from pinned `FlutterExtension.kt`; local SDK source.properties matches |
| Android signing inspection tools | Build-tools 36.0.0 | Workflows/scripts require this exact path; package bytes from SDK/runner not repository hash-pinned |
| Java | CI Temurin major 21; bytecode target 17 | `setup-java` is SHA-pinned but `java-version: '21'` resolves changing patch releases |
| Linux compiler/build | clang, CMake, ninja, pkg-config, GTK3 | Unversioned apt install on `ubuntu-24.04`; CMake minimum 3.13 (Flutter file 3.10) |
| Windows compiler/build | MSVC, CMake, Inno Setup 6 | `windows-2022` image tools; CMake minimum 3.14; script checks installed ISCC major directory, not exact patch; runtime minimum derived from compiler metadata |
| Linux packaging | Flatpak, GNOME Platform/SDK branch 50 | `packaging/linux/build-flatpak.sh`; Flathub branch pinned, OSTree revisions float; image/apt Flatpak not exact-pinned |
| Python / GitHub CLI / shell | Image-provided | Python uses standard library tools; no pip requirements/package manifest found. Publication uses image `gh`, Bash/PowerShell |

The pinned Flutter source provides strong framework selection, but engine/Dart binaries and host build tools still need run-level provenance. Pinning the app's Android signing certificate is identity verification, not a dependency pin, and it was not changed here.

## GitHub Actions dependencies

| Action | Exact committed pin | Version annotation in repository | Purpose |
|---|---|---|---|
| actions/checkout | `3d3c42e5aac5ba805825da76410c181273ba90b1` | v7.0.1 | Source checkout |
| actions/upload-artifact | `cf430e030ddbb5b0abf93d22962f4752f3646cd9` | v7.0.2 | Validation/candidate artifact retention |
| actions/download-artifact | `9000827ccba6bdab643e8b6fd33ac0654aef8333` | v8.0.2 | Fetch exact candidate payload for promotion |
| actions/setup-java | `d1374f8ac74474200d16ef8ecee22c7ae7a51880` | v6.3.0 | Android Java installation |

Local setup-Flutter action and reusable validate workflow resolve with repository source; they are not independent third-party action versions. Action tag annotations above are local documentation, not separately verified tag attestations.

## Installed local host snapshot (not CI image identity)

Observed under `/workspace/toolchains/env.sh`: Clang 19.1.7, CMake 3.31.6, ninja 1.12.1, pkg-config 1.8.1, GTK3 3.24.49, Python 3.12.14, OpenJDK 21.0.12.1+1-1-deb13u1-Debian. Android cmdline-tools 22.0, platform-tools 37.0.1, emulator 37.1.11, Android-36 platform revision 2, build-tools 36.0.0, NDK 28.2.13676358. Flutter/Dart match the CI source pin. Flatpak was not on this shell PATH; Windows tools cannot be sampled from Linux. These installed versions are a local snapshot; no repository manifest pins their host package bytes. CI's Ubuntu 24.04 and Windows 2022 labels float as GitHub updates images; apt-selected package versions and Windows preinstalled patches float too.

## Update automation and coverage

Before this maintenance change, no committed Dependabot, Renovate or equivalent updater existed. The bounded configuration below is committed and its first scans ran (see below). Repository-level security alert/settings state is not inferred from source inspection.

Implemented initial configuration in `.github/dependabot.yml`:

```yaml
version: 2
updates:
  - package-ecosystem: pub
    directory: /
    schedule:
      interval: weekly
    open-pull-requests-limit: 3
  - package-ecosystem: github-actions
    directory: /
    schedule:
      interval: weekly
    open-pull-requests-limit: 2
  - package-ecosystem: gradle
    directory: /android
    schedule:
      interval: monthly
    open-pull-requests-limit: 2
```

Keep individual PRs initially: no automatic merge and no cross-package grouping that conceals a hook/native payload change. Existing CI validates candidates; a bot suggestion is not release acceptance. Verify the first pub PR resolves using the pinned Flutter SDK and updates the checked-in app lockfile deterministically. Verify the Gradle updater actually recognizes `settings.gradle.kts` plugin declarations and handles wrapper updates; documented support is broader than proof for this project's dynamic Flutter include-build. Wrapper updates can execute Gradle and need the same untrusted-PR boundary as other build code.

The first scans completed successfully and opened separate PRs for AGP and the
Gradle wrapper, verifying those two declaration paths are recognized. They remain
unmerged. Read-only synthetic PR CI is evaluation, not source-review acceptance;
review every new version before merging or giving it signing/publication access.

Dependabot documents `pub`, `github-actions`, and `gradle` support. It understands SHA-pinned repository actions and ignores local action references; therefore it will **not** update the custom shell-cloned Flutter tag/commit. It also does not cover this repository's apt selections, hosted runner image patch inventory, Java major-only patch selection, SDK/NDK values inherited inside Flutter, Flathub branch revisions, or native SQLite payloads independently of their parent pub package. Track those via a compact periodic manual tooling/native review, not invented Dependabot ecosystems. Flutter SDK changes need a coordinated tag+verified commit change plus review of inherited Android defaults.

## Required per-version review

1. Record old/new resolved versions, package content hashes and source repository/tag/commit. Read maintainer release notes and source diff for the exact versions, not only latest docs. Inspect all transitive lock changes; explain removals/additions and increased SDK floors.
2. Before executing a changed dependency in CI/local tools, review new/changed `hook/build.dart`, `hook/link.dart`, native sources/build scripts, plugin Gradle/CMake/CocoaPods logic, download URLs, expected hashes, selected assets and native exports. Package hashes protect selected archive identity; they do not establish trustworthy behavior. Hooks execute during compilation; action/build code can execute too.
3. For sqlite3 changes, identify bundled SQLite's real `sqlite3_libversion()`, validate target asset hashes against package hook data, inspect engine compile flags/extension choices/ABI and upstream SQLite notes; preserve schema/cache recovery and canonical replay behavior. For crypto/uuid changes, retain frozen hash/identity fixtures. For timezone changes, compare bundled IANA version and DST/ambiguous-wall-time tests before accepting changed temporal interpretation.
4. Use an isolated branch/worktree, the pinned toolchain, synthetic copied data and no publication credentials for update evaluation. Review source/hook changes first; retain only required read permissions. Don't run untrusted dependency PR code in a privileged promotion job or expose owner signing credentials. Existing release policies still control signing/publication.
5. Resolve deliberately, review lock diffs, then verify with `flutter pub get --enforce-lockfile` on a clean cache/worktree; fail rather than silently refreshing a content hash during candidate validation. Validation and signed-candidate workflows now enforce the committed lockfile; a local enforced-lockfile resolution passes with unchanged package graph. Run relevant domain/cache/widget tests, and native target/build/installer checks when changed native/tooling code warrants them. Reuse existing release gates for an actual candidate; no suite reruns were needed merely to inventory.
6. Record accepted version, provenance, relevant evidence, remaining target gaps, reviewer and revisit trigger. Update automation may open PRs; humans decide acceptance and stable release.
7. When the Flutter pin changes, diff upstream `calendar_date_picker.dart` against the [fork baseline](#forked-flutter-calendardatepicker--2026-10-27) recorded in `lib/presentation/calendar_date_picker_fork.dart`, port relevant fixes and update the recorded baseline.

Primary reference checks (2026-10-04): [Dependabot ecosystem support](https://docs.github.com/en/code-security/reference/supply-chain-security/supported-ecosystems-and-repositories), [Dependabot configuration](https://docs.github.com/en/code-security/reference/supply-chain-security/dependabot-options-reference), [Dart lockfiles and enforced content hashes](https://dart.dev/tools/pub/packages), [Dart hooks](https://dart.dev/tools/hooks). Source inspection establishes current project versions; docs establish automation and execution semantics.

## Complete resolved Dart graph and archive provenance

The [isolated Yrs experiment](archive/text-merge-prototype.md) preceded the authorized
[production text bridge](decisions/0010-collaborative-text-adoption.md).
One implementation now lives in `native/text_engine`; experiment wrappers include
it rather than maintain a second engine. Rust1.99.0, Yrs0.28.0, serde_json1.0.157
and base640.22.1 are pinned by the canonical Cargo.lock. Its46 registry pins,
checksums and dependency notices are recorded in
[`THIRD_PARTY_NOTICES.txt`](../native/text_engine/THIRD_PARTY_NOTICES.txt). The
review inspected actual native-target graphs and enabled build hooks, recovered
Yrs's omitted MIT text from its exact upstream source commit, and retained the
Unicode/parking and supplied Rust standard-library notices. Four offline tests
check the locked notices graph; source and target-feature review remains required.

The household approved carrying the narrowly patched Yrs0.28.0 source on 2026-10-05
(Sentinel_d979d6961af481918adb9e972c57a5e6). The official 67-file crate is
vendored in `native/text_engine/vendor/yrs-0.28.0`; only `src/undo.rs` changes:
Undo restoration sorts its HashSet candidates by immutable `(client, clock)`
IDs before allocating restored identities. This fixes repeated closed-editor
Undo replay divergence without changing canonical events or text admission.
The upstream archive SHA-256 is
`52c70dc8beca8666c77612a96889106ca3cd65318609721f464624ff79685da9`, from
upstream revision `23b7f5693bbf9e7d26340c521ee8647f79bdfba2`; the approved
[patch](../evidence/production-text/undo/proposed-deterministic-undo.patch)
SHA-256 is `9d502e49d1dfacbefb713658295a18997a3fbc4951932eba70c6f174f52b7532`.
The build gate checks every shipped file against the committed provenance
inventory and rejects missing/modified files or an absent Cargo override.
Cargo.lock resolves this local source; all other registry versions/checksums
remain unchanged. The original upstream MIT text remains in the bundled notices.

Maintenance owner: native text engine maintainers. Review the patch at every
Yrs update and re-run repeated save/Undo, peer-edit, exact receipt and replay
regressions. Exit condition: a reviewed upstream version supplies deterministic
restoration and passes those gates, allowing removal of the override. This patch
establishes deterministic traversal for the observed path, not a claim that all
Yrs execution is deterministic. No additional build hooks or downloads are added.

The build helper requires preinstalled official Rust/std targets, reviewed Cargo
inputs and NDK28.2.13676358. App builds use locked offline Cargo and do not fetch
dependencies, tools or notices. Every app target bundles the notices as a Flutter
asset, loaded on demand from Settings → Licenses. The pub/Gradle updater does not
cover Cargo; manually review exact Rust graph/toolchain changes under the same
policy before execution. New-platform/feature enablement requires another graph
and notice review. Production Windows/Android and final package gates remain
pending; historical prototype builds do not establish their acceptance.

All hosted entries below are `https://pub.dev` package archives with their committed SHA-256. SDK entries come from the pinned Flutter SDK. This appendix distinguishes direct/dev/transitive without presenting transitive packages as direct app requirements.

| Package | Resolved | Role | Archive SHA-256 / SDK source |
|---|---|---|---|

| args | 2.7.0 | transitive | `d0481093c50b1da8910eb0bb301626d4d8eb7284aa739614d2b394ee09e3ea04` |
| async | 2.13.1 | transitive | `e2eb0491ba5ddb6177742d2da23904574082139b07c1e33b8503b9f46f3e1a37` |
| boolean_selector | 2.1.2 | transitive | `8aab1771e1243a5063b8b0ff68042d67334e3feab9e95b9490f9a6ebf73b42ea` |
| characters | 1.4.1 | transitive | `faf38497bda5ead2a8c7615f4f7939df04333478bf32e4173fcb06d428b5716b` |
| clock | 1.1.3 | transitive | `e51d50bca3217c9a9fa2b41a30e4a38971133f5f9ec7a3d57bae095007f1d28e` |
| code_assets | 1.2.1 | transitive | `bf394f466ba9205f1812a0433b392d6af280f155f56651eda7c18cc32ed493b8` |
| collection | 1.19.1 | transitive | `2f5709ae4d3d59dd8f7cd309b4e023046b57d8a6c82130785d2b0e5868084e76` |
| cross_file | 0.3.5+5 | transitive | `f141ea4f277af142a0356955707f6556f37b03947d39d55585981a06ca437bd6` |
| crypto | 3.0.8 | direct main | `e3626ae6270383c9e3a549f34c9e4cd26c09ae6a9adaab2bf4737a00340efdc4` |
| fake_async | 1.3.3 | direct dev | `5368f224a74523e8d2e7399ea1638b37aecfca824a3cc4dfdf77bf1fa905ac44` |
| ffi | 2.2.0 | direct main | `6d7fd89431262d8f3125e81b50d3847a091d846eafcd4fdb88dd06f36d705a45` |
| file | 7.0.1 | transitive | `a3b4f84adafef897088c160faf7dfffb7696046cb13ae90b508c2cbc95d3b8d4` |
| file_selector | 1.1.0 | direct main | `bd15e43e9268db636b53eeaca9f56324d1622af30e5c34d6e267649758c84d9a` |
| file_selector_android | 0.5.2+11 | transitive | `d670cd0ce77a2e785b18d8b4d0a8d6a222d6a813ec9b7ddf2790a1b4fb6fa92c` |
| file_selector_ios | 0.5.3+6 | transitive | `97269e5307a0ab813b1fa2430bada0a96e0afb74848417f8676f64ba5de0051c` |
| file_selector_linux | 0.9.4+1 | transitive | `da76400e7872ce7637ffdce12749ec24169c25f6195c28372208e65a24bcd2ab` |
| file_selector_macos | 0.9.5+1 | transitive | `d57c62362766b5e7ae739448650b66c6aab7a68ba7ecc65e04018652645ae0f4` |
| file_selector_platform_interface | 2.7.0 | transitive | `35e0bd61ebcdb91a3505813b055b09b79dfdc7d0aee9c09a7ba59ae4bb13dc85` |
| file_selector_web | 0.9.5 | transitive | `73181fbc5257776d8ecaa6a94ab3c8e920ad143b9132a6d984a9271dfc6928d3` |
| file_selector_windows | 0.9.3+6 | transitive | `fbefc5fb92c6d3cbe8d284a2cd971b593bb07d2cd6da8557b81a862250b4acec` |
| fixnum | 1.1.1 | transitive | `b6dc7065e46c974bc7c5f143080a6764ec7a4be6da1285ececdc37be96de53be` |
| flutter | 0.0.0 | direct main | `Flutter SDK 3.47.9` |
| flutter_driver | 0.0.0 | transitive | `Flutter SDK 3.47.9` |
| flutter_lints | 6.0.0 | direct dev | `3105dc8492f6183fb076ccf1f351ac3d60564bff92e20bfc4af9cc1651f4e7e1` |
| flutter_test | 0.0.0 | direct dev | `Flutter SDK 3.47.9` |
| flutter_web_plugins | 0.0.0 | transitive | `Flutter SDK 3.47.9` |
| fuchsia_remote_debug_protocol | 0.0.0 | transitive | `Flutter SDK 3.47.9` |
| glob | 2.2.0 | transitive | `218aeb56050c714f62a3182775320dfa04602b55074873e24e31bbd39bda96fb` |
| hooks | 2.2.0 | transitive | `eaac480a35ec0814146c2c48d96aaa829e0e44a7662c88ae84c9edf4bc35651f` |
| http | 1.6.0 | transitive | `87721a4a50b19c7f1d49001e51409bddc46303966ce89a65af4f4e6004896412` |
| http_parser | 4.1.2 | transitive | `178d74305e7866013777bab2c3d8726205dc5a4dd935297175b19a23a2e66571` |
| integration_test | 0.0.0 | direct dev | `Flutter SDK 3.47.9` |
| jni | 1.0.3 | transitive | `f038e58b4dc2c9037f50e233175086337e0b305e356d28211bf55f21c504cbd3` |
| jni_flutter | 1.0.3 | transitive | `b2310cdd4c18c65c081ab141a41efa94aa26c65431803703ece51996f174f351` |
| jni_util | 1.0.0 | transitive | `1ba86da04a5f2bf18fde2edb235587e70c5b0fc5bd4ba955f46b00942c3fc35f` |
| leak_tracker | 11.0.2 | transitive | `33e2e26bdd85a0112ec15400c8cbffea70d0f9c3407491f672a2fad47915e2de` |
| leak_tracker_flutter_testing | 3.0.10 | transitive | `1dbc140bb5a23c75ea9c4811222756104fbcd1a27173f0c34ca01e16bea473c1` |
| leak_tracker_testing | 3.0.2 | transitive | `8d5a2d49f4a66b49744b23b018848400d23e54caf9463f4eb20df3eb8acb2eb1` |
| lints | 6.1.0 | transitive | `12f842a479589fea194fe5c5a3095abc7be0c1f2ddfa9a0e76aed1dbd26a87df` |
| logging | 1.3.0 | transitive | `c8245ada5f1717ed44271ed1c26b8ce85ca3228fd2ffdb75468ab01979309d61` |
| matcher | 0.12.20 | transitive | `31bd099b47c10cd1aeb55146a2d46ce0277630ecef3f7dae54ad7873f36696cd` |
| material_color_utilities | 0.13.0 | transitive | `9c337007e82b1889149c82ed242ed1cb24a66044e30979c44912381e9be4c48b` |
| meta | 1.19.0 | transitive | `307249ce4ff29d58a18e97f6345f539382eb9c9c29ecda628900f31de0443dd9` |
| native_toolchain_c | 0.19.3 | transitive | `a1c26117c48cebe5677b0cf0e33a980a79a7c5577effc86f52e5a0d309cdcb60` |
| objective_c | 9.5.0 | transitive | `b7fb95a6d9a4f009edd63dc5ac69f07420b23a16161c6dd8660290b59c602e8e` |
| package_config | 3.0.0 | transitive | `ffcf4cf3d6c0b74ac43708d9f56625506e8a68aa935abe9d267a7330f320eb5d` |
| path | 1.9.1 | transitive | `75cca69d1490965be98c73ceaea117e8a04dd21217b37b292c9ddbec0d955bc5` |
| path_provider | 2.1.7 | direct main | `0c96a414722bb63f2aa059adef62ff675bb019630b02d45813aedd09669fd413` |
| path_provider_android | 2.3.1 | transitive | `69cbd515a62b94d32a7944f086b2f82b4ac40a1d45bebfc00813a430ab2dabcd` |
| path_provider_foundation | 2.6.0 | transitive | `2a376b7d6392d80cd3705782d2caa734ca4727776db0b6ec36ef3f1855197699` |
| path_provider_linux | 2.2.2 | transitive | `58c2005f147315b11e9b4a7bc889cd5203e250cba8e3f012dae259b4972b5c16` |
| path_provider_platform_interface | 2.1.3 | transitive | `484838772624c3a4b94f1e44a3e19897fee738f2d5c4ce448443b0417f7c9dda` |
| path_provider_windows | 2.3.0 | transitive | `bd6f00dbd873bfb70d0761682da2b3a2c2fccc2b9e84c495821639601d81afe7` |
| platform | 3.2.0 | transitive | `a36d119c13416516a7b5913fbe8af8531e11633d784c550b2125f76c758524ec` |
| plugin_platform_interface | 2.1.8 | transitive | `4820fbfdb9478b1ebae27888254d445073732dae3d6ea81f0b7e06d5dedc3f02` |
| process | 5.0.6 | transitive | `4242ba3508d37e01808bdf71ad1d5bb93a8d671bf2e7450e6b1b353fb0808891` |
| pub_semver | 2.2.1 | transitive | `261236774e8b1d69cfc6b9eabbc96c40f25e7a2d6b171f3385d4f65d5734fb24` |
| record_use | 1.1.1 | transitive | `1cb8564af8d43b464294411db9217f5ec04891c6f22ee2c32d73ae05e88a6bd2` |
| sky_engine | 0.0.0 | transitive | `Flutter SDK 3.47.9` |
| source_span | 1.10.2 | transitive | `56a02f1f4cd1a2d96303c0144c93bd6d909eea6bee6bf5a0e0b685edbd4c47ab` |
| markdown | 7.4.0 | direct main | `da4d5fb01371422ff394014df98687f37f6c1378ee7bbee858050bd3edb222f5` |
| sqlite3 | 3.9.4 | direct main | `6739b101e64a0e7c882e64aae4bbba985a655a59cbb0fac7d67765e29ae35e24` |
| stack_trace | 1.12.2 | transitive | `277654b3034d17ac6f9f1cb5595db011b1d5d41e8806866db28e0abaa101c490` |
| stream_channel | 2.1.4 | transitive | `969e04c80b8bcdf826f8f16579c7b14d780458bd97f56d107d3950fdbeef059d` |
| string_scanner | 1.4.1 | transitive | `921cd31725b72fe181906c6a94d987c78e3b98c2e205b397ea399d4054872b43` |
| sync_http | 0.3.1 | transitive | `7f0cd72eca000d2e026bcd6f990b81d0ca06022ef4e32fb257b30d3d1014a961` |
| term_glyph | 1.2.2 | transitive | `7f554798625ea768a7518313e58f83891c7f5024f88e46e7182a4558850a4b8e` |
| test_api | 0.7.12 | transitive | `2a122cbe059f8b610d3a5415f42e255b6c17b1f21eee1d960f31080237fb4f11` |
| timezone | 0.11.2 | direct main | `9f4e5a1a0e4fef7dd3424842c0575db01bfb7a11730e8d55753fcd5c5c98767b` |
| typed_data | 1.4.0 | transitive | `f9049c039ebfeb4cf7a7104a675823cd72dba8297f264b6637062516699fa006` |
| url_launcher | 6.3.3 | direct main | `e8cc955c97e06df9879140a1fe301f3d493f01b7c62dec7f46834be31d7e9fda` |
| url_launcher_android | 6.3.33 | transitive | `611e87fb320b70d1dd721dc46af89c98aceccea9b31fde49e084591414e0c610` |
| url_launcher_ios | 6.4.2 | transitive | `8faa1aab294f1ab4040b43660c887b0418d5fa4f0cffef76a484e6aa1092eb4a` |
| url_launcher_linux | 3.2.3 | transitive | `10f86fef4c2c43563fa6c211ff9cf757adf4d3ab762c56bd430664a947d70cd0` |
| url_launcher_macos | 3.2.6 | transitive | `5e835a3b869c2d70325349c81c5a45c28e20791265b67b2669da6b08c5cd5201` |
| url_launcher_platform_interface | 2.3.2 | transitive | `552f8a1e663569be95a8190206a38187b531910283c3e982193e4f2733f01029` |
| url_launcher_web | 2.4.3 | transitive | `85c81589622fbc87c1c683aaea164d3604a7777495a79d91e39ffcdec39ddb34` |
| url_launcher_windows | 3.1.6 | transitive | `6c5ad3f22cd4c38e089b81963b3cd7bb83b111b2df5dce008bb066162f42e429` |
| uuid | 4.7.0 | direct main | `83dbef912bd344d484f1fabbde8e38e83c81b1a78d77f15d22017325e12ba013` |
| vector_math | 2.4.0 | transitive | `1d774bbdf6b72a0b12122fc1560c9c2d2a67db5a4a4cc2bd8a5c990ab20e3188` |
| vm_service | 15.3.0 | transitive | `5f37239c4851efcef929cea7824e76df7f2f0970aef85d66bbc430afa40e72f0` |
| web | 1.1.1 | transitive | `868d88a33d8a87b18ffc05f9f030ba328ffefba92d6c127917a2ba740f9cfe4a` |
| webdriver | 3.2.0 | transitive | `28b82ec894fed45dd71c23ba62d1af973ed97dd59a4f5790a4d38b0b13e5657e` |
| xdg_directories | 1.1.0 | transitive | `7a3f37b05d989967cdddcbb571f1ea834867ae2faa29725fd085180e0883aa15` |
| yaml | 3.1.4 | transitive | `f67cdd8e07d3c6329146aaef1ba043542b3134c12489f553ca9a7435d1068aea` |

Inventory anchor hashes: `pubspec.lock` SHA-256 `15c472203a380705001c26a759d0e47c255ad0ebfb86d8cec80f4560a28852c8`; setup-Flutter action SHA-256 `d0b94d3f1eea9e4cc260eeabe008df39ef2aab9290fd29fb895481dca5896c22`.


## Flatpak AppStream packaging tools — 2026-10-11

The household authorized complete AppStream metadata/catalogs and sandbox-private profile defaults for the next preview. These changes introduce host build tooling only, with no Flutter/native application or GNOME runtime upgrade. The existing Ubuntu24.04 workflow installs `appstream`, `appstream-compose`, `libappstream5` and `libappstream-compose0`, each pinned to `1.0.2-1build6`, using normal authenticated apt and `--no-install-recommends`. No new ffmpeg/optipng recommendation is pulled in. The four official amd64 deb hashes, corresponding upstream source/debian packaging archives, native payloads and exact install hooks are bound in the [bounded review evidence](../evidence/flatpak-2026.10.4-rc.2/README.md) and its manifest. The AppStream upstream/debian tar hashes match the official source descriptor. Archive signatures were not verified locally; CI uses apt's authenticated Ubuntu repositories.

The new native tools are `appstreamcli` and its `appstreamcli-compose` delegate, plus `libappstream.so.5` and `libappstream-compose.so.0`. Exact package control files declare host libc/GLib/GIO, curl-GnuTLS, XML2/XMLB, YAML, systemd, Zstd, Snowball stemming, Cairo, FreeType/fontconfig, GdkPixbuf, Pango and librsvg. These are distro host tooling dependencies; none are copied into the application payload. The additional execution closure `libxmlb2=0.3.18-1` and `libstemmer0d=2.2.0-4build1` is explicitly pinned in the same tooling step and was fetched from the official Noble index, byte-verified, extracted, and its official source/debian build rules reviewed. Both library packages have only ldconfig triggers. Other OS rendering/compression/crypto libraries are the existing execution environment, not an app dependency update. The candidate log must retain the actual installed tool versions and successful composition; a pinned package no longer available causes a gated build failure, rather than accepting an unaudited version.

`appstream` maintainer scripts refresh distro OS metadata caches, handle an obsolete conffile and clean obsolete AppStream cache paths only for historical upgrade/purge cases. `appstream-compose` has no maintainer scripts; its two native libraries only trigger ldconfig. Source review covers CLI delegation, metadata/XML parsing, catalog serialization, local SVG rasterization and optional image/media subprocess paths. Validation and composition both use `--no-net`. No screenshot/video media is supplied or hosted; optional ffmpeg is unused. PNG optimization is optional when an already-installed optipng exists. No installation hooks run locally; actual audited extracted tools successfully validate and compose the shipped metainfo/desktop/SVG into the catalog and five icons.

Primary references: [Flatpak metadata and composition conventions](https://docs.flatpak.org/en/latest/conventions.html), [Ubuntu Noble appstream package/source](https://packages.ubuntu.com/noble/appstream), [Ubuntu composer package and SHA256](https://packages.ubuntu.com/noble/amd64/appstream-compose/download). Independent packaging review and actual full-candidate installed catalog/profile/lifecycle checks remain required before release acceptance.


### AppStream acquisition correction after candidate 38119736399

The preceding host-install policy is historical and superseded by this bounded correction. The actual Linux job114411832002 at source `d38ec4e29ae63dd1ed0925093ae41f0514d38912` failed before Flutter setup: the audited `libxmlb2=0.3.18-1` pin would downgrade the newer runner library and remove `fwupd`. Apt correctly rejected the plan with exit100 because downgrades were not allowed. The complete original audit/manifest/source review remains unchanged; no unaudited version is accepted to get past the failure.

`packaging/linux/prepare_appstream_tools.py` downloads only the same six allowlisted official Ubuntu amd64 packages recorded in the unchanged audit manifest, verifies exact size and SHA256 for all packages before reading/extracting any, checks package name/version/architecture, then uses unprivileged `dpkg-deb --extract` under `RUNNER_TEMP`. This unpacks package data only; no maintainer scripts, triggers, host installs, downgrades or removals execute. It publishes one `appstreamcli` wrapper through `GITHUB_PATH`; only the exact tool child receives its extracted `LD_LIBRARY_PATH`. The wrapper invokes the audited internal composer directly for `compose`, matching the reviewed CLI's delegation. Host AppStream/libxmlb/fwupd and the app/runtime library environment stay intact.

The receipt records the unchanged package URLs/hashes, actual AppStream1.0.2 runtime and ELF dependencies; each AppStream/XMLB/Snowball dependency must resolve to the extracted closure before CLI acceptance. The bundle build prints this receipt instead of claiming installed host-library versions match the tools. No app, sandbox permissions, runtime version, storage/metadata source, signing or publication policy changes are introduced. [Failure attribution, tests-first correction and evidence](../evidence/flatpak-2026.10.4-rc.2/tool-acquisition-correction/README.md) distinguish local extracted-tool checks from the still-required new combined candidate and installed Flatpak lifecycle gates.

## Selective serde_json patch — 2026-10-12 (merged; superseded by 1.0.157, 2026-12-07)

Production native serde_json1.0.151→1.0.154 has exact archive/VCS/signature/runtime-source/build-hook/license and resolved-feature review. Only its lock version/checksum and notice identifiers change; all46 other package records/edges/checksums remain unchanged, especially base64=0.22.1. base640.23.1 stays held for its new default unsafe SIMD and API changes. Defaults/std only are active; optional preserve_order/foldhash/arbitrary_precision/raw_value changes are excluded. No material user-facing or canonical-data change is identified. [Source audit and focused validation](../evidence/dependency-serde-json-2026-10-12/README.md) record actual Rust/native/parser/stable-v3/text/Undo/compatibility passes and required-CI boundary. Current advisory data identifies inherited informational smallstr unmaintained debt through Yrs, with owner/revisit/exit recorded there; no serde_json advisory or additional dependency update is included. Draft proposal only; no merge, publication, admission/signing policy change or production data operation.

## Crypto 3.0.8 — 2026-11-15

PR15's exact pub archive SHA-256 is
`e3626ae6270383c9e3a549f34c9e4cd26c09ae6a9adaab2bf4737a00340efdc4`,
matching pub.dev metadata and the lock pin; repository remains dart-lang/core.
Review against 3.0.7 covers all changed runtime source: ByteConversionSink
conversion, addSlice/HMAC finalization fix, in-place hash padding, MD5 round
unrolling, SHA256 eight-round unrolling, SHA512 unsigned shifts and inline/bounds
optimizations. The SHA constants and digest semantics remain unchanged. No native
payloads, hooks, new process/network/file access or runtime dependencies are added;
unused typed_data is dropped upstream. SDK floor remains ^3.4.0. Added upstream
Wycheproof/test-fetch tooling is development-only and is not run by application
resolution. Only crypto's direct constraint and lock entry change; no transitive
lock entries change. Frozen historical hash/replay fixtures remain unchanged.
Local validation and remaining release gates are recorded in this release's
evidence rather than treating source review as release acceptance.

## SQLite3 3.9.1 and setup-java 6.2.0 — 2026-11-15

PR17 (sqlite3 3.9.0) was closed upstream, superseded by PR20 (3.9.1).
The reviewed exact pub3.9.1 archive hash is
`8765980411f9b6733534efe9d014fad0750fa649590598772c04692deb34886b`.
All pub files match tag f144d1c56b22d5772d164c7c3f20eb1df482fcf3. Runtime
dependencies and SDK floor are unchanged; the hook now closes HTTP clients and
rejects non200 downloads, retaining origin/hash/cache verification. Optional
tracing and interrupt FFI APIs are not adopted. All five shipped native assets
were individually downloaded, hash-checked against package pins and GitHub
digests, and inspected for ABI/imports/exports/options. They remain plain SQLite
3.54.1, source id555e07ef33f69a0957d24d8e555b702464a131d6f1607f4c3c1e4551e8e6ca76;
the ARM32 fix is retained. Exact Linux old/new execution confirms identical
engine and compile options. Native bytes change to retain tracing symbols:
re-register reference dependency/native pins before qualifying. No schema change.

PR16 setup-java6.2.0 moves all four SHA pins to
`77dd5b2ce225ea11469928ac317850245a74ae78`, retaining Node24 and Temurin21.
Reviewed exact TypeScript/entry points and live shipped JS chunks, plus every
changed production npm archive verified against committed integrity. Optional
Maven mirrors, Corretto/Liberica resolution do not change retained configuration.
Cache6.3.0, Undici6.29.1 and XML parser5.11.2 fixes and Azure graph changes
introduce no install hooks or new standalone native payloads. Embedded CRC64
WASM is byte-identical. Azure storage-blob downgrades12.33 to12.31 and drops
Node26 workarounds: revisit before changing the action runtime from24.
Clearance covers prebundled action usage only, not npm install or rebuild.
Hosted exact-pin Android validation remains a release gate. Held AGP/Gradle
PR1/2 are unchanged. Source review is not all-platform release acceptance.

## setup-java 6.3.0 — 2026-11-23

PR21 moves all four SHA pins from 6.2.0 to
`d1374f8ac74474200d16ef8ecee22c7ae7a51880` (the `v6.3.0` tag commit), retaining
Node24 and Temurin21. Five upstream commits: the Java problem matcher now defaults
off (`problem-matcher: false`; only PR annotations change, build failures still
fail), architecture inputs are validated against a fixed token pattern, Microsoft
OpenJDK 25.0.5.0.2 and JetBrains hotfix selection (neither distribution is used
here), and fast-xml-parser 5.12.0 / fast-xml-builder 1.3.1 / strnum 2.5.1 /
is-unsafe 2.0.3. Reviewed exact tag tarballs: the shipped `dist/cleanup/230` chunk
is the former `80` cache/Azure bundle renumbered, differing only by those XML
package fixes (negative-zero string handling); `dist/setup/772` is the renumbered
Microsoft installer. No new child-process, network or eval use in changed shipped
code; no install hooks. The Temurin path is unchanged. Clearance covers
prebundled action usage only. Hosted exact-pin Android validation remains a
release gate.

## serde_json 1.0.157 and Kotlin 2.5.0 Android tuple — 2026-12-07

Branch `vex/deps-20261207` from main `545c7b43`; into the next release, no separate RC.

- serde_json 1.0.154→1.0.157 (RUSTSEC-2026-0649/0650: RawValue-from-Map validation skip and stack-depth bypass via the `$serde_json::private::RawValue` key). Reach is low: the bridge parses only requests from the app's own Dart layer, uses no RawValue, and user text arrives as string values, not keys. `cargo update -p serde_json --precise 1.0.157` with Rust1.99.0 changes only that lock record and checksum (`debc07d7…`, matching the downloaded crates.io archive); the other 46 records are unchanged. VCS stamp `fb0e0849` is the official signed "Release 1.0.157" commit that tag v1.0.157 points to. Source diff: parser fixes in `de.rs`/`read.rs`/`raw.rs` (a raw-value skip path behind the disabled `raw_value` feature, nested-RawValue rejection), error codes, number/value adjustments. `build.rs` now also writes two version-suffixed private-module files into `OUT_DIR` (no network, no other file access). License texts are byte-identical; notices change only the id/version/checksum lines.
- Android: KGP2.4.20→2.5.0, AGP9.2.1→9.4.1 (Dependabot #1), Gradle wrapper9.4.1→9.8.1 with the official checksum (#2 proposed 9.8.0). Kotlin2.5.0's documented matrix covers Gradle8.14–9.8.1 and AGP8.8.2–9.4.1, so the tuple is fully supported and the hold on #1/#2 is lifted. Gradle9.8.1 also fixes the three advisories noted in [ADR0020](decisions/0020-build-dependency-repository-routing.md). The repository policy now requires Gradle9.8.1; its reflection target (`PluginArtifactRepository.delegate`) is unchanged in 9.8.1. Flutter3.47.5's `gradle_utils` known maximums (AGP9.2, Gradle9.3.1, KGP2.4.0) are older; as before, this is not a build error. The Flutter included build keeps its own older Kotlin/AGP scopes.
- Local checks (Bender, pinned Flutter3.47.5, JDK21): text_engine `cargo test --locked` 7/7, notice-graph checks 4/4, native gate and repository-policy tool tests; full `flutter test` against the rebuilt production Linux library (1953 passed); `flutter build apk --debug` with the policy installed in a fresh Gradle home succeeds and resolves AGP9.4.1/KGP2.5.0 on Gradle9.8.1; `native_build_gates.py verify_payload --platform android` passes on that APK. Hosted CI is the next gate; the signed release build and Android runtime checks run with the release that includes this branch.

## sqlite3 3.9.3 and uuid 4.7.0 — 2026-12-22

PR23 (sqlite3 3.9.1 → 3.9.3) and PR24 (uuid 4.6.0 → 4.7.0), resolved with the
pinned Flutter so that only these two lock entries change (Dependabot's own
lock also moved `test_api`, `vector_math` and added `listen` for a newer SDK).

- sqlite3 3.9.2/3.9.3 for this app: native finalizers are detached before a
  statement or database is closed (an isolate killed in between closed it
  twice), and a NUL in SQL no longer hangs `prepare`. The rest is hook build
  flags, SQLCipher, web and `jsonb`, none used here.
- Assets, downloaded and hash-checked against the package pins and GitHub's
  digests: Linux x64 is byte-identical to 3.9.1's
  (`0a65852703763619a7a34633b4959b3b86c4103804a4dfe4e8b27b5de1c0647b`), so the
  reference host's library pin stays. arm Android `f7dc0c16…`, arm64 Android
  `e4355d77…`, x64 Android `e34495f9…` and x64 Windows `61c94505…` are new
  builds of the same SQLite 3.54.1 (source id `555e07ef…`). On Android the
  compile options are the same, 98
  functions are exported instead of 333, a SONAME is set, and the 16 KiB
  segment alignment stays. The app opens SQLite only through the package.
- uuid: hex parsing and formatting without regular expressions, stricter
  `parseHexToBytes`; the v7 generator is not used.
- No schema or format change.

## Flutter 3.47.9, sqlite3 3.9.4 and path_provider 2.1.7 — 2026-12-28

- **Flutter 3.47.5 → 3.47.9 (Dart 3.13.4 → 3.13.7)**, revision
  `c197ca5199e9ee5661e865596c9c07294dfab51c`. Reason: GHSA-frr6-h895-5pxp. Dart's
  TLS on Android and Windows accepted certificates from compromised eMudhra
  intermediates (Linux only with a stale CA bundle); the catalogue's HTTPS
  requests (`lib/media/catalog/catalog_http.dart`) use it. Fixed from 3.47.8.
  In the framework only text-selection and context-menu widgets change, plus a
  Windows message-loop fix in the engine.
- The forked date picker's upstream file is byte-identical in 3.47.5 and 3.47.9,
  so there is nothing to port; the baseline names the new revision.
- **sqlite3 3.9.3 → 3.9.4 (PR26):** SQLite 3.54.1 → 3.55.0 (source id
  `c63252be…`), download retries in the hook, and options for source builds and
  SQLCipher that are not used here. All five shipped assets, downloaded and
  hashed, equal both the package pins and GitHub's digests: Linux x64
  `502460c7…`, arm Android `1be2ea5d…`, arm64 Android `f57d0fe6…`, x64 Android
  `283bbab5…`, x64 Windows `40ac671f…`. The Linux build exports the same 98
  symbols; its only changed compile option is `MAX_MMAP_SIZE`, and the app does
  not use mmap. The Android libraries keep 98 exports, the SONAME and 16 KiB
  segment alignment.
- **path_provider 2.1.6 → 2.1.7 (PR25):** `lib/` is identical; only SDK
  constraints and the example change.
- Both were resolved with the pinned Flutter, so only these two lock entries and
  the lock's SDK floor (Dart 3.13, Flutter 3.47) change. Dependabot's own lock
  came from another Flutter and fails `pub get --enforce-lockfile`.
- No schema or history-format change.

## Gradle 9.9.4 — 2026-12-28

Gradle wrapper 9.8.1 → 9.9.4 with the official checksum (`69da9326…`), because of
GHSA-586q-8676-p43g (code injection through Kotlin DSL plugin accessors; the
Flutter included build applies `kotlin-dsl` with a precompiled script plugin) and
GHSA-882j-w269-vr32.

- **Outside Kotlin's documented range:** Kotlin 2.5.0 lists Gradle up to 9.8.1.
  Accepted because the builds pass, not because the tuple is supported. If a
  later Android build fails in the Kotlin plugin, look here first; going back
  means the wrapper, its checksum and the policy's version check together.
- The [repository policy](decisions/0020-build-dependency-repository-routing.md)
  now requires 9.9.4. Its reflection target,
  `PluginArtifactRepository.delegate`, still works there: with the policy
  installed in a fresh Gradle home the build resolves and completes, and the
  policy fails closed when that field is missing.
- AGP 9.4.1 and Kotlin 2.5.0 are unchanged.
