# Approved stack

See [ADR 0001](decisions/0001-client-and-storage.md). Flutter/Dart, SQLite, canonical JSONL logs and native folder adapters remain the application stack. [ADR 0010](decisions/0010-collaborative-text-adoption.md) authorizes a narrow Yrs/Rust bridge for collaborative task text; it shipped in stable 2026.10.2 (build 53). Domain commands and SQLite stay in Dart. Food inventory ([ADR0014](decisions/0014-food-inventory.md)) is the second domain module; add further domains only when the household asks for them.

The headless agent CLI (`tandemlog-cli`, [agent interface](agent-interface.md)) is plain Dart built with `dart build cli` (native assets for SQLite) and loads the app's own text library by explicit path; it ships inside the Flatpak and the Windows installer/ZIP, not separately.

Current toolchain: Flutter 3.47.5 / Dart 3.13.4, pinned dependencies in `pubspec.lock`. SQLite uses the maintained `sqlite3` native-assets package rather than its retired companion library package. Android uses a Kotlin MethodChannel for document-tree permissions and file operations; desktop uses Dart files plus the Flutter team's file selector.

## Storage and runtime constraints

Android SAF provides URI capabilities, not paths. Retain the granted tree permission and enumerate child documents anew on each access. Keep SQLite and writer identity private, disable Android app backup of identity, and fail visibly on permission or provider failures. [Android SAF](https://developer.android.com/training/data-storage/shared/documents-files).

The app does not control BasicSync or any other sync provider. Select a local folder both apps can access. Verify provider-specific append/durability and replacement behavior. [Syncthing's replacement behavior](https://docs.syncthing.net/users/syncing.html) and the closed [September 2026 Android report](https://github.com/syncthing/syncthing/issues/10887) motivate tests; they do not establish that tree grants universally fail or succeed.

Native Windows builds require a Windows host with Visual Studio C++ desktop tools; run the same integration suite there and record actual Windows workflows. [Flutter Windows setup](https://docs.flutter.dev/platform-integration/windows/setup). Linux builds require Clang/CMake/Ninja/GTK development libraries. Android builds require SDK/NDK/JDK; emulator acceleration availability is environment-dependent.

Web is not an implemented target. Do not spend effort on OPFS or web folder synchronization to avoid native QA. Current capability, measurements and commands belong in [status](status.md) and [runtime QA](runtime-qa.md).
