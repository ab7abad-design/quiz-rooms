import 'dart:convert';

import 'package:quiz_rooms/backend/backend.dart';

/// In-memory match for widget tests: the test sets the game_state JSON the
/// server would send (so the parser is exercised too) and reads the calls.
mixin FakeGame {
  final gameCalls = <String>[];
  Map<String, dynamic>? game;

  /// The server's verdict for the next answer (default: saved).
  AnswerOutcome Function(GameAnswer answer)? judge;

  Future<GameState> gameState(String roomId) async => GameState.fromJson(game!);

  Future<void> gameReady(String roomId) async => gameCalls.add('ready');

  Future<void> gameAdvance(String roomId) async => gameCalls.add('advance');

  Future<AnswerOutcome> gameAnswer(String roomId, GameAnswer answer) async {
    gameCalls.add('answer ${jsonEncode(answer.toJson())}');
    return judge?.call(answer) ?? const AnswerOutcome(result: 'saved');
  }

  Future<void> useLifeline(
    String roomId,
    String key, {
    String? targetId,
  }) async =>
      gameCalls.add('lifeline $key${targetId == null ? '' : ' $targetId'}');

  Future<void> boardPick(
    String roomId,
    String categoryId,
    int level, {
    int slot = 1,
  }) async => gameCalls.add('pick $categoryId $level #$slot');

  String mediaUrl(String path) => 'https://media.test/$path';
  String puzzleImageUrl(String path) => 'https://puzzle.test/$path';
}

/// A game_state reply as the server builds it. [extra] overrides keys.
Map<String, dynamic> gameJson(
  String phase, [
  Map<String, dynamic> extra = const {},
]) {
  final now = DateTime.now().toUtc();
  String t(Duration d) => now.add(d).toIso8601String();
  return {
    'server_now': t(Duration.zero),
    'status': phase == 'finished' ? 'finished' : 'playing',
    'phase': phase,
    'round': 1,
    'total_rounds': 5,
    'phase_started_at': t(Duration.zero),
    'phase_deadline': t(const Duration(minutes: 5)),
    'teams': false,
    'i_am_ready': false,
    'players': [
      {'user_id': 'g1', 'name': 'سعد'},
      {'user_id': 'p2', 'name': 'نورة'},
    ],
    'standings': [
      {'user_id': 'g1', 'points': 10, 'correct': 1, 'place': 1},
      {'user_id': 'p2', 'points': 0, 'correct': 0, 'place': 2},
    ],
    'leader_ids': <String>[],
    ...extra,
  };
}

Map<String, dynamic> rule(String format, {List<String> addons = const []}) => {
  'format': {
    'key': format,
    'name': {
      'ar': switch (format) {
        'mcq' => 'خيارات متعددة',
        'top_ten' => 'توب تن',
        'order' => 'رتّب العناصر',
        'bluff' => 'الخداع',
        _ => 'الكتابة العادية',
      },
    },
    'params': {'attempts': 3},
  },
  'scoring': {
    'key': 'correct',
    'name': {'ar': 'الإجابة الصحيحة'},
  },
  'addons': [
    for (final a in addons)
      {
        'key': a,
        'name': {'ar': a == 'memory' ? 'الذاكرة' : 'أول إجابة صحيحة'},
      },
  ],
  'category': {'ar': 'عواصم'},
};

Map<String, dynamic> question(
  String prompt, {
  List<(String, String)> options = const [],
  int answerCount = 0,
}) {
  final now = DateTime.now().toUtc();
  return {
    'prompt': prompt,
    'memory': false,
    'opens_at': now.subtract(const Duration(seconds: 1)).toIso8601String(),
    'deadline': now.add(const Duration(minutes: 5)).toIso8601String(),
    'options': [
      for (final (id, text) in options) {'id': id, 'text': text},
    ],
    'answer_count': answerCount,
  };
}
