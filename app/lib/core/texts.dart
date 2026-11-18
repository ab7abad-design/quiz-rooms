import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;

/// Every word the app shows. The dashboard's ui_texts win; the bundled
/// defaults (assets/texts/ar.json) cover first launch and offline errors.
/// The same defaults are synced into ui_texts so the owner can edit them.
class AppTexts {
  AppTexts(this._defaults, [Map<String, String> server = const {}])
    : _server = server;

  final Map<String, String> _defaults;
  final Map<String, String> _server;

  static const assetPath = 'assets/texts/ar.json';

  static Future<AppTexts> loadDefaults() async {
    final raw = await rootBundle.loadString(assetPath);
    final map = (jsonDecode(raw) as Map).cast<String, String>();
    return AppTexts(map);
  }

  AppTexts withServer(Map<String, String> server) =>
      AppTexts(_defaults, server);

  /// Text for [key] with `{name}` placeholders filled from [params].
  /// A missing key shows the key itself, so it is easy to spot.
  String t(String key, [Map<String, Object?> params = const {}]) {
    var text = _server[key] ?? _defaults[key] ?? key;
    for (final p in params.entries) {
      text = text.replaceAll('{${p.key}}', '${p.value ?? ''}');
    }
    return text;
  }
}
