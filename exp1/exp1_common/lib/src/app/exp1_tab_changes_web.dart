import 'dart:async';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

// A message posted on a BroadcastChannel reaches the other tabs (and
// windows) of the origin, not the one posting it.
final _channel = web.BroadcastChannel('sqflite_exp1_changes');

final StreamController<void> _changes = () {
  var controller = StreamController<void>.broadcast();
  _channel.onmessage = (web.MessageEvent event) {
    controller.add(null);
  }.toJS;
  return controller;
}();

/// Tells the other tabs of the web app that the database changed.
void exp1NotifyOtherTabs() => _channel.postMessage('changed'.toJS);

/// Emits when another tab of the web app changed the database.
Stream<void> get exp1OnOtherTabChange => _changes.stream;
