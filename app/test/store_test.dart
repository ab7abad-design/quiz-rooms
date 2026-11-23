import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quiz_rooms/backend/backend.dart';

import 'support.dart';

Future<FakeBackend> openAccount(
  WidgetTester tester,
  FakeBackend backend,
) async {
  await pumpApp(tester, backend);
  await tester.tap(find.byTooltip('حسابي'));
  await tester.pumpAndSettle();
  return backend;
}

void main() {
  testWidgets('upgrade page: plans, best value, and a test purchase', (
    tester,
  ) async {
    final backend = FakeBackend()
      ..guest = false
      ..testMode = true;
    await openAccount(tester, backend);
    // The gold card in «حسابي» leads to every plan and what gold adds.
    await tester.scrollUntilVisible(
      find.text('كل المزايا'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('كل المزايا'));
    await tester.pumpAndSettle();

    expect(find.text('يومي'), findsOneWidget);
    expect(find.text('شهري'), findsOneWidget);
    expect(find.text('الأفضل قيمة'), findsOneWidget);
    expect(find.text('23 SAR'), findsOneWidget);
    expect(find.text('ماذا يضيف الذهبي؟'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, 'اشترك').at(1));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'شراء تجريبي'));
    await tester.pumpAndSettle();
    expect(backend.storeCalls, contains('buy p2'));
  });

  testWidgets(
    'a player without test mode is told purchases come with release',
    (tester) async {
      final backend = FakeBackend()..guest = false;
      await openAccount(tester, backend);
      // The gold card in «حسابي» leads to every plan and what gold adds.
      await tester.scrollUntilVisible(
        find.text('كل المزايا'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('كل المزايا'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'اشترك').first);
      await tester.pumpAndSettle();
      expect(
        find.text('الاشتراك عبر المتجر يتوفّر عند نشر التطبيق'),
        findsOneWidget,
      );
      expect(backend.storeCalls, isEmpty);
    },
  );

  testWidgets('rewarded ads: progress, then a gold match', (tester) async {
    final backend = FakeBackend()
      ..guest = false
      ..testMode = true
      ..ads = const AdStatus(
        enabled: true,
        eligible: true,
        required: 2,
        dailyLimit: 3,
        placements: ['account'],
      );
    await openAccount(tester, backend);
    await tester.scrollUntilVisible(find.text('شاهد إعلاناً (0/2)'), 200);
    await tester.tap(find.text('شاهد إعلاناً (0/2)'));
    await tester.pumpAndSettle();
    expect(find.text('شاهد إعلاناً (1/2)'), findsOneWidget);
    await tester.tap(find.text('شاهد إعلاناً (1/2)'));
    await tester.pumpAndSettle();
    expect(backend.storeCalls.where((c) => c == 'ad view'), hasLength(2));
    expect(
      find.text('عندك مباراة ذهبية جاهزة: أنشئ غرفة لتستخدمها'),
      findsOneWidget,
    );
  });

  testWidgets('no ad card where the dashboard does not place it', (
    tester,
  ) async {
    final backend = FakeBackend()
      ..guest = false
      ..ads = const AdStatus(
        enabled: true,
        eligible: true,
        required: 2,
        placements: ['create_room'],
      );
    await openAccount(tester, backend);
    expect(find.text('ذهبي مجاناً بالإعلانات'), findsNothing);
  });
}
