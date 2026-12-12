// Step 23, A5: top ten and the category board as designed.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quiz_rooms/backend/backend.dart';
import 'package:quiz_rooms/models/models.dart';
import 'package:quiz_rooms/ui/speech_bubble.dart';

import 'a5_fixtures.dart';
import 'rooms_test.dart' show enterWaitingRoom;
import 'support.dart';

Future<FakeBackend> _start(
  WidgetTester tester,
  Map<String, dynamic> game,
) async {
  final backend = FakeBackend()..game = game;
  await enterWaitingRoom(tester, backend);
  backend.players = [
    ...backend.players,
    const RoomPlayer(userId: 'p2', name: 'نورة'),
  ];
  backend.status = RoomStatus.playing;
  backend.serverChanged();
  await tester.pumpAndSettle();
  return backend;
}

Future<void> _frames(WidgetTester tester, [int count = 20]) async {
  for (var i = 0; i < count; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void _motionOn(WidgetTester tester) =>
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures();

void _hardMode(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 1920);
  tester.view.devicePixelRatio = 3;
  tester.platformDispatcher.textScaleFactorTestValue = 1.3;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  _motionOn(tester);
}

Future<void> _show(
  WidgetTester tester,
  FakeBackend backend,
  Map<String, dynamic> game,
) async {
  backend.game = game;
  backend.serverChanged();
  await tester.pumpAndSettle();
}

Future<void> _send(WidgetTester tester, String text) async {
  await tester.enterText(find.byType(TextField), text);
  await tester.testTextInput.receiveAction(TextInputAction.send);
  await tester.pumpAndSettle();
}

Future<void> _plan(WidgetTester tester, String name) async {
  await tester.ensureVisible(find.text(name));
  await tester.tap(find.text(name));
  await tester.pumpAndSettle();
}

void main() {
  for (final MapEntry(key: name, value: game) in a5Rounds().entries) {
    testWidgets('$name: motion on, 360 wide, font 1.3', (tester) async {
      final backend = await _start(tester, a5Rounds()['board']!);
      _hardMode(tester);
      backend.game = game;
      backend.serverChanged();
      await _frames(tester);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets('board: the tapped tile of two is the one picked', (
    tester,
  ) async {
    final backend = await _start(
      tester,
      gameJson('board', {
        'board': boardJson(perLevel: 2),
        'side': {'user_id': 'g1', 'name': 'سعد'},
      }),
    );
    // The first 300 is taken, so the one left is the second.
    await tester.tap(find.bySemanticsLabel('عواصم 300'));
    // The board stays locked (a moving line) until the next screen comes.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(backend.gameCalls, contains('pick c1 1 #2'));
  });

  testWidgets('board: a won tile names the winner, a lost one is burned', (
    tester,
  ) async {
    await _start(tester, a5Rounds()['board']!);
    expect(find.bySemanticsLabel('عواصم 300، أخذها أنت'), findsOneWidget);
    expect(find.bySemanticsLabel('أعلام الدول 300، احترقت'), findsOneWidget);
    expect(find.byIcon(Icons.check_rounded), findsWidgets);
    expect(find.byIcon(Icons.close_rounded), findsWidgets);
  });

  testWidgets('board: not my turn says who picks, and picks nothing', (
    tester,
  ) async {
    final backend = await _start(
      tester,
      gameJson('board', {
        'board': boardJson(),
        'side': {'user_id': 'p2', 'name': 'نورة'},
      }),
    );
    await tester.tap(find.text('600').first);
    await tester.pumpAndSettle();
    expect(find.text('ليس دورك، الآن يختار نورة'), findsOneWidget);
    expect(backend.gameCalls.where((c) => c.startsWith('pick')), isEmpty);
  });

  testWidgets('board: a planned lifeline is used on the rule card', (
    tester,
  ) async {
    final backend = await _start(tester, a5Rounds()['board']!);
    await _plan(tester, 'مضاعفة النقاط');
    expect(backend.gameCalls.where((c) => c.startsWith('lifeline')), isEmpty);
    await _show(tester, backend, a5Rounds()['board rule']!);
    expect(backend.gameCalls, contains('lifeline double'));
  });

  testWidgets('board: a planned lifeline that does not fit is not spent', (
    tester,
  ) async {
    final backend = await _start(tester, a5Rounds()['board']!);
    await _plan(tester, 'مضاعفة النقاط');
    await _show(tester, backend, {
      ...a5Rounds()['board rule']!,
      'lifelines': <Object>[],
      'lifelines_off': [boardLifelines.first],
    });
    expect(
      find.text('«مضاعفة النقاط» لا تناسب سؤال هذه الخانة، ولم تُحسب عليك'),
      findsOneWidget,
    );
    expect(backend.gameCalls.where((c) => c.startsWith('lifeline')), isEmpty);
  });

  testWidgets('board: a lifeline on a rival waits for the card', (
    tester,
  ) async {
    await _start(tester, a5Rounds()['board']!);
    await _plan(tester, 'تجميد منافس');
    expect(find.textContaining('من بطاقة القانون'), findsOneWidget);
  });

  testWidgets('board: only who answers sees lifelines on the card', (
    tester,
  ) async {
    await _start(tester, {
      ...a5Rounds()['board rule']!,
      'side': {'user_id': 'p2', 'name': 'نورة', 'points': 600},
    });
    expect(find.text('مضاعفة النقاط'), findsNothing);
    expect(find.text('يجيب: نورة'), findsOneWidget);
  });

  testWidgets('chat bubbles on top ten and on the board', (tester) async {
    final backend = await _start(tester, a5Rounds()['board']!);
    backend.roomSays('p2', 'p1');
    await tester.pumpAndSettle();
    expect(find.byType(SpeechBubble), findsOneWidget, reason: 'board');
    for (final name in ['board question', 'top ten', 'top ten reveal']) {
      await _show(tester, backend, a5Rounds()[name]!);
      expect(find.byType(SpeechBubble), findsOneWidget, reason: name);
    }
  });

  for (final name in ['board', 'top ten']) {
    testWidgets('$name: the vote to kick starts from the players', (
      tester,
    ) async {
      final backend = await _start(tester, a5Rounds()[name]!);
      await tester.tap(find.text('نورة').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('تصويت لطرده'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'تصويت لطرده'));
      await tester.pumpAndSettle();
      expect(backend.roomCalls, contains('kick p2'));
    });
  }

  testWidgets('top ten: a sign flips when found', (tester) async {
    final game = a5Rounds()['top ten']!;
    final backend = await _start(tester, {...game, 'locked': <Object>[]});
    expect(find.text('تين'), findsNothing);
    _motionOn(tester);
    backend.game = game;
    backend.serverChanged();
    await tester.pump();
    await tester.pump();
    expect(find.text('تين'), findsNothing, reason: 'still turning');
    await _frames(tester);
    expect(find.text('تين'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('top ten: a right answer says its place and points', (
    tester,
  ) async {
    final backend = await _start(tester, a5Rounds()['top ten']!);
    backend.judge = (_) => const AnswerOutcome(result: 'correct', position: 2);
    await _send(tester, 'موز');
    expect(find.text('أحسنت! المركز 2 · +20'), findsOneWidget);
  });

  testWidgets('top ten: a taken answer names who found it', (tester) async {
    final backend = await _start(tester, a5Rounds()['top ten']!);
    backend.judge = (_) => const AnswerOutcome(result: 'locked', position: 9);
    await _send(tester, 'تين');
    expect(find.textContaining('وجدها نورة قبلك'), findsOneWidget);
  });

  testWidgets('top ten: a miss says how many tries are left', (tester) async {
    final backend = await _start(tester, a5Rounds()['top ten']!);
    backend.judge = (_) => const AnswerOutcome(result: 'wrong');
    await _send(tester, 'خيار');
    expect(find.text('ليست ضمن العشرة · باقي 1 محاولات'), findsOneWidget);
  });

  testWidgets('top ten counting mistakes: right answers cost nothing', (
    tester,
  ) async {
    final game = a5Rounds()['top ten']!;
    final rule = game['rule'] as Map<String, dynamic>;
    final format = rule['format'] as Map<String, dynamic>;
    final wrongOnly = {
      ...game,
      'rule': {
        ...rule,
        'format': {
          ...format,
          'params': {
            ...format['params'] as Map<String, dynamic>,
            'count_wrong_only': true,
          },
        },
      },
      // Three guesses, two of them right: one mistake used of three.
      'me': {...game['me'] as Map<String, dynamic>, 'attempts': 3, 'wrong': 1},
    };
    final backend = await _start(tester, wrongOnly);
    expect(find.text('أخطاؤك المسموحة'), findsOneWidget);
    backend.judge = (_) => const AnswerOutcome(result: 'wrong');
    await _send(tester, 'خيار');
    expect(find.text('ليست ضمن العشرة · باقي 1 أخطاء'), findsOneWidget);
  });

  testWidgets('top ten teams: the rule card says the shared tries', (
    tester,
  ) async {
    await _start(tester, a5Rounds()['top ten rule']!);
    expect(find.textContaining('لفريقك 5 محاولات مشتركة'), findsOneWidget);
  });

  testWidgets('board intro: says the question passes, and counts tiles', (
    tester,
  ) async {
    await _start(tester, a5Rounds()['board intro']!);
    expect(find.textContaining('انتقل السؤال للفريق الآخر'), findsOneWidget);
    expect(find.text('عدد الخانات: 6'), findsOneWidget);
  });

  testWidgets('board reveal: burned, and a row only for who had a go', (
    tester,
  ) async {
    await _start(tester, a5Rounds()['board reveal']!);
    expect(find.text('احترقت الخانة، لا نقاط'), findsOneWidget);
    expect(find.text('جدة'), findsOneWidget);
    expect(find.text('نورة'), findsNothing);
  });
}
