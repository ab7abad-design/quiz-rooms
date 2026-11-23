// Step 23, A6: winner, account, public chat and news as designed.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quiz_rooms/models/models.dart';
import 'package:quiz_rooms/ui/haptics.dart';
import 'package:quiz_rooms/ui/speech_bubble.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'a6_fixtures.dart';
import 'rooms_test.dart' show enterWaitingRoom;
import 'support.dart';

Future<FakeBackend> _finished(
  WidgetTester tester,
  Map<String, dynamic> game, [
  FakeBackend? fake,
]) async {
  final backend = fake ?? FakeBackend();
  backend.game = game;
  await enterWaitingRoom(tester, backend);
  backend.players = [
    ...backend.players,
    const RoomPlayer(userId: 'p2', name: 'نورة'),
  ];
  backend.status = RoomStatus.finished;
  backend.serverChanged();
  await tester.pumpAndSettle();
  return backend;
}

Future<void> _tab(WidgetTester tester, String tooltip) async {
  await tester.tap(find.byTooltip(tooltip));
  await tester.pumpAndSettle();
}

Future<void> _frames(WidgetTester tester, [int n = 40]) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void _hardMode(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 1920);
  tester.view.devicePixelRatio = 3;
  tester.platformDispatcher.textScaleFactorTestValue = 1.3;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  tester.platformDispatcher.accessibilityFeaturesTestValue =
      const FakeAccessibilityFeatures();
}

NewsItem _news(String id, String kind, {bool featured = false, int age = 0}) =>
    NewsItem(
      id: id,
      kind: kind,
      title: 'خبر $id',
      body: 'تفاصيل الخبر $id',
      featured: featured,
      ctaLabel: kind == 'category' ? 'العب الآن' : null,
      ctaTarget: kind == 'category' ? 'rooms' : null,
      publishAt: DateTime.now().subtract(Duration(days: age)),
      eventAt: featured ? DateTime.now().add(const Duration(days: 2)) : null,
    );

void main() {
  group('winner', () {
    testWidgets('podium, awards, the others; play again and rate', (
      tester,
    ) async {
      final fake = FakeBackend()
        ..awards = const [
          MatchAward(key: 'fastest', userId: 'p4', data: {'avg_ms': 2100}),
          MatchAward(
            key: 'accurate',
            userId: 'g1',
            data: {'correct': 7, 'of': 8},
          ),
        ];
      final backend = await _finished(tester, winnerFive(), fake);
      expect(find.text('أنت الفائز!'), findsOneWidget);
      expect(find.text('بفارق 100 نقطة عن نورة'), findsOneWidget);
      expect(find.text('الأسرع'), findsOneWidget);
      expect(find.text('2.1 ث بالمتوسط'), findsOneWidget);
      expect(find.text('7 من 8 صحيحة'), findsOneWidget);
      expect(find.text('ماجد'), findsOneWidget, reason: '5th, in the list');

      await tester.tap(find.text('العب مرة أخرى (0/2)'));
      await tester.pumpAndSettle();
      expect(backend.roomCalls, contains('again true'));

      await tester.tap(find.byTooltip('لم تعجبني'));
      await tester.pumpAndSettle();
      expect(backend.roomCalls, contains('rate-match -1'));
    });

    testWidgets('who agreed shows on the button; tap again to cancel', (
      tester,
    ) async {
      final backend = FakeBackend();
      await _finished(tester, winnerFive(), backend);
      backend.players = [
        const RoomPlayer(userId: 'g1', name: 'سعد', wantsAgain: true),
        const RoomPlayer(userId: 'p2', name: 'نورة'),
      ];
      backend.serverChanged();
      await tester.pumpAndSettle();
      await tester.tap(find.text('بانتظار البقية (1/2)'));
      await tester.pumpAndSettle();
      expect(backend.roomCalls, contains('again false'));
    });

    testWidgets('a team wins', (tester) async {
      await _finished(tester, winnerTeams());
      expect(find.text('فاز الفريق 1'), findsOneWidget);
    });

    testWidgets('«الغرف» leaves and opens the rooms list', (tester) async {
      final backend = await _finished(tester, winnerFive());
      await tester.tap(find.text('الغرف').last);
      await tester.pumpAndSettle();
      expect(backend.roomCalls, contains('leave'));
      expect(find.text('عندك كود غرفة؟'), findsOneWidget);
    });

    testWidgets('chat bubbles over the podium', (tester) async {
      final backend = await _finished(tester, winnerFive());
      backend.roomSays('p2', 'p1');
      await tester.pumpAndSettle();
      expect(find.byType(SpeechBubble), findsOneWidget);
    });
  });

  group('account', () {
    testWidgets('the vibration switch turns every vibration off', (
      tester,
    ) async {
      final backend = FakeBackend()..guest = false;
      await pumpApp(tester, backend);
      await _tab(tester, 'حسابي');
      await tester.scrollUntilVisible(
        find.text('الاهتزاز'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('الاهتزاز'));
      await tester.pumpAndSettle();
      expect(backend.calls, contains('updateSettings vibration=false'));
      expect(Haptics.on, isFalse);
      Haptics.on = true;
    });

    testWidgets('the dashboard chooses what a guest sees', (tester) async {
      final backend = FakeBackend()
        ..extraSettings = {
          'account.guest_sections': ['profile', 'gold'],
        };
      await pumpApp(tester, backend);
      await _tab(tester, 'حسابي');
      expect(find.text('عدّل اسمي وشخصيتي'), findsOneWidget);
      expect(find.text('اشترك في ذهبي'), findsOneWidget);
      expect(find.text('75%'), findsNothing, reason: 'stats not chosen');
    });

    testWidgets('privacy and contact rows show only with a link', (
      tester,
    ) async {
      final backend = FakeBackend()
        ..extraSettings = {'account.privacy_url': 'https://example.com/p'};
      await pumpApp(tester, backend);
      await _tab(tester, 'حسابي');
      await tester.scrollUntilVisible(
        find.text('الخصوصية والشروط'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('الخصوصية والشروط'), findsOneWidget);
      expect(find.text('تواصل معنا'), findsNothing);
    });
  });

  group('chat', () {
    testWidgets('who is here, who is typing', (tester) async {
      final backend = FakeBackend()..guest = false;
      await pumpApp(tester, backend);
      await _tab(tester, 'المحادثة');
      backend.publicSays('u3', 'نورة', 'أهلين');
      backend.presenceIs(12, {'u3'});
      await tester.pumpAndSettle();
      expect(find.text('12 متصل الآن · المحادثة العامة'), findsOneWidget);
      expect(find.text('يكتب الآن: نورة'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'هلا');
      await tester.pump();
      expect(backend.chatCalls, contains('typing true'));
    });

    testWidgets('reply to a message; then the slow mode waits', (tester) async {
      final backend = FakeBackend()
        ..guest = false
        ..extraSettings = {'chat.min_interval_ms': 3000};
      await pumpApp(tester, backend);
      await _tab(tester, 'المحادثة');
      backend.publicSays('u3', 'نورة', 'من يلعب؟');
      await tester.pumpAndSettle();
      await tester.tap(find.text('من يلعب؟'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('ردّ'));
      await tester.pumpAndSettle();
      expect(find.text('ردّ على نورة: من يلعب؟'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'أنا');
      await tester.tap(find.byTooltip('إرسال'));
      await tester.pump();
      expect(
        backend.chatCalls.any((c) => c.startsWith('public أنا ↩')),
        isTrue,
      );
      expect(find.text('انتظر 3 ث…'), findsOneWidget);
      expect(
        find.text('الوضع البطيء: رسالة كل 3 ثوانٍ · تُراقَب المحادثة'),
        findsOneWidget,
      );
      await tester.pump(const Duration(seconds: 4));
    });

    testWidgets('a room invitation opens «من أنت؟»', (tester) async {
      final backend = FakeBackend();
      await pumpApp(tester, backend);
      await _tab(tester, 'المحادثة');
      backend.publicMessage(
        PublicMessage(
          id: 7,
          userId: 'u5',
          name: 'فهد',
          body: 'ABC234',
          kind: 'invite',
          createdAt: DateTime.now(),
          gold: true,
          invite: const RoomInvite(
            code: 'ABC234',
            status: 'waiting',
            modeKey: 'quick',
            modeName: 'سؤال سريع',
            players: 3,
            maxPlayers: 8,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('فهد يدعوكم للعب'), findsOneWidget);
      expect(find.text('الكود ABC234 · 3/8 لاعبين'), findsOneWidget);
      await tester.tap(find.text('انضم'));
      await tester.pumpAndSettle();
      expect(find.text('من أنت؟'), findsOneWidget);
    });
  });

  group('news', () {
    // The device memory of what was read (empty at the start).
    setUp(() => SharedPreferences.setMockInitialValues({}));

    testWidgets('new items, the dot, filters, and a button into the app', (
      tester,
    ) async {
      final backend = FakeBackend()
        ..news.addAll([
          _news('n1', 'contest', featured: true),
          _news('n2', 'category'),
          _news('n3', 'update', age: 30),
        ]);
      await pumpApp(tester, backend);
      await _tab(tester, 'آخر الأخبار');
      // The old one is not new any more (news.new_days = 7).
      expect(find.text('2 جديد'), findsOneWidget);

      await tester.tap(find.text('خبر n2'));
      await tester.pumpAndSettle();
      expect(find.text('1 جديد'), findsOneWidget);

      await tester.tap(find.widgetWithText(ChoiceChip, 'تحديث'));
      await tester.pumpAndSettle();
      expect(find.text('خبر n2'), findsNothing);
      await tester.tap(find.widgetWithText(ChoiceChip, 'الكل'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('ذكّرني'));
      await tester.pumpAndSettle();
      expect(backend.chatCalls, contains('remind n1 true'));

      await tester.tap(find.text('خبر n2'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('خبر n2'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('العب الآن'));
      await tester.pumpAndSettle();
      expect(find.text('عندك كود غرفة؟'), findsOneWidget);
    });
  });

  group('every A6 page, motion on, 360 wide, font 1.3', () {
    testWidgets('winner (solo and teams)', (tester) async {
      final backend = await _finished(tester, winnerFive());
      _hardMode(tester);
      await _frames(tester);
      expect(tester.takeException(), isNull, reason: 'solo');
      backend.game = winnerTeams();
      backend.serverChanged();
      await _frames(tester);
      expect(tester.takeException(), isNull, reason: 'teams');
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('account, chat and news', (tester) async {
      final backend = FakeBackend()
        ..guest = false
        ..news.addAll([
          _news('n1', 'contest', featured: true),
          _news('n2', 'category'),
        ]);
      await pumpApp(tester, backend);
      _hardMode(tester);
      for (final tab in ['حسابي', 'المحادثة', 'آخر الأخبار']) {
        await tester.tap(find.byTooltip(tab));
        await _frames(tester, 20);
        if (tab == 'المحادثة') {
          backend.publicSays('u3', 'لاعب باسم طويل', 'رسالة طويلة ' * 8);
          backend.presenceIs(3, {'u3'});
          await _frames(tester, 20);
        }
        expect(tester.takeException(), isNull, reason: tab);
      }
      await tester.pumpWidget(const SizedBox());
    });
  });

  test('every vibration goes through the player\'s switch', () {
    for (final f in Directory('lib').listSync(recursive: true)) {
      if (f is! File || !f.path.endsWith('.dart')) continue;
      if (f.path.endsWith('haptics.dart')) continue;
      expect(
        f.readAsStringSync().contains('HapticFeedback.'),
        isFalse,
        reason: '${f.path}: use Haptics',
      );
    }
  });
}
