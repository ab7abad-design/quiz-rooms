import 'dart:async';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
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
    await _claimPendingHandoff();
  }

  /// Browser sign-in leaves the page; the guest's hand-off token waits in
  /// local storage and is claimed once Google brings the player back.
  static const _handoffKey = 'pending_guest_handoff';

  Future<void> _claimPendingHandoff() async {
    if (!kIsWeb) return;
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString(_handoffKey);
    if (token == null) return;
    await prefs.remove(_handoffKey);
    final user = _db.auth.currentUser;
    if (user == null || user.isAnonymous) return; // sign-in did not finish
    try {
      await _db.rpc('claim_guest_handoff', params: {'handoff_token': token});
    } catch (_) {
      // The guest's statistics stay with the guest; signing in still worked.
    }
  }

  /// Browser: Google's own page, then back here (the phone flow's
  /// authenticate() does not exist on the web).
  Future<SignInOutcome> _signInWithGoogleWeb() async {
    final current = _db.auth.currentUser;
    if (current != null && current.isAnonymous) {
      final token = await _db.rpc('create_guest_handoff') as String;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_handoffKey, token);
    }
    await _db.auth.signInWithOAuth(
      OAuthProvider.google,
      redirectTo: Uri.base.origin,
      authScreenLaunchMode: LaunchMode.platformDefault,
    );
    return SignInOutcome.redirecting;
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
    if (kIsWeb) return _signInWithGoogleWeb();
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
        .select('key, value, color, hidden')
        .eq('locale', locale);
    final modes = await _db
        .from('game_modes')
        .select(
          'id, key, name, description, icon_path, delivery, creator_options, '
          'icon, color, cover_path, how_steps, params',
        )
        .eq('enabled', true)
        .order('sort', ascending: true);
    final lifelineRows = await _db
        .from('mode_components')
        .select('mode_id, component_key')
        .eq('component_kind', 'lifeline')
        .eq('enabled', true);
    final lifelineNames = {
      for (final l
          in await _db
              .from('lifelines')
              .select('key, name')
              .eq('enabled', true)
              .order('sort', ascending: true))
        l['key'] as String: _ar(l['name']),
    };
    final formatRows = await _db
        .from('mode_components')
        .select('mode_id, component_key')
        .eq('component_kind', 'format')
        .eq('enabled', true)
        .gt('draw_weight', 0);
    final formatNames = {
      for (final f
          in await _db
              .from('question_formats')
              .select('key, name')
              .eq('enabled', true)
              .order('sort', ascending: true))
        f['key'] as String: _ar(f['name']),
    };
    List<FormatInfo> formatsOf(String modeId) => [
      for (final e in formatNames.entries)
        if (formatRows.any(
          (c) => c['mode_id'] == modeId && c['component_key'] == e.key,
        ))
          FormatInfo(key: e.key, name: e.value),
    ];
    final lifelineModes = {
      for (final c in lifelineRows) c['mode_id'] as String,
    };
    List<LifelineInfo> lifelinesOf(String modeId) => [
      for (final e in lifelineNames.entries)
        if (lifelineRows.any(
          (c) => c['mode_id'] == modeId && c['component_key'] == e.key,
        ))
          LifelineInfo(key: e.key, name: e.value),
    ];
    final presets = await _db
        .from('chat_presets')
        .select('id, text, exclusive')
        .eq('enabled', true)
        .order('sort', ascending: true);
    final palettes = await _db
        .from('theme_palettes')
        .select('key, colors')
        .eq('enabled', true)
        .order('sort', ascending: true);
    final parts = await _db
        .from('avatar_parts')
        .select('kind, key, name, data, gold')
        .eq('enabled', true)
        .order('sort', ascending: true);
    final topTier = await _db
        .from('tiers')
        .select('id')
        .eq('enabled', true)
        .order('rank', ascending: false)
        .limit(1);
    final topLimits = topTier.isEmpty
        ? const <Map<String, dynamic>>[]
        : await _db
              .from('tier_feature_values')
              .select('feature_key, value')
              .eq('tier_id', topTier.first['id'] as String);
    final versions = await _db
        .from('app_versions')
        .select()
        .eq('platform', platform);
    final v = versions.isEmpty ? null : versions.first;
    return AppConfig(
      version: version,
      settings: {for (final s in settings) s['key'] as String: s['value']},
      texts: {for (final t in texts) t['key'] as String: t['value'] as String},
      textColors: {
        for (final t in texts)
          if (t['color'] is String) t['key'] as String: t['color'] as String,
      },
      hiddenTexts: {
        for (final t in texts)
          if (t['hidden'] == true) t['key'] as String,
      },
      palettes: {
        for (final p in palettes)
          p['key'] as String: (p['colors'] as Map).cast<String, dynamic>(),
      },
      topTierLimits: {
        for (final l in topLimits)
          if (l['value'] is num)
            l['feature_key'] as String: (l['value'] as num).toInt(),
      },
      botParts: [
        for (final p in parts)
          BotPart(
            kind: p['kind'] as String,
            key: p['key'] as String,
            name: _ar(p['name']),
            data: (p['data'] as Map? ?? const {}).cast<String, dynamic>(),
            gold: p['gold'] == true,
          ),
      ],
      modes: [
        for (final m in modes)
          GameModeInfo(
            key: m['key'] as String,
            name: _ar(m['name']),
            description: _ar(m['description']),
            iconUrl: m['icon_path'] == null
                ? null
                : _publicUrl('app-assets', m['icon_path'] as String),
            creatorOptions: [
              for (final o in (m['creator_options'] as List? ?? const []))
                o as String,
            ],
            isBoard: m['delivery'] == 'board_turns',
            hasLifelines: lifelineModes.contains(m['id']),
            lifelines: lifelinesOf(m['id'] as String),
            formats: formatsOf(m['id'] as String),
            icon: m['icon'] as String? ?? 'bolt',
            color: m['color'] as String?,
            coverUrl: m['cover_path'] == null
                ? null
                : _publicUrl('app-assets', m['cover_path'] as String),
            howSteps: [
              for (final s in (m['how_steps'] as List? ?? const []))
                if (_ar(s).trim().isNotEmpty) _ar(s).trim(),
            ],
            teamsDefault: (m['params'] as Map?)?['teams_default'] == true,
            teamsDefaultCount:
                ((m['params'] as Map?)?['teams_default_count'] as num? ?? 2)
                    .toInt(),
          ),
      ],
      presets: [
        for (final p in presets)
          ChatPreset(
            id: p['id'] as String,
            text: _ar(p['text']),
            exclusive: p['exclusive'] == true,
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
      vibrationOn: settings['vibration_on'] != false,
      notifications: settings['notifications'] != false,
      locale: settings['locale'] as String? ?? 'ar',
      matchesPlayed: (a['matches_played'] as num? ?? 0).toInt(),
      limits: (tierWrap['limits'] as Map?)?.cast<String, Object?>() ?? const {},
      tierRank: (tier['rank'] as num? ?? 0).toInt(),
      testMode: a['test_mode'] == true,
      bot: (profile['bot'] as Map?)?.map((k, v) => MapEntry('$k', '$v')),
    );
  });

  @override
  Future<List<AvatarInfo>> avatars() => _guard(() async {
    final rows = await _db
        .from('avatars')
        .select('id, file_path')
        .eq('enabled', true)
        .order('sort', ascending: true);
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
    bool? vibrationOn,
    bool? notifications,
    String? locale,
  }) => _guard(() async {
    final values = {
      'sounds_on': ?soundsOn,
      'vibration_on': ?vibrationOn,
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

  // --- Rooms ---------------------------------------------------------------

  @override
  Future<Set<String>> roomCategories(String roomId) => _guard(() async {
    final rows = await _db.rpc('room_categories', params: {'room': roomId});
    return {for (final r in (rows as List)) '$r'};
  });

  @override
  Future<List<CategoryGroup>> categoryTree(String modeKey) => _guard(() async {
    final mode = await _db
        .from('game_modes')
        .select('id, separate_bank')
        .eq('key', modeKey)
        .single();
    var groupsQuery = _db.from('question_groups').select('id, name');
    groupsQuery = mode['separate_bank'] == true
        ? groupsQuery.eq('mode_id', mode['id'] as String)
        : groupsQuery.isFilter('mode_id', null);
    final groups = await groupsQuery
        .eq('enabled', true)
        .order('sort', ascending: true);
    final cats = await _db
        .from('question_categories')
        .select(
          'id, group_id, name, icon_path, description, '
          'required_tier:tiers(name, rank)',
        )
        .eq('enabled', true)
        .order('sort', ascending: true);
    return [
      for (final g in groups)
        CategoryGroup(
          id: g['id'] as String,
          name: _ar(g['name']),
          categories: [
            for (final c in cats)
              if (c['group_id'] == g['id'])
                CategoryInfo(
                  id: c['id'] as String,
                  name: _ar(c['name']),
                  requiredTierName: c['required_tier'] == null
                      ? null
                      : _ar((c['required_tier'] as Map)['name']),
                  requiredTierRank:
                      ((c['required_tier'] as Map?)?['rank'] as num?)?.toInt(),
                  imageUrl: c['icon_path'] == null
                      ? null
                      : _publicUrl('app-assets', c['icon_path'] as String),
                  description: _ar(c['description']),
                ),
          ],
        ),
    ];
  });

  @override
  Future<List<RoomSummary>> listRooms(String modeKey) => _guard(() async {
    final rows =
        await _db.rpc('list_rooms', params: {'mode_key': modeKey}) as List;
    return [
      for (final r in rows.cast<Map<String, dynamic>>())
        RoomSummary(
          id: r['id'] as String,
          code: r['code'] as String?,
          hostName: r['host_name'] as String? ?? '',
          players: (r['players'] as num).toInt(),
          maxPlayers: (r['max_players'] as num).toInt(),
          teamsEnabled: r['teams_enabled'] == true,
          name: r['name'] as String?,
          hostGold: r['host_gold'] == true,
          hostBot: (r['host_bot'] as Map?)?.map((k, v) => MapEntry('$k', '$v')),
          isPrivate: r['is_private'] == true,
          status: r['status'] as String? ?? 'waiting',
          round: (r['round'] as num? ?? 0).toInt(),
          totalRounds: (r['total_rounds'] as num?)?.toInt(),
          rounds: (r['rounds'] as num?)?.toInt(),
          categoryCount: (r['category_count'] as num?)?.toInt(),
          questionTimeMs: (r['question_time_ms'] as num?)?.toInt(),
          groupNames: [
            for (final g in (r['group_names'] as List? ?? const [])) _ar(g),
          ],
          createdAt: DateTime.tryParse(r['created_at'] as String? ?? ''),
          modeKey: r['mode_key'] as String?,
          formatKey: r['format_key'] as String?,
          formatName: r['format_name'] == null ? null : _ar(r['format_name']),
        ),
    ];
  });

  @override
  Future<String> quickJoinCode(String modeKey) => _guard(
    () async =>
        await _db.rpc('quick_join_code', params: {'mode_key': modeKey})
            as String,
  );

  @override
  Future<String> createRoom(String modeKey, RoomSettings settings) => _guard(
    () async => await _db.rpc(
      'create_room',
      params: {'mode_key': modeKey, 'settings': settings.toJson()},
    ) as String,
  );

  @override
  Future<String> joinRoom(
    String code, {
    required String displayName,
    String? avatarId,
  }) => _guard(
    () async => await _db.rpc(
      'join_room',
      params: {
        'room_code': code,
        'display_name': displayName,
        'avatar_id': avatarId,
      },
    ) as String,
  );

  @override
  Future<void> leaveRoom(String roomId) =>
      _guard(() => _db.rpc('leave_room', params: {'room': roomId}));

  @override
  Future<RoomSnapshot> roomState(String roomId) => _guard(() async {
    final s = (await _db.rpc('room_state', params: {'room': roomId}) as Map)
        .cast<String, dynamic>();
    final r = (s['room'] as Map).cast<String, dynamic>();
    final mode = (s['mode'] as Map).cast<String, dynamic>();
    final picks = <String, List<String>>{};
    for (final p in (s['picks'] as List).cast<Map<String, dynamic>>()) {
      (picks[p['user_id'] as String] ??= []).add(p['category_id'] as String);
    }
    int? optInt(Object? v) => (v as num?)?.toInt();
    return RoomSnapshot(
      serverNow: DateTime.parse(s['server_now'] as String),
      myStatus: s['my_status'] as String,
      id: r['id'] as String,
      code: r['code'] as String,
      status: RoomStatus.values.byName(r['status'] as String),
      hostId: r['host_id'] as String?,
      modeKey: mode['key'] as String,
      modeName: _ar(mode['name']),
      formatKey: r['format_key'] as String?,
      isBoard: mode['delivery'] == 'board_turns',
      creatorOptions: [
        for (final o in (mode['creator_options'] as List? ?? const []))
          o as String,
      ],
      isPrivate: r['is_private'] == true,
      name: r['name'] as String?,
      groupIds: [for (final g in (r['group_ids'] as List)) g as String],
      questionTimeMs: (r['question_time_ms'] as num).toInt(),
      rounds: optInt(r['rounds']),
      categoryCount: optInt(r['category_count']),
      maxPlayers: (r['max_players'] as num).toInt(),
      lifelines: r['lifelines'] == true,
      teamsEnabled: r['teams_enabled'] == true,
      teamCount: (r['team_count'] as num).toInt(),
      readyDeadline: r['ready_deadline'] == null
          ? null
          : DateTime.parse(r['ready_deadline'] as String),
      pickQuota: (s['pick_quota'] as num).toInt(),
      hostImmune: s['host_immune'] == true,
      maxTeams: (s['max_teams'] as num).toInt(),
      teamNames: {
        for (final e in ((r['team_names'] as Map?) ?? const {}).entries)
          int.parse(e.key as String): e.value as String,
      },
      teamJoin: r['team_join'] as String? ?? 'free',
      startMinReady: optInt((s['lobby'] as Map?)?['start_min_ready']) ?? 2,
      countdownMs: optInt((s['lobby'] as Map?)?['countdown_ms']) ?? 30000,
      earlyStart: (s['lobby'] as Map?)?['early_start'] == true,
      lifelineUsesLeft: optInt(s['lifeline_uses_left']),
      questionPasses: s['question_passes'] == true,
      teamCapacity:
          optInt(s['team_capacity']) ?? (r['max_players'] as num).toInt(),
      players: [
        for (final p in (s['players'] as List).cast<Map<String, dynamic>>())
          RoomPlayer(
            userId: p['user_id'] as String,
            name: p['name'] as String,
            avatarId: p['avatar_id'] as String?,
            team: optInt(p['team']),
            teamLeader: p['team_leader'] == true,
            ready: p['ready'] == true,
            wantsAgain: p['wants_again'] == true,
            bot: (p['bot'] as Map?)?.map((k, v) => MapEntry('$k', '$v')),
          ),
      ],
      picks: picks,
      votes: [
        for (final v in (s['votes'] as List).cast<Map<String, dynamic>>())
          KickVoteInfo(
            id: v['id'] as String,
            targetId: v['target_id'] as String,
            yes: (v['yes'] as num).toInt(),
            eligible: (v['eligible'] as num).toInt(),
            iVoted: v['i_voted'] == true,
            iCanVote: v['i_can_vote'] == true,
          ),
      ],
    );
  });

  final Map<String, _RoomChannel> _rooms = {};

  /// One private realtime channel per room (`room:<id>`), shared by
  /// [roomChanges] and [roomPresence]. Presence is keyed by user id.
  _RoomChannel _channel(String roomId) => _rooms.putIfAbsent(roomId, () {
    final uid = _db.auth.currentUser!.id;
    final rc = _RoomChannel();
    final ch = _db.channel(
      'room:$roomId',
      opts: RealtimeChannelConfig(private: true, key: uid),
    );
    rc.channel = ch;
    ch
        .onBroadcast(event: 'changed', callback: (_) => rc.changes.add(null))
        .onBroadcast(
          event: 'chat',
          callback: (payload) {
            final p = (payload['payload'] as Map? ?? payload)
                .cast<String, dynamic>();
            rc.chat.add(_roomMessage(p));
          },
        )
        .onPresenceSync((_) {
          rc.presence.add({for (final s in ch.presenceState()) s.key});
        })
        .subscribe((status, error) async {
          if (status == RealtimeSubscribeStatus.subscribed) {
            await ch.track({'user_id': uid});
            // Catch up on anything missed while connecting.
            rc.changes.add(null);
          }
        });
    return rc;
  });

  @override
  Stream<void> roomChanges(String roomId) => _channel(roomId).changes.stream;

  @override
  Stream<Set<String>> roomPresence(String roomId) =>
      _channel(roomId).presence.stream;

  @override
  Future<void> closeRoom(String roomId) async {
    final rc = _rooms.remove(roomId);
    if (rc == null) return;
    await _db.removeChannel(rc.channel);
    await rc.changes.close();
    await rc.presence.close();
    await rc.chat.close();
  }

  @override
  Future<void> pickCategories(String roomId, List<String> categoryIds) =>
      _guard(
        () => _db.rpc(
          'pick_categories',
          params: {'room': roomId, 'category_ids': categoryIds},
        ),
      );

  @override
  Future<void> setReady(String roomId, {required bool ready}) => _guard(
    () => _db.rpc('set_ready', params: {'room': roomId, 'ready': ready}),
  );

  @override
  Future<void> forceStart(String roomId) =>
      _guard(() => _db.rpc('force_start', params: {'room': roomId}));

  @override
  Future<void> advanceRoom(String roomId) =>
      _guard(() => _db.rpc('advance_room', params: {'room': roomId}));

  @override
  Future<void> setTeams(
    String roomId, {
    required bool enabled,
    int teamCount = 2,
  }) => _guard(
    () => _db.rpc(
      'set_teams',
      params: {'room': roomId, 'enabled': enabled, 'team_count': teamCount},
    ),
  );

  @override
  Future<void> placeInTeam(String roomId, String userId, int team) => _guard(
    () => _db.rpc(
      'place_in_team',
      params: {'room': roomId, 'player': userId, 'team': team},
    ),
  );

  @override
  Future<void> setMyBot({
    required String color,
    required String face,
    required String extra,
  }) => _guard(
    () => _db.rpc(
      'set_my_bot',
      params: {'color': color, 'face': face, 'extra': extra},
    ),
  );

  @override
  Future<bool> playAgain(String roomId, {bool wants = true}) => _guard(
    () async =>
        await _db.rpc('play_again', params: {'room': roomId, 'wants': wants}) ==
        true,
  );

  @override
  Future<void> rateQuestion(String questionId, int value) => _guard(
    () => _db.rpc(
      'rate_question',
      params: {'question': questionId, 'value': value},
    ),
  );

  @override
  Future<void> rateMatch(String roomId, int value) => _guard(
    () => _db.rpc('rate_match', params: {'room': roomId, 'value': value}),
  );

  @override
  Future<List<MatchAward>> matchAwards(String roomId) => _guard(() async {
    final rows = await _db.rpc('game_awards', params: {'room': roomId}) as List;
    return [
      for (final r in rows.cast<Map<String, dynamic>>()) MatchAward.fromJson(r),
    ];
  });

  @override
  Future<void> hostKick(String roomId, String targetUserId) => _guard(
    () =>
        _db.rpc('host_kick', params: {'room': roomId, 'target': targetUserId}),
  );

  @override
  Future<void> startNow(String roomId) =>
      _guard(() => _db.rpc('start_now', params: {'room': roomId}));

  @override
  Future<void> shuffleTeams(String roomId) =>
      _guard(() => _db.rpc('shuffle_teams', params: {'room': roomId}));

  @override
  Future<void> setTeamJoin(String roomId, String joinMode) => _guard(
    () => _db.rpc(
      'set_team_join',
      params: {'room': roomId, 'join_mode': joinMode},
    ),
  );

  @override
  Future<void> setTeamLeader(String roomId, String userId) => _guard(
    () =>
        _db.rpc('set_team_leader', params: {'room': roomId, 'player': userId}),
  );

  @override
  Future<void> setTeamName(String roomId, int team, String name) => _guard(
    () => _db.rpc(
      'set_team_name',
      params: {'room': roomId, 'team': team, 'team_name': name},
    ),
  );

  @override
  Future<void> voteKick(String roomId, String targetUserId) => _guard(
    () =>
        _db.rpc('vote_kick', params: {'room': roomId, 'target': targetUserId}),
  );

  @override
  Future<void> touchRoom(String roomId) =>
      _guard(() => _db.rpc('touch_room', params: {'room': roomId}));

  // --- Chat ----------------------------------------------------------------

  RoomChatMessage _roomMessage(Map<String, dynamic> m) => RoomChatMessage(
    id: (m['id'] as num).toInt(),
    userId: m['user_id'] as String,
    presetId: m['preset_id'] as String?,
    body: m['body'] as String?,
    createdAt: DateTime.parse(m['created_at'] as String),
  );

  PublicMessage _publicMessage(Map<String, dynamic> m) => PublicMessage(
    id: (m['id'] as num).toInt(),
    userId: m['user_id'] as String,
    name: m['name'] as String? ?? '',
    body: m['body'] as String,
    createdAt: DateTime.parse(m['created_at'] as String),
    avatarId: m['avatar_id'] as String?,
    photoUrl: m['photo'] == null
        ? null
        : _publicUrl('avatars', m['photo'] as String),
    badge: (m['badge'] as Map?)?['ar'] as String?,
    kind: m['kind'] as String? ?? 'text',
    gold: m['gold'] == true,
    bot: (m['bot'] as Map?)?.map((k, v) => MapEntry('$k', '$v')),
    reply: switch (m['reply']) {
      final Map r => PublicReply(
        id: (r['id'] as num).toInt(),
        userId: r['user_id'] as String,
        name: r['name'] as String? ?? '',
        body: r['body'] as String?,
      ),
      _ => null,
    },
    invite: switch (m['room']) {
      final Map r => RoomInvite(
        code: r['code'] as String,
        status: r['status'] as String,
        modeKey: r['mode_key'] as String,
        modeName: (r['mode_name'] as Map?)?['ar'] as String? ?? '',
        players: (r['players'] as num).toInt(),
        maxPlayers: (r['max_players'] as num).toInt(),
      ),
      _ => null,
    },
  );

  @override
  Future<void> sendRoomChat(String roomId, String presetId) => _guard(
    () => _db.rpc(
      'send_room_message',
      params: {'room': roomId, 'preset': presetId},
    ),
  );

  @override
  Future<void> sendRoomText(String roomId, String text) => _guard(
    () => _db.rpc('send_room_text', params: {'room': roomId, 'body': text}),
  );

  @override
  Future<bool> roomChatTyped(String roomId) => _guard(
    () async =>
        await _db.rpc('room_chat_typed', params: {'room': roomId}) != false,
  );

  @override
  Future<void> shareRoomToChat(String roomId) =>
      _guard(() => _db.rpc('share_room_to_chat', params: {'room': roomId}));

  @override
  Future<List<RoomChatMessage>> roomChatHistory(
    String roomId,
  ) => _guard(() async {
    final rows =
        await _db.rpc('room_chat_history', params: {'room': roomId}) as List;
    return [for (final r in rows.cast<Map<String, dynamic>>()) _roomMessage(r)];
  });

  @override
  Stream<RoomChatMessage> roomChat(String roomId) =>
      _channel(roomId).chat.stream;

  RealtimeChannel? _publicChannel;
  StreamController<PublicChatEvent>? _publicEvents;
  StreamController<ChatPresence>? _publicPresence;
  bool _typing = false;

  @override
  Future<List<PublicMessage>> publicChatHistory() => _guard(() async {
    final rows = await _db.rpc('public_chat_history') as List;
    return [
      for (final r in rows) _publicMessage((r as Map).cast<String, dynamic>()),
    ];
  });

  @override
  Stream<PublicChatEvent> publicChat() {
    final existing = _publicEvents;
    if (existing != null) return existing.stream;
    final events = StreamController<PublicChatEvent>.broadcast();
    _publicEvents = events;
    final presence = _publicPresence ??=
        StreamController<ChatPresence>.broadcast();
    final uid = _db.auth.currentUser!.id;
    Map<String, dynamic> body(Map<String, dynamic> p) =>
        (p['payload'] as Map? ?? p).cast<String, dynamic>();
    late final RealtimeChannel ch;
    ch = _publicChannel = _db
        .channel(
          'public-chat',
          opts: RealtimeChannelConfig(private: true, key: uid),
        )
        .onBroadcast(
          event: 'message',
          callback: (p) =>
              events.add(PublicMessageAdded(_publicMessage(body(p)))),
        )
        .onBroadcast(
          event: 'deleted',
          callback: (p) =>
              events.add(PublicMessageDeleted((body(p)['id'] as num).toInt())),
        )
        .onPresenceSync((_) {
          final state = ch.presenceState();
          presence.add(
            ChatPresence(
              online: state.length,
              typing: {
                for (final s in state)
                  if (s.presences.any((p) => p.payload['typing'] == true))
                    s.key,
              },
            ),
          );
        })
        .subscribe((status, _) async {
          if (status == RealtimeSubscribeStatus.subscribed) {
            await ch.track({'typing': _typing});
          }
        });
    return events.stream;
  }

  @override
  Stream<ChatPresence> publicPresence() =>
      (_publicPresence ??= StreamController<ChatPresence>.broadcast()).stream;

  @override
  Future<void> setChatTyping(bool typing) async {
    if (_typing == typing) return;
    _typing = typing;
    try {
      await _publicChannel?.track({'typing': typing});
    } catch (_) {
      // Only a hint for the others.
    }
  }

  @override
  Future<void> closePublicChat() async {
    final ch = _publicChannel;
    _publicChannel = null;
    if (ch != null) await _db.removeChannel(ch);
    await _publicEvents?.close();
    _publicEvents = null;
    _typing = false;
  }

  @override
  Future<void> sendPublicChat(String text, {int? replyTo}) => _guard(
    () => _db.rpc(
      'send_public_message',
      params: {'body': text, 'reply_to': replyTo},
    ),
  );

  @override
  Future<List<NewsItem>> newsFeed() => _guard(() async {
    final rows = await _db.rpc('news_feed') as List;
    String ar(Object? v) => (v as Map?)?['ar'] as String? ?? '';
    return [
      for (final r in rows.cast<Map<String, dynamic>>())
        NewsItem(
          id: r['id'] as String,
          kind: r['kind'] as String,
          title: ar(r['title']),
          body: ar(r['body']),
          ctaLabel: r['cta_label'] == null ? null : ar(r['cta_label']),
          ctaTarget: r['cta_target'] as String?,
          featured: r['featured'] == true,
          publishAt: DateTime.parse(r['publish_at'] as String),
          eventAt: r['event_at'] == null
              ? null
              : DateTime.parse(r['event_at'] as String),
          reminded: r['reminded'] == true,
        ),
    ];
  });

  @override
  Future<void> remindNews(String newsId, {bool wants = true}) => _guard(
    () => _db.rpc('remind_news', params: {'news': newsId, 'wants': wants}),
  );

  @override
  Future<void> reportMessage(int messageId, {String? reason}) => _guard(
    () => _db.rpc(
      'report_message',
      params: {'message': messageId, 'reason': reason},
    ),
  );

  @override
  Future<List<MutedUser>> mutedUsers() => _guard(() async {
    final rows = await _db.from('user_mutes').select('muted_id');
    final ids = [for (final r in rows) r['muted_id'] as String];
    if (ids.isEmpty) return const [];
    final names = await _db
        .from('profiles')
        .select('id, display_name')
        .inFilter('id', ids);
    final byId = {
      for (final n in names) n['id'] as String: n['display_name'] as String?,
    };
    return [for (final id in ids) MutedUser(userId: id, name: byId[id] ?? '')];
  });

  @override
  Future<void> mute(String userId) => _guard(
    () => _db.from('user_mutes').upsert({
      'user_id': _db.auth.currentUser!.id,
      'muted_id': userId,
    }, onConflict: 'user_id,muted_id'),
  );

  @override
  Future<void> unmute(String userId) => _guard(
    () => _db
        .from('user_mutes')
        .delete()
        .eq('user_id', _db.auth.currentUser!.id)
        .eq('muted_id', userId),
  );

  // --- Game ----------------------------------------------------------------

  @override
  Future<GameState> gameState(String roomId) => _guard(() async {
    final res = await _db.rpc('game_state', params: {'room': roomId});
    return GameState.fromJson((res as Map).cast<String, dynamic>());
  });

  @override
  Future<void> gameReady(String roomId) =>
      _guard(() => _db.rpc('game_ready', params: {'room': roomId}));

  @override
  Future<void> gameAdvance(String roomId) =>
      _guard(() => _db.rpc('game_advance', params: {'room': roomId}));

  @override
  Future<AnswerOutcome> gameAnswer(String roomId, GameAnswer answer) =>
      _guard(() async {
        final res = await _db.rpc(
          'game_answer',
          params: {'room': roomId, 'answer': answer.toJson()},
        );
        return AnswerOutcome.fromJson((res as Map).cast<String, dynamic>());
      });

  @override
  Future<void> useLifeline(String roomId, String key, {String? targetId}) =>
      _guard(
        () => _db.rpc(
          'game_use_lifeline',
          params: {'room': roomId, 'lifeline': key, 'target': targetId},
        ),
      );

  @override
  Future<void> boardPick(
    String roomId,
    String categoryId,
    int level, {
    int slot = 1,
  }) => _guard(
    () => _db.rpc(
      'game_board_pick',
      params: {
        'room': roomId,
        'category': categoryId,
        'level': level,
        'slot': slot,
      },
    ),
  );

  @override
  String mediaUrl(String path) => _publicUrl('question-media', path);

  @override
  String puzzleImageUrl(String path) => _publicUrl('puzzle-images', path);

  // --- Gold plans and rewarded ads ---------------------------------------------

  @override
  Future<List<StorePlan>> storePlans(String store) => _guard(() async {
    final rows = await _db
        .from('store_products')
        .select(
          'id, plan, product_id, store, duration_days, renewing, price, '
          'strike_price, discount_pct, badge_text_key',
        )
        .eq('store', store)
        .eq('enabled', true)
        .order('sort', ascending: true);
    return [for (final r in rows) StorePlan.fromJson(r)];
  });

  @override
  Future<List<TierFeatureRow>> tierComparison() => _guard(() async {
    final features = await _db
        .from('tier_features')
        .select('key, name, default_value')
        .order('sort', ascending: true);
    final tiers = await _db.from('tiers').select('id, key').inFilter('key', [
      'normal',
      'gold',
    ]);
    final ids = {for (final t in tiers) t['key'] as String: t['id'] as String};
    final values = await _db
        .from('tier_feature_values')
        .select('tier_id, feature_key, value')
        .inFilter('tier_id', ids.values.toList());
    Object? valueOf(String tierKey, Map<String, dynamic> f) =>
        values
            .where(
              (v) =>
                  v['tier_id'] == ids[tierKey] && v['feature_key'] == f['key'],
            )
            .firstOrNull?['value'] ??
        f['default_value'];
    return [
      for (final f in features)
        TierFeatureRow(
          key: f['key'] as String,
          name: _ar(f['name']),
          normal: valueOf('normal', f),
          gold: valueOf('gold', f),
        ),
    ];
  });

  @override
  Future<void> testPurchase(String productId) =>
      _guard(() => _db.rpc('test_purchase', params: {'product': productId}));

  @override
  Future<AdStatus> adStatus() => _guard(() async {
    final res = await _db.rpc('my_ad_status');
    return AdStatus.fromJson((res as Map).cast<String, dynamic>());
  });

  @override
  Future<AdStatus> recordTestAdView() => _guard(() async {
    final res = await _db.rpc('ad_test_view');
    return AdStatus.fromJson((res as Map).cast<String, dynamic>());
  });

  // --- Helpers -------------------------------------------------------------

  String _publicUrl(String bucket, String path) =>
      _db.storage.from(bucket).getPublicUrl(path);

  static String _ar(Object? json) =>
      json is Map ? (json['ar'] as String? ?? '') : (json as String? ?? '');

  Future<T> _guard<T>(Future<T> Function() run) async {
    try {
      return await run();
    } on PostgrestException catch (e) {
      throw BackendFailure(
        e.message,
        code: e.code,
        details: e.details?.toString(),
      );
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

class _RoomChannel {
  late final RealtimeChannel channel;
  final changes = StreamController<void>.broadcast();
  final presence = StreamController<Set<String>>.broadcast();
  final chat = StreamController<RoomChatMessage>.broadcast();
}
