import '../models/game.dart';
import '../models/models.dart';
import '../models/store.dart';
export '../models/game.dart';
export '../models/store.dart';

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
    bool? vibrationOn,
    bool? notifications,
    String? locale,
  });

  /// Tells the server the player is active.
  Future<void> touchLastSeen();

  // --- Rooms ---------------------------------------------------------------

  /// Groups and their enabled categories for [modeKey]'s question bank.
  Future<List<CategoryGroup>> categoryTree(String modeKey);

  /// The categories that can be played in the room: on the board, those
  /// with questions at every level; elsewhere, those with an approved
  /// question for the room's mode.
  Future<Set<String>> roomCategories(String roomId);

  /// Open public rooms of a mode that still wait for players.
  Future<List<RoomSummary>> listRooms(String modeKey);

  /// Creates a room and returns its code (the creator joins next).
  Future<String> createRoom(String modeKey, RoomSettings settings);

  /// «دخول سريع»: the code of the newest open public room of [modeKey];
  /// fails with reason no_rooms when there is none.
  Future<String> quickJoinCode(String modeKey);

  /// Joins by code with this room's name and avatar; returns the room id.
  Future<String> joinRoom(
    String code, {
    required String displayName,
    String? avatarId,
  });

  Future<void> leaveRoom(String roomId);

  Future<RoomSnapshot> roomState(String roomId);

  /// Fires whenever anything in the room changes (then read [roomState]).
  /// While listened to, this device counts as present in the room.
  Stream<void> roomChanges(String roomId);

  /// User ids whose app is open in the room right now (others look away).
  Stream<Set<String>> roomPresence(String roomId);

  /// Stops [roomChanges] / [roomPresence] for this room.
  Future<void> closeRoom(String roomId);

  Future<void> pickCategories(String roomId, List<String> categoryIds);

  Future<void> setReady(String roomId, {required bool ready});

  /// Test mode only (host): start now, with no minimum or requirements.
  Future<void> forceStart(String roomId);

  /// The countdown ended on this phone: asks the server to start if due.
  Future<void> advanceRoom(String roomId);

  /// Host only.
  Future<void> setTeams(
    String roomId, {
    required bool enabled,
    int teamCount = 2,
  });

  /// A player joins a team; the host may place anyone.
  Future<void> placeInTeam(String roomId, String userId, int team);

  /// Host only, before the start: removes a player (who cannot come back).
  /// After the start, kicks are by vote ([voteKick]).
  Future<void> hostKick(String roomId, String targetUserId);

  /// Host only, where the mode allows it: start without everyone ready.
  Future<void> startNow(String roomId);

  /// Saves this player's quiz-bot (part keys; gold parts need the gold tier).
  Future<void> setMyBot({
    required String color,
    required String face,
    required String extra,
  });

  /// After the end: this player wants (or no longer wants) to play again in
  /// the same room. True when everyone agreed and the room went back to
  /// waiting.
  Future<bool> playAgain(String roomId, {bool wants = true});

  /// 👍 (1) or 👎 (-1) on a question this player was asked.
  Future<void> rateQuestion(String questionId, int value);

  /// 👍 (1) or 👎 (-1) on every question this player was asked in the match.
  Future<void> rateMatch(String roomId, int value);

  /// End-of-match awards (which ones show is a dashboard setting).
  Future<List<MatchAward>> matchAwards(String roomId);

  /// Host only: everyone into random, even teams.
  Future<void> shuffleTeams(String roomId);

  /// Host only: 'free' (players pick a team) or 'random' (shuffles at once).
  Future<void> setTeamJoin(String roomId, String joinMode);

  /// The host (or the team's leader) makes a team member its leader.
  Future<void> setTeamLeader(String roomId, String userId);

  /// The team's leader (or the host) names the team; empty clears the name.
  Future<void> setTeamName(String roomId, int team, String name);

  /// Starts a kick vote or adds this player's yes vote. Cannot be undone.
  Future<void> voteKick(String roomId, String targetUserId);

  /// Keeps this player present while in the room.
  Future<void> touchRoom(String roomId);

  // --- Game ----------------------------------------------------------------

  /// The match as this player sees it now (answers only after a question).
  Future<GameState> gameState(String roomId);

  /// «جاهز» on the current screen; it ends early when everyone is ready.
  Future<void> gameReady(String roomId);

  /// This phone's timer hit zero: asks the server to move on if due.
  Future<void> gameAdvance(String roomId);

  Future<AnswerOutcome> gameAnswer(String roomId, GameAnswer answer);

  /// Chooses a lifeline for the coming question ([targetId] for ones that
  /// affect another player).
  Future<void> useLifeline(String roomId, String key, {String? targetId});

  /// Category board: the side on turn (in a team, its leader) picks a cell;
  /// [slot] tells the two tiles of a level apart.
  Future<void> boardPick(
    String roomId,
    String categoryId,
    int level, {
    int slot = 1,
  });

  /// Public address of a question's picture or video.
  String mediaUrl(String path);

  /// Public address of a sliding-puzzle image.
  String puzzleImageUrl(String path);

  // --- Gold plans and rewarded ads ---------------------------------------------

  /// Gold plans of one store ("google" | "apple"), in order.
  Future<List<StorePlan>> storePlans(String store);

  /// Each tier feature with its value for the normal and the gold tier.
  Future<List<TierFeatureRow>> tierComparison();

  /// Test-mode accounts only: buys a plan without the store (same grant
  /// path the store purchases use once the app is published).
  Future<void> testPurchase(String productId);

  /// This player's rewarded-ad progress today and any active reward.
  Future<AdStatus> adStatus();

  /// Test-mode accounts only: counts one ad view without the ad network.
  Future<AdStatus> recordTestAdView();

  // --- Chat ----------------------------------------------------------------

  Future<void> sendRoomChat(String roomId, String presetId);

  /// Typed text in the room (where the mode allows typing).
  Future<void> sendRoomText(String roomId, String text);

  /// Whether this room's mode allows typed messages (quick ones always work).
  Future<bool> roomChatTyped(String roomId);

  /// Shares this (public, waiting) room in the public chat as an invite card.
  Future<void> shareRoomToChat(String roomId);

  Future<List<RoomChatMessage>> roomChatHistory(String roomId);

  /// New room chat messages (shares the room's realtime channel).
  Stream<RoomChatMessage> roomChat(String roomId);

  Future<List<PublicMessage>> publicChatHistory();

  /// New and deleted public messages while listened to.
  Stream<PublicChatEvent> publicChat();

  Future<void> closePublicChat();

  /// How many are on the public chat page, and who is typing (presence).
  Stream<ChatPresence> publicPresence();

  /// Tells the others whether this player is typing in the public chat.
  Future<void> setChatTyping(bool typing);

  Future<void> sendPublicChat(String text, {int? replyTo});

  Future<void> reportMessage(int messageId, {String? reason});

  // --- News ------------------------------------------------------------------

  /// Published news, featured first.
  Future<List<NewsItem>> newsFeed();

  /// «Remind me» on a dated news item (or take it back).
  Future<void> remindNews(String newsId, {bool wants = true});

  Future<List<MutedUser>> mutedUsers();

  Future<void> mute(String userId);

  Future<void> unmute(String userId);
}

enum SignInOutcome {
  /// The guest account now belongs to the Google account (same player).
  linked,

  /// Signed in to an existing player; the guest's statistics moved there.
  switchedAccount,

  /// The player closed the Google window.
  cancelled,

  /// Browser: the page is leaving for Google and comes back signed in.
  redirecting,
}

/// A server error in host-neutral form. [code] is the PostgreSQL error code
/// when there is one; [reason] is a short code from our own functions
/// (e.g. "name_length").
class BackendFailure implements Exception {
  const BackendFailure(this.message, {this.code, this.details});

  final String message;
  final String? code;

  /// Extra data the server sent with the error (e.g. a ban as JSON).
  final String? details;

  bool get notAllowed => code == '42501';
  String? get reason => code == '22023' ? message : null;

  @override
  String toString() => code == null ? message : '$message ($code)';
}
