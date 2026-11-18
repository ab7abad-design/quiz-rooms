import 'dart:math';
import 'dart:typed_data';

import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/models.dart';
import 'backend.dart';
import 'backend_config.dart';

/// [Backend] implemented on Supabase. Everything Supabase-specific lives in
/// this file.
class SupabaseBackend implements Backend {
  SupabaseBackend(this._config);

  final BackendConfig _config;

  SupabaseClient get _db => Supabase.instance.client;

  @override
  String get name => 'Supabase';

  @override
  Future<void> init() async {
    await Supabase.initialize(
      url: _config.url,
      publishableKey: _config.publicKey,
    );
  }

  @override
  Future<Duration> ping() async {
    final watch = Stopwatch()..start();
    final res = await http.get(
      Uri.parse('${_config.url}/auth/v1/health'),
      headers: {'apikey': _config.publicKey},
    );
    watch.stop();
    if (res.statusCode != 200) {
      throw BackendFailure('Server answered ${res.statusCode}');
    }
    return watch.elapsed;
  }

  // --- Session -------------------------------------------------------------

  PlayerSession? _toSession(User? u) =>
      u == null ? null : PlayerSession(userId: u.id, isGuest: u.isAnonymous);

  @override
  PlayerSession? get session => _toSession(_db.auth.currentUser);

  @override
  Stream<PlayerSession?> get sessionChanges =>
      _db.auth.onAuthStateChange.map((s) => _toSession(s.session?.user));

  @override
  Future<PlayerSession> signInAsGuest() => _guard(() async {
    final res = await _db.auth.signInAnonymously();
    return _toSession(res.user)!;
  });

  @override
  Future<void> signOut() => _guard(() async {
    if (_googleReady) {
      // So the next Google sign-in can pick a different account.
      await GoogleSignIn.instance.signOut();
    }
    await _db.auth.signOut();
  });

  bool _googleReady = false;

  @override
  Future<SignInOutcome> signInWithGoogle() => _guard(() async {
    if (_config.googleClientId.isEmpty) {
      throw const BackendFailure('Google sign-in is not configured');
    }
    final google = GoogleSignIn.instance;
    if (!_googleReady) {
      await google.initialize(serverClientId: _config.googleClientId);
      _googleReady = true;
    }
    final GoogleSignInAccount account;
    try {
      account = await google.authenticate();
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled ||
          e.code == GoogleSignInExceptionCode.interrupted) {
        return SignInOutcome.cancelled;
      }
      throw BackendFailure(e.description ?? e.code.name);
    }
    final idToken = account.authentication.idToken;
    if (idToken == null) {
      throw const BackendFailure('Google returned no ID token');
    }

    final SignInOutcome outcome;
    final current = _db.auth.currentUser;
    if (current != null && current.isAnonymous) {
      try {
        // Same player: the guest account gets a Google identity.
        await _db.auth.linkIdentityWithIdToken(
          provider: OAuthProvider.google,
          idToken: idToken,
        );
        await _db.auth.refreshSession();
        outcome = SignInOutcome.linked;
      } on AuthException catch (e) {
        // identity_already_exists: this Google account already has a player.
        // email_exists: another account (e.g. the dashboard's email sign-in)
        // already owns this email; signing in with Google attaches to it.
        // Either way the player is someone else: hand the guest's
        // statistics over to that account.
        if (e.code != 'identity_already_exists' && e.code != 'email_exists') {
          rethrow;
        }
        final token = await _db.rpc('create_guest_handoff') as String;
        await _db.auth.signInWithIdToken(
          provider: OAuthProvider.google,
          idToken: idToken,
        );
        await _db.rpc('claim_guest_handoff', params: {'handoff_token': token});
        return SignInOutcome.switchedAccount;
      }
    } else {
      await _db.auth.signInWithIdToken(
        provider: OAuthProvider.google,
        idToken: idToken,
      );
      outcome = SignInOutcome.switchedAccount;
    }

    // A first-time player gets their Google name if they had none.
    final name = account.displayName?.trim();
    if (name != null && name.isNotEmpty) {
      final rows = await _db
          .from('profiles')
          .select('display_name')
          .eq('id', _db.auth.currentUser!.id);
      if (rows.isNotEmpty && rows.first['display_name'] == null) {
        try {
          await _db.rpc('update_my_profile', params: {'display_name': name});
        } on PostgrestException {
          // Too long for the dashboard's limit: the player sets a name later.
        }
      }
    }
    return outcome;
  });

  // --- Configuration -------------------------------------------------------

  @override
  Future<int> configVersion() => _guard(() async {
    final row = await _db.from('config_version').select('version').single();
    return (row['version'] as num).toInt();
  });

  @override
  Future<AppConfig> loadConfig({
    required String locale,
    required String platform,
  }) => _guard(() async {
    final version = await configVersion();
    final settings = await _db
        .from('app_settings')
        .select('key, value')
        .eq('is_public', true);
    final texts = await _db
        .from('ui_texts')
        .select('key, value')
        .eq('locale', locale);
    final modes = await _db
        .from('game_modes')
        .select('key, name, description, icon_path')
        .eq('enabled', true)
        .order('sort');
    final versions = await _db
        .from('app_versions')
        .select()
        .eq('platform', platform);
    final v = versions.isEmpty ? null : versions.first;
    return AppConfig(
      version: version,
      settings: {for (final s in settings) s['key'] as String: s['value']},
      texts: {for (final t in texts) t['key'] as String: t['value'] as String},
      modes: [
        for (final m in modes)
          GameModeInfo(
            key: m['key'] as String,
            name: _ar(m['name']),
            description: _ar(m['description']),
            iconUrl: m['icon_path'] == null
                ? null
                : _publicUrl('app-assets', m['icon_path'] as String),
          ),
      ],
      versionRule: v == null
          ? null
          : AppVersionRule(
              minVersion: v['min_version'] as String,
              latestVersion: v['latest_version'] as String,
              storeUrl: v['store_url'] as String?,
            ),
    );
  });

  // --- Account -------------------------------------------------------------

  @override
  Future<AccountInfo> myAccount() => _guard(() async {
    final a = (await _db.rpc('my_account') as Map).cast<String, dynamic>();
    final profile = (a['profile'] as Map?)?.cast<String, dynamic>() ?? {};
    final settings = (a['settings'] as Map?)?.cast<String, dynamic>() ?? {};
    final tierWrap = (a['tier'] as Map?)?.cast<String, dynamic>() ?? {};
    final tier = (tierWrap['tier'] as Map?)?.cast<String, dynamic>() ?? {};
    final stats = (a['stats'] as Map?)?.cast<String, dynamic>() ?? {};
    final avatarId = profile['avatar_id'] as String?;
    String? avatarUrl;
    if (avatarId != null) {
      final rows = await _db
          .from('avatars')
          .select('file_path')
          .eq('id', avatarId);
      if (rows.isNotEmpty) {
        avatarUrl = _publicUrl('app-assets', rows.first['file_path'] as String);
      }
    }
    final custom = profile['custom_avatar_path'] as String?;
    final expires = tierWrap['expires_at'] as String?;
    return AccountInfo(
      userId: a['id'] as String,
      isGuest: a['is_guest'] == true,
      email: a['email'] as String?,
      displayName: profile['display_name'] as String?,
      avatarId: avatarId,
      avatarUrl: avatarUrl,
      customAvatarUrl: custom == null ? null : _publicUrl('avatars', custom),
      tierName: _ar(tier['name']),
      tierBadge: (tier['badge'] as Map?)?['ar'] as String?,
      tierExpiresAt: expires == null ? null : DateTime.parse(expires),
      stats: {
        for (final e in stats.entries)
          e.key: e.value is Map ? _ar(e.value) : e.value,
      },
      soundsOn: settings['sounds_on'] != false,
      notifications: settings['notifications'] != false,
      locale: settings['locale'] as String? ?? 'ar',
      matchesPlayed: (a['matches_played'] as num? ?? 0).toInt(),
    );
  });

  @override
  Future<List<AvatarInfo>> avatars() => _guard(() async {
    final rows = await _db
        .from('avatars')
        .select('id, file_path')
        .eq('enabled', true)
        .order('sort');
    return [
      for (final r in rows)
        AvatarInfo(
          id: r['id'] as String,
          url: _publicUrl('app-assets', r['file_path'] as String),
        ),
    ];
  });

  @override
  Future<void> updateProfile({
    String? displayName,
    String? avatarId,
    String? customAvatarPath,
    bool clearCustomAvatar = false,
  }) => _guard(
    () => _db.rpc(
      'update_my_profile',
      params: {
        'display_name': displayName,
        'avatar_id': avatarId,
        'custom_avatar_path': customAvatarPath,
        'clear_custom_avatar': clearCustomAvatar,
      },
    ),
  );

  @override
  Future<String> uploadProfilePhoto(
    List<int> bytes, {
    required String extension,
    required String contentType,
  }) => _guard(() async {
    final uid = _db.auth.currentUser!.id;
    // 0x7fffffff: the largest bound that is safe on the web (32-bit ints).
    final rnd = Random.secure().nextInt(0x7fffffff).toRadixString(16);
    final path =
        '$uid/${DateTime.now().toUtc().millisecondsSinceEpoch}-$rnd.$extension';
    await _db.storage
        .from('avatars')
        .uploadBinary(
          path,
          Uint8List.fromList(bytes),
          fileOptions: FileOptions(contentType: contentType),
        );
    return path;
  });

  @override
  Future<void> updateSettings({
    bool? soundsOn,
    bool? notifications,
    String? locale,
  }) => _guard(() async {
    final values = {
      'sounds_on': ?soundsOn,
      'notifications': ?notifications,
      'locale': ?locale,
    };
    if (values.isEmpty) return;
    await _db
        .from('profile_settings')
        .update(values)
        .eq('user_id', _db.auth.currentUser!.id);
  });

  @override
  Future<void> touchLastSeen() => _guard(() => _db.rpc('touch_last_seen'));

  // --- Helpers -------------------------------------------------------------

  String _publicUrl(String bucket, String path) =>
      _db.storage.from(bucket).getPublicUrl(path);

  static String _ar(Object? json) =>
      json is Map ? (json['ar'] as String? ?? '') : (json as String? ?? '');

  Future<T> _guard<T>(Future<T> Function() run) async {
    try {
      return await run();
    } on PostgrestException catch (e) {
      throw BackendFailure(e.message, code: e.code);
    } on AuthException catch (e) {
      throw BackendFailure(e.message, code: e.statusCode);
    } on StorageException catch (e) {
      throw BackendFailure(
        e.message,
        code: e.statusCode == '403' ? '42501' : e.statusCode,
      );
    }
  }
}
