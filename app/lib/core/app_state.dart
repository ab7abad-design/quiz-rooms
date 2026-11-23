import 'package:flutter/widgets.dart';

import '../ads/ad_provider.dart';
import '../backend/backend.dart';
import '../models/models.dart';
import '../ui/haptics.dart';
import 'texts.dart';
import 'versions.dart';

enum AppStatus { starting, ready, updateRequired, failed }

/// What the whole app shares: connection, config, texts, the player.
class AppState extends ChangeNotifier {
  AppState({
    required this.backend,
    required this.texts,
    required this.appVersion,
    required this.platform,
    this.locale = 'ar',
    AdProvider? ads,
  }) : ads = ads ?? const NoAds();

  /// Rewarded ads (behind their own interface; none on the web preview).
  final AdProvider ads;

  final Backend backend;
  final String appVersion;
  final String platform;
  final String locale;

  AppStatus status = AppStatus.starting;
  Object? error;
  AppConfig? config;
  AccountInfo? account;
  AppTexts texts;

  /// Players this player muted (hidden in every chat and bubble).
  Set<String> muted = {};

  /// Ready-made avatar id -> picture url (loaded once at start).
  Map<String, String> avatarUrls = const {};

  String t(String key, [Map<String, Object?> params = const {}]) =>
      texts.t(key, params);

  /// Connect, make sure there is a player (a guest if needed), load the
  /// dashboard config and the account, and check for a forced update.
  Future<void> start() async {
    status = AppStatus.starting;
    error = null;
    notifyListeners();
    try {
      if (backend.session == null) await backend.signInAsGuest();
      final cfg = await backend.loadConfig(locale: locale, platform: platform);
      config = cfg;
      texts = _texts(cfg);
      final rule = cfg.versionRule;
      if (rule != null && compareVersions(appVersion, rule.minVersion) < 0) {
        status = AppStatus.updateRequired;
        notifyListeners();
        return;
      }
      _account(await backend.myAccount());
      muted = {for (final m in await backend.mutedUsers()) m.userId};
      try {
        avatarUrls = {for (final a in await backend.avatars()) a.id: a.url};
      } catch (_) {
        // Pictures are decoration; chat and rooms work without them.
      }
      status = AppStatus.ready;
      backend.touchLastSeen().ignore();
    } catch (e) {
      error = e;
      status = AppStatus.failed;
    }
    notifyListeners();
  }

  AppTexts _texts(AppConfig cfg) => texts.withServer(
    cfg.texts,
    colors: cfg.textColors,
    hidden: cfg.hiddenTexts,
  );

  /// Start-up failed before [start] could run (e.g. the server is unreachable).
  void fail(Object e) {
    error = e;
    status = AppStatus.failed;
    notifyListeners();
  }

  Future<void> refreshAccount() async {
    _account(await backend.myAccount());
    notifyListeners();
  }

  void _account(AccountInfo a) {
    account = a;
    Haptics.on = a.vibrationOn;
  }

  /// Reloads config only when the dashboard changed something.
  Future<void> refreshConfigIfChanged() async {
    final current = config;
    if (current == null) return;
    if (await backend.configVersion() == current.version) return;
    final cfg = await backend.loadConfig(locale: locale, platform: platform);
    config = cfg;
    texts = _texts(cfg);
    notifyListeners();
  }

  Future<SignInOutcome> signInWithGoogle() async {
    final outcome = await backend.signInWithGoogle();
    if (outcome == SignInOutcome.linked ||
        outcome == SignInOutcome.switchedAccount) {
      _account(await backend.myAccount());
      notifyListeners();
    }
    return outcome;
  }

  Future<void> muteUser(String userId) async {
    await backend.mute(userId);
    muted = {...muted, userId};
    notifyListeners();
  }

  Future<void> unmuteUser(String userId) async {
    await backend.unmute(userId);
    muted = {...muted}..remove(userId);
    notifyListeners();
  }

  Future<void> signOut() async {
    await backend.signOut();
    account = null;
    await start();
  }
}

/// Makes [AppState] available to every screen.
class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState state, required super.child})
    : super(notifier: state);

  static AppState of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;
}

extension AppStateX on BuildContext {
  AppState get app => AppScope.of(this);
  String t(String key, [Map<String, Object?> params = const {}]) =>
      AppScope.of(this).t(key, params);

  /// Text to draw with TintText: carries its dashboard colour.
  String tc(String key, [Map<String, Object?> params = const {}]) =>
      AppScope.of(this).texts.tinted(key, params);
}
