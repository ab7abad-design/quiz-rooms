/// Which server the app talks to. Comes from a config file at build time
/// (`--dart-define-from-file=config/dev.json`), never hard-coded, so the
/// host can change without touching the code.
class BackendConfig {
  const BackendConfig({
    required this.provider,
    required this.url,
    required this.publicKey,
    this.googleClientId = '',
  });

  factory BackendConfig.fromEnvironment() => const BackendConfig(
    provider: String.fromEnvironment(
      'BACKEND_PROVIDER',
      defaultValue: 'supabase',
    ),
    url: String.fromEnvironment('BACKEND_URL'),
    publicKey: String.fromEnvironment('BACKEND_PUBLIC_KEY'),
    googleClientId: String.fromEnvironment('GOOGLE_WEB_CLIENT_ID'),
  );

  final String provider;
  final String url;

  /// Public (publishable) key only. Secret keys never go in the app.
  final String publicKey;

  /// Google "Web application" OAuth client id (not a secret). Its ID tokens
  /// are what the server verifies. Empty = Google sign-in unavailable.
  final String googleClientId;

  bool get isComplete => url.isNotEmpty && publicKey.isNotEmpty;
}
