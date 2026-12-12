import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quiz_rooms/backend/backend.dart';
import 'package:quiz_rooms/models/models.dart';

import 'rooms_test.dart' show enterWaitingRoom;

import 'package:quiz_rooms/ui/pill_button.dart';

import 'support.dart';

/// Enters a room whose match is already in [game].
Future<FakeBackend> startGame(
  WidgetTester tester,
  Map<String, dynamic> game, [
  FakeBackend? fake,
]) async {
  final backend = (fake ?? FakeBackend())..game = game;
  await enterWaitingRoom(tester, backend);
  backend.status = RoomStatus.playing;
  backend.serverChanged();
  await tester.pumpAndSettle();
  return backend;
}

void main() {
  testWidgets('intro: how to play, and «جاهز»', (tester) async {
    final backend = await startGame(tester, gameJson('intro'));
    expect(find.text('طريقة اللعب'), findsOneWidget);
    expect(find.text('عدد الجولات: 5'), findsOneWidget);
    await tester.tap(find.textContaining('جاهز'));
    await tester.pumpAndSettle();
    expect(backend.gameCalls, contains('ready'));
  });

  testWidgets('choices: one tap answers; the verdict waits for the reveal', (
    tester,
  ) async {
    final backend = await startGame(
      tester,
      gameJson('question', {
        'rule': rule('mcq'),
        'question': question(
          'أكبر كوكب؟',
          options: [('a1', 'المشتري'), ('a2', 'زحل')],
        ),
        'me': {'finished': false},
      }),
    );
    backend.judge = (_) => const AnswerOutcome(result: 'correct');
    expect(find.text('أكبر كوكب؟'), findsOneWidget);
    await tester.tap(find.text('المشتري'));
    await tester.pumpAndSettle();
    expect(backend.gameCalls, contains('answer {"choice":"a1"}'));
    expect(find.text('صحيح!'), findsNothing);

    // A wrong pick looks like any pick: green with a check, no red.
    backend.game = gameJson('question', {
      'rule': rule('mcq'),
      'question': question(
        'أكبر كوكب؟',
        options: [('a1', 'المشتري'), ('a2', 'زحل')],
      ),
      'me': {'finished': true, 'choice': 'a2', 'correct': false},
    });
    backend.serverChanged();
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.check_circle_rounded), findsOneWidget);
    expect(find.byIcon(Icons.cancel_rounded), findsNothing);
  });

  testWidgets('top ten: my answers, answers locked by others, attempts left', (
    tester,
  ) async {
    await startGame(
      tester,
      gameJson('question', {
        'rule': rule('top_ten', addons: ['first_correct']),
        'question': question('أشهر الفواكه', answerCount: 10),
        'me': {
          'attempts': 1,
          'found': [
            {'position': 10, 'text': 'كيوي'},
          ],
        },
        'locked': [
          {'position': 9, 'text': 'تين', 'user_id': 'p2', 'name': 'نورة'},
          {'position': 10, 'text': 'كيوي', 'user_id': 'g1', 'name': 'سعد'},
        ],
      }),
    );
    expect(find.text('كيوي'), findsOneWidget);
    expect(find.text('تين'), findsOneWidget);
    expect(find.text('نورة'), findsWidgets, reason: 'who found it');
    expect(find.bySemanticsLabel(RegExp('2 من 3')), findsOneWidget);
    expect(find.text('من 10'), findsOneWidget);
  });

  testWidgets('top ten teams: the other team waits; shared attempts shown', (
    tester,
  ) async {
    final game = gameJson('question', {
      'teams': true,
      'rule': rule('top_ten'),
      'question': question('أشهر الفواكه', answerCount: 10),
      'me': {'attempts': 0},
      'turn': {
        'team': 2,
        'index': 1,
        'count': 2,
        'attempts': 5,
        'attempts_left': 3,
      },
      'locked': [
        {'position': 4, 'user_id': 'p2', 'name': 'نورة', 'team': 2},
      ],
      'players': [
        {'user_id': 'g1', 'name': 'سعد', 'team': 1},
        {'user_id': 'p2', 'name': 'نورة', 'team': 2},
      ],
    });
    await startGame(tester, game);
    expect(find.text('دور الفريق 2، تابع إجاباتهم'), findsOneWidget);
    expect(find.text('محاولات الفريق'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('3 من 5')), findsOneWidget);
    expect(find.text('مأخوذة'), findsOneWidget);
    expect(find.text('نورة'), findsWidgets, reason: 'who found it');
    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.enabled, isFalse);
  });

  testWidgets('reading time: the question alone, no timer, no answer box', (
    tester,
  ) async {
    final q = question('أشهر الفواكه', answerCount: 10);
    q['opens_at'] = DateTime.now()
        .toUtc()
        .add(const Duration(minutes: 1))
        .toIso8601String();
    await startGame(
      tester,
      gameJson('question', {
        'rule': rule('top_ten'),
        'question': q,
        'me': {'attempts': 0},
      }),
    );
    expect(find.text('أشهر الفواكه'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    expect(find.byType(LinearProgressIndicator), findsNothing);
  });

  Map<String, dynamic> board() => {
    'categories': [
      {
        'id': 'c1',
        'name': {'ar': 'عواصم'},
      },
      {
        'id': 'c2',
        'name': {'ar': 'أعلام'},
      },
    ],
    'levels': [
      {'level': 1, 'points': 300},
      {'level': 2, 'points': 600},
    ],
    'cells': [
      {'category_id': 'c1', 'level': 1, 'points': 300, 'state': 'used'},
      {'category_id': 'c1', 'level': 2, 'points': 600, 'state': 'open'},
      {'category_id': 'c2', 'level': 1, 'points': 300, 'state': 'open'},
      {'category_id': 'c2', 'level': 2, 'points': 600, 'state': 'empty'},
    ],
  };

  testWidgets('board: my turn, I pick an open cell', (tester) async {
    final backend = await startGame(
      tester,
      gameJson('board', {
        'board': board(),
        'side': {'user_id': 'g1', 'name': 'سعد'},
      }),
    );
    expect(find.text('دورك: اختر خانة من اللوحة'), findsOneWidget);
    expect(find.byIcon(Icons.remove_rounded), findsOneWidget, reason: 'empty');
    final bars = find.byType(LinearProgressIndicator).evaluate().length;
    await tester.tap(find.text('600'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(backend.gameCalls, contains('pick c1 2 #1'));
    // Picked: the board is locked until the next screen, so a slow server
    // does not get a second pick.
    expect(find.byType(LinearProgressIndicator), findsNWidgets(bars + 1));
    await tester.tap(find.text('300').last);
    await tester.pump(const Duration(milliseconds: 500));
    expect(backend.gameCalls.where((c) => c.startsWith('pick')).length, 1);
  });

  testWidgets('board: another player\'s turn, cells and answers locked', (
    tester,
  ) async {
    await startGame(
      tester,
      gameJson('question', {
        'board': board(),
        'side': {
          'user_id': 'p2',
          'name': 'نورة',
          'points': 600,
          'transfer': true,
        },
        'rule': rule('mcq'),
        'question': question('أكبر كوكب؟', options: [('a1', 'المشتري')]),
        'me': {'finished': false},
      }),
    );
    expect(find.text('انتقل السؤال إلى نورة'), findsOneWidget);
    expect(find.text('600 نقطة'), findsOneWidget);
    // Not this player's turn: tapping a choice does nothing.
    final pressable = tester.widget<Pressable>(
      find.ancestor(of: find.text('المشتري'), matching: find.byType(Pressable)),
    );
    expect(pressable.onTap, isNull);
  });

  testWidgets('board team: only the leader answers for the team', (
    tester,
  ) async {
    await startGame(
      tester,
      gameJson('question', {
        'teams': true,
        'board': board(),
        'side': {
          'team': 1,
          'leader_id': 'p2',
          'leader_name': 'نورة',
          'points': 300,
        },
        'players': [
          {'user_id': 'g1', 'name': 'سعد', 'team': 1},
          {'user_id': 'p2', 'name': 'نورة', 'team': 1},
        ],
        'rule': rule('mcq'),
        'question': question('أكبر كوكب؟', options: [('a1', 'المشتري')]),
        'me': {'finished': false},
      }),
    );
    expect(find.text('يجيب: الفريق 1 (نورة)'), findsOneWidget);
    expect(find.text('300 نقطة'), findsOneWidget);
    final pressable = tester.widget<Pressable>(
      find.ancestor(of: find.text('المشتري'), matching: find.byType(Pressable)),
    );
    expect(pressable.onTap, isNull, reason: 'a teammate, not the leader');
  });

  testWidgets('order: drag list, confirm sends the order once', (tester) async {
    final backend = await startGame(
      tester,
      gameJson('question', {
        'rule': rule('order'),
        'question': question(
          'رتّب من الأصغر',
          options: [('i2', 'اثنان'), ('i1', 'واحد')],
        ),
        'me': {'finished': false},
      }),
    );
    await tester.tap(find.text('أرسل الترتيب'));
    await tester.pumpAndSettle();
    expect(backend.gameCalls, contains('answer {"order":["i2","i1"]}'));
  });

  testWidgets('rule card: a lifeline that targets asks on whom', (
    tester,
  ) async {
    final backend = await startGame(
      tester,
      gameJson('rule', {
        'rule': rule('mcq'),
        'lifelines': [
          {
            'key': 'freeze',
            'name': {'ar': 'تجميد منافس'},
            'description': {'ar': 'لاعب تختاره لا يجيب أول ثوانٍ'},
            'needs_target': true,
            'uses_left': 1,
          },
        ],
        'lifeline_opens_at': DateTime.now().toUtc().toIso8601String(),
      }),
    );
    expect(find.text('خيارات متعددة'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('تجميد منافس'),
      120,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.text('تجميد منافس'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('تجميد منافس'));
    await tester.pumpAndSettle();
    // The name is also in the small players row; the sheet's is on top.
    await tester.tap(find.text('نورة').last);
    await tester.pumpAndSettle();
    expect(backend.gameCalls, contains('lifeline freeze p2'));
  });

  testWidgets('reveal: my points, the answer, who used what', (tester) async {
    await startGame(
      tester,
      gameJson('reveal', {
        'rule': rule('mcq'),
        'question': question('أكبر كوكب؟'),
        'me': {'points': 20},
        'reveal': {
          'answers': [
            {'id': 'a1', 'position': 1, 'text': 'المشتري', 'correct': true},
            {'id': 'a2', 'position': 2, 'text': 'زحل', 'correct': false},
          ],
          'players': [
            {
              'user_id': 'g1',
              'name': 'سعد',
              'points': 20,
              'correct': true,
              'lifeline': 'double',
              'lifeline_name': {'ar': 'مضاعفة النقاط'},
            },
          ],
        },
      }),
    );
    // My big points, and my row.
    expect(find.text('+20'), findsNWidgets(2));
    expect(find.text('المشتري'), findsOneWidget);
    expect(find.text('زحل'), findsNothing);
    expect(find.text('استخدم: مضاعفة النقاط'), findsOneWidget);
  });

  testWidgets('top ten reveal: every answer, its points, who found it', (
    tester,
  ) async {
    final r = rule('top_ten');
    (r['format'] as Map)['params'] = {
      'attempts': 1,
      'rank_points': [1, 2, 3],
    };
    await startGame(
      tester,
      gameJson('reveal', {
        'rule': r,
        'question': question('أشهر الفواكه'),
        'me': {'points': 3},
        'reveal': {
          'answers': [
            {'id': 'a1', 'position': 1, 'text': 'تفاح', 'correct': true},
            {'id': 'a2', 'position': 2, 'text': 'موز', 'correct': true},
            {'id': 'a3', 'position': 3, 'text': 'كيوي', 'correct': true},
          ],
          'players': [
            {
              'user_id': 'p2',
              'name': 'نورة',
              'points': 3,
              'correct': true,
              'found': [3],
            },
          ],
        },
      }),
    );
    expect(find.text('موز'), findsOneWidget, reason: 'nobody wrote it');
    expect(find.text('لم يجدها أحد'), findsNWidgets(2));
    expect(find.text('+3'), findsWidgets, reason: 'the found place');
    expect(find.text('نورة'), findsWidgets, reason: 'who found it');
  });

  testWidgets('finished: the winner and the final standings', (tester) async {
    await startGame(
      tester,
      gameJson('finished', {
        'winner_ids': ['g1'],
      }),
    );
    expect(find.text('أنت الفائز!'), findsOneWidget);
    expect(find.text('بفارق 10 نقطة عن نورة'), findsOneWidget);
    expect(find.text('10 نقطة'), findsOneWidget, reason: 'the podium');
    expect(find.text('جاهز'), findsNothing);
  });

  testWidgets('remove two: the removed choices stay, struck and locked', (
    tester,
  ) async {
    final q = question(
      'أكبر كوكب؟',
      options: [('a1', 'المشتري'), ('a2', 'زحل'), ('a3', 'المريخ')],
    );
    // The server keeps removed choices in the list, flagged.
    q['options'] = [
      ...(q['options'] as List).take(2),
      {'id': 'a3', 'text': 'المريخ', 'removed': true},
    ];
    final backend = await startGame(
      tester,
      gameJson('question', {
        'rule': rule('mcq'),
        'question': q,
        'me': {'finished': false},
      }),
    );
    final mars = tester.widget<Text>(find.text('المريخ'));
    expect(mars.style?.decoration, TextDecoration.lineThrough);
    await tester.tap(find.text('المريخ'));
    await tester.pumpAndSettle();
    expect(backend.gameCalls.where((c) => c.startsWith('answer')), isEmpty);
  });
}
