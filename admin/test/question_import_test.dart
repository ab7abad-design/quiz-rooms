import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quiz_rooms_admin/features/bank/question_import.dart';
import 'package:quiz_rooms_admin/features/bank/questions_screen.dart';

import 'bank_test.dart' show bankBackend, bankTables, pumpApp;

BankLookups _lookups() {
  final t = bankTables();
  return BankLookups(
    t['question_groups']!,
    t['question_categories']!,
    t['question_formats']!,
    t['game_modes']!,
    {
      'typed': {'m1'},
      'mcq': {'m1'},
    },
  );
}

const _good = '''
هذه أسئلتك:
```json
{"questions": [
  {"c": "جغرافيا/أعلام", "f": "mcq", "l": 1, "q": "ما لون علم اليابان؟", "a": ["أزرق", "*أبيض وأحمر", "أخضر", "أسود"]},
  {"c": "أعلام", "f": "typed", "l": 2, "q": "ما الدولة التي علمها ورقة القيقب؟", "a": ["كندا|canada"]}
]}
```
بالتوفيق!''';

void main() {
  group('reading what the AI gave back', () {
    test('finds the JSON inside words and a code fence', () {
      final items = readImport(_good);
      checkImport(items, _lookups(), const {});
      expect(items, hasLength(2));
      expect(items.every((i) => i.ok), isTrue);
      final mcq = items.first;
      expect(mcq.categoryId, 'c2');
      expect(
        [for (final a in mcq.answers) a.correct],
        [false, true, false, false],
      );
      expect(mcq.modeIds, ['m1'], reason: 'every mode that takes the format');
      final typed = items.last;
      expect(typed.categoryId, 'c2', reason: 'a category name used once');
      expect(typed.answers.single.aliases, ['canada']);
      expect(typed.toSave()['level'], 2);
    });

    test('a bare list works too', () {
      final items = readImport(
        '[{"c": "جغرافيا/عواصم", "f": "typed", "l": 1, "q": "س", "a": ["ج"]}]',
      );
      expect(items, hasLength(1));
    });

    test('text without questions is refused', () {
      expect(
        () => readImport('لا أستطيع المساعدة'),
        throwsA(isA<ImportFormatException>()),
      );
      expect(
        () => readImport('{"questions": "x"}'),
        throwsA(isA<ImportFormatException>()),
      );
    });

    test('each problem is named', () {
      final items = readImport('''[
        {"c": "تاريخ/حضارات", "f": "typed", "l": 1, "q": "س1", "a": ["ج"]},
        {"c": "جغرافيا/عواصم", "f": "puzzle", "l": 1, "q": "س2", "a": ["ج"]},
        {"c": "جغرافيا/عواصم", "f": "typed", "l": 9, "q": "س3", "a": ["ج"]},
        {"c": "جغرافيا/عواصم", "f": "mcq", "l": 1, "q": "س4", "a": ["أ", "ب"]},
        {"c": "جغرافيا/عواصم", "f": "mcq", "l": 1, "q": "س5", "a": ["أ", "ب", "ج", "د"]},
        {"c": "جغرافيا/عواصم", "f": "typed", "l": 1, "q": "ما عاصمة السعودية؟", "a": ["الرياض"]},
        {"c": "جغرافيا/عواصم", "f": "typed", "l": 1, "q": "س7", "a": ["ج"]},
        {"c": "جغرافيا/عواصم", "f": "typed", "l": 1, "q": "س7", "a": ["ج"]},
        {"c": "جغرافيا/عواصم", "f": "typed", "l": 1, "q": "", "a": []}
      ]''');
      checkImport(items, _lookups(), {
        'c1': {'ما عاصمة السعودية؟'},
      });
      List<String> codes(int i) => [for (final p in items[i].problems) p.code];
      expect(codes(0), ['category']);
      expect(codes(1), ['format']);
      expect(codes(2), ['level']);
      expect(codes(3), containsAll(['count', 'one_correct']));
      expect(codes(4), ['one_correct']);
      expect(codes(5), ['duplicate']);
      expect(codes(6), isEmpty);
      expect(codes(7), ['duplicate_in_file']);
      expect(codes(8), containsAll(['prompt', 'answers']));
    });
  });

  testWidgets('copy, paste, check, and save the good ones as pending', (
    tester,
  ) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String?;
        }
        return null;
      },
    );
    final backend = bankBackend(['questions.write']);
    await pumpApp(tester, backend);
    await tester.tap(find.text('استيراد أسئلة'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('انسخ التعليمات'));
    await tester.pumpAndSettle();
    expect(copied, contains('جغرافيا/أعلام'), reason: 'the bank categories');
    expect(copied, contains('typed'));

    await tester.enterText(
      find.byType(TextField),
      _good.replaceFirst(
        ']}\n```',
        ',\n  {"c": "رياضة/كرة", "f": "typed", "l": 1, "q": "س", "a": ["ج"]}\n]}\n```',
      ),
    );
    await tester.tap(find.text('افحص الأسئلة'));
    await tester.pumpAndSettle();
    expect(find.textContaining('صالح: 2 · فيه مشكلة: 1'), findsOneWidget);
    expect(find.text('الفئة «رياضة/كرة» غير موجودة في البنك'), findsOneWidget);

    await tester.ensureVisible(find.text('أدخل 2 سؤالاً بانتظار المراجعة'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('أدخل 2 سؤالاً بانتظار المراجعة'));
    await tester.pumpAndSettle();
    final saves = backend.writes
        .where((w) => w.startsWith('call admin_save_question'))
        .toList();
    expect(saves, hasLength(2));
    expect(saves.first, contains('prompt: ما لون علم اليابان؟'));
    await tester.ensureVisible(find.textContaining('أُدخل 2 سؤالاً'));
    expect(find.textContaining('أُدخل 2 سؤالاً'), findsOneWidget);

    await tester.tap(find.text('رجوع للأسئلة'));
    await tester.pumpAndSettle();
    expect(find.text('سؤال جديد'), findsOneWidget);
  });

  testWidgets('readers who cannot write see no import button', (tester) async {
    await pumpApp(tester, bankBackend(['questions.read']));
    expect(find.text('استيراد أسئلة'), findsNothing);
  });
}
