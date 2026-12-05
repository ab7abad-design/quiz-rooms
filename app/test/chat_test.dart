import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quiz_rooms/backend/backend.dart';
import 'package:quiz_rooms/models/models.dart';

import 'rooms_test.dart' show enterWaitingRoom;
import 'support.dart';

Future<void> openPublicChat(WidgetTester tester, FakeBackend backend) async {
  await pumpApp(tester, backend);
  await tester.tap(find.byTooltip('المحادثة'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a guest reads the public chat but cannot write', (tester) async {
    final backend = FakeBackend()
      ..publicHistory.add(
        PublicMessage(
          id: 1,
          userId: 'u2',
          name: 'فهد',
          body: 'مساء الخير',
          createdAt: DateTime(2026),
          badge: 'مشرف',
        ),
      );
    await openPublicChat(tester, backend);
    expect(find.text('مساء الخير'), findsOneWidget);
    expect(find.text('مشرف'), findsOneWidget, reason: 'moderator badge');
    expect(find.textContaining('سجّل الدخول من «حسابي»'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
  });

  testWidgets('a registered player writes; new messages arrive live', (
    tester,
  ) async {
    final backend = FakeBackend()..guest = false;
    await openPublicChat(tester, backend);
    await tester.enterText(find.byType(TextField), 'هلا بالجميع');
    await tester.tap(find.byTooltip('إرسال'));
    await tester.pumpAndSettle();
    expect(backend.chatCalls, contains('public هلا بالجميع'));
    expect(find.text('هلا بالجميع'), findsOneWidget);

    backend.publicSays('u3', 'نورة', 'أهلين');
    await tester.pumpAndSettle();
    expect(find.text('أهلين'), findsOneWidget);
  });

  testWidgets('a banned player is told until when and why', (tester) async {
    final backend = FakeBackend()
      ..guest = false
      ..publicChatFailure = const BackendFailure(
        'account_banned',
        code: '22023',
        details: '{"reason": "سب", "until": null}',
      );
    await openPublicChat(tester, backend);
    await tester.enterText(find.byType(TextField), 'مرحبا');
    await tester.tap(find.byTooltip('إرسال'));
    await tester.pumpAndSettle();
    expect(find.textContaining('حسابك محظور بشكل دائم'), findsOneWidget);
    expect(find.textContaining('السبب: سب'), findsOneWidget);
  });

  testWidgets('tap a message: report or mute; muted messages disappear', (
    tester,
  ) async {
    final backend = FakeBackend();
    await openPublicChat(tester, backend);
    backend.publicSays('u4', 'مزعج', 'رسالة مزعجة');
    await tester.pumpAndSettle();

    await tester.tap(find.text('رسالة مزعجة'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('إبلاغ عن الرسالة'));
    await tester.pumpAndSettle();
    expect(backend.chatCalls.any((c) => c.startsWith('report')), isTrue);

    await tester.tap(find.text('رسالة مزعجة'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('كتم مزعج'));
    await tester.pumpAndSettle();
    expect(find.text('رسالة مزعجة'), findsNothing);
    expect(backend.mutedIds, contains('u4'));
  });

  testWidgets('room chat: presets, bubble over the sender, unread badge', (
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

    backend.roomSays('p2', 'p1');
    await tester.pumpAndSettle();
    // Bubble above Noura on the game tab (and an unread dot on chat).
    expect(find.text('السلام عليكم'), findsOneWidget);

    await tester.tap(find.text('الدردشة'));
    await tester.pumpAndSettle();
    expect(find.text('نورة'), findsOneWidget);

    // Guests cannot use exclusive presets.
    final gold = find.widgetWithText(ActionChip, 'الذهبي وصل');
    expect(tester.widget<ActionChip>(gold).onPressed, isNull);
    await tester.tap(find.widgetWithText(ActionChip, 'السلام عليكم'));
    await tester.pumpAndSettle();
    expect(backend.chatCalls, contains('room p1'));
  });
}
