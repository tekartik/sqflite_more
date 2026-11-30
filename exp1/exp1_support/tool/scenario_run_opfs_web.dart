/// The exp1 scenarios of the web_opfs variant (sqflite_common_ffi_web 1.3.0,
/// `databaseFactoryFfiWebOpfs`: dedicated worker, OPFS) in Chrome.
///
/// Extra arguments go to `scenario_run.dart`:
///
/// ```bash
/// dart run tool/scenario_run_opfs_web.dart -s crud --verbose
/// ```
library;

import 'scenario_run.dart' as scenario_run;

Future<void> main(List<String> arguments) =>
    scenario_run.main(['-v', 'web_opfs', '-d', 'chrome', ...arguments]);
