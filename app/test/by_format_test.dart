// «حسب النمط»: the creator picks one question format for every round.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quiz_rooms/models/models.dart';

import 'game_test.dart' show startGame;
import 'rooms_test.dart' show openMode;
import 'support.dart';

const _formats = [
  FormatInfo(key: 'top_ten', name: 'توب تن'),
  FormatInfo(key: 'mcq', name: 'خيارات متعددة'),
];

void main() {
  testWidgets('the create page offers the mode\'s formats and sends the '
      'chosen one', (tester) async {
    final backend = FakeBackend()
      ..modeOptions = const ['format']
      ..modeFormats = _formats;
    await openMode(tester, backend);
    await tester.tap(find.text('أنشئ غرفة سؤال سريع'));
    await tester.pumpAndSettle();
    expect(find.text('شكل الأسئلة'), findsOneWidget);
    final first = find.widgetWithText(ChoiceChip, 'توب تن');
    expect(
      tester.widget<ChoiceChip>(first).selected,
      isTrue,
      reason: 'the first format is chosen at first',
    );

    await tester.tap(find.text('خيارات متعددة'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('إنشاء الغرفة'));
    await tester.tap(find.text('إنشاء الغرفة'));
    await tester.pumpAndSettle();
    expect(backend.roomCalls, contains('create format=mcq'));
  });

  testWidgets('a mode without the option shows no formats', (tester) async {
    final backend = FakeBackend()..modeFormats = _formats;
    await openMode(tester, backend);
    await tester.tap(find.text('أنشئ غرفة سؤال سريع'));
    await tester.pumpAndSettle();
    expect(find.text('شكل الأسئلة'), findsNothing);
    await tester.ensureVisible(find.text('إنشاء الغرفة'));
    await tester.tap(find.text('إنشاء الغرفة'));
    await tester.pumpAndSettle();
    expect(backend.roomCalls.where((c) => c.contains('format=')), isEmpty);
  });

  testWidgets('the room card says the format', (tester) async {
    final backend = FakeBackend()
      ..openRooms = [
        const RoomSummary(
          id: 'r1',
          code: 'OPEN77',
          hostName: 'سارة',
          players: 1,
          maxPlayers: 4,
          teamsEnabled: false,
          modeKey: 'quick',
          formatKey: 'mcq',
          formatName: 'خيارات متعددة',
        ),
      ];
    await openMode(tester, backend);
    expect(find.text('خيارات متعددة'), findsOneWidget);
  });

  testWidgets('the intro speaks of the one format', (tester) async {
    await startGame(
      tester,
      gameJson('intro'),
      FakeBackend()..formatKey = 'mcq',
    );
    expect(find.textContaining('كل الجولات بشكل واحد للأسئلة'), findsOneWidget);
  });
}
