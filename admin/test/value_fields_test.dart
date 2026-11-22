import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quiz_rooms_admin/l10n/app_localizations.dart';
import 'package:quiz_rooms_admin/ui/value_fields.dart';

void main() {
  group('parseValue', () {
    test('int accepts whole non-negative numbers only', () {
      expect(parseValue('45000', ValueKind.int), 45000);
      expect(parseValue(' 7 ', ValueKind.int), 7);
      expect(identical(parseValue('-1', ValueKind.int), invalid), isTrue);
      expect(identical(parseValue('1.5', ValueKind.int), invalid), isTrue);
      expect(identical(parseValue('abc', ValueKind.int), invalid), isTrue);
    });

    test('number accepts decimals', () {
      expect(parseValue('0.6', ValueKind.number), 0.6);
      expect(identical(parseValue('-0.1', ValueKind.number), invalid), isTrue);
    });

    test('json parses lists and objects', () {
      expect(parseValue('["guest", "normal"]', ValueKind.json), [
        'guest',
        'normal',
      ]);
      expect(parseValue('{"a": 1}', ValueKind.json), {'a': 1});
      expect(identical(parseValue('[1,', ValueKind.json), invalid), isTrue);
    });

    test('text keeps the text as typed', () {
      expect(parseValue(' Asia/Riyadh', ValueKind.text), ' Asia/Riyadh');
    });
  });

  test('inferKind guesses from the stored value', () {
    expect(inferKind(3), ValueKind.int);
    expect(inferKind(0.25), ValueKind.number);
    expect(inferKind(true), ValueKind.bool);
    expect(inferKind('x'), ValueKind.text);
    expect(inferKind([1, 2]), ValueKind.json);
  });

  test('formatValue round-trips JSON', () {
    final text = formatValue({'points': 10}, ValueKind.json);
    expect(parseValue(text, ValueKind.json), {'points': 10});
  });

  testWidgets('board questions per level is a 1 or 2 list', (tester) async {
    Map<String, dynamic>? saved;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ar'),
        localizationsDelegates: const [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: ParamsEditor(
            params: const {'board_questions_per_level': 1},
            onChanged: (v) => saved = v,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('1'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('2').last);
    await tester.pumpAndSettle();
    expect(saved, {'board_questions_per_level': 2}, reason: 'a number');
  });
}
