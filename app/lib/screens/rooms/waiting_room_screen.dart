import 'dart:async';

import 'package:brand/brand.dart';
import 'package:game_core/game_core.dart';
import 'package:material_ui/material_ui.dart';

import '../../backend/backend.dart';
import '../../core/app_state.dart';
import '../../core/texts.dart';
import '../../models/models.dart';
import '../../ui/tint_text.dart';
import '../game/game_view.dart';
import '../../ui/look.dart';
import '../../ui/mode_look.dart';
import '../../ui/motion.dart';
import '../../ui/pill_button.dart';
import '../../ui/quiz_bot.dart';
import 'room_chat_view.dart';
import 'waiting_parts.dart';
import 'room_ui.dart';
import '../../ui/haptics.dart';
import '../game/game_widgets.dart' show FinishActions;
import '../home_screen.dart';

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

  /// Every category's picture (the board shows them).
  Map<String, String> _categoryImages = const {};
  final _subs = <StreamSubscription<Object?>>[];
  Timer? _heartbeat;
  Timer? _tick;
  bool _advanceSent = false;

  /// One room-state request at a time; changes that arrive meanwhile ask
  /// for one more afterwards.
  bool _loading = false;
  bool _again = false;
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
    if (room != null && room.allows('categories')) {
      try {
        final tree = await backend.categoryTree(room.modeKey);
        if (mounted) {
          setState(
            () => _categoryImages = {
              for (final g in tree)
                for (final c in g.categories) c.id: ?c.imageUrl,
            },
          );
        }
        // Only categories that can be played here (the board: a question
        // at every level; elsewhere: an approved question for the mode).
        final playable = await backend.roomCategories(widget.roomId);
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
                        if (playable.contains(c.id)) c,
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
    if (_loading) {
      _again = true;
      return;
    }
    _loading = true;
    try {
      final app = context.app;
      final room = await app.backend.roomState(widget.roomId);
      if (!mounted) return;
      // The match started, ended or began again: what this player may do
      // (tier, a one-match ad reward) can have changed, so reload it.
      final before = _room?.status;
      if (before != null && before != room.status) {
        app.refreshAccount().catchError((_) {});
      }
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
    } finally {
      _loading = false;
      if (_again && mounted) {
        _again = false;
        _refresh();
      }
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
    final text = context.tc(messageKey);
    Navigator.of(context).pop();
    messenger.showSnackBar(SnackBar(content: TintText(text)));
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
        content: TintText(context.tc('waiting.leave_confirm')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: TintText(context.tc('common.cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: TintText(context.tc('waiting.leave')),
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

  /// The winner page's «الغرف»: leave and open the rooms list.
  Future<void> _toRooms() async {
    _gone = true;
    final backend = context.app.backend;
    final nav = Navigator.of(context);
    await backend.leaveRoom(widget.roomId).catchError((_) {});
    HomeShell.requests.value = HomePlace.rooms;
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
    Haptics.selection();
    await _act(
      () => context.app.backend.pickCategories(widget.roomId, current),
    );
  }

  // --- Build ---------------------------------------------------------------

  /// No ready while a team has nobody (the server checks too).
  bool _hasEmptyTeam(RoomSnapshot room) => [
    for (var t = 1; t <= room.teamCount; t++)
      room.players.any((p) => p.team == t),
  ].contains(false);

  bool _away(String userId) => _present != null && !_present!.contains(userId);

  BotLook get _myLook => BotLook.fromMap(context.app.account?.bot);

  Future<void> _share(RoomSnapshot room) => showShareSheet(
    context,
    room: room,
    myLook: _myLook,
    onShareToChat: () async {
      final messenger = ScaffoldMessenger.of(context);
      final done = context.tc('waiting.shared_chat');
      try {
        await context.app.backend.shareRoomToChat(widget.roomId);
        messenger.showSnackBar(SnackBar(content: TintText(done)));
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
        hint: AppTexts.plain(current),
        maxLength: settingInt(context, 'room.team_name_max', 16),
      ),
    );
    if (name == null || !mounted) return;
    await _act(
      () => context.app.backend.setTeamName(widget.roomId, team, name),
    );
  }

  /// The mode's colours (dashboard colour, else the palette's).
  (Color, Color)? _modeColor(BuildContext context, RoomSnapshot room) {
    for (final m in context.app.config?.modes ?? const <GameModeInfo>[]) {
      if (m.key == room.modeKey) {
        final look = ModeLook.of(context, m);
        return (look.main, look.light);
      }
    }
    return null;
  }

  /// During the game: mute, or vote to kick (the host cannot remove
  /// players directly once the game started).
  Future<void> _gameMenu(RoomSnapshot room, RoomPlayer p) async {
    final muted = context.app.muted.contains(p.userId);
    final voting = room.votes.any((v) => v.targetId == p.userId);
    final choice = await showModalBottomSheet<String>(
      context: context,
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: SizedBox.square(
                dimension: 40,
                child: QuizBot(look: BotLook.fromMap(p.bot)),
              ),
              title: TintText(
                p.name,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            ListTile(
              leading: Icon(
                muted ? Icons.volume_up_rounded : Icons.volume_off_rounded,
              ),
              title: TintText(
                context.tc(muted ? 'chat.unmute' : 'chat.mute', {
                  'name': p.name,
                }),
              ),
              onTap: () => Navigator.pop(sheet, 'mute'),
            ),
            if (!voting && !(room.hostImmune && p.userId == room.hostId))
              ListTile(
                leading: const Icon(Icons.how_to_vote_rounded),
                title: TintText(context.tc('kick.start')),
                onTap: () => Navigator.pop(sheet, 'kick'),
              ),
          ],
        ),
      ),
    );
    if (choice == null || !mounted) return;
    if (choice == 'mute') {
      final app = context.app;
      await _act(
        () => muted ? app.unmuteUser(p.userId) : app.muteUser(p.userId),
      );
      return;
    }
    final yes = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        content: TintText(context.tc('kick.confirm', {'name': p.name})),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: TintText(context.tc('common.cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: TintText(context.tc('kick.start')),
          ),
        ],
      ),
    );
    if (yes == true) await _vote(p.userId);
  }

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
        : context.tc('rooms.host', {
            'name': room.player(room.hostId ?? '')?.name ?? '',
          });
    return PopScope(
      canPop: _gone,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        // Back closes the chat sheet before it offers to leave.
        playing && _tab == 1 ? _showChat(false) : _leave();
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
                    TintText(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    TintText(
                      context.tc('waiting.mode_code', {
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
                  label: context.tc('waiting.invite'),
                  onPressed: () => _share(room),
                ),
              ),
          ],
        ),
        body: room == null
            ? const Center(child: CircularProgressIndicator())
            : !playing && _tab == 1
            ? SafeArea(child: _roomChat(room))
            : playing
            // The chat slides over the game, which keeps running underneath.
            ? _GameWithChat(
                open: _tab == 1,
                chat: _roomChat(room),
                onClose: () => _showChat(false),
                game: Column(
                  children: [
                    for (final v in room.votes)
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.lg,
                        ),
                        child: VoteBanner(room: room, vote: v, onVote: _vote),
                      ),
                    Expanded(
                      child: GameView(
                        roomId: widget.roomId,
                        avatarUrls: _avatarUrls,
                        bubbleFor: _bubble,
                        bots: {for (final p in room.players) p.userId: p.bot},
                        questionTimeMs: room.questionTimeMs,
                        modeKey: room.modeKey,
                        formatKey: room.formatKey,
                        categoryImages: _categoryImages,
                        teamLooks: {
                          if (room.teamsEnabled)
                            for (var t = 1; t <= room.teamCount; t++)
                              t: teamLook(context, room, t),
                        },
                        modeColor: _modeColor(context, room),
                        finish: FinishActions(
                          wantsAgain: {
                            for (final p in room.players)
                              if (p.wantsAgain) p.userId,
                          },
                          players: room.players.length,
                          modeName: room.modeName,
                          playAgain: (wants) => _act(
                            () => context.app.backend.playAgain(
                              widget.roomId,
                              wants: wants,
                            ),
                          ),
                          toRooms: _toRooms,
                          awards: () =>
                              context.app.backend.matchAwards(widget.roomId),
                          rate: (v) =>
                              context.app.backend.rateMatch(widget.roomId, v),
                        ),
                        onPlayer: (id) {
                          final p = room.player(id);
                          if (p != null) _gameMenu(room, p);
                        },
                      ),
                    ),
                  ],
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

  Widget _pill() =>
      GameChatPill(chat: _tab == 1, unread: _unread, onChanged: _showChat);

  void _showChat(bool chat) {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _tab = chat ? 1 : 0;
      if (chat) _unread = 0;
    });
  }

  Widget _roomChat(RoomSnapshot room) => RoomChatView(
    messages: _chat,
    players: room.players,
    me: _me,
    onSend: (presetId) =>
        _act(() => context.app.backend.sendRoomChat(widget.roomId, presetId)),
    onSendText: _typed
        ? (text) async {
            final backend = context.app.backend;
            try {
              await backend.sendRoomText(widget.roomId, text);
              return true;
            } catch (e) {
              if (mounted) showRoomError(context, e);
              return false;
            }
          }
        : null,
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
        ? context.tc('waiting.leader_picks')
        : room.pickQuota == 1
        ? context.tc('waiting.pick_hint_one')
        : context.tc('waiting.pick_hint_many', {'n': room.pickQuota});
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
        if (isHost && room.allows('teams') && room.teamsEnabled) ...[
          const SizedBox(height: AppSpacing.md),
          TeamSetupCard(
            room: room,
            busy: _busy,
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
            // A drawn bulb: 💡 is not in the bundled fonts.
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.lightbulb_rounded, color: context.palette.ink),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: AppText(
                    'waiting.board_no_pass_note',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: context.palette.ink,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
        if (room.allows('categories')) ...[
          const SizedBox(height: AppSpacing.lg),
          Row(
            children: [
              TintText(
                context.tc('waiting.categories'),
                style: theme.textTheme.titleLarge,
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: TintText(
                  (me?.ready ?? false)
                      ? context.tc('waiting.ready_locked')
                      : hint,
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
        : room.teamsEnabled && _hasEmptyTeam(room)
        ? 'waiting.team_empty'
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
      status = context.tc('waiting.starts_in', {
        't': '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}',
      });
    } else if (blocker != null && !ready) {
      status = context.tc(blocker);
    } else if (teamsWaiting) {
      status = context.tc('waiting.timer_needs_teams');
    } else {
      status = context.tc('waiting.status', {
        'ready': readyCount,
        'n': total,
        'mine': mine,
        'quota': room.pickQuota,
      });
    }
    return ReadyPanel(
      status: TintText(
        status,
        textAlign: TextAlign.center,
        style: theme.textTheme.bodyMedium?.copyWith(
          color: urgent ? theme.colorScheme.error : p.sub,
          fontWeight: left != null ? FontWeight.w700 : null,
        ),
      ),
      button: PillButton(
        label: ready
            ? context.tc('waiting.wait_others')
            : context.tc('waiting.ready_n', {'ready': readyCount, 'n': total}),
        icon: ready ? Icons.hourglass_top_rounded : Icons.check_rounded,
        color: ready ? Colors.white.withValues(alpha: .18) : null,
        progress: total == 0 ? 0 : readyCount / total,
        onPressed: _busy || (blocker != null && !ready)
            ? null
            : () {
                Haptics.light();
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
            label: TintText(context.tc('waiting.start_now')),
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
            label: TintText(context.tc('waiting.force_start')),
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
              title: TintText(
                p.name,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            // Before the start only the host removes a player; votes come
            // during the game.
            if (isHost)
              ListTile(
                leading: const Icon(Icons.person_remove_outlined),
                title: TintText(context.tc('kick.host')),
                onTap: () => Navigator.pop(sheetContext, ('kick', null)),
              ),
            ListTile(
              leading: Icon(
                context.app.muted.contains(p.userId)
                    ? Icons.volume_up_outlined
                    : Icons.volume_off_outlined,
              ),
              title: TintText(
                context.tc(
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
                title: TintText(context.tc('waiting.make_leader')),
                onTap: () => Navigator.pop(sheetContext, ('leader', null)),
              ),
            if (isHost && room.teamsEnabled)
              for (var t = 1; t <= room.teamCount; t++)
                if (p.team != t)
                  ListTile(
                    leading: const Icon(Icons.swap_horiz),
                    title: TintText(
                      '${context.tc('kick.move_team')}: '
                      '${context.tc('waiting.team_n', {'n': t})}',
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
        content: TintText(context.tc('kick.host_confirm', {'name': p.name})),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: TintText(context.tc('common.cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: TintText(context.tc('kick.host')),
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
    title: TintText(context.tc('waiting.team_rename')),
    content: TextField(
      controller: _c,
      autofocus: true,
      maxLength: widget.maxLength,
      decoration: InputDecoration(
        hintText: widget.hint,
        helperText: context.t('waiting.team_rename_hint'),
        helperStyle: TextStyle(
          color: context.textColor('waiting.team_rename_hint'),
        ),
      ),
      onSubmitted: (v) => Navigator.pop(context, v.trim()),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: TintText(context.tc('common.cancel')),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(context, _c.text.trim()),
        child: TintText(context.tc('common.save')),
      ),
    ],
  );
}

/// During the game: the game, and the chat as a sheet over it (opens in
/// 400 ms, closes in 350). The game is never rebuilt from scratch by it.
class _GameWithChat extends StatelessWidget {
  const _GameWithChat({
    required this.open,
    required this.game,
    required this.chat,
    required this.onClose,
  });

  final bool open;
  final Widget game;
  final Widget chat;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final duration = Motion.of(context, open ? Motion.slow : Motion.medium);
    return SafeArea(
      child: ClipRect(
        child: LayoutBuilder(
          builder: (context, box) => Stack(
            children: [
              Positioned.fill(
                child: ExcludeFocus(excluding: open, child: game),
              ),
              if (open)
                Positioned.fill(
                  child: Semantics(
                    button: true,
                    label: context.t('modes.close'),
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: onClose,
                    ),
                  ),
                ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                // With the keyboard up the sheet takes all the room left.
                height: box.maxHeight < 420
                    ? box.maxHeight
                    : (box.maxHeight * .64).clamp(380, 520).toDouble(),
                child: IgnorePointer(
                  ignoring: !open,
                  child: AnimatedSwitcher(
                    duration: duration,
                    switchInCurve: Motion.smoothOut,
                    switchOutCurve: Motion.smoothOut.flipped,
                    transitionBuilder: (child, animation) => SlideTransition(
                      position: animation.drive(
                        Tween(begin: const Offset(0, 1), end: Offset.zero),
                      ),
                      child: child,
                    ),
                    child: !open
                        ? const SizedBox.shrink()
                        : Material(
                            key: const ValueKey('chat'),
                            color: context.palette.bg1,
                            clipBehavior: Clip.antiAlias,
                            borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(AppRadius.sheet),
                            ),
                            child: Column(
                              children: [
                                Padding(
                                  padding: const EdgeInsetsDirectional.only(
                                    start: AppSpacing.lg,
                                  ),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: TintText(
                                          context.tc('room.tab.chat'),
                                          style: theme.textTheme.titleMedium,
                                        ),
                                      ),
                                      IconButton(
                                        tooltip: context.t('modes.close'),
                                        onPressed: onClose,
                                        icon: const Icon(Icons.close_rounded),
                                      ),
                                    ],
                                  ),
                                ),
                                Expanded(child: chat),
                              ],
                            ),
                          ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
