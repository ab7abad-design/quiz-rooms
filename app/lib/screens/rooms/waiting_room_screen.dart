import 'dart:async';

import 'package:brand/brand.dart';
import 'package:flutter/services.dart';
import 'package:game_core/game_core.dart';
import 'package:material_ui/material_ui.dart';

import '../../backend/backend.dart';
import '../../core/app_state.dart';
import '../../models/models.dart';
import '../game/game_view.dart';
import '../../ui/look.dart';
import '../../ui/pill_button.dart';
import '../../ui/quiz_bot.dart';
import 'room_chat_view.dart';
import 'waiting_parts.dart';
import 'room_ui.dart';

/// Players, code, categories, teams, ready + countdown, kick votes.
/// Everything shown comes from the server's room_state, refreshed on every
/// realtime change signal.
class WaitingRoomScreen extends StatefulWidget {
  const WaitingRoomScreen({
    super.key,
    required this.roomId,
    this.showShare = false,
  });

  final String roomId;

  /// Just created: open the invite sheet once the room is loaded.
  final bool showShare;

  @override
  State<WaitingRoomScreen> createState() => _WaitingRoomScreenState();
}

class _WaitingRoomScreenState extends State<WaitingRoomScreen>
    with WidgetsBindingObserver {
  RoomSnapshot? _room;
  ServerClock? _clock;
  Set<String>? _present;
  Map<String, String> _avatarUrls = const {};
  List<CategoryGroup> _groups = const [];
  final _subs = <StreamSubscription<Object?>>[];
  Timer? _heartbeat;
  Timer? _tick;
  bool _advanceSent = false;
  bool _busy = false;
  bool _gone = false;

  /// The mode allows typed chat (asked once).
  bool _typed = false;

  // Bottom tabs: 0 = game, 1 = chat.
  int _tab = 0;
  final _chat = <RoomChatMessage>[];
  int _unread = 0;

  /// Latest message per player, shown as a bubble until it expires.
  final _bubbles = <String, (String, DateTime)>{};

  /// Kept from the start: dispose() must not look up inherited widgets.
  Backend? _backend;

  String get _me => context.app.backend.session!.userId;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _backend = context.app.backend;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _start());
  }

  Future<void> _start() async {
    final backend = context.app.backend;
    _subs
      ..add(backend.roomChanges(widget.roomId).listen((_) => _refresh()))
      ..add(
        backend.roomPresence(widget.roomId).listen((ids) {
          if (mounted) setState(() => _present = ids);
        }),
      )
      ..add(backend.roomChat(widget.roomId).listen(_onChat));
    backend
        .roomChatHistory(widget.roomId)
        .then((history) {
          if (!mounted) return;
          setState(() {
            final seen = {for (final m in _chat) m.id};
            _chat.insertAll(0, history.where((m) => !seen.contains(m.id)));
          });
        })
        .catchError((_) {});
    final every = settingInt(context, 'room.heartbeat_ms', 10000);
    _heartbeat = Timer.periodic(
      Duration(milliseconds: every),
      (_) => backend.touchRoom(widget.roomId).ignore(),
    );
    _tick = Timer.periodic(const Duration(seconds: 1), (_) => _onTick());
    try {
      final avatars = await backend.avatars();
      _avatarUrls = {for (final a in avatars) a.id: a.url};
    } catch (_) {
      // Avatars are decoration; the room works without them.
    }
    backend
        .roomChatTyped(widget.roomId)
        .then((v) {
          if (mounted) setState(() => _typed = v);
        })
        .catchError((_) {});
    await _refresh();
    final room = _room;
    if (room != null && widget.showShare && mounted) {
      _share(room).ignore();
    }
    if (room != null) {
      try {
        final tree = await backend.categoryTree(room.modeKey);
        // The board shows only categories with a question at every level.
        final complete = room.isBoard
            ? await backend.boardCategories(widget.roomId)
            : null;
        if (mounted) {
          setState(
            () => _groups = [
              for (final g in tree)
                if (room.groupIds.contains(g.id))
                  CategoryGroup(
                    id: g.id,
                    name: g.name,
                    categories: [
                      for (final c in g.categories)
                        if (complete == null || complete.contains(c.id)) c,
                    ],
                  ),
            ],
          );
        }
      } catch (_) {}
    }
  }

  String _presetText(String presetId) =>
      context.app.config?.presets
          .where((p) => p.id == presetId)
          .firstOrNull
          ?.text ??
      '';

  void _onChat(RoomChatMessage m) {
    if (!mounted || _chat.any((x) => x.id == m.id)) return;
    final ms = settingInt(context, 'chat.bubble_ms', 4000);
    setState(() {
      _chat.add(m);
      if (!context.app.muted.contains(m.userId)) {
        _bubbles[m.userId] = (
          m.body ?? _presetText(m.presetId ?? ''),
          DateTime.now().add(Duration(milliseconds: ms)),
        );
        if (_tab != 1) _unread++;
      }
    });
  }

  String? _bubble(String userId) {
    final b = _bubbles[userId];
    if (b == null || DateTime.now().isAfter(b.$2)) return null;
    return b.$1;
  }

  Future<void> _refresh() async {
    try {
      final room = await context.app.backend.roomState(widget.roomId);
      if (!mounted) return;
      setState(() {
        _room = room;
        _clock = ServerClock(
          serverNow: room.serverNow,
          localNow: DateTime.now(),
        );
        if (room.readyDeadline == null) _advanceSent = false;
      });
      if (room.myStatus == 'kicked') _exit('room.kicked');
      if (room.status == RoomStatus.closed) _exit('room.closed');
    } catch (_) {
      // A missed refresh is retried by the next change signal or tick.
    }
  }

  void _onTick() {
    final room = _room;
    final clock = _clock;
    if (!mounted || room == null) return;
    setState(() {}); // redraw the countdown
    final deadline = room.readyDeadline;
    if (deadline != null &&
        clock != null &&
        !_advanceSent &&
        clock.until(deadline, DateTime.now()) == Duration.zero) {
      _advanceSent = true;
      context.app.backend.advanceRoom(widget.roomId).ignore();
    }
  }

  void _exit(String messageKey) {
    if (_gone) return;
    _gone = true;
    final messenger = ScaffoldMessenger.of(context);
    final text = context.t(messageKey);
    Navigator.of(context).pop();
    messenger.showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      context.app.backend.touchRoom(widget.roomId).ignore();
      _refresh();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    for (final s in _subs) {
      s.cancel();
    }
    _heartbeat?.cancel();
    _tick?.cancel();
    _backend?.closeRoom(widget.roomId).ignore();
    super.dispose();
  }

  Future<void> _act(Future<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
      await _refresh();
    } catch (e) {
      if (mounted) showRoomError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _leave() async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        content: Text(context.t('waiting.leave_confirm')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(context.t('common.cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(context.t('waiting.leave')),
          ),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    _gone = true;
    final backend = context.app.backend;
    final nav = Navigator.of(context);
    await backend.leaveRoom(widget.roomId).catchError((_) {});
    nav.pop();
  }

  // --- Picks ---------------------------------------------------------------

  /// The picks this player controls: their own, or their team's when a
  /// board team leader picks for the team.
  List<String> _myPicks(RoomSnapshot room) => room.picks[_me] ?? const [];

  bool _teamLeaderPicks(RoomSnapshot room) => room.isBoard && room.teamsEnabled;

  RoomPlayer? _myLeader(RoomSnapshot room) {
    final me = room.player(_me);
    if (me?.team == null) return null;
    return room.players
        .where((p) => p.team == me!.team && p.teamLeader)
        .firstOrNull;
  }

  bool _picksDone(RoomSnapshot room) {
    if (_teamLeaderPicks(room)) {
      final leader = _myLeader(room);
      return leader != null &&
          (room.picks[leader.userId]?.length ?? 0) >= room.pickQuota;
    }
    return _myPicks(room).length >= room.pickQuota;
  }

  Future<void> _togglePick(RoomSnapshot room, String categoryId) async {
    final current = [..._myPicks(room)];
    if (current.contains(categoryId)) {
      current.remove(categoryId);
    } else if (room.pickQuota == 1) {
      current
        ..clear()
        ..add(categoryId);
    } else if (current.length < room.pickQuota) {
      current.add(categoryId);
    } else {
      return;
    }
    HapticFeedback.selectionClick();
    await _act(
      () => context.app.backend.pickCategories(widget.roomId, current),
    );
  }

  // --- Build ---------------------------------------------------------------

  bool _away(String userId) => _present != null && !_present!.contains(userId);

  BotLook get _myLook => BotLook.fromMap(context.app.account?.bot);

  Future<void> _share(RoomSnapshot room) => showShareSheet(
    context,
    room: room,
    myLook: _myLook,
    onShareToChat: () async {
      final messenger = ScaffoldMessenger.of(context);
      final done = context.t('waiting.shared_chat');
      try {
        await context.app.backend.shareRoomToChat(widget.roomId);
        messenger.showSnackBar(SnackBar(content: Text(done)));
      } catch (e) {
        if (mounted) showRoomError(context, e);
      }
    },
  );

  Future<void> _rename(RoomSnapshot room, int team) async {
    final (current, _) = teamLook(context, room, team);
    final name = await showDialog<String>(
      context: context,
      builder: (_) => _TeamNameDialog(
        initial: room.teamNames[team] ?? '',
        hint: current,
        maxLength: settingInt(context, 'room.team_name_max', 16),
      ),
    );
    if (name == null || !mounted) return;
    await _act(
      () => context.app.backend.setTeamName(widget.roomId, team, name),
    );
  }

  /// Most teams the host may choose: the tier limit, but never more teams
  /// than the room has seats.
  int _teamMax(RoomSnapshot room) =>
      room.maxTeams < room.maxPlayers ? room.maxTeams : room.maxPlayers;

  void _setTeamCount(RoomSnapshot room, int n) => _act(
    () => context.app.backend.setTeams(
      widget.roomId,
      enabled: true,
      teamCount: n,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final room = _room;
    final playing =
        room != null &&
        (room.status == RoomStatus.playing ||
            room.status == RoomStatus.finished);
    final name = room == null
        ? ''
        : (room.name?.isNotEmpty ?? false)
        ? room.name!
        : context.t('rooms.host', {
            'name': room.player(room.hostId ?? '')?.name ?? '',
          });
    return PopScope(
      canPop: _gone,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _leave();
      },
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            tooltip: context.t('waiting.leave'),
            onPressed: _leave,
            icon: const Icon(Icons.close_rounded),
          ),
          title: room == null
              ? null
              : Column(
                  children: [
                    Text(name, maxLines: 1, overflow: TextOverflow.ellipsis),
                    Text(
                      context.t('waiting.mode_code', {
                        'mode': room.modeName,
                        'code': room.code,
                      }),
                      style: Theme.of(context).textTheme.bodySmall
                          ?.copyWith(color: context.palette.sub),
                    ),
                  ],
                ),
          actions: [
            if (room != null && !playing)
              Padding(
                padding: const EdgeInsetsDirectional.only(end: AppSpacing.md),
                child: PillButton(
                  expand: false,
                  height: 38,
                  icon: Icons.person_add_alt_1_rounded,
                  label: context.t('waiting.invite'),
                  onPressed: () => _share(room),
                ),
              ),
          ],
        ),
        body: room == null
            ? const Center(child: CircularProgressIndicator())
            : _tab == 1
            ? SafeArea(
                child: RoomChatView(
                  messages: _chat,
                  players: room.players,
                  me: _me,
                  onSend: (presetId) => _act(
                    () => context.app.backend.sendRoomChat(
                      widget.roomId,
                      presetId,
                    ),
                  ),
                  onSendText: _typed
                      ? (text) async {
                          final backend = context.app.backend;
                          try {
                            await backend.sendRoomText(
                              widget.roomId,
                              text,
                            );
                            return true;
                          } catch (e) {
                            if (mounted) showRoomError(this.context, e);
                            return false;
                          }
                        }
                      : null,
                ),
              )
            : playing
            ? SafeArea(
                child: GameView(
                  roomId: widget.roomId,
                  avatarUrls: _avatarUrls,
                  bubbleFor: _bubble,
                ),
              )
            : _body(context, room),
        bottomNavigationBar: room == null
            ? null
            : _tab == 0 && room.status == RoomStatus.waiting
            ? _readyPanel(context, room)
            : SafeArea(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                  child: Center(heightFactor: 1, child: _pill()),
                ),
              ),
      ),
    );
  }

  Widget _pill() => GameChatPill(
    chat: _tab == 1,
    unread: _unread,
    onChanged: (chat) => setState(() {
      _tab = chat ? 1 : 0;
      if (chat) _unread = 0;
    }),
  );

  Widget _body(BuildContext context, RoomSnapshot room) {
    final theme = Theme.of(context);
    final isHost = room.hostId == _me;
    final me = room.player(_me);
    final freeTeam = room.teamJoin == 'free' || isHost;
    final iPick =
        !_teamLeaderPicks(room) ||
        _myLeader(room) == null ||
        _myLeader(room)!.userId == _me;
    final hint = !iPick
        ? context.t('waiting.leader_picks')
        : room.pickQuota == 1
        ? context.t('waiting.pick_hint_one')
        : context.t('waiting.pick_hint_many', {'n': room.pickQuota});
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.sm,
        AppSpacing.lg,
        AppSpacing.xl,
      ),
      children: [
        for (final v in room.votes)
          VoteBanner(room: room, vote: v, onVote: _vote),
        if (!room.teamsEnabled)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (final p in room.players)
                  PlayerBadge(
                    player: p,
                    isHost: p.userId == room.hostId,
                    isMe: p.userId == _me,
                    away: _away(p.userId),
                    bubble: _bubble(p.userId),
                    onTap: p.userId == _me ? null : () => _playerMenu(room, p),
                  ),
                if (room.players.length < room.maxPlayers)
                  InviteSlot(onTap: () => _share(room)),
              ],
            ),
          ),
        if (isHost && room.allows('teams')) ...[
          const SizedBox(height: AppSpacing.md),
          TeamSetupCard(
            room: room,
            busy: _busy,
            maxTeams: _teamMax(room),
            onTeams: (on) => _act(
              () => context.app.backend.setTeams(
                widget.roomId,
                enabled: on,
                teamCount: room.teamCount,
              ),
            ),
            onCount: (n) => _setTeamCount(room, n),
            onJoin: (mode) => _act(
              () => context.app.backend.setTeamJoin(widget.roomId, mode),
            ),
            onShuffle: () =>
                _act(() => context.app.backend.shuffleTeams(widget.roomId)),
          ),
        ],
        if (room.teamsEnabled) ...[
          const SizedBox(height: AppSpacing.md),
          for (var t = 1; t <= room.teamCount; t++)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: TeamCard(
                room: room,
                team: t,
                me: _me,
                away: _away,
                bubbleFor: _bubble,
                onPlayer: (p) => _playerMenu(room, p),
                onJoin:
                    _busy || me?.team == t || !freeTeam || (me?.ready ?? false)
                    ? null
                    : () => _act(
                        () => context.app.backend.placeInTeam(
                          widget.roomId,
                          _me,
                          t,
                        ),
                      ),
                onRename: isHost || (me?.team == t && (me?.teamLeader ?? false))
                    ? () => _rename(room, t)
                    : null,
              ),
            ),
        ],
        // The board passes a question only between exactly two teams.
        if (room.isBoard && !room.questionPasses) ...[
          const SizedBox(height: AppSpacing.sm),
          Container(
            padding: const EdgeInsets.all(AppSpacing.md),
            decoration: BoxDecoration(
              color: context.palette.title,
              borderRadius: BorderRadius.circular(AppRadius.lg),
            ),
            child: AppText(
              'waiting.board_no_pass',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: context.palette.ink,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
        const SizedBox(height: AppSpacing.lg),
        Row(
          children: [
            Text(
              context.t('waiting.categories'),
              style: theme.textTheme.titleLarge,
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Text(
                (me?.ready ?? false) ? context.t('waiting.ready_locked') : hint,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: context.palette.sub,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        CategorySections(
          groups: _groups,
          room: room,
          me: _me,
          canPick:
              !_busy &&
              iPick &&
              !(me?.ready ?? false) &&
              !(room.teamsEnabled && me?.team == null),
          onToggle: (id) => _togglePick(room, id),
        ),
      ],
    );
  }

  Widget _readyPanel(BuildContext context, RoomSnapshot room) {
    final theme = Theme.of(context);
    final p = context.palette;
    final me = room.player(_me);
    final minPlayers = settingInt(context, 'room.min_players', 2);
    final String? blocker = room.players.length < minPlayers
        ? 'waiting.need_player'
        : room.teamsEnabled && me?.team == null
        ? 'waiting.choose_team_first'
        : !_picksDone(room)
        ? 'waiting.pick_first'
        : null;
    final ready = me?.ready ?? false;
    final readyCount = room.players.where((x) => x.ready).length;
    final total = room.players.length;
    final clock = _clock;
    final left = room.readyDeadline == null || clock == null
        ? null
        : clock.until(room.readyDeadline!, DateTime.now());
    final teamsWaiting =
        room.teamsEnabled &&
        readyCount > 0 &&
        [
          for (var t = 1; t <= room.teamCount; t++)
            room.players.any((x) => x.team == t && x.ready),
        ].contains(false);
    final mine = (room.picks[_me] ?? const []).length;
    final String status;
    var urgent = false;
    if (left != null) {
      final s = (left.inMilliseconds / 1000).ceil();
      urgent = s <= 10;
      status = context.t('waiting.starts_in', {
        't': '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}',
      });
    } else if (blocker != null && !ready) {
      status = context.t(blocker);
    } else if (teamsWaiting) {
      status = context.t('waiting.timer_needs_teams');
    } else {
      status = context.t('waiting.status', {
        'ready': readyCount,
        'n': total,
        'mine': mine,
        'quota': room.pickQuota,
      });
    }
    return ReadyPanel(
      status: Text(
        status,
        textAlign: TextAlign.center,
        style: theme.textTheme.bodyMedium?.copyWith(
          color: urgent ? theme.colorScheme.error : p.sub,
          fontWeight: left != null ? FontWeight.w700 : null,
        ),
      ),
      button: PillButton(
        label: ready
            ? context.t('waiting.wait_others')
            : context.t('waiting.ready_n', {'ready': readyCount, 'n': total}),
        icon: ready ? Icons.hourglass_top_rounded : Icons.check_rounded,
        color: ready ? Colors.white.withValues(alpha: .18) : null,
        progress: total == 0 ? 0 : readyCount / total,
        onPressed: _busy || (blocker != null && !ready)
            ? null
            : () {
                HapticFeedback.lightImpact();
                _act(
                  () => context.app.backend.setReady(
                    widget.roomId,
                    ready: !ready,
                  ),
                );
              },
      ),
      extra: [
        // The mode lets the host start without everyone ready.
        if (room.earlyStart && room.hostId == _me)
          OutlinedButton.icon(
            onPressed: _busy
                ? null
                : () => _act(() => context.app.backend.startNow(widget.roomId)),
            icon: const Icon(Icons.play_arrow_rounded),
            label: Text(context.t('waiting.start_now')),
          ),
        // Test mode (owner / testers): start now, no requirements.
        if ((context.app.account?.testMode ?? false) &&
            !room.earlyStart &&
            room.hostId == _me)
          OutlinedButton.icon(
            onPressed: _busy
                ? null
                : () =>
                      _act(() => context.app.backend.forceStart(widget.roomId)),
            icon: const Icon(Icons.science_outlined),
            label: Text(context.t('waiting.force_start')),
          ),
      ],
      tabs: _pill(),
    );
  }

  Future<void> _vote(String targetId) =>
      _act(() => context.app.backend.voteKick(widget.roomId, targetId));

  Future<void> _playerMenu(RoomSnapshot room, RoomPlayer p) async {
    final isHost = room.hostId == _me;
    final choice = await showModalBottomSheet<(String, int?)>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: Text(
                p.name,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            // Before the start only the host removes a player; votes come
            // during the game.
            if (isHost)
              ListTile(
                leading: const Icon(Icons.person_remove_outlined),
                title: Text(context.t('kick.host')),
                onTap: () => Navigator.pop(sheetContext, ('kick', null)),
              ),
            ListTile(
              leading: Icon(
                context.app.muted.contains(p.userId)
                    ? Icons.volume_up_outlined
                    : Icons.volume_off_outlined,
              ),
              title: Text(
                context.t(
                  context.app.muted.contains(p.userId)
                      ? 'chat.unmute'
                      : 'chat.mute',
                  {'name': p.name},
                ),
              ),
              onTap: () => Navigator.pop(sheetContext, ('mute', null)),
            ),
            if (isHost && room.teamsEnabled && p.team != null && !p.teamLeader)
              ListTile(
                leading: const Icon(Icons.workspace_premium_outlined),
                title: Text(context.t('waiting.make_leader')),
                onTap: () => Navigator.pop(sheetContext, ('leader', null)),
              ),
            if (isHost && room.teamsEnabled)
              for (var t = 1; t <= room.teamCount; t++)
                if (p.team != t)
                  ListTile(
                    leading: const Icon(Icons.swap_horiz),
                    title: Text(
                      '${context.t('kick.move_team')}: '
                      '${context.t('waiting.team_n', {'n': t})}',
                    ),
                    onTap: () => Navigator.pop(sheetContext, ('team', t)),
                  ),
          ],
        ),
      ),
    );
    if (choice == null || !mounted) return;
    final (action, team) = choice;
    if (action == 'mute') {
      final app = context.app;
      await _act(
        () => app.muted.contains(p.userId)
            ? app.unmuteUser(p.userId)
            : app.muteUser(p.userId),
      );
      return;
    }
    if (action == 'leader') {
      await _act(
        () => context.app.backend.setTeamLeader(widget.roomId, p.userId),
      );
      return;
    }
    if (action == 'team') {
      await _act(
        () => context.app.backend.placeInTeam(widget.roomId, p.userId, team!),
      );
      return;
    }
    final yes = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        content: Text(context.t('kick.host_confirm', {'name': p.name})),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(context.t('common.cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(context.t('kick.host')),
          ),
        ],
      ),
    );
    if (yes == true) {
      await _act(() => context.app.backend.hostKick(widget.roomId, p.userId));
    }
  }
}

/// The leader (or host) names the team; empty brings back the default.
class _TeamNameDialog extends StatefulWidget {
  const _TeamNameDialog({
    required this.initial,
    required this.hint,
    required this.maxLength,
  });

  final String initial;
  final String hint;
  final int maxLength;

  @override
  State<_TeamNameDialog> createState() => _TeamNameDialogState();
}

class _TeamNameDialogState extends State<_TeamNameDialog> {
  late final _c = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(context.t('waiting.team_rename')),
    content: TextField(
      controller: _c,
      autofocus: true,
      maxLength: widget.maxLength,
      decoration: InputDecoration(
        hintText: widget.hint,
        helperText: context.t('waiting.team_rename_hint'),
      ),
      onSubmitted: (v) => Navigator.pop(context, v.trim()),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(context.t('common.cancel')),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(context, _c.text.trim()),
        child: Text(context.t('common.save')),
      ),
    ],
  );
}
