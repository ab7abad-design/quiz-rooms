import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quiz_rooms_admin/backend/admin_backend.dart';
import 'package:quiz_rooms_admin/main.dart';

import 'fake_backend.dart';

Map<String, List<DbRow>> bankTables() => {
  'question_groups': [
    {
      'id': 'g1',
      'name': {'ar': 'جغرافيا'},
      'mode_id': null,
      'enabled': true,
      'sort': 10,
    },
  ],
  'question_categories': [
    {
      'id': 'c1',
      'group_id': 'g1',
      'name': {'ar': 'عواصم'},
      'enabled': true,
      'sort': 10,
    },
    {
      'id': 'c2',
      'group_id': 'g1',
      'name': {'ar': 'أعلام'},
      'enabled': true,
      'sort': 20,
    },
  ],
  'question_formats': [
    {
      'key': 'typed',
      'name': {'ar': 'الكتابة العادية'},
      'params': {'points': 10},
      'sort': 10,
    },
    {
      'key': 'mcq',
      'name': {'ar': 'خيارات متعددة'},
      'params': {'options': 4},
      'sort': 20,
    },
  ],
  'game_modes': [
    {
      'id': 'm1',
      'key': 'quick',
      'name': {'ar': 'سؤال سريع'},
      'sort': 10,
      'separate_bank': false,
    },
  ],
  'mode_components': [
    {
      'mode_id': 'm1',
      'component_kind': 'format',
      'component_key': 'typed',
      'enabled': true,
    },
    {
      'mode_id': 'm1',
      'component_kind': 'format',
      'component_key': 'mcq',
      'enabled': true,
    },
  ],
  'questions': [
    {
      'id': 'q1',
      'category_id': 'c1',
      'format_key': 'typed',
      'level': 1,
      'prompt': 'ما عاصمة السعودية؟',
      'status': 'pending',
      'media_id': null,
      'media_note': null,
      'times_used': 0,
    },
  ],
  'app_settings': [
    {'key': 'media.image_max_bytes', 'value': 2097152, 'section': 'media'},
  ],
};

FakeBackend bankBackend(List<String> permissions) {
  final b = FakeBackend(
    user: const AdminUser(id: 'w', email: 'writer@test.local'),
    permissions: permissions,
    tables: bankTables(),
  );
  b.functions['admin_bank_counts'] = (_) => [
    {'category_id': 'c1', 'status': 'pending', 'n': 1},
  ];
  b.functions['admin_save_question'] = (_) => 'q-new';
  return b;
}

Future<void> pumpApp(WidgetTester tester, FakeBackend backend) async {
  tester.view.physicalSize = const Size(1400, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(AdminApp(backend: backend));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a writer adds a typed question with aliases', (tester) async {
    final backend = bankBackend(['questions.write']);
    await pumpApp(tester, backend);

    // Pending filter is on by default and shows the existing question.
    expect(find.text('ما عاصمة السعودية؟'), findsOneWidget);
    expect(find.text('اعتماد'), findsNothing, reason: 'writers cannot approve');

    await tester.tap(find.text('سؤال جديد'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'نص السؤال'),
      'ما عاصمة الإمارات؟',
    );
    await tester.enterText(find.widgetWithText(TextField, 'الجواب'), 'أبوظبي');
    await tester.enterText(
      find.widgetWithText(TextField, 'صيغ أخرى مقبولة'),
      'ابوظبي، Abu Dhabi',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'حفظ'));
    await tester.pumpAndSettle();

    final call = backend.writes.singleWhere(
      (w) => w.startsWith('call admin_save_question'),
    );
    expect(call, contains('format_key: typed'));
    expect(call, contains('prompt: ما عاصمة الإمارات؟'));
    expect(call, contains('aliases: [ابوظبي, Abu Dhabi]'));
    expect(call, contains('mode_ids: [m1]'));
  });

  testWidgets('empty answers are caught before reaching the server', (
    tester,
  ) async {
    final backend = bankBackend(['questions.write']);
    await pumpApp(tester, backend);
    await tester.tap(find.text('سؤال جديد'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'نص السؤال'), 'سؤال');
    await tester.tap(find.widgetWithText(FilledButton, 'حفظ'));
    await tester.pumpAndSettle();
    expect(find.text('يوجد جواب فارغ.'), findsOneWidget);
    expect(
      backend.writes.where((w) => w.contains('admin_save_question')),
      isEmpty,
    );
  });

  testWidgets('switching to multiple choice shows four options', (
    tester,
  ) async {
    final backend = bankBackend(['questions.write']);
    await pumpApp(tester, backend);
    await tester.tap(find.text('سؤال جديد'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('الكتابة العادية').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('خيارات متعددة').last);
    await tester.pumpAndSettle();
    for (var i = 1; i <= 4; i++) {
      expect(find.widgetWithText(TextField, 'الخيار $i'), findsOneWidget);
    }
    expect(find.byType(Radio<int>), findsNWidgets(4));
  });

  testWidgets('trying an answer shows the server verdict', (tester) async {
    final backend = bankBackend(['questions.write']);
    backend.tables['question_answers'] = [
      {
        'question_id': 'q1',
        'position': 1,
        'text': 'الرياض',
        'aliases': [],
        'is_correct': true,
      },
    ];
    backend.functions['admin_try_answer'] = (p) => [
      {
        'answer_text': 'الرياض',
        'distance': p['input'] == 'الرياظ' ? 1 : 3,
        'allowed': 1,
        'matched': p['input'] == 'الرياظ',
      },
    ];
    await pumpApp(tester, backend);
    await tester.tap(find.text('ما عاصمة السعودية؟'));
    await tester.pumpAndSettle();

    final input = find.widgetWithText(TextField, 'جواب اللاعب');
    await tester.enterText(input, 'الرياظ');
    await tester.tap(find.widgetWithText(FilledButton, 'جرّب'));
    await tester.pumpAndSettle();
    expect(find.text('مقبول: يطابق «الرياض» بعدد أخطاء 1.'), findsOneWidget);

    await tester.enterText(input, 'الرباط');
    await tester.tap(find.widgetWithText(FilledButton, 'جرّب'));
    await tester.pumpAndSettle();
    expect(
      find.text('مرفوض: أقرب جواب «الرياض» بعدد أخطاء 3، والمسموح 1.'),
      findsOneWidget,
    );
  });

  testWidgets('a reviewer approves from the list', (tester) async {
    final backend = bankBackend(['questions.review']);
    await pumpApp(tester, backend);
    await tester.tap(find.widgetWithText(FilledButton, 'اعتماد'));
    await tester.pumpAndSettle();
    expect(
      backend.writes,
      contains('update questions {id: q1} {status: approved}'),
    );
  });

  testWidgets('a category with questions cannot be deleted', (tester) async {
    final backend = bankBackend(['bank.manage']);
    await pumpApp(tester, backend);
    expect(find.text('عواصم'), findsOneWidget);
    expect(find.text('معتمد 0 · بانتظار المراجعة 1'), findsOneWidget);

    // Second "more" menu = the first category (the first is the group's).
    await tester.tap(find.byTooltip('المزيد').at(1));
    await tester.pumpAndSettle();
    await tester.tap(find.text('حذف').last);
    await tester.pumpAndSettle();
    expect(find.textContaining('في هذه الفئة 1 سؤال'), findsOneWidget);
    expect(backend.writes.where((w) => w.startsWith('remove')), isEmpty);
  });

  testWidgets('a new category goes at the end of its group', (tester) async {
    final backend = bankBackend(['bank.manage']);
    await pumpApp(tester, backend);
    await tester.tap(find.byTooltip('المزيد').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('فئة جديدة'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'خرائط');
    await tester.tap(find.widgetWithText(FilledButton, 'حفظ'));
    await tester.pumpAndSettle();
    expect(
      backend.writes,
      contains(
        'insert question_categories {group_id: g1, name: {ar: خرائط}, sort: 30}',
      ),
    );
  });
}
