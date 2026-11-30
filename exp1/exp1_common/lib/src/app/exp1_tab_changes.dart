/// Database changes shared between the tabs of the web app: a tab tells the
/// others after a write (`exp1NotifyOtherTabs`), they read again
/// (`exp1OnOtherTabChange`). Nothing off the web.
library;

export 'exp1_tab_changes_stub.dart'
    if (dart.library.js_interop) 'exp1_tab_changes_web.dart';
