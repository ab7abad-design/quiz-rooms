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
    this.creatorOptions = const [],
    this.isBoard = false,
    this.hasLifelines = false,
    this.icon = 'bolt',
    this.color,
    this.lifelines = const [],
    this.coverUrl,
    this.howSteps = const [],
    this.teamsDefault = false,
    this.teamsDefaultCount = 2,
    this.formats = const [],
  });

  /// The question formats a creator may choose from («حسب النمط»), in order.
  final List<FormatInfo> formats;

  /// Picture on the mode's full page (dashboard).
  final String? coverUrl;

  /// «كيف تلعب» steps, in order (dashboard).
  final List<String> howSteps;

  /// Rooms of this mode start in teams, with this many (create page).
  final bool teamsDefault;
  final int teamsDefaultCount;

  /// The mode's enabled lifelines (the create page lets the host pick).
  final List<LifelineInfo> lifelines;

  /// Icon key chosen in the dashboard (bolt, cup, grid, star, ...).
  final String icon;

  /// `#rrggbb` from the dashboard; null = the palette's colour for this mode.
  final String? color;

  final String key;
  final String name;
  final String description;
  final String? iconUrl;

  /// Room settings the creator may change in this mode.
  final List<String> creatorOptions;

  /// Category board (turns on a board) instead of questions for everyone.
  final bool isBoard;

  /// The mode has at least one lifeline enabled.
  final bool hasLifelines;

  bool allows(String option) => creatorOptions.contains(option);
}

class FormatInfo {
  const FormatInfo({required this.key, required this.name});

  final String key;
  final String name;
}

class LifelineInfo {
  const LifelineInfo({required this.key, required this.name});

  final String key;
  final String name;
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
    this.presets = const [],
    this.palettes = const {},
    this.botParts = const [],
    this.textColors = const {},
    this.hiddenTexts = const {},
    this.topTierLimits = const {},
  });

  /// The paid (top) tier's limits, for hints like «ذهبي حتى 16».
  final Map<String, int> topTierLimits;

  /// Enabled colour palettes: key -> colours json (the one in use is the
  /// setting theme.palette).
  final Map<String, Map<String, dynamic>> palettes;

  /// Enabled quiz-bot parts (colours, faces, extras), in dashboard order.
  final List<BotPart> botParts;

  /// Text key -> `#rrggbb` the dashboard gave that text.
  final Map<String, String> textColors;

  /// Text keys the dashboard hid.
  final Set<String> hiddenTexts;

  final int version;
  final Map<String, Object?> settings;
  final Map<String, String> texts;
  final List<GameModeInfo> modes;
  final AppVersionRule? versionRule;

  /// Room chat texts, in dashboard order.
  final List<ChatPreset> presets;

  T setting<T>(String key, T fallback) {
    final v = settings[key];
    return v is T ? v : fallback;
  }
}

/// One quiz-bot part from the dashboard (table avatar_parts).
class BotPart {
  const BotPart({
    required this.kind,
    required this.key,
    required this.name,
    required this.data,
    this.gold = false,
  });

  /// 'color', 'face' or 'extra'.
  final String kind;
  final String key;
  final String name;

  /// colour: {main, light, dark}; face/extra: {svg, back?, no_antenna?}.
  final Map<String, dynamic> data;

  /// Only players with the gold_characters feature may pick it.
  final bool gold;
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
    this.limits = const {},
    this.tierRank = 0,
    this.testMode = false,
    this.bot,
    this.vibrationOn = true,
  });

  /// The «الاهتزاز» switch.
  final bool vibrationOn;

  /// The player's quiz-bot: {color, face, extra} part keys (null = default).
  final Map<String, String>? bot;

  /// On the paid tier (the same rank the upgrade page has always used).
  bool get isGold => tierRank >= 20;

  /// May pick gold-only character parts.
  bool get goldCharacters => testMode || limits['gold_characters'] == true;

  /// Higher = more privileges (gold above normal above guest).
  final int tierRank;

  /// Owner/tester: may start a room at once and go beyond tier limits.
  final bool testMode;

  /// The player's tier limits (max_players, max_rounds, max_teams, ...).
  final Map<String, Object?> limits;

  int limit(String key, int fallback) =>
      (limits[key] as num?)?.toInt() ?? fallback;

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

// --- Rooms -------------------------------------------------------------------

class CategoryInfo {
  const CategoryInfo({
    required this.id,
    required this.name,
    this.requiredTierName,
    this.requiredTierRank,
    this.imageUrl,
    this.description = '',
  });

  final String id;
  final String name;

  /// The category's picture (dashboard), or null for the icon card.
  final String? imageUrl;

  /// The info text behind ⓘ (dashboard), may be empty.
  final String description;

  /// Set when the category is reserved for a tier (e.g. gold) and above.
  final String? requiredTierName;
  final int? requiredTierRank;

  /// Whether a player of [tierRank] may pick it.
  bool openTo(int tierRank) =>
      requiredTierRank == null || tierRank >= requiredTierRank!;
}

/// A group (تصنيف) with its enabled categories (فئات).
class CategoryGroup {
  const CategoryGroup({
    required this.id,
    required this.name,
    required this.categories,
  });

  final String id;
  final String name;
  final List<CategoryInfo> categories;
}

/// What the creator chose. Keys the mode does not let them change are
/// ignored by the server.
class RoomSettings {
  const RoomSettings({
    required this.groupIds,
    required this.questionTimeMs,
    this.rounds,
    this.categoryCount,
    required this.maxPlayers,
    this.lifelines = false,
    this.lifelineKeys,
    this.lifelineUses,
    this.isPrivate = false,
    this.name,
    this.teams,
    this.teamCount,
    this.formatKey,
  });

  /// The one question format of every round («حسب النمط»).
  final String? formatKey;

  /// Solo or teams, chosen on the create page (null = the mode's default).
  final bool? teams;
  final int? teamCount;

  /// Optional room name (null = «غرفة» + the host's name).
  final String? name;

  final List<String> groupIds;
  final int questionTimeMs;
  final int? rounds;
  final int? categoryCount;
  final int maxPlayers;
  final bool lifelines;

  /// The mode's lifelines this room offers (null = all of them).
  final List<String>? lifelineKeys;

  /// Lifelines each player may use in the whole match (null = default).
  final int? lifelineUses;
  final bool isPrivate;

  Map<String, Object?> toJson() => {
    'group_ids': groupIds,
    'question_time_ms': questionTimeMs,
    'rounds': ?rounds,
    'category_count': ?categoryCount,
    'max_players': maxPlayers,
    'lifelines': lifelines,
    'lifeline_keys': ?lifelineKeys,
    'lifeline_uses': ?lifelineUses,
    'is_private': isPrivate,
    'teams': ?teams,
    'team_count': ?teamCount,
    'name': ?name,
    'format_key': ?formatKey,
  };
}

/// One line of the open rooms list.
class RoomSummary {
  const RoomSummary({
    required this.id,
    required this.code,
    required this.hostName,
    required this.players,
    required this.maxPlayers,
    required this.teamsEnabled,
    this.name,
    this.hostGold = false,
    this.hostBot,
    this.isPrivate = false,
    this.status = 'waiting',
    this.round = 0,
    this.totalRounds,
    this.rounds,
    this.categoryCount,
    this.questionTimeMs,
    this.groupNames = const [],
    this.createdAt,
    this.modeKey,
    this.formatKey,
    this.formatName,
  });

  /// The room's mode (the «الكل» list mixes modes).
  final String? modeKey;

  /// The room's one question format («حسب النمط») and its name.
  final String? formatKey;
  final String? formatName;

  final String id;

  /// null for private rooms (joined by code or link) and started rooms.
  final String? code;
  final String hostName;
  final int players;
  final int maxPlayers;
  final bool teamsEnabled;

  /// The name the host gave (null = «غرفة» + the host's name).
  final String? name;
  final bool hostGold;
  final Map<String, String>? hostBot;
  final bool isPrivate;

  /// waiting or playing.
  final String status;
  final int round;
  final int? totalRounds;
  final int? rounds;
  final int? categoryCount;
  final int? questionTimeMs;
  final List<String> groupNames;
  final DateTime? createdAt;

  bool get isFull => players >= maxPlayers;
  bool get started => status != 'waiting';
}

class RoomPlayer {
  const RoomPlayer({
    required this.userId,
    required this.name,
    this.avatarId,
    this.team,
    this.teamLeader = false,
    this.ready = false,
    this.wantsAgain = false,
    this.bot,
  });

  final String userId;
  final String name;
  final String? avatarId;
  final int? team;
  final bool teamLeader;

  /// After the end: tapped «play again».
  final bool wantsAgain;

  /// The player's quiz-bot: {color, face, extra} part keys (null = default).
  final Map<String, String>? bot;
  final bool ready;
}

class KickVoteInfo {
  const KickVoteInfo({
    required this.id,
    required this.targetId,
    required this.yes,
    required this.eligible,
    required this.iVoted,
    required this.iCanVote,
  });

  final String id;
  final String targetId;
  final int yes;
  final int eligible;
  final bool iVoted;
  final bool iCanVote;
}

enum RoomStatus { waiting, playing, finished, closed }

/// Everything the waiting room shows, as the server sees it right now.
class RoomSnapshot {
  const RoomSnapshot({
    required this.serverNow,
    required this.myStatus,
    required this.id,
    required this.code,
    required this.status,
    required this.hostId,
    required this.modeKey,
    required this.modeName,
    this.formatKey,
    required this.isBoard,
    required this.creatorOptions,
    required this.isPrivate,
    required this.groupIds,
    required this.questionTimeMs,
    this.rounds,
    this.categoryCount,
    required this.maxPlayers,
    required this.lifelines,
    required this.teamsEnabled,
    required this.teamCount,
    this.readyDeadline,
    required this.pickQuota,
    required this.hostImmune,
    required this.maxTeams,
    this.teamNames = const {},
    this.teamJoin = 'free',
    this.questionPasses = false,
    this.teamCapacity = 8,
    this.startMinReady = 2,
    this.countdownMs = 30000,
    this.earlyStart = false,
    this.lifelineUsesLeft,
    required this.players,
    required this.picks,
    required this.votes,
    this.name,
  });

  /// The name the host gave the room (null = «غرفة» + the host's name).
  final String? name;

  final DateTime serverNow;

  /// active, left or kicked.
  final String myStatus;
  final String id;
  final String code;
  final RoomStatus status;
  final String? hostId;
  final String modeKey;
  final String modeName;

  /// The room's one question format («حسب النمط»); null = the mode draws.
  final String? formatKey;
  final bool isBoard;
  final List<String> creatorOptions;
  final bool isPrivate;
  final List<String> groupIds;
  final int questionTimeMs;
  final int? rounds;
  final int? categoryCount;
  final int maxPlayers;
  final bool lifelines;
  final bool teamsEnabled;
  final int teamCount;
  final DateTime? readyDeadline;
  final int pickQuota;
  final bool hostImmune;
  final int maxTeams;

  /// Team number -> the name its leader gave it (optional).
  final Map<int, String> teamNames;

  /// How players join teams: 'free' (they pick) or 'random' (the host shuffles).
  final String teamJoin;

  /// Board: a wrong or missing answer passes the question to the other team
  /// (only with exactly two teams, unless the dashboard says otherwise).
  final bool questionPasses;

  /// Most players one team may hold.
  final int teamCapacity;

  /// Lobby rules of this mode (dashboard): ready players needed before the
  /// start countdown runs, its length, and whether the host may start early.
  final int startMinReady;
  final int countdownMs;
  final bool earlyStart;

  /// Lifelines this player may still use in the match (null = no room limit).
  final int? lifelineUsesLeft;
  final List<RoomPlayer> players;

  /// user id -> picked category ids.
  final Map<String, List<String>> picks;
  final List<KickVoteInfo> votes;

  RoomPlayer? player(String userId) =>
      players.where((p) => p.userId == userId).firstOrNull;

  bool allows(String option) => creatorOptions.contains(option);
}

// --- Chat --------------------------------------------------------------------

/// A ready-made room chat text. [exclusive] ones need a tier with the
/// exclusive_chat feature (gold by default).
class ChatPreset {
  const ChatPreset({
    required this.id,
    required this.text,
    this.exclusive = false,
  });

  final String id;
  final String text;
  final bool exclusive;
}

class RoomChatMessage {
  const RoomChatMessage({
    required this.id,
    required this.userId,
    this.presetId,
    this.body,
    required this.createdAt,
  });

  final int id;
  final String userId;

  /// A quick message, or null for a typed one.
  final String? presetId;

  /// The typed text, or null for a quick message.
  final String? body;
  final DateTime createdAt;
}

class PublicMessage {
  const PublicMessage({
    required this.id,
    required this.userId,
    required this.name,
    required this.body,
    required this.createdAt,
    this.avatarId,
    this.photoUrl,
    this.badge,
    this.kind = 'text',
    this.reply,
    this.invite,
    this.bot,
    this.gold = false,
  });

  /// The writer's quiz-bot part keys.
  final Map<String, String>? bot;

  /// The writer is on the paid tier.
  final bool gold;

  final int id;
  final String userId;
  final String name;
  final String body;

  /// 'text' or 'invite' (a room shared as a card with «join»).
  final String kind;

  /// The message this one answers, if any.
  final PublicReply? reply;

  /// The shared room, for an invite.
  final RoomInvite? invite;
  final DateTime createdAt;
  final String? avatarId;
  final String? photoUrl;

  /// Moderator badge text, when the dashboard shows badges.
  final String? badge;
}

/// Something that happened in the public chat.
sealed class PublicChatEvent {
  const PublicChatEvent();
}

class PublicMessageAdded extends PublicChatEvent {
  const PublicMessageAdded(this.message);

  final PublicMessage message;
}

class PublicMessageDeleted extends PublicChatEvent {
  const PublicMessageDeleted(this.id);

  final int id;
}

class MutedUser {
  const MutedUser({required this.userId, required this.name});

  final String userId;
  final String name;
}

/// An end-of-match award (fastest, accurate, climber). [data] holds the
/// numbers behind it (avg_ms; correct/of; from/to).
class MatchAward {
  const MatchAward({
    required this.key,
    required this.userId,
    this.data = const {},
  });

  factory MatchAward.fromJson(Map<String, dynamic> j) => MatchAward(
    key: j['key'] as String,
    userId: j['user_id'] as String,
    data: {
      for (final e in j.entries)
        if (e.key != 'key' && e.key != 'user_id') e.key: e.value,
    },
  );

  final String key;
  final String userId;
  final Map<String, Object?> data;
}

/// The message a public chat reply answers (body is null when deleted).
class PublicReply {
  const PublicReply({
    required this.id,
    required this.userId,
    required this.name,
    this.body,
  });

  final int id;
  final String userId;
  final String name;
  final String? body;
}

/// A room shared in the public chat.
class RoomInvite {
  const RoomInvite({
    required this.code,
    required this.status,
    required this.modeKey,
    required this.modeName,
    required this.players,
    required this.maxPlayers,
  });

  final String code;
  final String status;
  final String modeKey;
  final String modeName;
  final int players;
  final int maxPlayers;

  bool get open => status == 'waiting' && players < maxPlayers;
}

/// One news item, written in the dashboard.
class NewsItem {
  const NewsItem({
    required this.id,
    required this.kind,
    required this.title,
    required this.body,
    this.ctaLabel,
    this.ctaTarget,
    this.featured = false,
    required this.publishAt,
    this.eventAt,
    this.reminded = false,
  });

  final String id;

  /// update, contest, category or gold.
  final String kind;
  final String title;
  final String body;
  final String? ctaLabel;

  /// An app place (rooms, modes, profile, account, chat, store) or https://...
  final String? ctaTarget;
  final bool featured;
  final DateTime publishAt;
  final DateTime? eventAt;
  final bool reminded;
}

/// Who is on the public chat page now, and who of them is typing.
class ChatPresence {
  const ChatPresence({this.online = 0, this.typing = const {}});

  final int online;

  /// User ids.
  final Set<String> typing;
}
