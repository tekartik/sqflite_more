import 'package:sqflite_exp1_common/exp1_shared.dart';
import 'package:sqflite_exp1_support/src/exp1_driver.dart';
import 'package:sqflite_exp1_support/src/exp1_variants.dart';
import 'package:tekartik_flutter_driver_build/flutter_driver_build.dart';

/// The app of an exp1 variant on a device (`flutter run --machine` and
/// flutter_driver), restarted by the scenarios.
class Exp1Session extends FlutterScenarioSession {
  Exp1Driver? _driver;

  /// Session of [variant] on [device], not launched yet.
  Exp1Session(
    Exp1Variant super.variant,
    super.device,
    FlutterScenarioOptions options,
  ) : super(
        options: options,
        // The app enables its flutter_driver extension.
        dartDefines: const ['EXP1_DRIVER=true'],
      );

  @override
  Exp1Variant get variant => super.variant as Exp1Variant;

  /// The driver of the running app.
  Exp1Driver get driver => _driver ?? (throw StateError('not launched'));

  @override
  Future<void> onConnected() async {
    _driver = Exp1Driver.of(flutterDriver);
    var state = await driver.waitReady();
    step('connected: ${state.implementation}, ${state.path}');
  }
}

/// A scenario of the exp1 apps.
typedef Exp1Scenario = FlutterScenario<Exp1Session>;

/// The exp1 driver of a web tab.
extension Exp1WebTabExt on FlutterWebTab {
  /// Drives the app of the tab.
  Exp1Driver get exp1 => Exp1Driver.of(driver);
}

/// Lists and tasks through the UI, counts through the views.
class Exp1CrudScenario extends Exp1Scenario {
  @override
  String get name => 'crud';

  @override
  String get description =>
      'reset, add a list and tasks, toggle, delete (counts read from the views)';

  @override
  Future<void> run(Exp1Session session) async {
    var driver = session.driver;
    var state = await driver.reset();
    var groceries = state.list('Groceries')!;
    session.check(
      groceries.taskCount == 3 && groceries.doneCount == 1,
      'demo data: $groceries',
    );
    const name = 'Scenario list';
    await driver.addList(name);
    await driver.openList(name);
    await driver.addTask(name, 'First');
    await driver.addTask(name, 'Second');
    await driver.toggleTask(name, 'First');
    var list = (await driver.state()).list(name)!;
    session.check(
      list.taskCount == 2 && list.doneCount == 1,
      'list counts: $list',
    );
    await driver.deleteCurrentList(name);
    state = await driver.state();
    session.check(
      state.list(name) == null && state.lists.length == exp1DemoData.length,
      'list deleted with its tasks: ${state.lists}',
    );
  }
}

/// Checks after a restart or a hot restart while a transaction was held.
Future<void> _checkAfterHeldRestart(Exp1Session session, String name) async {
  var driver = session.driver;
  var state = await driver.state();
  session.check(!state.held, 'no transaction held after the restart');
  session.check(state.list(name) != null, 'list $name still there');
  session.check(
    !state.taskTitles.contains(exp1HeldTaskTitle),
    'held transaction rolled back',
  );
  // The database must be writable.
  await driver.openList(name);
  await driver.addTask(name, 'Written after restart');
  await driver.back();
  await driver.waitFor(Exp1Ids.addList);
  session.check(true, 'database writable');
}

/// The app and its database after a hot reload.
class Exp1HotReloadScenario extends Exp1Scenario {
  @override
  String get name => 'hot-reload';

  @override
  String get description =>
      'add a list, open it, hot reload: the page shown and the open '
      'database are kept, the database writable';

  @override
  Future<void> run(Exp1Session session) async {
    const name = 'Before hot reload';
    var driver = session.driver;
    await driver.reset();
    await driver.addList(name);
    await driver.openList(name);
    await session.hotReload();
    // A hot restart would show the lists page again.
    await driver.waitFor(Exp1Ids.addTask);
    session.check(true, 'still on the tasks page of $name');
    // The task is written through the database opened before the reload.
    await driver.addTask(name, 'Written after hot reload');
    await driver.back();
    await driver.waitFor(Exp1Ids.addList);
    var list = (await driver.state()).list(name);
    session.check(
      list != null && list.taskCount == 1,
      'list kept, database writable: $list',
    );
  }
}

/// Data and write lock after a hot restart.
class Exp1HotRestartScenario extends Exp1Scenario {
  @override
  String get name => 'hot-restart';

  @override
  String get description =>
      'add a list, hold a write transaction, hot restart: the list is kept, '
      'the transaction rolled back, the database writable';

  @override
  Future<void> run(Exp1Session session) async {
    const name = 'Before hot restart';
    await session.driver.reset();
    await session.driver.addList(name);
    await session.driver.holdTransaction();
    session.step('write transaction held');
    await session.hotRestart();
    await _checkAfterHeldRestart(session, name);
  }
}

/// Data and write lock after a restart of the app.
class Exp1RestartScenario extends Exp1Scenario {
  @override
  String get name => 'restart';

  @override
  String get description =>
      'add a list, hold a write transaction, stop and launch the app: the '
      'list is persisted, the transaction rolled back, the database writable';

  @override
  Future<void> run(Exp1Session session) async {
    const name = 'Before restart';
    await session.driver.reset();
    await session.driver.addList(name);
    await session.driver.holdTransaction();
    session.step('write transaction held');
    await session.restart();
    await _checkAfterHeldRestart(session, name);
  }
}

/// Two tabs of one browser on the same database.
class Exp1TwoTabsScenario extends Exp1Scenario {
  @override
  String get name => 'two-tabs';

  @override
  String get description =>
      'web: two windows of one Chrome on the same database, a change made '
      'in one is seen in the other (OPFS: one tab at a time, the second '
      'opens the database once the first has left)';

  @override
  bool get needsApp => false;

  @override
  bool supports(String platform) => platform == 'web';

  @override
  Future<void> run(Exp1Session session) async {
    var variant = session.variant;
    var tabs = await session.startWebTabs();
    try {
      var a = await tabs.openTab('A');
      var state = await a.exp1.waitReady();
      session.step('tab A: ${state.implementation}, ${state.path}');
      if (variant.oneTabAtATime) {
        await _oneTabAtATime(session, tabs, a);
      } else {
        await _sharedDatabase(session, tabs, a);
      }
    } catch (_) {
      for (var path in await tabs.saveScreenshots(
        session.options.failuresDir,
        '${variant.name}_$name',
      )) {
        session.step('screenshot: $path');
      }
      rethrow;
    } finally {
      await tabs.close();
    }
  }

  /// Shared worker: both tabs use the same database.
  Future<void> _sharedDatabase(
    Exp1Session session,
    FlutterWebTabs tabs,
    FlutterWebTab a,
  ) async {
    const name = 'From tab A';
    const task = 'Task from tab B';
    var b = await tabs.openTab('B');
    var state = await b.exp1.waitReady();
    session.check(
      state.lists.map((list) => list.name).join(',') ==
          exp1DemoData.keys.join(','),
      'tab B opens the database of tab A: ${state.lists.join(', ')}',
    );

    session.step('tab A adds a list');
    var listId = await a.exp1.addList(name);
    await b.exp1.waitState(
      (state) => state.list(name) != null,
      reason: 'list added in tab A read in tab B',
    );
    // Without any action in tab B: tab A told it.
    await b.exp1.waitFor(Exp1Ids.list(listId));
    session.check(true, 'tab B shows the list added in tab A');

    session.step('tab B adds a task to it');
    await b.exp1.openList(name);
    await b.exp1.addTask(name, task);
    state = await a.exp1.waitState(
      (state) => state.list(name)?.taskCount == 1,
      reason: 'task added in tab B read in tab A',
    );
    session.check(
      true,
      'tab A reads the task added in tab B: ${state.list(name)}',
    );

    session.step('tab A marks it done');
    await a.exp1.openList(name);
    await a.exp1.toggleTask(name, task);
    await a.exp1.back();
    await a.exp1.waitFor(Exp1Ids.addList);
    state = await b.exp1.waitState(
      (state) => state.list(name)?.doneCount == 1,
      reason: 'task done in tab A read in tab B',
    );
    session.check(
      true,
      'tab B reads the task done in tab A: ${state.list(name)}',
    );

    session.step('tab B deletes the list');
    await b.exp1.deleteCurrentList(name);
    await a.exp1.waitState(
      (state) => state.list(name) == null,
      reason: 'list deleted in tab B gone in tab A',
    );
    session.check(true, 'tab A no longer has the list deleted in tab B');
  }

  /// OPFS: the database is locked by the tab that opened it.
  Future<void> _oneTabAtATime(
    Exp1Session session,
    FlutterWebTabs tabs,
    FlutterWebTab a,
  ) async {
    const name = 'From tab A';
    await a.exp1.addList(name);

    session.step('tab B, while tab A has the database');
    var b = await tabs.openTab('B');
    var state = await b.exp1.waitState(
      (state) => state.openError != null,
      reason: 'tab B fails to open the database',
    );
    var error = state.openError!;
    session.check(
      error.contains('NoModificationAllowedError'),
      'tab B cannot open the database held by tab A: '
      '${error.length > 120 ? '${error.substring(0, 120)}...' : error}',
    );

    session.step('tab A leaves, tab B loads the app again');
    await a.leave();
    await b.load();
    state = await b.exp1.waitReady();
    session.check(
      state.list(name) != null,
      'tab B opens the database once tab A has left, with its list',
    );
    await b.exp1.addList('From tab B');
    session.check(true, 'database writable in tab B');
  }
}

/// The scenarios, in run order.
final exp1Scenarios = <Exp1Scenario>[
  Exp1CrudScenario(),
  Exp1HotReloadScenario(),
  Exp1HotRestartScenario(),
  Exp1RestartScenario(),
  Exp1TwoTabsScenario(),
];

/// The exp1 scenario tool: variants, scenarios and the command line.
final exp1ScenarioTool = FlutterScenarioTool<Exp1Variant, Exp1Session>(
  variants: exp1Variants,
  scenarios: exp1Scenarios,
  createSession: Exp1Session.new,
  prepare: exp1PrepareVariant,
  defaultVariant: 'merged',
);

/// The variant named [name].
Exp1Variant exp1Variant(String name) => exp1ScenarioTool.variant(name);
