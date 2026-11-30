/// The exp1 scenarios of the web variant (sqflite_common_ffi_web, shared
/// worker, IndexedDB) in Chrome.
///
/// Extra arguments go to `scenario_run.dart`:
///
/// ```bash
/// dart run tool/scenario_run_web.dart -s crud --verbose
/// ```
library;

import 'scenario_run.dart' as scenario_run;

Future<void> main(List<String> arguments) =>
    scenario_run.main(['-v', 'web', '-d', 'chrome', ...arguments]);
