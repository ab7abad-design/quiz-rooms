import 'dart:async';

import 'package:brand/brand.dart';
import 'package:flutter/services.dart';
import 'package:game_core/game_core.dart';
import 'package:material_ui/material_ui.dart';

import '../../backend/backend.dart';
import '../../core/app_state.dart';
import '../../models/models.dart';
import '../account_tab.dart' show PlayerAvatar;
import '../game/game_view.dart';
import 'room_chat_view.dart';
import 'room_ui.dart';

/// Players, code, categories, teams, ready + countdown, kick votes.
/// Everything shown comes from the server's room_state, refreshed on every
/// realtime change signal.
class WaitingRoomScreen extends StatefulWidget {
  const WaitingRoomScreen({super.key, required this.roomId});

  final String roomId;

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
    await _refresh();
    final room = _room;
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

  @override
  Widget build(BuildContext context) {
    final room = _room;
    return PopScope(
      canPop: _gone,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _leave();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(room?.modeName ?? ''),
          actions: [
            IconButton(
              tooltip: context.t('waiting.leave'),
              onPressed: _leave,
              icon: const Icon(Icons.logout),
            ),
          ],
        ),
        body: SafeArea(
          child: room == null
              ? const Center(child: CircularProgressIndicator())
              : _tab == 1
              ? RoomChatView(
                  messages: _chat,
                  players: room.players,
                  onSend: (presetId) => _act(
                    () => context.app.backend.sendRoomChat(
                      widget.roomId,
                      presetId,
                    ),
                  ),
                )
              : room.status == RoomStatus.playing ||
                    room.status == RoomStatus.finished
              ? GameView(
                  roomId: widget.roomId,
                  avatarUrls: _avatarUrls,
                  bubbleFor: _bubble,
                )
              : _body(context, room),
        ),
        bottomNavigationBar: room == null
            ? null
            : Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_tab == 0 && room.status == RoomStatus.waiting)
                    _readyBar(context, room),
                  NavigationBar(
                    selectedIndex: _tab,
                    onDestinationSelected: (i) => setState(() {
                      _tab = i;
                      if (i == 1) _unread = 0;
                    }),
                    destinations: [
                      NavigationDestination(
                        icon: const Icon(Icons.sports_esports_outlined),
                        selectedIcon: const Icon(Icons.sports_esports),
                        label: context.t('room.tab.game'),
                      ),
                      NavigationDestination(
                        icon: Badge(
                          isLabelVisible: _unread > 0,
                          label: Text('$_unread'),
                          child: const Icon(Icons.chat_bubble_outline),
                        ),
                        selectedIcon: const Icon(Icons.chat_bubble),
                        label: context.t('room.tab.chat'),
                      ),
                    ],
                  ),
                ],
              ),
      ),
    );
  }

  Widget _body(BuildContext context, RoomSnapshot room) {
    final theme = Theme.of(context);
    final clock = _clock;
    final left = room.readyDeadline == null || clock == null
        ? null
        : clock.until(room.readyDeadline!, DateTime.now());
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      children: [
        for (final v in room.votes)
          _VoteBanner(room: room, vote: v, onVote: _vote),
        if (left != null)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.md),
            child: _Countdown(left: left),
          ),
        Text(
          context.t('waiting.players', {
            'n': room.players.length,
            'max': room.maxPlayers,
          }),
          style: theme.textTheme.titleMedium,
        ),
        const SizedBox(height: AppSpacing.sm),
        Wrap(
          spacing: AppSpacing.md,
          runSpacing: AppSpacing.md,
          children: [
            for (final p in room.players)
              _PlayerChip(
                player: p,
                avatarUrl: _avatarUrls[p.avatarId],
                isHost: p.userId == room.hostId,
                isMe: p.userId == _me,
                away: _present != null && !_present!.contains(p.userId),
                bubble: _bubble(p.userId),
                onTap: p.userId == _me ? null : () => _playerMenu(room, p),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.lg),
        _CodeCard(code: room.code),
        const SizedBox(height: AppSpacing.lg),
        if (room.allows('teams')) ...[
          _teams(context, room),
          const SizedBox(height: AppSpacing.lg),
        ],
        _categories(context, room),
      ],
    );
  }

  Widget _categories(BuildContext context, RoomSnapshot room) {
    final theme = Theme.of(context);
    final leaderOnly = _teamLeaderPicks(room);
    final leader = _myLeader(room);
    final iPick = !leaderOnly || leader == null || leader.userId == _me;
    final mine = _myPicks(room).toSet();
    final takenByOthers = {
      for (final e in room.picks.entries)
        if (e.key != _me) ...e.value,
    };
    final hint = !iPick
        ? context.t('waiting.leader_picks')
        : room.pickQuota == 1
        ? context.t('waiting.pick_hint_one')
        : context.t('waiting.pick_hint_many', {'n': room.pickQuota});
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          context.t('waiting.categories'),
          style: theme.textTheme.titleMedium,
        ),
        Text(hint, style: theme.textTheme.bodySmall),
        const SizedBox(height: AppSpacing.sm),
        for (final g in _groups) ...[
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.sm),
            child: Text(g.name, style: theme.textTheme.labelLarge),
          ),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            children: [
              for (final c in g.categories)
                Builder(
                  builder: (context) {
                    final account = context.app.account;
                    // Reserved for a higher tier: shown, locked, labelled.
                    final locked =
                        !(account?.testMode ?? false) &&
                        !c.openTo(account?.tierRank ?? 0);
                    final chip = FilterChip(
                      avatar: locked ? const Icon(Icons.lock, size: 16) : null,
                      label: Text(
                        locked
                            ? '${c.name} · ${context.t('waiting.tier_only', {'tier': c.requiredTierName})}'
                            : c.name,
                      ),
                      selected: mine.contains(c.id),
                      onSelected:
                          locked ||
                              _busy ||
                              !iPick ||
                              (room.teamsEnabled &&
                                  room.player(_me)?.team == null) ||
                              (room.isBoard && takenByOthers.contains(c.id))
                          ? null
                          : (_) => _togglePick(room, c.id),
                    );
                    return chip;
                  },
                ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _teams(BuildContext context, RoomSnapshot room) {
    final theme = Theme.of(context);
    final isHost = room.hostId == _me;
    final me = room.player(_me);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    context.t('waiting.teams'),
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                if (isHost)
                  Switch(
                    value: room.teamsEnabled,
                    // Works even alone: the board starts in teams and the
                    // host must be able to turn them off before others join.
                    onChanged: _busy
                        ? null
                        : (v) => _act(
                            () => context.app.backend.setTeams(
                              widget.roomId,
                              enabled: v,
                              teamCount: room.teamCount,
                            ),
                          ),
                  ),
              ],
            ),
            // A stepper, not one chip per number: test mode lifts the limit
            // to 100, and a team needs at least one seat.
            if (room.teamsEnabled && isHost && _teamMax(room) > 2)
              Row(
                children: [
                  Expanded(child: Text(context.t('waiting.teams_count'))),
                  IconButton(
                    icon: const Icon(Icons.remove_circle_outline),
                    onPressed: _busy || room.teamCount <= 2
                        ? null
                        : () => _setTeamCount(room, room.teamCount - 1),
                  ),
                  Text('${room.teamCount}', style: theme.textTheme.titleMedium),
                  IconButton(
                    icon: const Icon(Icons.add_circle_outline),
                    onPressed: _busy || room.teamCount >= _teamMax(room)
                        ? null
                        : () => _setTeamCount(room, room.teamCount + 1),
                  ),
                ],
              ),
            if (room.teamsEnabled)
              for (var t = 1; t <= room.teamCount; t++)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: CircleAvatar(child: Text('$t')),
                  title: Text(context.t('waiting.team_n', {'n': t})),
                  subtitle: Text(
                    room.players
                        .where((p) => p.team == t)
                        .map(
                          (p) => p.teamLeader
                              ? '${p.name} (${context.t('waiting.leader')})'
                              : p.name,
                        )
                        .join('، '),
                  ),
                  trailing: me?.team == t
                      ? const Icon(Icons.check_circle)
                      : TextButton(
                          onPressed: _busy
                              ? null
                              : () => _act(
                                  () => context.app.backend.placeInTeam(
                                    widget.roomId,
                                    _me,
                                    t,
                                  ),
                                ),
                          child: Text(context.t('waiting.join_team')),
                        ),
                ),
          ],
        ),
      ),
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

  Widget _readyBar(BuildContext context, RoomSnapshot room) {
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
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (blocker != null && !ready)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                child: Text(context.t(blocker)),
              ),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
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
                icon: Icon(ready ? Icons.close : Icons.check),
                label: Text(
                  context.t(ready ? 'waiting.not_ready' : 'waiting.ready'),
                ),
              ),
            ),
            // The mode lets the host start without everyone ready.
            if (room.earlyStart && room.hostId == _me) ...[
              const SizedBox(height: AppSpacing.sm),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: _busy
                      ? null
                      : () => _act(
                          () => context.app.backend.startNow(widget.roomId),
                        ),
                  icon: const Icon(Icons.play_arrow_rounded),
                  label: Text(context.t('waiting.start_now')),
                ),
              ),
            ],
            // Test mode (owner / testers): start now, no requirements.
            if ((context.app.account?.testMode ?? false) &&
                !room.earlyStart &&
                room.hostId == _me) ...[
              const SizedBox(height: AppSpacing.sm),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: _busy
                      ? null
                      : () => _act(
                          () => context.app.backend.forceStart(widget.roomId),
                        ),
                  icon: const Icon(Icons.science_outlined),
                  label: Text(context.t('waiting.force_start')),
                ),
              ),
            ],
          ],
        ),
      ),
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

class _PlayerChip extends StatelessWidget {
  const _PlayerChip({
    required this.player,
    required this.avatarUrl,
    required this.isHost,
    required this.isMe,
    required this.away,
    required this.onTap,
    this.bubble,
  });

  /// The player's latest chat message, shown above them for a moment.
  final String? bubble;
  final RoomPlayer player;
  final String? avatarUrl;
  final bool isHost;
  final bool isMe;
  final bool away;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final extras = theme.extension<BrandExtras>()!;
    return Semantics(
      label: [
        player.name,
        if (isHost) context.t('waiting.host'),
        if (player.ready) context.t('waiting.ready'),
        if (away) context.t('waiting.away'),
      ].join('، '),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.md),
        onTap: onTap,
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 250),
          opacity: away ? 0.4 : 1,
          child: SizedBox(
            width: 76,
            child: Column(
              children: [
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 200),
                  child: bubble == null
                      ? const SizedBox(height: 0, key: ValueKey('none'))
                      : Container(
                          key: ValueKey(bubble),
                          margin: const EdgeInsets.only(bottom: AppSpacing.xs),
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.sm,
                            vertical: AppSpacing.xs,
                          ),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.secondaryContainer,
                            borderRadius: BorderRadius.circular(AppRadius.md),
                          ),
                          child: Text(
                            bubble!,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: theme.colorScheme.onSecondaryContainer,
                            ),
                          ),
                        ),
                ),
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    PlayerAvatar(url: avatarUrl, radius: 28),
                    if (player.ready)
                      PositionedDirectional(
                        end: -4,
                        bottom: -4,
                        child: Icon(Icons.check_circle, color: extras.success),
                      ),
                    if (isHost)
                      PositionedDirectional(
                        start: -4,
                        top: -6,
                        child: Icon(
                          Icons.workspace_premium,
                          color: extras.accent,
                          size: 20,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  player.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: isMe
                      ? theme.textTheme.labelLarge
                      : theme.textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CodeCard extends StatelessWidget {
  const _CodeCard({required this.code});

  final String code;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: ListTile(
        title: Text(context.t('waiting.code')),
        subtitle: Text(
          code,
          textDirection: TextDirection.ltr,
          style: theme.textTheme.headlineSmall?.copyWith(letterSpacing: 4),
        ),
        trailing: IconButton(
          tooltip: context.t('waiting.copy'),
          icon: const Icon(Icons.copy),
          onPressed: () async {
            final messenger = ScaffoldMessenger.of(context);
            final copied = context.t('waiting.copied');
            await Clipboard.setData(ClipboardData(text: code));
            messenger.showSnackBar(SnackBar(content: Text(copied)));
          },
        ),
      ),
    );
  }
}

class _Countdown extends StatelessWidget {
  const _Countdown({required this.left});

  final Duration left;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final seconds = (left.inMilliseconds / 1000).ceil();
    // The last seconds turn red.
    final urgent = seconds <= 10;
    final color = urgent ? theme.colorScheme.error : theme.colorScheme.primary;
    return Card(
      color: color.withValues(alpha: 0.1),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.timer_outlined, color: color),
            const SizedBox(width: AppSpacing.sm),
            // Wraps on narrow phones / large system fonts instead of overflowing.
            Flexible(
              child: Text(
                context.t('waiting.countdown', {'s': seconds}),
                textAlign: TextAlign.center,
                style: theme.textTheme.titleMedium?.copyWith(color: color),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _VoteBanner extends StatelessWidget {
  const _VoteBanner({
    required this.room,
    required this.vote,
    required this.onVote,
  });

  final RoomSnapshot room;
  final KickVoteInfo vote;
  final Future<void> Function(String targetId) onVote;

  @override
  Widget build(BuildContext context) {
    final target = room.player(vote.targetId);
    if (target == null) return const SizedBox.shrink();
    final pct = settingInt(context, 'room.kick_vote_pct', 75);
    final needed = kickVotesNeeded(
      yesVotes: 0,
      eligibleVoters: vote.eligible,
      thresholdPercent: pct,
    );
    final scheme = Theme.of(context).colorScheme;
    return Card(
      color: scheme.errorContainer,
      margin: const EdgeInsets.only(bottom: AppSpacing.md),
      child: ListTile(
        leading: Icon(Icons.how_to_vote, color: scheme.onErrorContainer),
        title: Text(
          context.t('kick.vote_banner', {
            'name': target.name,
            'yes': vote.yes,
            'needed': needed,
          }),
          style: TextStyle(color: scheme.onErrorContainer),
        ),
        trailing: vote.iCanVote && !vote.iVoted
            ? FilledButton(
                onPressed: () => onVote(vote.targetId),
                child: Text(context.t('kick.vote')),
              )
            : vote.iVoted
            ? Text(
                context.t('kick.voted'),
                style: TextStyle(color: scheme.onErrorContainer),
              )
            : null,
      ),
    );
  }
}
