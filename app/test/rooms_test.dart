import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quiz_rooms/models/models.dart';

import 'package:quiz_rooms/ui/pill_button.dart';

import 'support.dart';

Future<void> openMode(WidgetTester tester, FakeBackend backend) async {
  await pumpApp(tester, backend);
  await tester.tap(find.byTooltip('الغرف'));
  await tester.pumpAndSettle();
}

/// From the rooms page: type a code and reach the «من أنت؟» page.
Future<void> enterCode(WidgetTester tester, String code) async {
  await tester.enterText(find.byType(TextField), code);
  await tester.tap(find.text('دخول'));
  await tester.pumpAndSettle();
}

/// Lands in the waiting room as the only player.
Future<void> enterWaitingRoom(WidgetTester tester, FakeBackend backend) async {
  await openMode(tester, backend);
  await enterCode(tester, 'abc234');
  await tester.enterText(find.byType(TextField), 'سعد');
  await tester.pump(); // the join button enables once a name is typed
  await tester.tap(find.text('ادخل الغرفة'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('empty list invites to create; «الكل» or chosen groups', (
    tester,
  ) async {
    final backend = FakeBackend();
    await openMode(tester, backend);
    expect(find.text('لا توجد غرف سؤال سريع الآن'), findsOneWidget);

    await tester.tap(find.text('أنشئ غرفة سؤال سريع'));
    await tester.pumpAndSettle();
    final submit = find.widgetWithText(PillButton, 'إنشاء الغرفة');
    // «الكل» is on at first, so the room can be created at once.
    expect(tester.widget<PillButton>(submit).onPressed, isNotNull);

    // Choosing one group turns «الكل» off; none chosen = no room.
    await tester.tap(find.text('جغرافيا'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('جغرافيا'));
    await tester.pumpAndSettle();
    expect(tester.widget<PillButton>(submit).onPressed, isNull);
    await tester.tap(find.text('جغرافيا'));
    await tester.pumpAndSettle();
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(backend.roomCalls, contains('create quick groups=[g1]'));
    // Next comes the name and character page.
    expect(find.text('من أنت؟'), findsOneWidget);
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
    expect(find.text('ممتلئة'), findsOneWidget);
    await tester.tap(find.text('غرفة فهد'));
    await tester.pumpAndSettle();
    expect(find.text('من أنت؟'), findsNothing);
  });

  testWidgets('join by code: the code is upper-cased', (tester) async {
    final backend = FakeBackend();
    await enterWaitingRoom(tester, backend);
    expect(backend.roomCalls, contains('join ABC234 سعد'));
    expect(find.textContaining('ABC234'), findsOneWidget);
    expect(find.text('سعد'), findsOneWidget);
  });

  testWidgets('board room: incomplete categories are not offered', (
    tester,
  ) async {
    final backend = FakeBackend()
      ..board = true
      ..completeCategories = {'c1'};
    await enterWaitingRoom(tester, backend);
    await tester.scrollUntilVisible(
      find.text('عواصم'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('عواصم'), findsOneWidget);
    expect(find.text('أعلام'), findsNothing);
  });

  testWidgets('ready needs a second player and a category', (tester) async {
    final backend = FakeBackend();
    await enterWaitingRoom(tester, backend);
    PillButton readyButton() => tester.widget<PillButton>(
      find.byWidgetPredicate(
        (w) => w is PillButton && w.label.startsWith('جاهز'),
      ),
    );
    expect(find.text('بانتظار انضمام لاعب آخر على الأقل'), findsOneWidget);
    expect(readyButton().onPressed, isNull);

    backend.players = [
      ...backend.players,
      const RoomPlayer(userId: 'p2', name: 'نورة'),
    ];
    backend.serverChanged();
    await tester.pumpAndSettle();
    expect(find.text('نورة'), findsOneWidget);
    expect(find.text('اختر فئتك أولاً'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('عواصم'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('عواصم'));
    await tester.pumpAndSettle();
    expect(backend.roomCalls, contains('pick [c1]'));
    expect(readyButton().onPressed, isNotNull);
    expect(readyButton().label, 'جاهز (0/2)');

    await tester.tap(find.text('جاهز (0/2)'));
    await tester.pumpAndSettle();
    expect(backend.roomCalls, contains('ready true'));
  });

  testWidgets('a running countdown is shown; at zero the phone asks to start', (
    tester,
  ) async {
    final backend = FakeBackend()
      ..deadline = DateTime.now().add(const Duration(seconds: 2));
    await enterWaitingRoom(tester, backend);
    expect(find.textContaining('تبدأ بعد'), findsOneWidget);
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
    expect(find.text('عندك كود غرفة؟'), findsOneWidget);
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
    await tester.scrollUntilVisible(
      find.text('خرائط'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.bySemanticsLabel(RegExp('^خرائط · ذهبي فقط')), findsOneWidget);
    await tester.ensureVisible(find.text('خرائط'));
    await tester.pumpAndSettle();
    // The lock overlay is on top of the name: the tap lands on it.
    await tester.tap(find.text('خرائط'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(backend.roomCalls.where((c) => c.startsWith('pick')), isEmpty);
  });

  testWidgets('test mode: the host can start alone at once', (tester) async {
    final backend = FakeBackend()
      ..testMode = true
      ..game = gameJson('intro');
    await enterWaitingRoom(tester, backend);
    // Test mode also unlocks reserved categories.
    await tester.scrollUntilVisible(
      find.text('خرائط'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.text('خرائط'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('خرائط'));
    await tester.pumpAndSettle();
    expect(backend.roomCalls, contains('pick [c3]'));
    await tester.tap(find.text('ابدأ الآن (وضع التجربة)'));
    await tester.pumpAndSettle();
    expect(backend.roomCalls, contains('force'));
    expect(find.text('طريقة اللعب'), findsOneWidget);
  });

  testWidgets('players do not see the test-mode button', (tester) async {
    await enterWaitingRoom(tester, FakeBackend());
    expect(find.text('ابدأ الآن (وضع التجربة)'), findsNothing);
  });

  testWidgets('quick join enters the open room, or says there is none', (
    tester,
  ) async {
    final backend = FakeBackend();
    await openMode(tester, backend);
    await tester.tap(find.text('دخول سريع'));
    await tester.pumpAndSettle();
    expect(find.text('لا توجد غرف متاحة'), findsOneWidget);

    backend.openRooms = const [
      RoomSummary(
        id: 'r7',
        code: 'OPEN77',
        hostName: 'سارة',
        players: 1,
        maxPlayers: 4,
        teamsEnabled: false,
      ),
    ];
    await tester.tap(find.text('دخول سريع'));
    await tester.pumpAndSettle();
    expect(find.text('من أنت؟'), findsOneWidget);
  });

  testWidgets('a private room shows its badge and no way in from the list', (
    tester,
  ) async {
    final backend = FakeBackend()
      ..openRooms = const [
        RoomSummary(
          id: 'r8',
          code: null,
          hostName: 'هند',
          players: 1,
          maxPlayers: 4,
          teamsEnabled: false,
          isPrivate: true,
          name: 'أصدقاء الحي',
        ),
      ];
    await openMode(tester, backend);
    expect(find.text('أصدقاء الحي'), findsOneWidget);
    expect(find.text('خاص'), findsOneWidget);
    await tester.tap(find.text('أصدقاء الحي'));
    await tester.pumpAndSettle();
    expect(find.text('من أنت؟'), findsNothing);
  });

  testWidgets('character: gold parts are locked; a new look is saved', (
    tester,
  ) async {
    final backend = FakeBackend();
    await openMode(tester, backend);
    await enterCode(tester, 'abc234');
    await tester.tap(find.bySemanticsLabel('ذهبي'));
    await tester.pump();
    expect(find.text('خاص بـذهبي'), findsOneWidget);

    await tester.tap(find.text('الوجه'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('غمزة'));
    await tester.enterText(find.byType(TextField), 'سعد');
    await tester.pump();
    await tester.tap(find.text('ادخل الغرفة'));
    await tester.pumpAndSettle();
    expect(backend.roomCalls, contains('bot pink wink none'));
    expect(backend.roomCalls, contains('join ABC234 سعد'));
  });

  testWidgets('after creating, the invite sheet shows the code', (
    tester,
  ) async {
    final backend = FakeBackend();
    await openMode(tester, backend);
    await tester.tap(find.text('أنشئ غرفة سؤال سريع'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('جغرافيا'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('إنشاء الغرفة'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'سعد');
    await tester.pump();
    await tester.tap(find.text('ادخل الغرفة'));
    await tester.pumpAndSettle();
    expect(find.text('ادعُ أصدقاءك'), findsOneWidget);
    expect(find.text('نسخ الدعوة'), findsOneWidget);
  });

  testWidgets('solo or teams is chosen on the create page only', (
    tester,
  ) async {
    final backend = FakeBackend()..modeOptions = const ['teams'];
    await openMode(tester, backend);
    await tester.tap(find.text('أنشئ غرفة سؤال سريع'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('فرق'));
    await tester.pumpAndSettle();
    expect(find.text('عدد الفرق'), findsOneWidget);
    await tester.ensureVisible(find.text('إنشاء الغرفة'));
    await tester.tap(find.text('إنشاء الغرفة'));
    await tester.pumpAndSettle();
    expect(backend.roomCalls, contains('create teams=true count=2'));
  });

  testWidgets('the waiting room no longer switches solo or teams', (
    tester,
  ) async {
    final backend = FakeBackend()..modeOptions = const ['teams'];
    await enterWaitingRoom(tester, backend);
    expect(find.text('فردي'), findsNothing);
    expect(find.text('فرق'), findsNothing);
  });
}
