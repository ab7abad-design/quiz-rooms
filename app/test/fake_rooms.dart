import 'dart:async';

import 'package:quiz_rooms/backend/backend.dart';
import 'package:quiz_rooms/models/models.dart';

/// In-memory rooms for widget tests: one room, rules simplified (the real
/// rules are tested on the server).
mixin FakeRooms {
  String get myId;
  final roomCalls = <String>[];
  final _changes = StreamController<void>.broadcast();
  final _presence = StreamController<Set<String>>.broadcast();

  List<RoomSummary> openRooms = [];
  String code = 'ABC234';
  String myStatus = 'active';
  RoomStatus status = RoomStatus.waiting;
  List<RoomPlayer> players = [];
  Map<String, List<String>> picks = {};
  DateTime? deadline;
  bool board = false;
  bool teams = false;
  int teamCount = 2;

  /// The room's one question format («حسب النمط»).
  String? formatKey;

  final groups = const [
    CategoryGroup(
      id: 'g1',
      name: 'جغرافيا',
      categories: [
        CategoryInfo(id: 'c1', name: 'عواصم'),
        CategoryInfo(id: 'c2', name: 'أعلام'),
        CategoryInfo(
          id: 'c3',
          name: 'خرائط',
          requiredTierName: 'ذهبي',
          requiredTierRank: 20,
        ),
      ],
    ),
  ];

  /// Simulates a server-side change (another player, the tick...).
  void serverChanged() => _changes.add(null);

  Future<List<CategoryGroup>> categoryTree(String modeKey) async => groups;

  Future<List<RoomSummary>> listRooms(String modeKey) async {
    roomCalls.add('list $modeKey');
    return openRooms;
  }

  /// Board rooms: complete categories (null = all of them).
  Set<String>? completeCategories;

  Future<Set<String>> roomCategories(String roomId) async =>
      completeCategories ??
      {
        for (final g in groups)
          for (final c in g.categories) c.id,
      };

  Future<String> quickJoinCode(String modeKey) async {
    final open = openRooms.where((r) => r.code != null && !r.isFull);
    if (open.isEmpty) throw const BackendFailure('no_rooms', code: '22023');
    return open.first.code!;
  }

  Future<String> createRoom(String modeKey, RoomSettings settings) async {
    roomCalls.add('create $modeKey groups=${settings.groupIds}');
    if (settings.formatKey != null) {
      roomCalls.add('create format=${settings.formatKey}');
    }
    if (settings.teams != null) {
      roomCalls.add(
        'create teams=${settings.teams} count=${settings.teamCount}',
      );
    }
    return code;
  }

  Future<String> joinRoom(
    String code, {
    required String displayName,
    String? avatarId,
  }) async {
    roomCalls.add('join $code $displayName');
    players = [...players, RoomPlayer(userId: myId, name: displayName)];
    return 'r1';
  }

  Future<void> leaveRoom(String roomId) async => roomCalls.add('leave');

  Future<RoomSnapshot> roomState(String roomId) async => RoomSnapshot(
    serverNow: DateTime.now(),
    myStatus: myStatus,
    id: roomId,
    code: code,
    status: status,
    hostId: myId,
    formatKey: formatKey,
    modeKey: 'quick',
    modeName: 'سؤال سريع',
    isBoard: board,
    creatorOptions: const ['categories', 'teams'],
    isPrivate: false,
    groupIds: const ['g1'],
    questionTimeMs: 20000,
    rounds: 10,
    maxPlayers: 8,
    lifelines: false,
    teamsEnabled: teams,
    teamCount: teamCount,
    readyDeadline: deadline,
    pickQuota: 1,
    hostImmune: false,
    maxTeams: 2,
    players: players,
    picks: picks,
    votes: const [],
  );

  Stream<void> roomChanges(String roomId) => _changes.stream;

  Stream<Set<String>> roomPresence(String roomId) => _presence.stream;

  Future<void> closeRoom(String roomId) async {}

  Future<void> hostKick(String roomId, String targetUserId) async =>
      roomCalls.add('host-kick $targetUserId');

  Future<void> startNow(String roomId) async => roomCalls.add('start-now');

  Future<void> setMyBot({
    required String color,
    required String face,
    required String extra,
  }) async => roomCalls.add('bot $color $face $extra');

  Future<bool> playAgain(String roomId, {bool wants = true}) async {
    roomCalls.add('again $wants');
    return false;
  }

  Future<void> rateQuestion(String questionId, int value) async =>
      roomCalls.add('rate $questionId $value');

  Future<void> rateMatch(String roomId, int value) async =>
      roomCalls.add('rate-match $value');

  /// What game_awards answers.
  List<MatchAward> awards = const [];

  Future<List<MatchAward>> matchAwards(String roomId) async => awards;

  Future<void> shuffleTeams(String roomId) async => roomCalls.add('shuffle');

  Future<void> setTeamJoin(String roomId, String joinMode) async =>
      roomCalls.add('join-mode $joinMode');

  Future<void> setTeamLeader(String roomId, String userId) async =>
      roomCalls.add('leader $userId');

  Future<void> setTeamName(String roomId, int team, String name) async =>
      roomCalls.add('team-name $team $name');

  Future<void> pickCategories(String roomId, List<String> categoryIds) async {
    roomCalls.add('pick $categoryIds');
    picks = {...picks, myId: categoryIds};
  }

  Future<void> setReady(String roomId, {required bool ready}) async {
    roomCalls.add('ready $ready');
    players = [
      for (final p in players)
        p.userId == myId
            ? RoomPlayer(userId: p.userId, name: p.name, ready: ready)
            : p,
    ];
  }

  Future<void> advanceRoom(String roomId) async => roomCalls.add('advance');

  Future<void> forceStart(String roomId) async {
    roomCalls.add('force');
    status = RoomStatus.playing;
  }

  Future<void> setTeams(
    String roomId, {
    required bool enabled,
    int teamCount = 2,
  }) async => roomCalls.add('teams $enabled');

  Future<void> placeInTeam(String roomId, String userId, int team) async =>
      roomCalls.add('team $userId $team');

  Future<void> voteKick(String roomId, String targetUserId) async =>
      roomCalls.add('kick $targetUserId');

  Future<void> touchRoom(String roomId) async {}
}

/// Thrown by fakes to mimic a server rule refusing an action.
BackendFailure roomRefusal(String reason) =>
    BackendFailure(reason, code: '22023');
