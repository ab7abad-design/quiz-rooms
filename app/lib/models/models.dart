/// Plain data the screens use. No backend types leak past `Backend`.
library;

class PlayerSession {
  const PlayerSession({required this.userId, required this.isGuest});

  final String userId;
  final bool isGuest;
}

class GameModeInfo {
  const GameModeInfo({
    required this.key,
    required this.name,
    required this.description,
    this.iconUrl,
  });

  final String key;
  final String name;
  final String description;
  final String? iconUrl;
}

class AppVersionRule {
  const AppVersionRule({
    required this.minVersion,
    required this.latestVersion,
    this.storeUrl,
  });

  final String minVersion;
  final String latestVersion;
  final String? storeUrl;
}

/// Everything configurable that the app reads at start.
class AppConfig {
  const AppConfig({
    required this.version,
    required this.settings,
    required this.texts,
    required this.modes,
    this.versionRule,
  });

  final int version;
  final Map<String, Object?> settings;
  final Map<String, String> texts;
  final List<GameModeInfo> modes;
  final AppVersionRule? versionRule;

  T setting<T>(String key, T fallback) {
    final v = settings[key];
    return v is T ? v : fallback;
  }
}

class AvatarInfo {
  const AvatarInfo({required this.id, required this.url});

  final String id;
  final String url;
}

class AccountInfo {
  const AccountInfo({
    required this.userId,
    required this.isGuest,
    this.email,
    this.displayName,
    this.avatarId,
    this.avatarUrl,
    this.customAvatarUrl,
    required this.tierName,
    this.tierBadge,
    this.tierExpiresAt,
    required this.stats,
    required this.soundsOn,
    required this.notifications,
    required this.locale,
    required this.matchesPlayed,
  });

  final String userId;
  final bool isGuest;
  final String? email;
  final String? displayName;
  final String? avatarId;
  final String? avatarUrl;
  final String? customAvatarUrl;
  final String tierName;
  final String? tierBadge;

  /// null with a paid/granted tier = no end date.
  final DateTime? tierExpiresAt;

  /// Only the statistics the admin chose to show: key -> value
  /// (matches, wins, correct_pct, best_mode, best_category).
  final Map<String, Object?> stats;
  final bool soundsOn;
  final bool notifications;
  final String locale;
  final int matchesPlayed;

  /// The picture to show: custom photo first, then the ready avatar.
  String? get pictureUrl => customAvatarUrl ?? avatarUrl;
}
