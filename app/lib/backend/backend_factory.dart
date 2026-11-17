import 'backend.dart';
import 'backend_config.dart';
import 'supabase_backend.dart';

/// Picks the implementation named in the config. A new host = a new case here.
Backend createBackend(BackendConfig config) {
  switch (config.provider) {
    case 'supabase':
      return SupabaseBackend(config);
    default:
      throw UnsupportedError('Unknown backend provider: ${config.provider}');
  }
}
