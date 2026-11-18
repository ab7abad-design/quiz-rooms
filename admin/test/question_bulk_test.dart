import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'bank_test.dart' show bankBackend, pumpApp;

void main() {
  testWidgets('a reviewer ticks the page and approves it at once', (
    tester,
  ) async {
    final backend = bankBackend(['questions.review']);
    backend.functions['admin_questions_bulk'] = (p) =>
        (p['ids'] as List).length;
    await pumpApp(tester, backend);

    expect(find.text('عدد الأسئلة المطابقة: 1'), findsOneWidget);
    await tester.tap(find.text('تحديد كل الصفحة'));
    await tester.pumpAndSettle();
    expect(find.text('تم تحديد 1'), findsOneWidget);

    await tester.tap(find.text('اعتماد المحدد'));
    await tester.pumpAndSettle();
    expect(
      backend.writes,
      contains(
        'call admin_questions_bulk {ids: [q1], action: approve, value: null}',
      ),
    );
    expect(find.text('تم تحديث 1 سؤالاً'), findsOneWidget);
  });

  testWidgets('filter by level: no level-3 questions', (tester) async {
    final backend = bankBackend(['questions.review']);
    await pumpApp(tester, backend);
    await tester.tap(
      find.widgetWithText(DropdownButtonFormField<int?>, 'الكل'),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('المستوى 3').last);
    await tester.pumpAndSettle();
    expect(find.text('لا توجد أسئلة بهذه التصفية'), findsOneWidget);
    expect(find.text('ما عاصمة السعودية؟'), findsNothing);
  });
}
