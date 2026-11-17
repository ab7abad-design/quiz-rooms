import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import 'backend.dart';
import 'backend_config.dart';

/// [Backend] implemented on Supabase. Everything Supabase-specific lives in
/// this file (and its future siblings under lib/backend/supabase/).
class SupabaseBackend implements Backend {
  SupabaseBackend(this._config);

  final BackendConfig _config;

  @override
  String get name => 'Supabase';

  @override
  Future<void> init() async {
    await Supabase.initialize(
      url: _config.url,
      publishableKey: _config.publicKey,
    );
  }

  @override
  Future<Duration> ping() async {
    final watch = Stopwatch()..start();
    final res = await http.get(
      Uri.parse('${_config.url}/auth/v1/health'),
      headers: {'apikey': _config.publicKey},
    );
    watch.stop();
    if (res.statusCode != 200) {
      throw Exception('Server answered ${res.statusCode}');
    }
    return watch.elapsed;
  }
}
