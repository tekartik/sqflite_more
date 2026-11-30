# exp1: one demo database, every sqflite implementation

A small todo app (lists and their tasks) written once and run on every
sqflite implementation, plus a scenario tool checking it end to end,
including hot restart and restart with a write transaction in progress.

## Layout

| Package | Content | Platforms |
|---|---|---|
| [exp1_common](exp1_common) | database, UI, widget ids, scenario hooks | - |
| [exp1_sqflite](exp1_sqflite) | `sqflite` plugin | Android, iOS, macOS |
| [exp1_sqflite_ffi](exp1_sqflite_ffi) | `sqflite_ffi` (SQLite bundled by `package:sqlite3`) | Android, iOS, macOS, Linux, Windows |
| [exp1_web](exp1_web) | `sqflite_common_ffi_web` (SQLite wasm in a shared worker, IndexedDB); `lib/main_opfs.dart`: `databaseFactoryFfiWebOpfs` (a dedicated worker, OPFS, sqflite_common_ffi_web 1.3.0), the `web_opfs` variant of the scenario tool | web |
| [exp1_app](exp1_app) | merged: the plugin when supported (Android, iOS, macOS), `sqflite_ffi` on Linux and Windows, `sqflite_common_ffi_web` on the web | all |
| [exp1_support](exp1_support) | scenario tool: the exp1 variants, driver and scenarios, on the shared tooling of [tekartik_flutter_driver_build](https://github.com/tekartik/app_build.dart/tree/main/packages/flutter_driver_build) | host |

Each app is a `main.dart` choosing a `DatabaseFactory` and calling
`runExp1App()`. The common code never uses the global `databaseFactory`; the
factory is passed explicitly, so having both the `sqflite` and `sqflite_ffi`
plugins in the merged app is not a problem.

## Database

Two tables and two views ([exp1_schema.dart](exp1_common/lib/src/db/exp1_schema.dart)):

- `TodoList (id, name, created)`
- `Task (id, list_id → TodoList ON DELETE CASCADE, title, done, created)`
- `TodoListView`: lists with `task_count` and `done_count` (LEFT JOIN + GROUP BY)
- `TaskView`: tasks with their `list_name`

The views hold the joins and aggregates once, so the app code
([exp1_db.dart](exp1_common/lib/src/db/exp1_db.dart)) has no raw SQL:

- reads use `query()` on the views (`db.query('TodoListView', orderBy: ...)`);
- writes use `insert()`, `update()` and `delete()` on the tables. Deleting a
  list deletes its tasks (`PRAGMA foreign_keys = ON` in `onConfigure`).

## Run an app

Platform folders are not checked in. Create the ones you need, then run:

```bash
cd exp1_app
flutter create --org com.tekartik.exp1 --platforms linux,android,web .
# web only: SQLite wasm binary and the sqflite shared worker
dart run sqflite_common_ffi_web:setup
flutter run -d linux
```

The scenario tool does this for you (`flutter create` the first time, then
the web setup). It runs the web setup at each web run: the setup rebuilds the
worker when the version of `sqflite_common_ffi_web` changed and copies a cached
build otherwise. After changing `sqflite_common_ffi_web` or
`sqflite_common_ffi` without a new version, run
`dart run sqflite_common_ffi_web:setup --force` in `exp1_web` and `exp1_app`
to test the new worker.

The lists page menu has two dev actions: *Reset demo database* and *Hold a
write transaction*. The second inserts a task in a transaction that never
ends, so the database stays locked until the app is hot restarted or
restarted.

## Scenario tool

```bash
cd exp1_support
# variants, scenarios and connected devices
dart run tool/scenario_run.dart --list
# all scenarios of the merged app on the host desktop
dart run tool/scenario_run.dart
# every variant supported by a device
dart run tool/scenario_run.dart -v all -d emulator-5554
# chosen scenarios, with the flutter run and app output
dart run tool/scenario_run.dart -v web -d chrome -s crud,restart --verbose
# the web variants in Chrome (extra arguments go to scenario_run.dart)
dart run tool/scenario_run_web.dart
dart run tool/scenario_run_opfs_web.dart -s crud
# two windows of one Chrome, on the desktop to watch them
dart run tool/scenario_run_web.dart -s two-tabs --chrome visible
# another port when the one of the variant is in use (another run)
dart run tool/scenario_run_web.dart --web-port 8771
```

How it works (the launch, the driver connections, the web tabs and the
command line are those of `tekartik_flutter_driver_build`; exp1_support
holds what is specific to the apps):

- The app is launched in debug with `flutter run --machine -d <device>
  --dart-define=EXP1_DRIVER=true`. The daemon protocol (stdin/stdout JSON)
  gives the VM service uri, and handles hot reload and hot restart
  (`app.restart`, `fullRestart` false or true) and stop (`app.stop`).
- With `EXP1_DRIVER`, the app enables the flutter_driver extension
  ([exp1_setup.dart](exp1_common/lib/src/app/exp1_setup.dart)). The tool
  connects to the `main` isolate (the sqflite_ffi isolate is another one)
  and drives the UI through widget ids.
- Every widget used by a scenario is wrapped in `Exp1Id`
  ([exp1_id.dart](exp1_common/lib/src/ui/exp1_id.dart)). The id is a
  `ValueKey` (flutter_driver `find.byValueKey`) and a `Semantics.identifier`:
  the Android `resource-id` for uiautomator, `flt-semantics-identifier` on
  the web, `accessibilityIdentifier` on iOS. Ids are listed in
  [exp1_ids.dart](exp1_common/lib/src/exp1_ids.dart). That file is pure
  Dart, shared with the tool through `package:sqflite_exp1_common/exp1_shared.dart`.
- Checks read the database through `requestData('state')`: lists, counts
  from the views, and tasks, as JSON.
- On a failure, a screenshot is saved in `.local/scenario_failures/` (not on
  the web, where the driver has no screenshot; `two-tabs` saves one per tab).
- `two-tabs` does not use `flutter run`, which debugs a single tab in its own
  Chrome profile: the tool builds the web app (`flutter build web --profile`,
  driver extension enabled), serves it on a free port and opens it in two
  windows of one Chrome (`FlutterWebTabs`: `--chrome headless`, `virtual` or
  `visible`). Each window is driven by flutter_driver through the DevTools
  protocol (`CdpFlutterDriver`): on the web the driver extension answers `window.$flutterDriver(command)`
  in `window.$flutterDriverResult`, no VM service needed.
- The tabs of the web app tell each other about their writes (a
  `BroadcastChannel`,
  [exp1_tab_changes_web.dart](exp1_common/lib/src/app/exp1_tab_changes_web.dart)):
  sqflite has no change notification between tabs, each tab reads again
  when told.

Scenarios:

| Scenario | Steps | Checks |
|---|---|---|
| `crud` | reset, add a list, add two tasks, toggle one, delete the list | counts from the views, cascade delete |
| `hot-reload` | reset, add a list, open it, hot reload, add a task | still on the tasks page (the Dart state is kept), database writable through the connection opened before |
| `hot-restart` | reset, add a list, hold a write transaction, hot restart | list kept, held task rolled back, database writable |
| `restart` | reset, add a list, hold a write transaction, stop and launch | list persisted, held task rolled back, database writable |
| `two-tabs` (web) | two windows of one Chrome: A adds a list, B adds a task to it, A marks it done, B deletes the list | each change is read in the other window, and shown there without any action |
| `two-tabs` (web_opfs) | A opens the database, B opens the app, A leaves, B loads again | B is refused while A has the database (`NoModificationAllowedError`), then opens it with the data of A |

Gotchas found on the way:

- flutter_driver `find.pageBack()` and `find.byTooltip()` only match the
  `flutter/material` widgets, not the `material_ui` ones: the tasks page
  back button has its own id.
- On the web, IndexedDB is per origin, port included. The tool launches the
  web apps on a fixed port (`--web-port`, 8761 for web, 8762 for web_opfs,
  8764 for merged; OPFS is per origin too);
  with the default random port, the data is lost at each launch.
- The `app.debugPort` event comes after `app.started` on the web.
- Two runs of a web variant at once (a second terminal, the IDE) fight for
  its port: `flutter run` exits with "Address already in use". They also
  share the Chrome profile Flutter keeps per project
  (`.dart_tool/chrome-device`), which `restart` relies on: one run at a
  time per app, `--web-port` only spares the port.
- A window in the background does not draw (no animation frame): the two
  tabs of `two-tabs` are two windows, and Chrome is started without
  background throttling.

## Results

2026-10-22, Flutter 3.47.6, Linux host, Android emulator (API 36), Chrome:

| Variant | Device | crud | hot-restart | restart |
|---|---|---|---|---|
| sqflite | Android | PASS | PASS | PASS |
| sqflite_ffi | Android | PASS | PASS | PASS |
| sqflite_ffi | Linux | PASS | PASS | PASS |
| web | Chrome | PASS | **FAIL** | PASS |
| merged | Android (plugin) | PASS | PASS | PASS |
| merged | Linux (ffi) | PASS | PASS | PASS |
| merged | Chrome (web) | PASS | **FAIL** | PASS |

2026-11-30, Flutter 3.50.1, Chrome 157, sqflite_common_ffi_web 1.3.1-wip
(the web variants, all five scenarios):

| Variant | crud | hot-reload | hot-restart | restart | two-tabs |
|---|---|---|---|---|---|
| web | PASS | PASS | PASS | PASS | PASS |
| web_opfs | PASS | PASS | PASS | PASS | PASS |

The hot restart released the held transaction everywhere except on the web,
until sqflite_common_ffi_web 1.3.1:

- **sqflite plugin:** the native connection survives the hot restart, and
  opening the single instance database again rolls back the active
  transaction (`rollbackActiveTransactionOnOpen`, on by default in debug).
- **sqflite_ffi:** the hot restart shuts down the isolate group, and the
  native finalizer of `package:sqlite3` closes the connection, which rolls
  back the transaction.
- **sqflite_common_ffi_web:** the shared worker outlives the page and keeps
  the transaction open. After the hot restart, opening the database never
  completes until every tab of the site is closed. A hot restart without an open
  transaction works, data included. Same with OPFS (`web_opfs`): its
  dedicated worker is kept across hot restarts and keeps the transaction.
  Fixed in 1.3.1: each call names its page and the run of its Dart code,
  and the worker answers `recoveredInTransaction` when the page that
  started the transaction opens the database again from a new run (a hot
  restart), so sqflite_common rolls it back as it does with the plugin.
  Another tab still waits for the transaction.
