import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quiz_rooms_admin/backend/admin_backend.dart';

import 'bank_test.dart' show pumpApp;
import 'fake_backend.dart';

FakeBackend chatBackend(List<String> permissions) {
  final b = FakeBackend(
    user: const AdminUser(id: 'mod', email: 'mod@test.local'),
    permissions: permissions,
    tables: {
      'chat_presets': [
        {
          'id': 'p1',
          'text': {'ar': 'بالتوفيق'},
          'exclusive': false,
          'enabled': true,
          'sort': 10,
        },
      ],
      'banned_words': [
        {'id': 'w1', 'word': 'سيئة', 'action': 'reject'},
      ],
      'profiles': [
        {'id': 'u1', 'display_name': 'مشاغب'},
        {'id': 'u2', 'display_name': 'مبلّغ'},
      ],
      'public_messages': [
        {
          'id': 7,
          'user_id': 'u1',
          'body': 'رسالة مزعجة',
          'created_at': '2026-11-18T10:00:00Z',
          'deleted_at': null,
        },
      ],
      'chat_reports': [
        {
          'id': 'r1',
          'message_id': 7,
          'reporter_id': 'u2',
          'reason': 'إزعاج',
          'status': 'open',
          'created_at': '2026-11-18T10:01:00Z',
        },
      ],
      'chat_bans': [],
    },
  );
  for (final f in [
    'mod_delete_message',
    'mod_dismiss_report',
    'mod_restrict_user',
    'mod_lift_restriction',
  ]) {
    b.functions[f] = (_) => null;
  }
  return b;
}

void main() {
  testWidgets('a moderator sees a report and deletes the message', (
    tester,
  ) async {
    final backend = chatBackend(['chat.moderate']);
    await pumpApp(tester, backend);

    expect(find.text('الإشراف على الدردشة'), findsWidgets);
    expect(
      find.text('عبارات الغرف'),
      findsNothing,
      reason: 'needs chat.config',
    );
    expect(find.text('رسالة مزعجة'), findsOneWidget);
    expect(find.text('مشاغب'), findsOneWidget);
    expect(find.text('أبلغ عنها: مبلّغ: إزعاج'), findsOneWidget);

    await tester.tap(find.text('حذف الرسالة'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'حذف'));
    await tester.pumpAndSettle();
    expect(backend.writes, contains('call mod_delete_message {message: 7}'));
  });

  testWidgets('a moderator mutes the sender for a day', (tester) async {
    final backend = chatBackend(['chat.moderate']);
    await pumpApp(tester, backend);

    await tester.tap(find.text('كتم أو حظر المرسل'));
    await tester.pumpAndSettle();
    expect(find.text('تقييد مشاغب'), findsOneWidget);
    await tester.tap(find.text('يوم'));
    await tester.enterText(find.byType(TextField), 'إزعاج متكرر');
    await tester.tap(find.widgetWithText(FilledButton, 'تأكيد'));
    await tester.pumpAndSettle();
    expect(
      backend.writes,
      contains(
        'call mod_restrict_user {target: u1, kind: mute, minutes: 1440, '
        'reason: إزعاج متكرر}',
      ),
    );
  });

  testWidgets('chat config adds an exclusive preset and a banned word', (
    tester,
  ) async {
    final backend = chatBackend(['chat.config']);
    await pumpApp(tester, backend);
    expect(find.text('الإشراف على الدردشة'), findsNothing);

    // The first section it may open is the presets page.
    expect(find.text('بالتوفيق'), findsOneWidget);
    await tester.tap(find.text('عبارة جديدة'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'أسطورة!');
    await tester.tap(find.text('حصرية'));
    await tester.tap(find.widgetWithText(FilledButton, 'حفظ'));
    await tester.pumpAndSettle();
    final insert = backend.writes.singleWhere(
      (w) => w.startsWith('insert chat_presets'),
    );
    expect(insert, contains('exclusive: true'));
    expect(insert, contains('sort: 20'));

    await tester.tap(find.text('الكلمات الممنوعة').first);
    await tester.pumpAndSettle();
    expect(find.text('سيئة · رفض'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'كلمة');
    await tester.tap(find.text('إخفاء'));
    await tester.tap(find.widgetWithText(FilledButton, 'إضافة'));
    await tester.pumpAndSettle();
    expect(
      backend.writes,
      contains('insert banned_words {word: كلمة, action: mask}'),
    );
    expect(find.text('كلمة · إخفاء'), findsOneWidget);
  });
}
