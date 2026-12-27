import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'dart:ui' show Size;

import 'package:flutter_test/flutter_test.dart';
import 'package:quiz_rooms/backend/backend.dart';
import 'package:quiz_rooms/core/texts.dart';
import 'package:quiz_rooms/main.dart';
import 'package:quiz_rooms/models/models.dart';

import 'fake_rooms.dart';
export 'fake_rooms.dart';
import 'fake_chat.dart';
export 'fake_chat.dart';
import 'fake_game.dart';
export 'fake_game.dart';
import 'fake_store.dart';
export 'fake_store.dart';

/// In-memory backend: a guest account with editable profile and settings.
class FakeBackend
    with FakeRooms, FakeChat, FakeGame, FakeStore
    implements Backend {
  @override
  String get myId => 'g1';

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
  bool vibration = true;
  bool guest = true;
  bool testMode = false;
  int matches = 0;
  Map<String, String> serverTexts = {'modes.subtitle': 'اختر لعبتك'};

  /// Text key -> colour from the dashboard.
  Map<String, String> textColors = {};

  /// What the creator may set in the fake mode.
  List<String> modeOptions = const ['categories'];

  /// More modes beside «سؤال سريع».
  List<GameModeInfo> moreModes = const [];

  /// «كيف تلعب» steps of the fake mode.
  List<String> modeSteps = const [];

  /// The quick mode's formats a creator may choose from («حسب النمط»).
  List<FormatInfo> modeFormats = const [];

  /// The gold tier's limits.
  Map<String, int> topTierLimits = {};

  /// Text keys the dashboard hid.
  Set<String> hiddenTexts = {};

  /// More dashboard settings for one test.
  Map<String, Object?> extraSettings = {};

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
        'brand.gold_word': 'ذهبي',
        'character.default_color': 'pink',
        'character.default_face': 'happy',
        'character.default_extra': 'none',
        ...extraSettings,
      },
      texts: serverTexts,
      hiddenTexts: hiddenTexts,
      textColors: textColors,
      topTierLimits: topTierLimits,
      botParts: const [
        BotPart(
          kind: 'color',
          key: 'pink',
          name: 'وردي',
          data: {'main': '#e0287f', 'light': '#ff79b4', 'dark': '#9a1253'},
        ),
        BotPart(
          kind: 'color',
          key: 'gold',
          name: 'ذهبي',
          data: {'main': '#f2b705', 'light': '#fff0a0', 'dark': '#9a6b00'},
          gold: true,
        ),
        BotPart(kind: 'face', key: 'happy', name: 'سعيد', data: {'svg': ''}),
        BotPart(kind: 'face', key: 'wink', name: 'غمزة', data: {'svg': ''}),
        BotPart(kind: 'extra', key: 'none', name: 'بدون', data: {'svg': ''}),
      ],
      modes: [
        GameModeInfo(
          key: 'quick',
          creatorOptions: modeOptions,
          name: 'سؤال سريع',
          description: 'كل سؤال بقانون',
          howSteps: modeSteps,
          formats: modeFormats,
        ),
        ...moreModes,
      ],
      presets: const [
        ChatPreset(id: 'p1', text: 'السلام عليكم'),
        ChatPreset(id: 'p9', text: 'الذهبي وصل', exclusive: true),
      ],
      versionRule: AppVersionRule(
        minVersion: minVersion,
        latestVersion: minVersion,
      ),
    );
  }

  /// How many times the app loaded the account.
  int accountLoads = 0;

  @override
  Future<AccountInfo> myAccount() async => (
    accountLoads++,
    AccountInfo(
      userId: 'g1',
      isGuest: guest,
      email: guest ? null : 'player@test.local',
      displayName: displayName,
      tierName: guest ? 'زائر' : 'عادي',
      tierRank: guest ? 0 : 10,
      testMode: testMode,
      limits: {'public_chat_write': !guest, 'exclusive_chat': false},
      stats: {'matches': matches, 'correct_pct': 75},
      soundsOn: sounds,
      vibrationOn: vibration,
      notifications: true,
      locale: 'ar',
      matchesPlayed: matches,
    ),
  ).$2;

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
    bool? vibrationOn,
    bool? notifications,
    String? locale,
  }) async {
    calls.add(
      vibrationOn != null
          ? 'updateSettings vibration=$vibrationOn'
          : 'updateSettings sounds=$soundsOn',
    );
    if (soundsOn != null) sounds = soundsOn;
    if (vibrationOn != null) vibration = vibrationOn;
  }

  @override
  Future<void> touchLastSeen() async {}
}

AppTexts defaults() => AppTexts(
  (jsonDecode(File('assets/texts/ar.json').readAsStringSync()) as Map)
      .cast<String, String>(),
);

Future<void> pumpApp(WidgetTester tester, FakeBackend backend) async {
  // A portrait phone (≈ 400×860), like the real target, not the default
  // landscape 800×600 test surface.
  tester.view.physicalSize = const Size(1080, 2340);
  tester.view.devicePixelRatio = 2.7;
  addTearDown(tester.view.reset);
  // Reduced motion: no endless idle animations (the bot bobbing), so
  // pumpAndSettle can settle.
  tester.platformDispatcher.accessibilityFeaturesTestValue =
      const FakeAccessibilityFeatures(disableAnimations: true);
  addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
  final app = buildTestApp(backend, defaults());
  await tester.pumpWidget(app);
  await app.state.start();
  await tester.pumpAndSettle();
}
