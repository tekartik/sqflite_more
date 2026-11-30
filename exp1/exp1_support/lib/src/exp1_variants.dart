import 'dart:io';

import 'package:dev_build/shell.dart';
import 'package:path/path.dart';
import 'package:tekartik_flutter_driver_build/flutter_driver_build.dart';

/// An exp1 app variant.
class Exp1Variant extends FlutterScenarioVariant {
  /// Package folder, in the exp1 folder.
  final String dirName;

  /// True when a single tab of the web app can open the database (OPFS).
  final bool oneTabAtATime;

  /// Variant [name] in [dirName].
  const Exp1Variant(
    super.name,
    this.dirName,
    super.platforms, {
    super.webPort,
    super.target,
    this.oneTabAtATime = false,
  });

  @override
  String get dir => join(exp1Dir, dirName);

  @override
  List<String> get createArguments => const ['--org', 'com.tekartik.exp1'];
}

/// The variants.
const exp1Variants = [
  Exp1Variant('sqflite', 'exp1_sqflite', {'android', 'ios', 'macos'}),
  Exp1Variant('sqflite_ffi', 'exp1_sqflite_ffi', {
    'android',
    'ios',
    'macos',
    'linux',
    'windows',
  }),
  // IndexedDB and OPFS are per origin (port included): fixed ports.
  Exp1Variant('web', 'exp1_web', {'web'}, webPort: 8761),
  // OPFS storage (sqflite_common_ffi_web 1.3.0): a dedicated worker.
  Exp1Variant(
    'web_opfs',
    'exp1_web',
    {'web'},
    webPort: 8762,
    target: 'lib/main_opfs.dart',
    oneTabAtATime: true,
  ),
  Exp1Variant('merged', 'exp1_app', {
    'android',
    'ios',
    'macos',
    'linux',
    'windows',
    'web',
  }, webPort: 8764),
];

/// The exp1 folder, found from the current directory or the script.
String get exp1Dir {
  for (var start in [
    Directory.current.path,
    dirname(Platform.script.toFilePath()),
  ]) {
    var dir = normalize(absolute(start));
    while (true) {
      if (File(join(dir, 'exp1_common', 'pubspec.yaml')).existsSync()) {
        return dir;
      }
      var parent = dirname(dir);
      if (parent == dir) {
        break;
      }
      dir = parent;
    }
  }
  throw StateError('exp1 folder not found');
}

/// The sqflite web binaries of [variant] for the web (its platform folder
/// is created by the tool): the setup runs every time, it rebuilds the
/// worker when the version of sqflite_common_ffi_web changed (a cached copy
/// otherwise).
Future<void> exp1PrepareVariant(Exp1Variant variant, String platform) async {
  if (platform == 'web') {
    await Shell(workingDirectory: variant.dir)
        .run('dart run sqflite_common_ffi_web:setup');
  }
}
