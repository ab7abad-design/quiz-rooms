// Step 23 review: the owner's notes on the redesigned pages.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quiz_rooms/backend/backend.dart';
import 'package:quiz_rooms/models/models.dart';
import 'package:quiz_rooms/screens/game/game_inputs.dart';

import 'game_test.dart' show startGame;
import 'support.dart';

void main() {
  testWidgets('the bottom bar takes its icons and button colour from the '
      'dashboard', (tester) async {
    final backend = FakeBackend()
      ..extraSettings = {
        'theme.nav_icon_news': 'bell',
        'theme.nav_button_color': '#12a6c8',
      };
    await pumpApp(tester, backend);
    expect(find.byIcon(Icons.notifications_rounded), findsOneWidget);
    expect(find.byIcon(Icons.campaign_rounded), findsNothing);
    final button = tester
        .widgetList<DecoratedBox>(find.byType(DecoratedBox))
        .map((b) => b.decoration)
        .whereType<BoxDecoration>()
        .where((d) => d.shape == BoxShape.circle && d.boxShadow != null);
    expect(button.map((d) => d.color), contains(const Color(0xFF12A6C8)));
  });

  testWidgets('a mode\'s full page shows «كيف تلعب» steps', (tester) async {
    final backend = FakeBackend()..modeSteps = const ['اختر غرفة', 'أجب بسرعة'];
    await pumpApp(tester, backend);
    await tester.tap(find.text('سؤال سريع'));
    await tester.pumpAndSettle();
    expect(find.text('كيف تلعب'), findsOneWidget);
    expect(find.text('أجب بسرعة'), findsOneWidget);
  });

  testWidgets('a picked answer takes the dashboard colour, not green', (
    tester,
  ) async {
    final backend = FakeBackend()
      ..extraSettings = {'theme.picked_color': '#ffd23f'};
    await startGame(
      tester,
      gameJson('question', {
        'rule': rule('mcq'),
        'question': question('أكبر كوكب؟', options: [('a1', 'المشتري')]),
        'me': {'finished': true, 'choice': 'a1'},
      }),
      backend,
    );
    final ctx = tester.element(find.byType(AnswerOption));
    expect(pickedColor(ctx), const Color(0xFFFFD23F));
    final box = tester
        .widgetList<AnimatedContainer>(
          find.descendant(
            of: find.byType(AnswerOption),
            matching: find.byType(AnimatedContainer),
          ),
        )
        .first;
    expect((box.decoration as BoxDecoration).color, const Color(0xFFFFD23F));
  });

  testWidgets('a saved typed answer shows no «تم حفظ جوابك» line', (
    tester,
  ) async {
    final backend = FakeBackend();
    await startGame(
      tester,
      gameJson('question', {
        'rule': rule('typed'),
        'question': question('ما عاصمة عُمان؟'),
        'me': {'finished': false},
      }),
      backend,
    );
    backend.judge = (_) => const AnswerOutcome(result: 'saved');
    await tester.enterText(find.byType(TextField), 'مسقط');
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pumpAndSettle();
    expect(backend.gameCalls.any((c) => c.startsWith('answer')), isTrue);
    expect(find.text('تم حفظ جوابك'), findsNothing);
  });

  testWidgets('the rooms page opens on «الكل» and lists every mode', (
    tester,
  ) async {
    final backend = FakeBackend()
      ..moreModes = const [
        GameModeInfo(key: 'board', name: 'لوحة الفئات', description: ''),
      ];
    await pumpApp(tester, backend);
    await tester.tap(find.byTooltip('الغرف'));
    await tester.pumpAndSettle();
    expect(find.text('الكل'), findsOneWidget);
    expect(backend.roomCalls, contains('list '), reason: 'every mode');
    expect(find.text('لا توجد غرف الآن'), findsOneWidget);

    await tester.tap(find.text('لوحة الفئات'));
    await tester.pumpAndSettle();
    expect(backend.roomCalls, contains('list board'));
  });

  testWidgets('the account reloads when the match ends and starts again', (
    tester,
  ) async {
    final backend = await startGame(
      tester,
      gameJson('finished', {
        'winner_ids': ['g1'],
      }),
    );
    final before = backend.accountLoads;
    backend.status = RoomStatus.finished;
    backend.serverChanged();
    await tester.pumpAndSettle();
    backend.status = RoomStatus.waiting;
    backend.serverChanged();
    await tester.pumpAndSettle();
    expect(backend.accountLoads, greaterThanOrEqualTo(before + 2));
  });
}
