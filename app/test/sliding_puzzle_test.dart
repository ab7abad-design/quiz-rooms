import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quiz_rooms/backend/backend.dart';
import 'package:quiz_rooms/models/models.dart';
import 'package:quiz_rooms/ui/game_icons.dart';
import 'package:quiz_rooms/ui/mode_look.dart';

import 'game_test.dart' show startGame;
import 'support.dart';

void main() {
  testWidgets('picture_puzzle mode look uses puzzle icon and pattern', (
    tester,
  ) async {
    final backend = FakeBackend()
      ..moreModes = const [
        GameModeInfo(
          key: 'picture_puzzle',
          name: 'لغز ترتيب الصورة',
          description: 'وصف',
          icon: 'puzzle',
        ),
      ];
    await pumpApp(tester, backend);
    final ctx = tester.element(find.text('لغز ترتيب الصورة'));
    final look = ModeLook.of(
      ctx,
      const GameModeInfo(
        key: 'picture_puzzle',
        name: 'لغز ترتيب الصورة',
        description: 'وصف',
        icon: 'puzzle',
      ),
    );
    expect(look.icon, GameIcons.of('puzzle'));
    expect(look.pattern, ModePattern.puzzle);
  });

  testWidgets('sliding puzzle slides tiles and submits moves when solved', (
    tester,
  ) async {
    final now = DateTime.now().toUtc();
    final backend = await startGame(
      tester,
      gameJson('question', {
        'rule': {
          'format': {'key': 'sliding_puzzle', 'name': {'ar': 'لغز ترتيب الصورة'}},
          'scoring': {'key': 'correct', 'name': {'ar': 'الإجابة الصحيحة'}},
          'addons': const [],
        },
        'question': {
          'prompt': 'برج المملكة',
          'opens_at': now.subtract(const Duration(seconds: 2)).toIso8601String(),
          'deadline': now.add(const Duration(seconds: 25)).toIso8601String(),
          'puzzle': {
            'image_id': 'img-1',
            'title': {'ar': 'برج المملكة'},
            'path': '',
            'size': 3,
            // One move away from solved: tile 7 is at index 8, empty (8) is at 7.
            'initial_board': [0, 1, 2, 3, 4, 5, 6, 8, 7],
            'preview_ms': 3000,
          },
        },
        'me': {'finished': false},
      }),
    );
    backend.judge = (_) =>
        const AnswerOutcome(result: 'correct', moves: 1, solvedMs: 2000);

    // Ensure the bottom-right tile is scrolled above the pinned players strip.
    final tile = find.byKey(const ValueKey('tile_7'));
    await tester.ensureVisible(tile);
    await tester.pumpAndSettle();
    await tester.tap(tile);
    await tester.pumpAndSettle();

    expect(backend.gameCalls, contains('answer {"moves":[8]}'));
    expect(find.textContaining('الحركات: 1'), findsOneWidget);
  });

  testWidgets('reveal phase displays puzzle move count and time', (
    tester,
  ) async {
    await startGame(
      tester,
      gameJson('reveal', {
        'rule': {
          'format': {'key': 'sliding_puzzle', 'name': {'ar': 'لغز ترتيب الصورة'}},
          'scoring': {'key': 'correct', 'name': {'ar': 'الإجابة الصحيحة'}},
          'addons': const [],
        },
        'question': {
          'prompt': 'برج المملكة',
          'puzzle': {
            'image_id': 'img-1',
            'title': {'ar': 'برج المملكة'},
            'path': '',
            'size': 3,
            'initial_board': [0, 1, 2, 3, 4, 5, 6, 8, 7],
          },
        },
        'me': {
          'finished': true,
          'correct': true,
          'puzzle_move_count': 12,
          'puzzle_solved_ms': 8500,
          'points': 25,
        },
        'reveal': {
          'answers': const [],
          'players': [
            {
              'user_id': 'g1',
              'name': 'سعد',
              'points': 25,
              'correct': true,
              'puzzle_move_count': 12,
              'puzzle_solved_ms': 8500,
            },
            {
              'user_id': 'g2',
              'name': 'نورة',
              'points': 0,
              'correct': false,
            },
          ],
        },
      }),
    );

    expect(find.textContaining('12 حركة'), findsOneWidget);
    expect(find.textContaining('8.5 ث'), findsOneWidget);
    expect(find.text('لم تكتمل'), findsOneWidget);
  });
}
