import 'dart:async';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

/// Browser file chooser for a text file, read as text.
Future<String?> pickTextFile() async {
  final input = web.HTMLInputElement()
    ..type = 'file'
    ..accept = '.json,.txt,application/json,text/plain';
  final chosen = Completer<web.File?>();
  input.addEventListener(
    'change',
    ((web.Event _) {
      if (!chosen.isCompleted) chosen.complete(input.files?.item(0));
    }).toJS,
  );
  input.addEventListener(
    'cancel',
    ((web.Event _) {
      if (!chosen.isCompleted) chosen.complete(null);
    }).toJS,
  );
  input.click();
  final file = await chosen.future;
  if (file == null) return null;
  return (await file.text().toDart).toDart;
}
