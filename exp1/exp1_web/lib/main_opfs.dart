import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';
import 'package:sqflite_exp1_common/sqflite_exp1_common.dart';

/// Exp1 with sqflite_common_ffi_web and OPFS storage: web only.
///
/// SQLite (wasm) runs in a dedicated worker, each database in its own
/// directory of the origin private file system: one tab at a time per
/// database. Needs `web/sqlite3.wasm` and a `web/sqflite_sw.js` of
/// sqflite_common_ffi_web 1.3.0 or later
/// (`dart run sqflite_common_ffi_web:setup`).
Future<void> main() async {
  exp1EnsureInitialized();
  // No fallback to IndexedDB: this variant tests OPFS.
  if (!await sqfliteFfiWebOpfsSupported()) {
    throw UnsupportedError('OPFS is not supported by this browser');
  }
  await runExp1App(
    Exp1Setup(
      variant: 'web_opfs',
      implementation: 'sqflite_common_ffi_web (wasm, dedicated worker, OPFS)',
      databaseFactory: databaseFactoryFfiWebOpfs,
    ),
  );
}
