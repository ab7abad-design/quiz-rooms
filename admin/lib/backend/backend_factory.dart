import 'admin_backend.dart';
import 'backend_config.dart';
import 'supabase_admin_backend.dart';

/// Picks the implementation named in the config. A new host = a new case here.
AdminBackend createAdminBackend(BackendConfig config) {
  switch (config.provider) {
    case 'supabase':
      return SupabaseAdminBackend(config);
    default:
      throw UnsupportedError('Unknown backend provider: ${config.provider}');
  }
}
