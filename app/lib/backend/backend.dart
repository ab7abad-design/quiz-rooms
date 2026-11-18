import '../models/models.dart';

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

  // --- Session -------------------------------------------------------------

  PlayerSession? get session;

  Stream<PlayerSession?> get sessionChanges;

  /// Creates a guest account (kept on this device until sign-in).
  Future<PlayerSession> signInAsGuest();

  Future<void> signOut();

  /// Signs in with Google. A guest's account is linked to Google and keeps
  /// everything; if that Google account already has a player, the app
  /// switches to it and the guest's statistics move there.
  Future<SignInOutcome> signInWithGoogle();

  // --- Configuration -------------------------------------------------------

  /// Cheap check: has anything in the dashboard changed since [AppConfig.version]?
  Future<int> configVersion();

  /// Settings, texts in [locale], enabled game modes and the update rule
  /// for [platform] ("android", "ios", "web").
  Future<AppConfig> loadConfig({
    required String locale,
    required String platform,
  });

  // --- Account -------------------------------------------------------------

  Future<AccountInfo> myAccount();

  Future<List<AvatarInfo>> avatars();

  Future<void> updateProfile({
    String? displayName,
    String? avatarId,
    String? customAvatarPath,
    bool clearCustomAvatar = false,
  });

  /// Stores a registered player's own photo; returns its path for
  /// [updateProfile].
  Future<String> uploadProfilePhoto(
    List<int> bytes, {
    required String extension,
    required String contentType,
  });

  Future<void> updateSettings({
    bool? soundsOn,
    bool? notifications,
    String? locale,
  });

  /// Tells the server the player is active.
  Future<void> touchLastSeen();
}

enum SignInOutcome {
  /// The guest account now belongs to the Google account (same player).
  linked,

  /// Signed in to an existing player; the guest's statistics moved there.
  switchedAccount,

  /// The player closed the Google window.
  cancelled,
}

/// A server error in host-neutral form. [code] is the PostgreSQL error code
/// when there is one; [reason] is a short code from our own functions
/// (e.g. "name_length").
class BackendFailure implements Exception {
  const BackendFailure(this.message, {this.code});

  final String message;
  final String? code;

  bool get notAllowed => code == '42501';
  String? get reason => code == '22023' ? message : null;

  @override
  String toString() => code == null ? message : '$message ($code)';
}
