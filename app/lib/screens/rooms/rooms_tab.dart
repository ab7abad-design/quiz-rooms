import 'dart:async';

import 'package:brand/brand.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/app_state.dart';
import '../../models/models.dart';
import '../../ui/look.dart';
import '../../ui/mode_look.dart';
import '../../ui/motion.dart';
import '../../ui/pill_button.dart';
import '../../ui/quiz_bot.dart';
import '../../ui/soft_card.dart';
import '../../ui/tint_text.dart';
import '../game/game_look.dart' show formatIcon;
import 'create_room_screen.dart';
import 'join_identity_screen.dart';
import 'quick_join.dart';
import 'room_ui.dart';

/// «الغرف»: join by code, one tab per game mode (the last one used is
/// remembered on this device), the live list and «دخول سريع».
class RoomsTab extends StatefulWidget {
  const RoomsTab({super.key, this.modeRequest});

  /// Set by other pages to open a given mode's tab.
  final ValueListenable<String?>? modeRequest;

  @override
  State<RoomsTab> createState() => _RoomsTabState();
}

class _RoomsTabState extends State<RoomsTab> {
  /// '' = every mode («الكل», the default).
  String _mode = '';
  List<RoomSummary>? _rooms;
  Object? _error;
  Timer? _timer;
  int _load = 0;

  List<GameModeInfo> get _modes =>
      context.app.config?.modes ?? const <GameModeInfo>[];

  /// The chosen mode; null on «الكل» (with one mode, that mode).
  GameModeInfo? get _current {
    for (final m in _modes) {
      if (m.key == _mode) return m;
    }
    return _modes.length == 1 ? _modes.first : null;
  }

  GameModeInfo? _modeOf(String? key) {
    for (final m in _modes) {
      if (m.key == key) return m;
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    widget.modeRequest?.addListener(_onRequest);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_timer == null) {
      _refresh();
      final every = settingInt(context, 'room.list_refresh_ms', 5000);
      _timer = Timer.periodic(Duration(milliseconds: every), (_) => _refresh());
    }
  }

  @override
  void dispose() {
    widget.modeRequest?.removeListener(_onRequest);
    _timer?.cancel();
    super.dispose();
  }

  void _onRequest() {
    final m = widget.modeRequest?.value;
    if (m != null) _select(m);
  }

  void _select(String mode) {
    if (mode == _mode && _rooms != null) return;
    setState(() {
      _mode = mode;
      _rooms = null;
      _error = null;
    });
    _refresh();
  }

  Future<void> _refresh() async {
    if (_modes.isEmpty) return;
    // Covered by a room (or another page): no need to keep asking.
    if (_rooms != null && !(ModalRoute.of(context)?.isCurrent ?? true)) return;
    final ticket = ++_load;
    try {
      final rooms = await context.app.backend.listRooms(_mode);
      if (mounted && ticket == _load) {
        setState(() {
          _rooms = rooms;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted && ticket == _load) setState(() => _error = e);
    }
  }

  void _openJoin(String code) => Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => JoinIdentityScreen(code: code)),
  );

  void _create(GameModeInfo mode) => Navigator.of(
    context,
  ).push(MaterialPageRoute<void>(builder: (_) => CreateRoomScreen(mode: mode)));

  Future<void> _pickModeToCreate() async {
    final mode = await showModalBottomSheet<GameModeInfo>(
      context: context,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            0,
            AppSpacing.lg,
            AppSpacing.lg,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AppText(
                'rooms.pick_mode',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: AppSpacing.md),
              for (final m in _modes)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                  child: _ModeRow(
                    mode: m,
                    onTap: () => Navigator.of(context).pop(m),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
    if (mode != null && mounted) _create(mode);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final mode = _current;
    final rooms = _rooms;
    final open = rooms?.where((r) => !r.started).length ?? 0;
    return SafeArea(
      child: RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.lg,
            AppSpacing.lg,
            AppSpacing.xl,
          ),
          children: [
            Row(
              children: [
                Expanded(
                  child: AppText(
                    'rooms.title',
                    style: theme.textTheme.headlineMedium,
                  ),
                ),
                Tooltip(
                  message: context.t('rooms.pick_mode'),
                  child: Pressable(
                    onTap: _modes.isEmpty ? null : _pickModeToCreate,
                    child: Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: context.palette.accent,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.add_rounded,
                        color: context.palette.onAccent,
                        size: 28,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.lg),
            _CodeBox(onCode: _openJoin),
            const SizedBox(height: AppSpacing.lg),
            if (_modes.length > 1)
              _ModeTabs(modes: _modes, selected: _mode, onSelected: _select),
            const SizedBox(height: AppSpacing.md),
            if (_modes.isNotEmpty)
              Row(
                children: [
                  const _LiveDot(),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: TintText(
                      context.tc('rooms.live', {'n': open}),
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: context.palette.sub,
                      ),
                    ),
                  ),
                  PillButton(
                    expand: false,
                    height: 40,
                    color: context.palette.title,
                    foreground: context.palette.ink,
                    icon: Icons.bolt_rounded,
                    label: context.tc('rooms.quick_join'),
                    onPressed: () => quickJoin(context, mode),
                  ),
                ],
              ),
            const SizedBox(height: AppSpacing.md),
            if (_modes.isEmpty)
              const SizedBox.shrink()
            else if (rooms == null)
              _error == null
                  ? const Padding(
                      padding: EdgeInsets.all(AppSpacing.xxl),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  : Center(
                      child: TextButton.icon(
                        onPressed: _refresh,
                        icon: const Icon(Icons.refresh_rounded),
                        label: TintText(context.tc('common.retry')),
                      ),
                    )
            else if (rooms.isEmpty)
              _Empty(
                mode: mode,
                onCreate: mode == null
                    ? _pickModeToCreate
                    : () => _create(mode),
              )
            else
              for (var i = 0; i < rooms.length; i++)
                _Reveal(
                  key: ValueKey('$_mode-${rooms[i].id}'),
                  index: i,
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.md),
                    child: RoomCard(
                      room: rooms[i],
                      mode: _modeOf(rooms[i].modeKey) ?? mode ?? _modes.first,
                      onJoin: rooms[i].code == null
                          ? null
                          : () => _openJoin(rooms[i].code!),
                    ),
                  ),
                ),
          ],
        ),
      ),
    );
  }
}

/// Cards fade up 40 ms apart when the list (or the tab) changes; at most
/// the first 7 are staggered so the last never feels late.
class _Reveal extends StatelessWidget {
  const _Reveal({super.key, required this.index, required this.child});

  final int index;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (Motion.reduced(context)) return child;
    final delay = Motion.stagger.inMilliseconds * index.clamp(0, 7);
    final total = Motion.fast.inMilliseconds + delay;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: total),
      builder: (_, v, child) {
        final t = Motion.smoothOut.transform(
          ((v * total - delay) / Motion.fast.inMilliseconds).clamp(0, 1),
        );
        return Opacity(
          opacity: t,
          child: Transform.translate(
            offset: Offset(0, 8 * (1 - t)),
            child: child,
          ),
        );
      },
      child: child,
    );
  }
}

class _LiveDot extends StatelessWidget {
  const _LiveDot();

  @override
  Widget build(BuildContext context) => Container(
    width: 9,
    height: 9,
    decoration: const BoxDecoration(
      color: Color(0xFF2FD279),
      shape: BoxShape.circle,
    ),
  );
}

/// «عندك كود غرفة؟» + field + «دخول».
class _CodeBox extends StatefulWidget {
  const _CodeBox({required this.onCode});

  final ValueChanged<String> onCode;

  @override
  State<_CodeBox> createState() => _CodeBoxState();
}

class _CodeBoxState extends State<_CodeBox> {
  final _c = TextEditingController();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _go() {
    final code = _c.text.trim().toUpperCase();
    if (code.isEmpty) return;
    _c.clear();
    widget.onCode(code);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final maxLen = settingInt(context, 'room.code_length', 6);
    return Container(
      padding: const EdgeInsetsDirectional.fromSTEB(
        AppSpacing.lg,
        AppSpacing.sm,
        AppSpacing.sm,
        AppSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AppRadius.card),
      ),
      child: Row(
        children: [
          Icon(Icons.vpn_key_rounded, color: p.accent),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: TextField(
              controller: _c,
              maxLength: maxLen,
              textCapitalization: TextCapitalization.characters,
              textInputAction: TextInputAction.go,
              onSubmitted: (_) => _go(),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp('[a-zA-Z0-9]')),
              ],
              style: TextStyle(
                color: p.ink,
                fontWeight: FontWeight.w700,
                letterSpacing: 2,
              ),
              decoration: InputDecoration(
                counterText: '',
                filled: false,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                hintText: context.t('rooms.have_code'),
                hintStyle: TextStyle(
                  color:
                      context.textColor('rooms.have_code') ??
                      p.ink.withValues(alpha: .55),
                  letterSpacing: 0,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ),
          PillButton(
            expand: false,
            height: 44,
            label: context.tc('rooms.enter'),
            onPressed: _go,
          ),
        ],
      ),
    );
  }
}

/// Sliding pill tabs, one per mode, each in its mode's colour (250 ms).
class _ModeTabs extends StatelessWidget {
  const _ModeTabs({
    required this.modes,
    required this.selected,
    required this.onSelected,
  });

  final List<GameModeInfo> modes;

  /// '' = «الكل».
  final String selected;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    // Slot 0 is «الكل»; the modes follow.
    final index = selected == ''
        ? 0
        : modes.indexWhere((m) => m.key == selected) + 1;
    final color = index == 0
        ? context.palette.accent
        : ModeLook.of(context, modes[index - 1]).main;
    final tabs = [
      ('', context.tc('rooms.all')),
      for (final m in modes) (m.key, m.name),
    ];
    final duration = Motion.reduced(context) ? Duration.zero : Motion.fast;
    return Container(
      height: 48,
      padding: const EdgeInsets.all(AppSpacing.xs),
      decoration: ShapeDecoration(
        shape: const StadiumBorder(),
        color: Colors.white.withValues(alpha: .07),
      ),
      child: LayoutBuilder(
        builder: (context, box) {
          final w = box.maxWidth / tabs.length;
          return Stack(
            children: [
              AnimatedPositionedDirectional(
                duration: duration,
                curve: Motion.smoothOut,
                start: w * index,
                top: 0,
                bottom: 0,
                width: w,
                child: AnimatedContainer(
                  duration: duration,
                  decoration: ShapeDecoration(
                    shape: const StadiumBorder(),
                    color: color,
                  ),
                ),
              ),
              Row(
                children: [
                  for (final (i, (key, name)) in tabs.indexed)
                    Expanded(
                      child: Semantics(
                        button: true,
                        selected: i == index,
                        child: InkWell(
                          customBorder: const StadiumBorder(),
                          onTap: () => onSelected(key),
                          child: Center(
                            child: TintText(
                              name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.labelLarge
                                  ?.copyWith(color: Colors.white),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}

class _ModeRow extends StatelessWidget {
  const _ModeRow({required this.mode, required this.onTap});

  final GameModeInfo mode;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final look = ModeLook.of(context, mode);
    return SoftCard(
      onTap: onTap,
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Row(
        children: [
          IconTile(icon: look.icon, color: look.main, size: 44),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: TintText(
              mode.name,
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          const Icon(Icons.chevron_left_rounded),
        ],
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({required this.mode, required this.onCreate});

  /// null on «الكل».
  final GameModeInfo? mode;
  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) {
    final m = mode;
    final look = m == null ? null : ModeLook.of(context, m);
    final color = look?.main ?? context.palette.accent;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xl),
      child: Column(
        children: [
          IconTile(
            icon: look?.icon ?? Icons.grid_view_rounded,
            color: color,
            size: 72,
          ),
          const SizedBox(height: AppSpacing.lg),
          m == null
              ? AppText(
                  'rooms.no_rooms_all',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleMedium,
                )
              : AppText(
                  'rooms.no_rooms_mode',
                  params: {'mode': m.name},
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
          const SizedBox(height: AppSpacing.lg),
          PillButton(
            expand: false,
            color: color,
            icon: Icons.add_rounded,
            label: m == null
                ? context.tc('rooms.create_any')
                : context.tc('rooms.create_mode', {'mode': m.name}),
            onPressed: onCreate,
          ),
        ],
      ),
    );
  }
}

/// One room: host's bot (gold crown for a gold host), the room name,
/// status, chips (players, time, rounds or categories), category pills and
/// a round play button. Full and started rooms are dimmed.
class RoomCard extends StatelessWidget {
  const RoomCard({
    super.key,
    required this.room,
    required this.mode,
    required this.onJoin,
  });

  final RoomSummary room;
  final GameModeInfo mode;

  /// null for private (joined by code) and started rooms.
  final VoidCallback? onJoin;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = context.palette;
    final look = ModeLook.of(context, mode);
    final dim = room.isFull || room.started;
    final name = (room.name?.isNotEmpty ?? false)
        ? room.name!
        : context.tc('rooms.host', {'name': room.hostName});
    final status = room.started
        ? context.tc('rooms.started', {
            'round': room.round,
            'total': room.totalRounds ?? room.rounds ?? '-',
          })
        : room.isPrivate
        ? context.tc('rooms.private_code')
        : context.tc('rooms.waiting');
    final chips = <(IconData, String)>[
      if (room.formatKey != null && room.formatName != null)
        (formatIcon(room.formatKey!), room.formatName!),
      (Icons.group_rounded, '${room.players}/${room.maxPlayers}'),
      if (room.questionTimeMs != null)
        (
          Icons.timer_rounded,
          context.tc('rooms.seconds', {'n': room.questionTimeMs! ~/ 1000}),
        ),
      if (mode.isBoard && room.categoryCount != null)
        (
          Icons.grid_view_rounded,
          context.tc('rooms.categories', {'n': room.categoryCount}),
        )
      else if (room.rounds != null)
        (Icons.repeat_rounded, context.tc('rooms.rounds', {'n': room.rounds})),
      if (room.teamsEnabled)
        (Icons.groups_rounded, context.tc('rooms.teams_badge')),
    ];
    return Opacity(
      opacity: dim ? .55 : 1,
      child: SoftCard(
        onTap: onJoin == null || room.isFull ? null : onJoin,
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: look.main.withValues(alpha: .25),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  padding: const EdgeInsets.all(3),
                  child: QuizBot(look: BotLook.fromMap(room.hostBot)),
                ),
                if (room.hostGold)
                  PositionedDirectional(
                    top: -8,
                    end: -6,
                    child: Icon(
                      Icons.workspace_premium_rounded,
                      color: p.gold,
                      size: 22,
                    ),
                  ),
              ],
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: TintText(
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleMedium,
                        ),
                      ),
                      if (room.isPrivate) ...[
                        const SizedBox(width: AppSpacing.xs),
                        _Badge(
                          icon: Icons.lock_rounded,
                          text: context.tc('rooms.private_badge'),
                        ),
                      ],
                    ],
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: TintText(
                          status,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: p.sub,
                          ),
                        ),
                      ),
                      // Private and started rooms never show their code.
                      if (room.code != null)
                        IconButton(
                          tooltip: context.t('rooms.share'),
                          onPressed: () => shareInvite(context, room.code!),
                          icon: const Icon(Icons.ios_share_rounded, size: 20),
                        ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Wrap(
                    spacing: AppSpacing.xs,
                    runSpacing: AppSpacing.xs,
                    children: [
                      for (final (icon, text) in chips)
                        _Badge(icon: icon, text: text),
                      for (final g in room.groupNames.take(3))
                        _Badge(
                          text: g,
                          color: look.main.withValues(alpha: .35),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.sm),
              child: room.isFull && !room.started
                  ? _Badge(text: context.tc('rooms.full'))
                  : Tooltip(
                      message: context.t('rooms.join'),
                      child: Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: onJoin == null
                              ? Colors.white.withValues(alpha: .12)
                              : p.accent,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          onJoin == null && room.isPrivate
                              ? Icons.lock_rounded
                              : Icons.play_arrow_rounded,
                          color: Colors.white,
                        ),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.text, this.icon, this.color});

  final String text;
  final IconData? icon;
  final Color? color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm, vertical: 3),
    decoration: ShapeDecoration(
      shape: const StadiumBorder(),
      color: color ?? Colors.white.withValues(alpha: .10),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[
          Icon(icon, size: 14, color: Colors.white),
          const SizedBox(width: 4),
        ],
        TintText(
          text,
          style: Theme.of(context).textTheme.labelSmall
              ?.copyWith(color: Colors.white),
        ),
      ],
    ),
  );
}
