import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quiz_rooms_admin/backend/admin_backend.dart';
import 'package:quiz_rooms_admin/main.dart';

import 'fake_backend.dart';

const owner = AdminUser(id: 'u-owner', email: 'owner@test.local');

Map<String, List<DbRow>> sampleTables() => {
  'app_settings': [
    {
      'key': 'room.kick_vote_pct',
      'value': 75,
      'value_type': 'int',
      'section': 'rooms',
      'description': {'ar': 'نسبة الموافقة على الطرد'},
    },
    {
      'key': 'ads.enabled',
      'value': false,
      'value_type': 'bool',
      'section': 'ads',
      'description': {'ar': 'تشغيل الإعلانات المكافئة'},
    },
  ],
  'app_versions': [
    {'platform': 'android', 'min_version': '1.0.0', 'latest_version': '1.0.0'},
  ],
  'ui_texts': [
    {'key': 'home.tab.games', 'locale': 'ar', 'value': 'أنواع الألعاب'},
  ],
  'game_modes': [
    {
      'id': 'm1',
      'key': 'quick',
      'name': {'ar': 'سؤال سريع'},
      'description': {'ar': 'كل سؤال بقانون عشوائي'},
      'enabled': true,
      'sort': 10,
    },
  ],
};

Future<void> pumpApp(
  WidgetTester tester,
  FakeBackend backend, {
  double height = 900,
}) async {
  tester.view.physicalSize = Size(1400, height);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(AdminApp(backend: backend));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('signed out: login page validates the email and sends a link', (
    tester,
  ) async {
    final backend = FakeBackend();
    await pumpApp(tester, backend);

    expect(find.text('أرسل رابط الدخول'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'not-an-email');
    await tester.tap(find.text('أرسل رابط الدخول'));
    await tester.pumpAndSettle();
    expect(find.text('اكتب بريداً صحيحاً'), findsOneWidget);
    expect(backend.sentLinks, isEmpty);

    await tester.enterText(find.byType(TextField), 'owner@test.local');
    await tester.tap(find.text('أرسل رابط الدخول'));
    await tester.pumpAndSettle();
    expect(backend.sentLinks.single.$1, 'owner@test.local');
    expect(find.textContaining('owner@test.local'), findsOneWidget);
  });

  testWidgets('signed out: Google sign-in returns to this page', (
    tester,
  ) async {
    final backend = FakeBackend();
    await pumpApp(tester, backend);
    await tester.tap(find.text('الدخول بـ Google'));
    await tester.pumpAndSettle();
    expect(backend.googleRedirects, hasLength(1));
    expect(backend.googleRedirects.single.hasQuery, isFalse);
  });

  testWidgets('an account without permissions sees the no-access page', (
    tester,
  ) async {
    final backend = FakeBackend(
      user: const AdminUser(id: 'p', email: 'player@test.local'),
    );
    await pumpApp(tester, backend);
    expect(find.text('لا توجد صلاحيات'), findsOneWidget);
    expect(find.text('الإعدادات'), findsNothing);
  });

  testWidgets('the menu shows only the sections a moderator may open', (
    tester,
  ) async {
    final backend = FakeBackend(
      user: const AdminUser(id: 't', email: 'texts@test.local'),
      permissions: ['texts.manage'],
      tables: sampleTables(),
    );
    await pumpApp(tester, backend);
    expect(find.text('النصوص'), findsWidgets);
    expect(find.text('أنواع الألعاب'), findsOneWidget);
    expect(find.text('الإعدادات'), findsNothing);
    expect(find.text('الأنماط'), findsNothing);
    expect(find.text('سجل الأعمال'), findsNothing);
  });

  testWidgets('owner sees every section', (tester) async {
    final backend = FakeBackend(
      user: owner,
      isOwner: true,
      tables: sampleTables(),
    );
    await pumpApp(tester, backend, height: 1500);
    for (final label in [
      'الأنماط',
      'صور الألغاز',
      'القوانين والنقاط',
      'وسائل المساعدة',
      'الشاشات الانتقالية',
      'المستويات',
      'خطط المتجر',
      'المنح اليدوي',
      'الإشراف على الدردشة',
      'عبارات الغرف',
      'الكلمات الممنوعة',
      'الإعدادات',
      'النصوص',
      'الأدوار',
      'المشرفون',
      'سجل الأعمال',
    ]) {
      expect(find.text(label), findsWidgets, reason: label);
    }
  });

  testWidgets('a setting is saved with the right type; bad input blocks save', (
    tester,
  ) async {
    final backend = FakeBackend(
      user: owner,
      permissions: ['settings.manage'],
      tables: sampleTables(),
    );
    await pumpApp(tester, backend);
    expect(find.text('نسبة الموافقة على الطرد'), findsOneWidget);

    expect(find.widgetWithText(TextField, '75'), findsOneWidget);
    // The kick-vote setting's field comes first on the page.
    final field = find.byType(TextField).first;
    await tester.enterText(field, 'abc');
    await tester.pumpAndSettle();
    expect(find.text('اكتب عدداً صحيحاً (0 أو أكثر)'), findsOneWidget);

    await tester.enterText(field, '60');
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'حفظ').first);
    await tester.pumpAndSettle();
    expect(
      backend.writes,
      contains('update app_settings {key: room.kick_vote_pct} {value: 60}'),
    );
    expect(backend.tables['app_settings']!.first['value'], 60);
  });

  testWidgets('a yes/no setting saves as soon as it is switched', (
    tester,
  ) async {
    final backend = FakeBackend(
      user: owner,
      permissions: ['settings.manage'],
      tables: sampleTables(),
    );
    await pumpApp(tester, backend);
    await tester.tap(find.byType(Switch).first);
    await tester.pumpAndSettle();
    expect(
      backend.writes,
      contains('update app_settings {key: ads.enabled} {value: true}'),
    );
  });

  testWidgets('a disabled mode can be switched on from the list', (
    tester,
  ) async {
    final tables = sampleTables();
    tables['game_modes']!.first['enabled'] = false;
    final backend = FakeBackend(
      user: owner,
      permissions: ['game.config'],
      tables: tables,
    );
    await pumpApp(tester, backend);
    expect(find.text('سؤال سريع'), findsOneWidget);
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(
      backend.writes,
      contains('update game_modes {id: m1} {enabled: true}'),
    );
  });
}
