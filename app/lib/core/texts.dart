import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;

/// Every word the app shows. The dashboard's ui_texts win; the bundled
/// defaults (assets/texts/ar.json) cover first launch and offline errors.
/// The same defaults are synced into ui_texts so the owner can edit them.
class AppTexts {
  AppTexts(
    this._defaults, [
    Map<String, String> server = const {},
    this.colors = const {},
    this.hidden = const {},
  ]) : _server = server;

  final Map<String, String> _defaults;
  final Map<String, String> _server;

  /// Key -> `#rrggbb` set in the dashboard.
  final Map<String, String> colors;

  /// Keys hidden in the dashboard: [t] gives '' and [AppText] draws nothing.
  final Set<String> hidden;

  static const assetPath = 'assets/texts/ar.json';

  static Future<AppTexts> loadDefaults() async {
    final raw = await rootBundle.loadString(assetPath);
    final map = (jsonDecode(raw) as Map).cast<String, String>();
    return AppTexts(map);
  }

  AppTexts withServer(
    Map<String, String> server, {
    Map<String, String> colors = const {},
    Set<String> hidden = const {},
  }) => AppTexts(_defaults, server, colors, hidden);

  /// Text for [key] with `{name}` placeholders filled from [params].
  /// A missing key shows the key itself, so it is easy to spot.
  String t(String key, [Map<String, Object?> params = const {}]) {
    if (hidden.contains(key)) return '';
    var text = _server[key] ?? _defaults[key] ?? key;
    for (final p in params.entries) {
      text = text.replaceAll('{${p.key}}', '${p.value ?? ''}');
    }
    return text;
  }
}
