import 'text_pick_stub.dart'
    if (dart.library.js_interop) 'text_pick_web.dart'
    as impl;

/// Opens the browser's file chooser for a text file (json, txt, csv) and
/// returns its text; null if the admin cancels.
Future<String?> pickTextFile() => impl.pickTextFile();
