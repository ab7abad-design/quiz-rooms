import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quiz_rooms_admin/backend/admin_backend.dart';

import 'bank_test.dart' show pumpApp;
import 'fake_backend.dart';

FakeBackend accountsBackend(List<String> permissions) {
  final b = FakeBackend(
    user: const AdminUser(id: 'mod', email: 'mod@test.local'),
    permissions: permissions,
  );
  var banned = false;
  b.functions['admin_stats'] = (p) => {
    'accounts': {
      'registered': 12,
      'guests': 30,
      'new_registered': 2,
      'new_guests': 5,
    },
    'active': {'day': 4, 'period': 9},
    'gold': 1,
    'banned': 0,
    'ad_rewards': 3,
    'rooms': [
      {
        'key': 'quick',
        'name': {'ar': 'سريع'},
        'total': 7,
        'waiting': 1,
        'playing': 0,
        'finished': 5,
        'closed': 1,
        'formats': [],
      },
      {
        'key': 'by_format',
        'name': {'ar': 'حسب النمط'},
        'total': 2,
        'waiting': 0,
        'playing': 0,
        'finished': 2,
        'closed': 0,
        'formats': [
          {
            'key': 'top_ten',
            'name': {'ar': 'توب تن'},
            'total': 2,
          },
        ],
      },
    ],
    'matches': {'finished': 7, 'avg_players': 3.5},
    'questions': {'approved': 162, 'pending': 116},
    'daily': [
      {'day': '2026-12-05', 'registered': 1, 'guests': 2, 'rooms': 3},
    ],
  };
  DbRow account() => {
    'id': 'u1',
    'email': 'player@test.local',
    'display_name': 'لاعب مشاغب',
    'is_anonymous': false,
    'created_at': '2026-12-01T10:00:00Z',
    'last_seen_at': '2026-12-05T10:00:00Z',
    'tier': 'normal',
    'tier_name': {'ar': 'عادي'},
    'ban': banned ? {'reason': 'سب', 'until': null} : null,
    'is_owner': false,
  };
  b.functions['admin_accounts'] = (p) => {
    'total': 1,
    'items': [account()],
  };
  b.functions['admin_account_detail'] = (p) => {
    ...account(),
    'providers': ['google'],
    'stats': {
      'matches': 4,
      'wins': 1,
      'answers_total': 20,
      'answers_correct': 12,
    },
    'rooms_created': 2,
    'rooms_joined': 4,
    'public_messages': 9,
    'reports_against': 3,
    'chat_restriction': null,
    'bans': [],
    'recent_rooms': [],
  };
  b.functions['admin_ban_account'] = (p) {
    banned = true;
    return 'b1';
  };
  b.functions['admin_unban_account'] = (p) {
    banned = false;
    return null;
  };
  return b;
}

void main() {
  testWidgets('stats.view shows the numbers and rooms per mode', (
    tester,
  ) async {
    final backend = accountsBackend(['stats.view']);
    await pumpApp(tester, backend);

    expect(find.text('الإحصائيات'), findsWidgets);
    expect(find.text('الحسابات'), findsWidgets, reason: 'menu group');
    expect(find.text('حسابات مسجّلة'), findsOneWidget);
    expect(find.text('30'), findsOneWidget);
    expect(find.text('7 غرفة'), findsOneWidget);
    expect(find.text('توب تن: 2'), findsOneWidget);
    expect(backend.writes, contains('call admin_stats {days: 7}'));

    await tester.tap(find.text('الكل').first);
    await tester.pumpAndSettle();
    expect(backend.writes, contains('call admin_stats {days: null}'));
  });

  testWidgets('accounts.manage bans a player for a week, then lifts it', (
    tester,
  ) async {
    final backend = accountsBackend(['accounts.manage']);
    await pumpApp(tester, backend);

    expect(find.text('لاعب مشاغب'), findsOneWidget);
    await tester.tap(find.text('لاعب مشاغب'));
    await tester.pumpAndSettle();
    expect(find.text('تفاصيل الحساب'), findsOneWidget);
    expect(find.text('بلاغات على رسائله: 3'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, 'حظر الحساب'));
    await tester.pumpAndSettle();
    expect(find.text('حظر لاعب مشاغب'), findsOneWidget);
    await tester.tap(find.text('أسبوع'));
    await tester.enterText(find.byType(TextField).last, 'سب');
    await tester.tap(find.widgetWithText(FilledButton, 'حظر الحساب').last);
    await tester.pumpAndSettle();
    expect(
      backend.writes,
      contains(
        'call admin_ban_account {target: u1, minutes: 10080, reason: سب}',
      ),
    );
    expect(find.text('محظور دائماً · سب'), findsOneWidget);

    await tester.tap(find.text('رفع الحظر'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'تأكيد'));
    await tester.pumpAndSettle();
    expect(backend.writes, contains('call admin_unban_account {target: u1}'));
  });
}
