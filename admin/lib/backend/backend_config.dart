/// Which server the dashboard talks to. Comes from a config file at build
/// time (`--dart-define-from-file=config/dev.json`), never hard-coded.
class BackendConfig {
  const BackendConfig({
    required this.provider,
    required this.url,
    required this.publicKey,
  });

  factory BackendConfig.fromEnvironment() => const BackendConfig(
    provider: String.fromEnvironment(
      'BACKEND_PROVIDER',
      defaultValue: 'supabase',
    ),
    url: String.fromEnvironment('BACKEND_URL'),
    publicKey: String.fromEnvironment('BACKEND_PUBLIC_KEY'),
  );

  final String provider;
  final String url;

  /// Public (publishable) key only. Every permission is enforced by the
  /// database, so the dashboard needs no secret key.
  final String publicKey;

  bool get isComplete => url.isNotEmpty && publicKey.isNotEmpty;
}
