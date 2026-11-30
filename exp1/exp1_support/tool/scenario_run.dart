/// Runs the exp1 scenarios on a device: the app is launched in debug with
/// `flutter run --machine` (hot restart, stop) and driven with flutter_driver
/// through its widget ids.
///
/// ```bash
/// # all the scenarios of the merged app on the host desktop
/// dart run tool/scenario_run.dart
/// # one variant, one device, some scenarios
/// dart run tool/scenario_run.dart -v sqflite -d emulator-5554 -s crud,hot-restart
/// # every variant supported by the device
/// dart run tool/scenario_run.dart -v all -d chrome
/// # variants, scenarios and devices
/// dart run tool/scenario_run.dart --list
/// ```
library;

import 'package:sqflite_exp1_support/exp1_support.dart';

Future<void> main(List<String> arguments) => exp1ScenarioTool.main(arguments);
