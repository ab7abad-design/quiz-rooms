import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quiz_rooms/backend/backend.dart';
import 'package:quiz_rooms/core/texts.dart';
import 'package:quiz_rooms/core/versions.dart';
import 'package:quiz_rooms/main.dart';
import 'package:quiz_rooms/models/models.dart';

/// In-memory backend: a guest account with editable profile and settings.
class FakeBackend implements Backend {
  FakeBackend({
    this.minVersion = '1.0.0',
    this.failConfig = false,
    this.google = false,
  });

  bool google;
  SignInOutcome googleOutcome = SignInOutcome.linked;

  String minVersion;
  bool failConfig;
  PlayerSession? _session;
  final calls = <String>[];
  final _sessions = StreamController<PlayerSession?>.broadcast();
  String? displayName;
  bool sounds = true;
  int matches = 0;
  Map<String, String> serverTexts = {'home.tab.games': 'الألعاب'};

  @override
  String get name => 'Fake';
  @override
  Future<void> init() async {}
  @override
  Future<Duration> ping() async => Duration.zero;
  @override
  PlayerSession? get session => _session;
  @override
  Stream<PlayerSession?> get sessionChanges => _sessions.stream;

  @override
  Future<PlayerSession> signInAsGuest() async {
    calls.add('signInAsGuest');
    return _session = const PlayerSession(userId: 'g1', isGuest: true);
  }

  @override
  Future<void> signOut() async => _session = null;

  @override
  Future<SignInOutcome> signInWithGoogle() async {
    calls.add('google');
    return googleOutcome;
  }

  @override
  Future<int> configVersion() async => 1;

  @override
  Future<AppConfig> loadConfig({
    required String locale,
    required String platform,
  }) async {
    if (failConfig) throw const BackendFailure('offline');
    return AppConfig(
      version: 1,
      settings: {
        'guest.signup_reminder_after_matches': 3,
        'profile.name_max_length': 10,
        'auth.google_enabled': google,
      },
      texts: serverTexts,
      modes: const [
        GameModeInfo(
          key: 'quick',
          name: 'سؤال سريع',
          description: 'كل سؤال بقانون',
        ),
      ],
      versionRule: AppVersionRule(
        minVersion: minVersion,
        latestVersion: minVersion,
      ),
    );
  }

  @override
  Future<AccountInfo> myAccount() async => AccountInfo(
    userId: 'g1',
    isGuest: true,
    displayName: displayName,
    tierName: 'زائر',
    stats: {'matches': matches, 'correct_pct': 75},
    soundsOn: sounds,
    notifications: true,
    locale: 'ar',
    matchesPlayed: matches,
  );

  @override
  Future<List<AvatarInfo>> avatars() async => const [];

  @override
  Future<void> updateProfile({
    String? displayName,
    String? avatarId,
    String? customAvatarPath,
    bool clearCustomAvatar = false,
  }) async {
    calls.add('updateProfile $displayName');
    if (displayName != null) this.displayName = displayName;
  }

  @override
  Future<String> uploadProfilePhoto(
    List<int> bytes, {
    required String extension,
    required String contentType,
  }) async => 'g1/x.$extension';

  @override
  Future<void> updateSettings({
    bool? soundsOn,
    bool? notifications,
    String? locale,
  }) async {
    calls.add('updateSettings sounds=$soundsOn');
    if (soundsOn != null) sounds = soundsOn;
  }

  @override
  Future<void> touchLastSeen() async {}
}

AppTexts defaults() => AppTexts(
  (jsonDecode(File('assets/texts/ar.json').readAsStringSync()) as Map)
      .cast<String, String>(),
);

Future<void> pumpApp(WidgetTester tester, FakeBackend backend) async {
  final app = buildTestApp(backend, defaults());
  await tester.pumpWidget(app);
  await app.state.start();
  await tester.pumpAndSettle();
}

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
    expect(find.text('الألعاب'), findsWidgets);
    expect(find.text('سؤال سريع'), findsOneWidget);
    expect(find.text('حسابي'), findsOneWidget);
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

  testWidgets('account tab: guest badge, stats, reminder, name, sounds', (
    tester,
  ) async {
    final backend = FakeBackend()..matches = 3;
    await pumpApp(tester, backend);
    await tester.tap(find.text('حسابي'));
    await tester.pumpAndSettle();

    expect(find.text('زائر'), findsWidgets);
    expect(find.text('حساب زائر'), findsOneWidget);
    expect(find.text('75%'), findsOneWidget);
    expect(find.textContaining('سجّل دخولك حتى لا تضيع'), findsOneWidget);
    expect(
      find.text('تسجيل الدخول بـ Google وApple يُفعّل قريباً.'),
      findsOneWidget,
    );

    await tester.tap(find.byTooltip('تعديل الاسم'));
    await tester.pumpAndSettle();
    // The field stops at the dashboard's limit (10 here) while typing.
    await tester.enterText(find.byType(TextField), 'اسم طويل جداً جداً');
    await tester.pump();
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text.length,
      10,
    );
    await tester.enterText(find.byType(TextField), 'أبو فهد');
    await tester.tap(find.text('حفظ'));
    await tester.pumpAndSettle();
    expect(backend.calls, contains('updateProfile أبو فهد'));
    expect(find.text('أبو فهد'), findsOneWidget);

    await tester.scrollUntilVisible(find.text('الأصوات'), 200);
    await tester.tap(find.text('الأصوات'));
    await tester.pumpAndSettle();
    expect(backend.calls, contains('updateSettings sounds=false'));
  });
  testWidgets('Google button links the guest and says so', (tester) async {
    final backend = FakeBackend(google: true);
    await pumpApp(tester, backend);
    await tester.tap(find.text('حسابي'));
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
    await tester.tap(find.text('حسابي'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('الدخول بـ Google'), 200);
    await tester.tap(find.text('الدخول بـ Google'));
    await tester.pumpAndSettle();
    expect(find.byType(SnackBar), findsNothing);
  });
}
