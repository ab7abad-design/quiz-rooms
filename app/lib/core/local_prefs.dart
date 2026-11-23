import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Small per-device memories (last rooms tab, last create settings). Never
/// game data: if storage is unavailable the app simply forgets.
abstract final class LocalPrefs {
  static final Map<String, String> _memory = {};

  static Future<String?> read(String key) async {
    try {
      return (await SharedPreferences.getInstance()).getString(key) ??
          _memory[key];
    } catch (_) {
      return _memory[key];
    }
  }

  static Future<void> write(String key, String value) async {
    _memory[key] = value;
    try {
      await (await SharedPreferences.getInstance()).setString(key, value);
    } catch (_) {
      // Kept in memory for this run.
    }
  }

  static Future<Map<String, dynamic>?> readJson(String key) async {
    final raw = await read(key);
    if (raw == null) return null;
    try {
      return (jsonDecode(raw) as Map).cast<String, dynamic>();
    } catch (_) {
      return null;
    }
  }

  static Future<void> writeJson(String key, Map<String, Object?> value) =>
      write(key, jsonEncode(value));

  static const roomsMode = 'rooms.last_mode';

  /// News ids this device opened (comma separated).
  static const newsRead = 'news.read';
  static String createSettings(String mode) => 'create.last.$mode';
}
