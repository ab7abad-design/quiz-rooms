import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quiz_rooms/backend/backend.dart';
import 'package:quiz_rooms/core/texts.dart';
import 'package:quiz_rooms/core/versions.dart';

import 'support.dart';

void main() {
  test('versions compare numerically', () {
    expect(compareVersions('1.0.9', '1.0.10'), lessThan(0));
    expect(compareVersions('1.2.0', '1.2'), 0);
    expect(compareVersions('2.0.0+5', '1.9.9'), greaterThan(0));
  });

  test('texts fill placeholders and fall back to defaults', () {
    final t = AppTexts(
      {'a': 'مرحباً {name}', 'b': 'افتراضي'},
      {'b': 'من اللوحة'},
    );
    expect(t.t('a', {'name': 'سعد'}), 'مرحباً سعد');
    expect(t.t('b'), 'من اللوحة');
    expect(t.t('missing.key'), 'missing.key');
  });

  test('every text key used in the app has a default', () {
    final keys = defaults();
    final used = <String>{};
    for (final f in Directory(
      'lib',
    ).listSync(recursive: true).whereType<File>()) {
      for (final m in RegExp(
        // context.t('key') / app.t('key'), not select('...') etc.
        r"""\.t\('([a-z0-9_]+\.[a-z0-9_.]+)'""",
      ).allMatches(f.readAsStringSync())) {
        used.add(m[1]!);
      }
    }
    final missing = [
      for (final k in used)
        if (keys.t(k) == k) k,
    ];
    expect(missing, isEmpty, reason: 'add these keys to assets/texts/ar.json');
  });

  testWidgets('first launch signs in as a guest and shows the home tabs', (
    tester,
  ) async {
    final backend = FakeBackend();
    await pumpApp(tester, backend);
    expect(backend.calls, contains('signInAsGuest'));
    // Server text wins over the bundled default.
    expect(find.text('اختر لعبتك'), findsOneWidget);
    expect(find.text('سؤال سريع'), findsOneWidget);
    expect(find.byTooltip('حسابي'), findsOneWidget);
  });

  testWidgets('an old app version must update', (tester) async {
    await pumpApp(tester, FakeBackend(minVersion: '2.0.0'));
    expect(find.text('تحديث مطلوب'), findsOneWidget);
    expect(find.text('الألعاب'), findsNothing);
  });

  testWidgets('no connection shows retry', (tester) async {
    final backend = FakeBackend(failConfig: true);
    await pumpApp(tester, backend);
    expect(find.text('أعد المحاولة'), findsOneWidget);
    backend.failConfig = false;
    await tester.tap(find.text('أعد المحاولة'));
    await tester.pumpAndSettle();
    expect(find.text('سؤال سريع'), findsOneWidget);
  });

  testWidgets('guest account page: only sign-in and settings', (tester) async {
    final backend = FakeBackend()..matches = 3;
    await pumpApp(tester, backend);
    await tester.tap(find.byTooltip('حسابي'));
    await tester.pumpAndSettle();

    expect(find.textContaining('سجّل دخولك حتى لا تضيع'), findsOneWidget);
    expect(
      find.text('تسجيل الدخول بـ Google وApple يُفعّل قريباً.'),
      findsOneWidget,
    );
    // Hidden until sign-in (the dashboard may show more to guests).
    expect(find.text('75%'), findsNothing);
    expect(find.text('عدّل اسمي وشخصيتي'), findsNothing);
    expect(find.text('اشترك في ذهبي'), findsNothing);
    expect(find.text('احفظ تقدّمك'), findsOneWidget);

    // The switches are on the page.
    await tester.scrollUntilVisible(
      find.text('الأصوات'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('الأصوات'));
    await tester.pumpAndSettle();
    expect(backend.calls, contains('updateSettings sounds=false'));
  });

  testWidgets('registered account page: profile, stats, name edit', (
    tester,
  ) async {
    final backend = FakeBackend()
      ..guest = false
      ..matches = 3;
    await pumpApp(tester, backend);
    await tester.tap(find.byTooltip('حسابي'));
    await tester.pumpAndSettle();

    expect(find.text('75%'), findsOneWidget);
    expect(find.text('player@test.local'), findsOneWidget);
    expect(find.text('احفظ تقدّمك'), findsNothing);
    expect(find.textContaining('سجّل دخولك حتى لا تضيع'), findsNothing);

    await tester.tap(find.text('عدّل اسمي وشخصيتي'));
    await tester.pumpAndSettle();
    // The field stops at the dashboard's limit (10 here) while typing.
    await tester.enterText(find.byType(TextField), 'اسم طويل جداً جداً');
    await tester.pump();
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text.length,
      10,
    );
    await tester.enterText(find.byType(TextField), 'أبو فهد');
    await tester.pump();
    await tester.tap(find.text('احفظ'));
    await tester.pumpAndSettle();
    expect(backend.calls, contains('updateProfile أبو فهد'));
    expect(find.text('أبو فهد'), findsOneWidget);
  });

  testWidgets('Google button links the guest and says so', (tester) async {
    final backend = FakeBackend(google: true);
    await pumpApp(tester, backend);
    await tester.tap(find.byTooltip('حسابي'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('الدخول بـ Google'), 200);
    await tester.tap(find.text('الدخول بـ Google'));
    await tester.pumpAndSettle();
    expect(backend.calls, contains('google'));
    expect(
      find.text('تم ربط حسابك بـ Google، وإحصائياتك محفوظة فيه.'),
      findsOneWidget,
    );
  });

  testWidgets('closing the Google window shows nothing', (tester) async {
    final backend = FakeBackend(google: true)
      ..googleOutcome = SignInOutcome.cancelled;
    await pumpApp(tester, backend);
    await tester.tap(find.byTooltip('حسابي'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('الدخول بـ Google'), 200);
    await tester.tap(find.text('الدخول بـ Google'));
    await tester.pumpAndSettle();
    expect(find.byType(SnackBar), findsNothing);
  });
}
