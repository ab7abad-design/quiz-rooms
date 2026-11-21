import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quiz_rooms/models/models.dart';

import 'support.dart';

Future<void> openMode(WidgetTester tester, FakeBackend backend) async {
  await pumpApp(tester, backend);
  await tester.tap(find.text('سؤال سريع'));
  await tester.pumpAndSettle();
}

/// Lands in the waiting room as the only player.
Future<void> enterWaitingRoom(WidgetTester tester, FakeBackend backend) async {
  await openMode(tester, backend);
  await tester.tap(find.text('دخول بالكود'));
  await tester.pumpAndSettle();
  await tester.enterText(find.byType(TextField), 'abc234');
  await tester.tap(find.widgetWithText(FilledButton, 'دخول'));
  await tester.pumpAndSettle();
  await tester.enterText(find.byType(TextField), 'سعد');
  await tester.pump(); // the join button enables once a name is typed
  await tester.tap(find.text('دخول الغرفة'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('empty list invites to create; create needs a group', (
    tester,
  ) async {
    final backend = FakeBackend();
    await openMode(tester, backend);
    expect(find.textContaining('لا توجد غرف مفتوحة الآن'), findsOneWidget);

    await tester.tap(find.text('إنشاء غرفة'));
    await tester.pumpAndSettle();
    final submit = find.widgetWithText(FilledButton, 'إنشاء الغرفة');
    expect(tester.widget<FilledButton>(submit).onPressed, isNull);

    await tester.tap(find.text('جغرافيا'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(submit, 200);
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(backend.roomCalls, contains('create quick groups=[g1]'));
    // Next comes the name and picture page.
    expect(find.text('اسمك وصورتك في الغرفة'), findsOneWidget);
  });

  testWidgets('a full room cannot be joined from the list', (tester) async {
    final backend = FakeBackend()
      ..openRooms = const [
        RoomSummary(
          id: 'r9',
          code: 'FULL22',
          hostName: 'فهد',
          players: 4,
          maxPlayers: 4,
          teamsEnabled: false,
        ),
      ];
    await openMode(tester, backend);
    expect(find.text('غرفة فهد'), findsOneWidget);
    final full = find.widgetWithText(FilledButton, 'ممتلئة');
    expect(tester.widget<FilledButton>(full).onPressed, isNull);
  });

  testWidgets('join by code: the code is upper-cased', (tester) async {
    final backend = FakeBackend();
    await enterWaitingRoom(tester, backend);
    expect(backend.roomCalls, contains('join ABC234 سعد'));
    expect(find.text('ABC234'), findsOneWidget);
    expect(find.text('سعد'), findsOneWidget);
  });

  testWidgets('board room: incomplete categories are not offered', (
    tester,
  ) async {
    final backend = FakeBackend()
      ..board = true
      ..completeCategories = {'c1'};
    await enterWaitingRoom(tester, backend);
    await tester.scrollUntilVisible(find.text('عواصم'), 200);
    expect(find.text('عواصم'), findsOneWidget);
    expect(find.text('أعلام'), findsNothing);
  });

  testWidgets('ready needs a second player and a category', (tester) async {
    final backend = FakeBackend();
    await enterWaitingRoom(tester, backend);
    final ready = find.widgetWithText(FilledButton, 'جاهز');
    expect(find.text('بانتظار انضمام لاعب آخر على الأقل'), findsOneWidget);
    expect(tester.widget<FilledButton>(ready).onPressed, isNull);

    backend.players = [
      ...backend.players,
      const RoomPlayer(userId: 'p2', name: 'نورة'),
    ];
    backend.serverChanged();
    await tester.pumpAndSettle();
    expect(find.text('نورة'), findsOneWidget);
    expect(find.text('اختر فئتك أولاً'), findsOneWidget);

    await tester.scrollUntilVisible(find.text('عواصم'), 200);
    await tester.tap(find.text('عواصم'));
    await tester.pumpAndSettle();
    expect(backend.roomCalls, contains('pick [c1]'));
    expect(tester.widget<FilledButton>(ready).onPressed, isNotNull);

    await tester.tap(ready);
    await tester.pumpAndSettle();
    expect(backend.roomCalls, contains('ready true'));
    expect(find.text('إلغاء الجاهزية'), findsOneWidget);
  });

  testWidgets('a running countdown is shown; at zero the phone asks to start', (
    tester,
  ) async {
    final backend = FakeBackend()
      ..deadline = DateTime.now().add(const Duration(seconds: 2));
    await enterWaitingRoom(tester, backend);
    expect(find.textContaining('تبدأ اللعبة خلال'), findsOneWidget);
    // The countdown reads the real clock: let real time pass the deadline,
    // then let the once-a-second check run.
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 2500)),
    );
    await tester.pump(const Duration(seconds: 1));
    expect(backend.roomCalls, contains('advance'));
  });

  testWidgets('started: the room shows the game start', (tester) async {
    final backend = FakeBackend()..game = gameJson('intro');
    await enterWaitingRoom(tester, backend);
    backend.status = RoomStatus.playing;
    backend.serverChanged();
    await tester.pumpAndSettle();
    expect(find.text('طريقة اللعب'), findsOneWidget);
  });

  testWidgets('kicked: back to the list with a message', (tester) async {
    final backend = FakeBackend();
    await enterWaitingRoom(tester, backend);
    backend.myStatus = 'kicked';
    backend.serverChanged();
    await tester.pumpAndSettle();
    expect(find.text('أُخرجت من هذه الغرفة.'), findsOneWidget);
    expect(find.text('إنشاء غرفة'), findsOneWidget);
  });

  testWidgets('the host removes another player from their menu', (
    tester,
  ) async {
    final backend = FakeBackend();
    await enterWaitingRoom(tester, backend);
    backend.players = [
      ...backend.players,
      const RoomPlayer(userId: 'p2', name: 'نورة'),
    ];
    backend.serverChanged();
    await tester.pumpAndSettle();
    await tester.tap(find.text('نورة'));
    await tester.pumpAndSettle();
    // Before the start the host removes a player directly (no vote).
    await tester.tap(find.text('أخرِجه من الغرفة'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'أخرِجه من الغرفة'));
    await tester.pumpAndSettle();
    expect(backend.roomCalls, contains('host-kick p2'));
  });

  testWidgets('a gold-only category is shown locked to a guest', (
    tester,
  ) async {
    final backend = FakeBackend();
    await enterWaitingRoom(tester, backend);
    await tester.scrollUntilVisible(find.text('خرائط · ذهبي فقط'), 200);
    final chip = find.widgetWithText(FilterChip, 'خرائط · ذهبي فقط');
    expect(chip, findsOneWidget);
    expect(tester.widget<FilterChip>(chip).onSelected, isNull);
  });

  testWidgets('test mode: the host can start alone at once', (tester) async {
    final backend = FakeBackend()
      ..testMode = true
      ..game = gameJson('intro');
    await enterWaitingRoom(tester, backend);
    // Test mode also unlocks reserved categories.
    await tester.scrollUntilVisible(find.text('خرائط'), 200);
    expect(find.widgetWithText(FilterChip, 'خرائط'), findsOneWidget);
    await tester.tap(find.text('ابدأ الآن (وضع التجربة)'));
    await tester.pumpAndSettle();
    expect(backend.roomCalls, contains('force'));
    expect(find.text('طريقة اللعب'), findsOneWidget);
  });

  testWidgets('players do not see the test-mode button', (tester) async {
    await enterWaitingRoom(tester, FakeBackend());
    expect(find.text('ابدأ الآن (وضع التجربة)'), findsNothing);
  });
}
