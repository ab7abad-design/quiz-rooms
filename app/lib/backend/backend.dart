/// The only door between the app and the server.
///
/// Screens and game code talk to [Backend], never to Supabase (or any other
/// host) directly. Moving to another host means writing one new
/// implementation of this class; nothing else in the app changes.
abstract class Backend {
  /// Human-readable host name, e.g. "Supabase".
  String get name;

  /// Connects to the server. Called once at app start.
  Future<void> init();

  /// One round trip to the server; returns how long it took.
  Future<Duration> ping();
}
