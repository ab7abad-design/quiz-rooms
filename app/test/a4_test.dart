// Step 23, A4: the quick round as designed, with motion on, plus the gaps
// closed in A1-A3 (text colours, share, gold hint, empty team, list order).
import 'dart:io';

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quiz_rooms/models/models.dart';
import 'package:quiz_rooms/screens/game/game_view.dart';
import 'package:quiz_rooms/screens/rooms/rooms_tab.dart';
import 'package:quiz_rooms/ui/pill_button.dart';
import 'package:quiz_rooms/ui/speech_bubble.dart';

import 'a5_fixtures.dart';
import 'rooms_test.dart' show enterCode, enterWaitingRoom, openMode;
import 'support.dart';

const _noura = RoomPlayer(userId: 'p2', name: 'نورة');

Future<FakeBackend> _start(
  WidgetTester tester,
  Map<String, dynamic> game, [
  FakeBackend? fake,
]) async {
  final backend = fake ?? FakeBackend();
  backend.game = game;
  await enterWaitingRoom(tester, backend);
  backend.players = [...backend.players, _noura];
  backend.status = RoomStatus.playing;
  backend.serverChanged();
  await tester.pumpAndSettle();
  return backend;
}

Future<void> _show(
  WidgetTester tester,
  FakeBackend backend,
  Map<String, dynamic> game,
) async {
  backend.game = game;
  backend.serverChanged();
  await _frames(tester);
}

/// Endless idle motion never settles: pump two seconds of frames instead.
Future<void> _frames(WidgetTester tester) async {
  for (var i = 0; i < 20; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// The smallest phone we support, big system font, motion on.
void _hardMode(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 1920);
  tester.view.devicePixelRatio = 3;
  tester.platformDispatcher.textScaleFactorTestValue = 1.3;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  tester.platformDispatcher.accessibilityFeaturesTestValue =
      const FakeAccessibilityFeatures();
}

const _orderItems = [
  ('i1', 'روسيا'),
  ('i2', 'كندا'),
  ('i3', 'الصين'),
  ('i4', 'البرازيل'),
];

Map<String, dynamic> _revealPlayer(
  String id,
  String name, {
  bool correct = false,
  String? choiceText,
}) => {
  'user_id': id,
  'name': name,
  'points': correct ? 20 : 0,
  'correct': correct,
  'choice_text': ?choiceText,
};

/// Every screen of a quick round, in all its formats.
Map<String, Map<String, dynamic>> _rounds() {
  final choices = question(
    'ما الكوكب الأقرب إلى الشمس؟',
    options: [
      ('a1', 'عطارد'),
      ('a2', 'الزهرة'),
      ('a3', 'المريخ'),
      ('a4', 'الأرض'),
    ],
  );
  final players = [
    _revealPlayer('g1', 'سعد', correct: true, choiceText: 'عطارد'),
    _revealPlayer('p2', 'نورة', choiceText: 'الزهرة'),
  ];
  return {
    'intro': gameJson('intro'),
    'transition': gameJson('transition', {
      'transitions': [
        {
          'key': 'get_ready',
          'text_key': 'game.round',
          'duration_ms': 3000,
          'animation': 'countdown',
        },
      ],
    }),
    'rule': gameJson('rule', {
      'rule': rule('mcq', addons: ['first_correct']),
      'lifelines': [
        {
          'key': 'remove_two',
          'name': {'ar': 'حذف إجابتين'},
          'description': {'ar': 'تحذف خيارين خاطئين'},
          'uses_left': 1,
        },
      ],
      'lifelines_off': [
        {
          'key': 'hint',
          'name': {'ar': 'تلميح'},
          'description': {'ar': 'أول حرف'},
          'uses_left': 0,
        },
      ],
      'lifeline_uses_left': 3,
    }),
    'choices': gameJson('question', {
      'rule': rule('mcq'),
      'question': choices,
      'me': {'finished': true, 'choice': 'a2', 'lifeline': 'double'},
    }),
    'typed': gameJson('question', {
      'round': 2,
      'rule': rule('typed'),
      'question': question('ما أطول نهر في العالم؟'),
      'me': {'finished': false},
    }),
    'order': gameJson('question', {
      'round': 3,
      'rule': rule('order'),
      'question': question('رتّب من الأكبر', options: _orderItems),
      'me': {
        'hint': {'kind': 'item', 'id': 'i3', 'text': 'الصين', 'position': 1},
      },
    }),
    'bluff write': gameJson('question', {
      'round': 4,
      'rule': rule('bluff'),
      'question': question('الاسم الأول لنيويورك؟'),
      'me': {'finished': false},
    }),
    'bluff pick': gameJson('bluffPick', {
      'round': 4,
      'phase': 'bluff_pick',
      'rule': rule('bluff'),
      'question': question('الاسم الأول لنيويورك؟'),
      'me': {'finished': true, 'fake': 'نيو هولندا'},
      'pick_options': [
        {'key': 'k1', 'text': 'نيو أمستردام'},
        {'key': 'k2', 'text': 'نيو هولندا', 'mine': true},
        {'key': 'k3', 'text': 'بورت يورك', 'removed': true},
      ],
    }),
    'reveal choices': gameJson('reveal', {
      'rule': rule('mcq'),
      'question': choices,
      'me': {'points': 20},
      'reveal': {
        'answers': [
          {'id': 'a1', 'position': 1, 'text': 'عطارد', 'correct': true},
        ],
        'players': players,
      },
    }),
    'reveal order': gameJson('reveal', {
      'round': 3,
      'rule': rule('order'),
      'question': question('رتّب من الأكبر'),
      'me': {
        'order': ['i2', 'i1', 'i3', 'i4'],
        'in_place': 2,
        'points': 50,
      },
      'reveal': {
        'answers': [
          for (final (i, (id, text)) in _orderItems.indexed)
            {'id': id, 'position': i + 1, 'text': text, 'correct': true},
        ],
        'players': players,
      },
    }),
    'reveal bluff': gameJson('reveal', {
      'round': 4,
      'rule': {
        ...rule('bluff'),
        'format': {
          'key': 'bluff',
          'name': {'ar': 'الخداع'},
          'params': {'fooled_points_each': 50, 'pick_correct_points': 100},
        },
      },
      'question': question('الاسم الأول لنيويورك؟'),
      'me': {'points': 50},
      'reveal': {
        'answers': <Object>[],
        'bluff': [
          {
            'text': 'نيو هولندا',
            'correct': false,
            'authors': ['سعد'],
            'author_ids': ['g1'],
            'pickers': ['نورة'],
            'picker_ids': ['p2'],
          },
          {
            'text': 'نيو أمستردام',
            'correct': true,
            'authors': <String>[],
            'pickers': <String>[],
          },
        ],
        'players': players,
      },
    }),
    'results': gameJson('results', {
      'rule': rule('mcq'),
      'question': choices,
      'reveal': {'answers': <Object>[], 'players': players},
    }),
    'results re-ordered': gameJson('results', {
      'round': 2,
      'standings': [
        {'user_id': 'p2', 'points': 40, 'correct': 1, 'place': 1},
        {'user_id': 'g1', 'points': 10, 'correct': 1, 'place': 2},
      ],
    }),
    'finished': gameJson('finished', {
      'winner_ids': ['g1'],
    }),
  };
}

void main() {
  group('every round screen, motion on, 360 wide, font 1.3', () {
    testWidgets('no overflow and no error', (tester) async {
      final rounds = _rounds();
      final backend = await _start(tester, rounds['intro']!);
      _hardMode(tester);
      for (final MapEntry(key: name, value: game) in rounds.entries) {
        await _show(tester, backend, game);
        expect(tester.takeException(), isNull, reason: name);
      }
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('the chat sheet too, also as it closes', (tester) async {
      final backend = await _start(tester, _rounds()['typed']!);
      _hardMode(tester);
      await _frames(tester);
      await tester.tap(find.text('الدردشة'));
      await _frames(tester);
      expect(tester.takeException(), isNull);
      await tester.tap(find.byTooltip('إغلاق'));
      await _frames(tester);
      expect(tester.takeException(), isNull);
      expect(find.text('اكتب رسالة'), findsNothing);
      expect(backend.status, RoomStatus.playing);
      await tester.pumpWidget(const SizedBox());
    });
  });

  testWidgets('the chat opens over the game, which keeps its state', (
    tester,
  ) async {
    await _start(tester, _rounds()['choices']!);
    final game = tester.state(find.byType(GameView));
    await tester.tap(find.text('الدردشة'));
    await tester.pumpAndSettle();
    expect(find.text('ما الكوكب الأقرب إلى الشمس؟'), findsOneWidget);
    expect(find.text('اكتب رسالة'), findsOneWidget);
    expect(tester.state(find.byType(GameView)), same(game));
    await tester.tap(find.byTooltip('إغلاق'));
    await tester.pumpAndSettle();
    expect(find.text('اكتب رسالة'), findsNothing);
    expect(tester.state(find.byType(GameView)), same(game));
  });

  testWidgets('chat bubbles show on rule, reveal and points', (tester) async {
    final rounds = _rounds();
    final backend = await _start(tester, rounds['intro']!);
    backend.roomSays('p2', 'p1');
    await tester.pumpAndSettle();
    for (final name in ['rule', 'reveal choices', 'results']) {
      backend.game = rounds[name];
      backend.serverChanged();
      await tester.pumpAndSettle();
      expect(find.byType(SpeechBubble), findsOneWidget, reason: name);
    }
  });

  testWidgets('the vote to kick starts from a row on the reveal', (
    tester,
  ) async {
    final backend = await _start(tester, _rounds()['reveal choices']!);
    await tester.ensureVisible(find.text('نورة'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('نورة'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('تصويت لطرده'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'تصويت لطرده'));
    await tester.pumpAndSettle();
    expect(backend.roomCalls, contains('kick p2'));
  });

  testWidgets('the reveal shows what each player chose', (tester) async {
    await _start(tester, _rounds()['reveal choices']!);
    expect(find.text('الزهرة'), findsOneWidget);
    // The right answer on the panel, and in my row.
    expect(find.text('عطارد'), findsNWidgets(2));
  });

  testWidgets('order: the hinted item is fixed in its place', (tester) async {
    final backend = await _start(tester, _rounds()['order']!);
    // The hint put the third item first; moving the last up twice passes it
    // only as far as the second place.
    for (var i = 0; i < 2; i++) {
      final up = find.byTooltip('إلى الأعلى').last;
      await tester.ensureVisible(up);
      await tester.tap(up);
      await tester.pumpAndSettle();
    }
    await tester.ensureVisible(find.text('أرسل الترتيب'));
    await tester.tap(find.text('أرسل الترتيب'));
    await tester.pumpAndSettle();
    expect(
      backend.gameCalls,
      contains('answer {"order":["i3","i1","i2","i4"]}'),
    );
  });

  testWidgets('bluff: my fake and removed answers show but cannot be picked', (
    tester,
  ) async {
    final backend = await _start(tester, _rounds()['bluff pick']!);
    for (final text in ['نيو هولندا', 'بورت يورك']) {
      await tester.ensureVisible(find.text(text));
      await tester.tap(find.text(text));
      await tester.pumpAndSettle();
    }
    expect(backend.gameCalls.where((c) => c.startsWith('answer')), isEmpty);
    await tester.tap(find.text('نيو أمستردام'));
    await tester.pumpAndSettle();
    expect(backend.gameCalls, contains('answer {"pick":"k1"}'));
  });

  testWidgets('a lifeline locks once I am ready', (tester) async {
    final game = {..._rounds()['rule']!, 'i_am_ready': true};
    final backend = await _start(tester, game);
    await tester.scrollUntilVisible(
      find.text('حذف إجابتين'),
      120,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.text('حذف إجابتين'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('حذف إجابتين'));
    await tester.pumpAndSettle();
    expect(backend.gameCalls.where((c) => c.startsWith('lifeline')), isEmpty);
  });

  testWidgets('no ready while a team is empty', (tester) async {
    final backend = FakeBackend()..teams = true;
    await enterWaitingRoom(tester, backend);
    backend.players = const [
      RoomPlayer(userId: 'g1', name: 'سعد', team: 1),
      RoomPlayer(userId: 'p2', name: 'نورة', team: 1),
    ];
    backend.picks = {
      'g1': ['c1'],
    };
    backend.serverChanged();
    await tester.pumpAndSettle();
    expect(find.textContaining('يوجد فريق فارغ'), findsOneWidget);
    final ready = tester.widget<PillButton>(
      find.byWidgetPredicate(
        (w) => w is PillButton && w.label.startsWith('جاهز'),
      ),
    );
    expect(ready.onPressed, isNull);
  });

  testWidgets('only rooms with a visible code have a share button', (
    tester,
  ) async {
    final backend = FakeBackend()
      ..openRooms = const [
        RoomSummary(
          id: 'r1',
          code: 'OPEN77',
          hostName: 'سارة',
          players: 1,
          maxPlayers: 4,
          teamsEnabled: false,
        ),
        RoomSummary(
          id: 'r2',
          code: null,
          hostName: 'هند',
          players: 1,
          maxPlayers: 4,
          teamsEnabled: false,
          isPrivate: true,
        ),
      ];
    await openMode(tester, backend);
    expect(find.byType(RoomCard), findsNWidgets(2));
    expect(find.byTooltip('مشاركة الغرفة'), findsOneWidget);
  });

  testWidgets('entry pages fit 360 wide with font 1.3 and motion', (
    tester,
  ) async {
    final backend = FakeBackend();
    await openMode(tester, backend);
    _hardMode(tester);
    await _frames(tester);
    expect(tester.takeException(), isNull, reason: 'rooms');
    await tester.enterText(find.byType(TextField), 'abc234');
    await tester.tap(find.text('دخول'));
    await _frames(tester);
    expect(tester.takeException(), isNull, reason: 'character');
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a dashboard colour reaches every text on screen', (
    tester,
  ) async {
    const red = Color(0xFFFF0000);
    final words = defaults();
    final raw = File('assets/texts/ar.json').readAsStringSync();
    final keys = [
      for (final m in RegExp(r'^  "([^"]+)":', multiLine: true).allMatches(raw))
        m.group(1)!,
    ];
    // Texts without placeholders are recognisable on screen.
    final known = {
      for (final k in keys)
        if (!words.t(k).contains('{')) words.t(k),
    }..remove('ذهبي'); // also the tier's own name, which the server sends

    void check(String screen) {
      for (final box in tester.widgetList<RichText>(find.byType(RichText))) {
        final text = box.text.toPlainText();
        expect(text, isNot(contains('')), reason: '$screen: marker');
        if (!known.contains(text) || text.trim().length < 2) continue;
        Color? color;
        box.text.visitChildren((span) {
          if (span is TextSpan && (span.text?.isNotEmpty ?? false)) {
            color = span.style?.color ?? box.text.style?.color;
            return false;
          }
          return true;
        });
        expect(color, red, reason: '$screen: «$text»');
      }
    }

    final backend = FakeBackend()
      ..serverTexts = {}
      ..textColors = {for (final k in keys) k: '#ff0000'};
    final semantics = tester.ensureSemantics();
    await pumpApp(tester, backend);
    check('home');
    // A6: the account, chat and news pages too.
    for (final tab in ['حسابي', 'المحادثة', 'آخر الأخبار']) {
      await tester.tap(find.byTooltip(tab));
      await tester.pumpAndSettle();
      check(tab);
    }
    await tester.tap(find.byTooltip('الغرف'));
    await tester.pumpAndSettle();
    check('rooms');
    await enterCode(tester, 'abc234');
    check('character');
    await tester.enterText(find.byType(TextField), 'سعد');
    await tester.pump();
    await tester.tap(find.text('ادخل الغرفة'));
    await tester.pumpAndSettle();
    check('waiting');
    backend
      ..game = _rounds()['intro']
      ..status = RoomStatus.playing;
    backend.serverChanged();
    await tester.pumpAndSettle();
    for (final MapEntry(key: name, value: game) in {
      ..._rounds(),
      ...a5Rounds(),
    }.entries) {
      backend.game = game;
      backend.serverChanged();
      await tester.pumpAndSettle();
      check(name);
      expect(
        find.semantics.byPredicate(
          (SemanticsNode node) => node.label.contains(''),
        ),
        findsNothing,
        reason: '$name: a marker reached screen readers',
      );
    }
    semantics.dispose();
  });

  testWidgets('create: the gold limit is hinted', (tester) async {
    final backend = FakeBackend()
      ..modeOptions = const ['rounds']
      ..topTierLimits = {'max_rounds': 30};
    await openMode(tester, backend);
    await tester.tap(find.text('أنشئ غرفة سؤال سريع'));
    await tester.pumpAndSettle();
    expect(find.text('الحد في مستواك: 1 · ذهبي حتى 30'), findsOneWidget);
  });

  test('every text is drawn with TintText, every list sorted ascending', () {
    for (final f in Directory('lib').listSync(recursive: true)) {
      if (f is! File || !f.path.endsWith('.dart')) continue;
      final code = f.readAsStringSync();
      if (!f.path.endsWith('tint_text.dart')) {
        expect(
          RegExp(r'(?<![\w.])Text\(').hasMatch(code),
          isFalse,
          reason: '${f.path}: use TintText',
        );
      }
      expect(
        RegExp(r"\.order\('[a-z_]+'\)").hasMatch(code),
        isFalse,
        reason: '${f.path}: say ascending (the client sorts descending)',
      );
    }
  });
}
