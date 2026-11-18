import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quiz_rooms_admin/backend/admin_backend.dart';

import 'dashboard_test.dart' show pumpApp;
import 'fake_backend.dart';

void main() {
  testWidgets('top ten numbers per mode: quick solo only, top ten with teams', (
    tester,
  ) async {
    final backend = FakeBackend(
      user: const AdminUser(id: 'o', email: 'owner@test.local'),
      permissions: ['game.config'],
      tables: {
        'game_modes': [
          {
            'id': 'm1',
            'key': 'quick',
            'name': {'ar': 'سؤال سريع'},
            'team_delivery': 'all',
            'params': {'top_ten_attempts': 1, 'lifelines_per_player': 'all'},
            'sort': 10,
          },
          {
            'id': 'm2',
            'key': 'top_ten',
            'name': {'ar': 'نمط توب تن'},
            'team_delivery': 'team_rotation',
            'params': {'top_ten_attempts': 3},
            'sort': 20,
          },
        ],
        'mode_components': [
          for (final m in ['m1', 'm2'])
            {
              'mode_id': m,
              'component_kind': 'format',
              'component_key': 'top_ten',
              'enabled': true,
            },
        ],
        'question_formats': [
          {
            'key': 'top_ten',
            'name': {'ar': 'توب تن'},
            'params': {
              'attempts': 3,
              'rank_points': [1, 2, 3],
            },
            'sort': 10,
          },
        ],
        'scoring_types': [],
        'rule_addons': [],
        'rule_compatibility': [],
      },
    );
    await pumpApp(tester, backend, height: 1400);
    await tester.tap(find.text('القوانين والنقاط').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('توب تن حسب طريقة اللعب'));
    await tester.pumpAndSettle();

    expect(find.text('سؤال سريع'), findsOneWidget);
    expect(find.text('نمط توب تن'), findsOneWidget);
    // Team settings only for the mode that rotates teams.
    expect(
      find.text('محاولات الفريق حسب عدد الفرق (فريقان، 3، 4 …)'),
      findsOneWidget,
    );

    await tester.enterText(find.widgetWithText(TextField, '1'), '2');
    await tester.tap(find.widgetWithText(FilledButton, 'حفظ').first);
    await tester.pumpAndSettle();
    final update = backend.writes.singleWhere(
      (w) => w.startsWith('update game_modes'),
    );
    expect(update, contains('top_ten_attempts: 2'));
    expect(
      update,
      contains('lifelines_per_player: all'),
      reason: 'other params kept',
    );
  });
}
