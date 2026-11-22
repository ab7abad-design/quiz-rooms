import 'dart:convert';
import 'dart:math';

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
    return plain(_fill(key, params));
  }

  /// [t] for text that is drawn: it carries the dashboard colour along to
  /// the TintText that draws it. Use [t] for anything that is not drawn by
  /// TintText (tooltips, semantics, hints, clipboard, share).
  String tinted(String key, [Map<String, Object?> params = const {}]) {
    if (hidden.contains(key)) return '';
    final text = _fill(key, params);
    final color = colors[key]?.trim() ?? '';
    if (text.isEmpty || !_hex.hasMatch(color)) return text;
    return '$_open${color.replaceFirst('#', '')}$_mid$text$_close';
  }

  String _fill(String key, Map<String, Object?> params) {
    var text = _server[key] ?? _defaults[key] ?? key;
    for (final p in params.entries) {
      text = text.replaceAll('{${p.key}}', '${p.value ?? ''}');
    }
    return text;
  }

  static final _hex = RegExp(r'^#?([0-9a-fA-F]{6}|[0-9a-fA-F]{8})$');

  // The markers differ on every run, so a player's name cannot fake one.
  static final _run = Random().nextInt(1 << 20).toRadixString(16);
  static final _open = '\uE000$_run:';
  static const _mid = '\uE001';
  static final _close = '\uE002$_run\uE001';
  static final _marker = RegExp(
    '\uE000$_run:([0-9a-fA-F]+)\uE001|\uE002$_run\uE001',
  );

  /// [text] without colour markers.
  static String plain(String text) => text.replaceAll(_marker, '');

  /// [text] split into (words, colour) runs.
  static List<(String, String?)> runs(String text) {
    if (!text.contains(_mid)) return [(text, null)];
    final out = <(String, String?)>[];
    final open = <String>[];
    var at = 0;
    for (final m in _marker.allMatches(text)) {
      if (m.start > at) {
        out.add((text.substring(at, m.start), open.lastOrNull));
      }
      final color = m.group(1);
      if (color != null) {
        open.add(color);
      } else if (open.isNotEmpty) {
        open.removeLast();
      }
      at = m.end;
    }
    if (at < text.length) out.add((text.substring(at), open.lastOrNull));
    return out;
  }
}
