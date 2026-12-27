import 'package:brand/brand.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/app_state.dart';
import '../../core/local_prefs.dart';
import '../../models/models.dart';
import '../../ui/game_icons.dart';
import '../../ui/look.dart';
import '../../ui/mode_look.dart';
import '../../ui/motion.dart';
import '../../ui/pill_button.dart';
import '../../ui/soft_card.dart';
import '../../ui/tint_text.dart';
import '../game/game_look.dart' show formatIcon;
import '../store/ad_reward_card.dart';
import '../store/upgrade_screen.dart';
import 'join_identity_screen.dart';
import 'room_ui.dart';

/// «غرفة جديدة»: the creator's settings. Only what the mode allows is
/// shown, every number stays inside the player's tier limits (the server
/// checks again), and the page remembers the last settings per mode.
class CreateRoomScreen extends StatefulWidget {
  const CreateRoomScreen({super.key, required this.mode});

  final GameModeInfo mode;

  @override
  State<CreateRoomScreen> createState() => _CreateRoomScreenState();
}

class _CreateRoomScreenState extends State<CreateRoomScreen> {
  late GameModeInfo _mode = widget.mode;
  late Future<List<CategoryGroup>> _groups = _loadGroups();
  final _name = TextEditingController();
  final Set<String> _groupIds = {};
  int? _timeMs;
  int? _rounds;
  int? _categories;
  int? _players;
  bool _lifelines = true;
  Set<String>? _lifelineKeys;
  int? _lifelineUses;
  bool _private = false;
  bool _busy = false;

  /// Every group (the default, and new groups join it too).
  bool _allGroups = true;
  List<String> _allGroupIds = const [];

  /// Solo or teams (null = the mode's default), and how many teams.
  bool? _teams;
  int? _teamCount;

  /// «حسب النمط»: the one question format of every round.
  String? _format;

  /// The formats this mode lets the creator choose from (none = it draws).
  List<FormatInfo> get _formats =>
      _mode.allows('format') ? _mode.formats : const [];

  Future<List<CategoryGroup>> _loadGroups() => _mode.allows('categories')
      ? context.app.backend.categoryTree(_mode.key)
      : Future.value(const []);

  @override
  void initState() {
    super.initState();
    _restore();
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  /// The last settings used for this mode on this device.
  Future<void> _restore() async {
    final last = await LocalPrefs.readJson(
      LocalPrefs.createSettings(_mode.key),
    );
    if (last == null || !mounted) return;
    setState(() {
      _allGroups = last['all_groups'] != false;
      _groupIds
        ..clear()
        ..addAll([for (final g in last['groups'] as List? ?? const []) '$g']);
      _teams = last['teams'] as bool?;
      _teamCount = (last['team_count'] as num?)?.toInt();
      _format = last['format'] as String?;
      _timeMs = (last['time'] as num?)?.toInt();
      _rounds = (last['rounds'] as num?)?.toInt();
      _categories = (last['categories'] as num?)?.toInt();
      _players = (last['players'] as num?)?.toInt();
      _lifelines = last['lifelines'] != false;
      final keys = last['lifeline_keys'] as List?;
      _lifelineKeys = keys == null ? null : {for (final k in keys) '$k'};
      _lifelineUses = (last['lifeline_uses'] as num?)?.toInt();
      _private = last['private'] == true;
    });
  }

  void _switchMode(GameModeInfo m) {
    if (m.key == _mode.key) return;
    setState(() {
      _mode = m;
      _groups = _loadGroups();
      _groupIds.clear();
      _timeMs = _rounds = _categories = _players = _lifelineUses = null;
      _lifelineKeys = null;
      _lifelines = true;
      _private = false;
      _allGroups = true;
      _teams = null;
      _teamCount = null;
      _format = null;
    });
    _restore();
  }

  Future<void> _create() async {
    final app = context.app;
    final mode = _mode;
    final useLifelines =
        mode.hasLifelines && mode.allows('lifelines') && _lifelines;
    final keys = _lifelineKeys;
    final teams = mode.allows('teams') ? (_teams ?? mode.teamsDefault) : null;
    setState(() => _busy = true);
    try {
      final name = _name.text.trim();
      final code = await app.backend.createRoom(
        mode.key,
        RoomSettings(
          groupIds: _allGroups ? _allGroupIds : _groupIds.toList(),
          questionTimeMs: _timeMs!,
          rounds: mode.isBoard ? null : _rounds,
          categoryCount: mode.isBoard ? _categories : null,
          maxPlayers: _players!,
          lifelines: useLifelines,
          lifelineKeys: useLifelines && keys != null ? keys.toList() : null,
          lifelineUses: useLifelines ? _lifelineUses : null,
          isPrivate: _private,
          name: name.isEmpty ? null : name,
          teams: teams,
          teamCount: teams == true ? _teamCount : null,
          formatKey: _formats.isEmpty ? null : _format,
        ),
      );
      LocalPrefs.writeJson(LocalPrefs.createSettings(mode.key), {
        'groups': _groupIds.toList(),
        'time': _timeMs,
        'rounds': _rounds,
        'categories': _categories,
        'players': _players,
        'lifelines': _lifelines,
        'lifeline_keys': keys?.toList(),
        'lifeline_uses': _lifelineUses,
        'private': _private,
        'all_groups': _allGroups,
        'teams': ?_teams,
        'team_count': ?_teamCount,
        'format': ?_format,
      });
      if (!mounted) return;
      await Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => JoinIdentityScreen(code: code, created: true),
        ),
      );
    } catch (e) {
      if (mounted) showRoomError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// «الحد في مستواك: 8 · ذهبي حتى 16».
  String _limitHint(BuildContext context, String key, int max) {
    final mine = context.tc('create.limit_hint', {'max': max});
    final top = context.app.config?.topTierLimits[key];
    if (top == null || top <= max) return mine;
    final gold = context.tc('create.gold_up_to', {
      'gold': context.goldWord,
      'max': top,
    });
    return '$mine · $gold';
  }

  void _upgrade() =>
      Navigator.of(context)
          .push(MaterialPageRoute<void>(builder: (_) => const UpgradeScreen()));

  @override
  Widget build(BuildContext context) {
    final mode = _mode;
    final look = ModeLook.of(context, mode);
    final theme = Theme.of(context);
    final account = context.app.account;
    final modes = context.app.config?.modes ?? const <GameModeInfo>[];
    final minPlayers = settingInt(context, 'room.min_players', 2);
    final maxPlayers = account?.limit('max_players', minPlayers) ?? minPlayers;
    final minTime = settingInt(context, 'room.question_time_min_ms', 5000);
    final maxTime = settingInt(context, 'room.question_time_max_ms', 120000);
    final maxRounds = account?.limit('max_rounds', 1) ?? 1;
    final maxCats = account?.limit('board_categories', 1) ?? 1;
    final maxUses = settingInt(context, 'room.lifeline_uses_max', 7);
    final rawChoices =
        context.app.config?.settings['room.question_time_choices_ms'];
    final timeChoices = <int>[
      for (final v in (rawChoices is List ? rawChoices : const []))
        if (v is num && v >= minTime && v <= maxTime) v.toInt(),
    ];
    _timeMs ??= settingInt(
      context,
      'room.question_time_default_ms',
      minTime,
    ).clamp(minTime, maxTime);
    if (timeChoices.isNotEmpty && !timeChoices.contains(_timeMs)) {
      _timeMs = timeChoices.reduce(
        (a, b) => (a - _timeMs!).abs() <= (b - _timeMs!).abs() ? a : b,
      );
    }
    _rounds = (_rounds ?? settingInt(context, 'room.rounds_default', 1)).clamp(
      1,
      maxRounds,
    );
    _categories =
        (_categories ?? settingInt(context, 'room.category_count_default', 1))
            .clamp(1, maxCats);
    _players = (_players ?? maxPlayers).clamp(minPlayers, maxPlayers);
    _lifelineUses =
        (_lifelineUses ?? settingInt(context, 'room.lifeline_uses_default', 3))
            .clamp(1, maxUses);
    final showLifelines = mode.hasLifelines && mode.allows('lifelines');
    // Never more teams than the tier allows or the room has seats.
    final maxTeams = [
      account?.limit('max_teams', 2) ?? 2,
      _players!,
    ].reduce((a, b) => a < b ? a : b).clamp(2, 1 << 20);
    _teamCount = (_teamCount ?? mode.teamsDefaultCount).clamp(2, maxTeams);
    final hostName = account?.displayName?.trim();
    final formats = _formats;
    if (formats.isNotEmpty && !formats.any((f) => f.key == _format)) {
      _format = formats.first.key;
    }

    return Scaffold(
      appBar: AppBar(
        title: AppText('create.new_title'),
        actions: [
          Padding(
            padding: const EdgeInsetsDirectional.only(end: AppSpacing.lg),
            child: IconTile(icon: look.icon, color: look.main, size: 36),
          ),
        ],
      ),
      body: SafeArea(
        child: FutureBuilder<List<CategoryGroup>>(
          future: _groups,
          builder: (context, snap) {
            if (snap.hasError) {
              return Center(
                child: TextButton.icon(
                  onPressed: () => setState(() => _groups = _loadGroups()),
                  icon: const Icon(Icons.refresh_rounded),
                  label: TintText(context.tc('common.retry')),
                ),
              );
            }
            if (!snap.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            final groups = snap.data!;
            _groupIds.retainWhere((id) => groups.any((g) => g.id == id));
            _allGroupIds = [for (final g in groups) g.id];
            return Column(
              children: [
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.lg,
                      AppSpacing.sm,
                      AppSpacing.lg,
                      AppSpacing.xl,
                    ),
                    children: [
                      if (modes.length > 1) ...[
                        _Section(text: context.tc('create.mode')),
                        _Segments<GameModeInfo>(
                          values: modes,
                          selected: mode,
                          label: (m) => m.name,
                          color: (m) => ModeLook.of(context, m).main,
                          onSelected: _switchMode,
                        ),
                      ],
                      if (formats.isNotEmpty) ...[
                        _Section(
                          text: context.tc('create.format'),
                          hint: context.tc('create.format_hint'),
                        ),
                        Wrap(
                          spacing: AppSpacing.sm,
                          runSpacing: AppSpacing.sm,
                          children: [
                            for (final f in formats)
                              ChoiceChip(
                                avatar: Icon(formatIcon(f.key), size: 18),
                                label: TintText(f.name),
                                selected: _format == f.key,
                                onSelected: (_) =>
                                    setState(() => _format = f.key),
                              ),
                          ],
                        ),
                      ],
                      _Section(text: context.tc('create.name')),
                      TextField(
                        controller: _name,
                        maxLength: settingInt(context, 'room.name_max', 24),
                        decoration: InputDecoration(
                          hintStyle: TextStyle(
                            color: context.textColor('rooms.host'),
                          ),
                          hintText: context.t('rooms.host', {
                            'name': (hostName == null || hostName.isEmpty)
                                ? '…'
                                : hostName,
                          }),
                        ),
                      ),
                      if (mode.allows('categories')) ...[
                        _Section(
                          text: context.tc('create.groups'),
                          hint: context.tc('create.groups_hint'),
                        ),
                        Wrap(
                          spacing: AppSpacing.sm,
                          runSpacing: AppSpacing.sm,
                          children: [
                            FilterChip(
                              label: TintText(context.tc('create.groups_all')),
                              selected: _allGroups,
                              onSelected: (v) => setState(() {
                                _allGroups = v;
                                _groupIds.clear();
                              }),
                            ),
                            for (final g in groups)
                              FilterChip(
                                label: TintText(g.name),
                                selected:
                                    !_allGroups && _groupIds.contains(g.id),
                                onSelected: (v) => setState(() {
                                  if (_allGroups) {
                                    _allGroups = false;
                                    _groupIds.clear();
                                  }
                                  v
                                      ? _groupIds.add(g.id)
                                      : _groupIds.remove(g.id);
                                }),
                              ),
                          ],
                        ),
                      ],
                      const SizedBox(height: AppSpacing.lg),
                      SoftCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (mode.allows('question_time')) ...[
                              TintText(
                                context.tc('create.question_time'),
                                style: theme.textTheme.titleSmall,
                              ),
                              const SizedBox(height: AppSpacing.sm),
                              if (timeChoices.isNotEmpty)
                                _Segments<int>(
                                  values: timeChoices,
                                  selected: _timeMs!,
                                  label: (v) => context.tc('create.seconds', {
                                    'n': v ~/ 1000,
                                  }),
                                  onSelected: (v) =>
                                      setState(() => _timeMs = v),
                                )
                              else
                                _Stepper(
                                  label: context.tc('create.question_time'),
                                  value: _timeMs!,
                                  min: minTime,
                                  max: maxTime,
                                  step: settingInt(
                                    context,
                                    'room.question_time_step_ms',
                                    5000,
                                  ),
                                  format: (v) => context.tc('create.seconds', {
                                    'n': v ~/ 1000,
                                  }),
                                  onChanged: (v) => setState(() => _timeMs = v),
                                ),
                              const Divider(height: AppSpacing.xl),
                            ],
                            if (!mode.isBoard && mode.allows('rounds'))
                              _Stepper(
                                label: context.tc('create.rounds'),
                                hint: _limitHint(
                                  context,
                                  'max_rounds',
                                  maxRounds,
                                ),
                                value: _rounds!,
                                min: 1,
                                max: maxRounds,
                                onLimit: _upgrade,
                                onChanged: (v) => setState(() => _rounds = v),
                              ),
                            if (mode.isBoard && mode.allows('category_count'))
                              _Stepper(
                                label: context.tc('create.category_count'),
                                hint: _limitHint(
                                  context,
                                  'board_categories',
                                  maxCats,
                                ),
                                value: _categories!,
                                min: 1,
                                max: maxCats,
                                onLimit: _upgrade,
                                onChanged: (v) =>
                                    setState(() => _categories = v),
                              ),
                            if (mode.allows('teams')) ...[
                              const Divider(height: AppSpacing.xl),
                              SegmentedButton<bool>(
                                showSelectedIcon: false,
                                segments: [
                                  ButtonSegment(
                                    value: false,
                                    label: TintText(context.tc('waiting.solo')),
                                  ),
                                  ButtonSegment(
                                    value: true,
                                    label: TintText(
                                      context.tc('waiting.teams_mode'),
                                    ),
                                  ),
                                ],
                                selected: {_teams ?? mode.teamsDefault},
                                onSelectionChanged: (s) =>
                                    setState(() => _teams = s.single),
                              ),
                              if (_teams ?? mode.teamsDefault)
                                _Stepper(
                                  label: context.tc('waiting.teams_count'),
                                  hint: _limitHint(
                                    context,
                                    'max_teams',
                                    maxTeams,
                                  ),
                                  value: _teamCount!,
                                  min: 2,
                                  max: maxTeams,
                                  onLimit: _upgrade,
                                  onChanged: (v) =>
                                      setState(() => _teamCount = v),
                                ),
                            ],
                            if (mode.allows('max_players'))
                              _Stepper(
                                label: context.tc('create.max_players'),
                                hint: _limitHint(
                                  context,
                                  'max_players',
                                  maxPlayers,
                                ),
                                value: _players!,
                                min: minPlayers,
                                max: maxPlayers,
                                onLimit: _upgrade,
                                onChanged: (v) => setState(() => _players = v),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      SoftCard(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.lg,
                          vertical: AppSpacing.xs,
                        ),
                        child: Column(
                          children: [
                            if (showLifelines) ...[
                              SwitchListTile(
                                contentPadding: EdgeInsets.zero,
                                title: TintText(context.tc('create.lifelines')),
                                value: _lifelines,
                                onChanged: (v) =>
                                    setState(() => _lifelines = v),
                              ),
                              AnimatedSize(
                                duration: Motion.of(context, Motion.fast),
                                curve: Motion.smoothOut,
                                alignment: AlignmentDirectional.topStart,
                                child: _lifelines
                                    ? _LifelinePicker(
                                        lifelines: mode.lifelines,
                                        selected:
                                            _lifelineKeys ??
                                            {
                                              for (final l in mode.lifelines)
                                                l.key,
                                            },
                                        uses: _lifelineUses!,
                                        maxUses: maxUses,
                                        onSelected: (s) =>
                                            setState(() => _lifelineKeys = s),
                                        onUses: (v) =>
                                            setState(() => _lifelineUses = v),
                                      )
                                    : const SizedBox(width: double.infinity),
                              ),
                            ],
                            if (mode.allows('private'))
                              SwitchListTile(
                                contentPadding: EdgeInsets.zero,
                                title: TintText(context.tc('create.private')),
                                subtitle: TintText(
                                  context.tc('create.private_hint'),
                                ),
                                value: _private,
                                onChanged: (v) => setState(() => _private = v),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      const AdRewardCard(placement: 'create_room'),
                    ],
                  ),
                ),
                _BottomPanel(
                  summary: context.tc('create.summary', {
                    'mode': mode.name,
                    'time': _timeMs! ~/ 1000,
                    'players': _players,
                  }),
                  button: PillButton(
                    label: context.tc('create.submit'),
                    onPressed:
                        _busy ||
                            (!_allGroups && _groupIds.isEmpty) ||
                            (showLifelines &&
                                _lifelines &&
                                (_lifelineKeys?.isEmpty ?? false))
                        ? null
                        : _create,
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// The sticky bottom: a status line and one big button.
class _BottomPanel extends StatelessWidget {
  const _BottomPanel({required this.summary, required this.button});

  final String summary;
  final Widget button;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.bottomCenter,
          end: Alignment.topCenter,
          colors: [p.bg2, p.bg2.withValues(alpha: 0)],
          stops: const [.7, 1],
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.xl,
          AppSpacing.lg,
          AppSpacing.xl,
          AppSpacing.lg,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TintText(
              summary,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: p.sub),
            ),
            const SizedBox(height: AppSpacing.sm),
            button,
          ],
        ),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.text, this.hint});

  final String text;
  final String? hint;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.lg, bottom: AppSpacing.sm),
      child: Row(
        children: [
          TintText(text, style: theme.textTheme.titleMedium),
          if (hint != null) ...[
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: TintText(
                hint!,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: context.palette.sub,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// A row of pill choices with a sliding white (or coloured) pill.
class _Segments<T> extends StatelessWidget {
  const _Segments({
    required this.values,
    required this.selected,
    required this.label,
    required this.onSelected,
    this.color,
  });

  final List<T> values;
  final T selected;
  final String Function(T) label;
  final Color Function(T)? color;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) {
    final index = values.indexOf(selected).clamp(0, values.length - 1);
    final pill = color?.call(values[index]) ?? Colors.white;
    final onPill = color == null ? context.palette.ink : Colors.white;
    final duration = Motion.reduced(context) ? Duration.zero : Motion.fast;
    return Container(
      height: 46,
      padding: const EdgeInsets.all(AppSpacing.xs),
      decoration: ShapeDecoration(
        shape: const StadiumBorder(),
        color: Colors.white.withValues(alpha: .07),
      ),
      child: LayoutBuilder(
        builder: (context, box) {
          final w = box.maxWidth / values.length;
          return Stack(
            children: [
              AnimatedPositionedDirectional(
                duration: duration,
                curve: Motion.smoothOut,
                start: w * index,
                width: w,
                top: 0,
                bottom: 0,
                child: AnimatedContainer(
                  duration: duration,
                  decoration: ShapeDecoration(
                    shape: const StadiumBorder(),
                    color: pill,
                  ),
                ),
              ),
              Row(
                children: [
                  for (var i = 0; i < values.length; i++)
                    Expanded(
                      child: Semantics(
                        button: true,
                        selected: i == index,
                        child: InkWell(
                          customBorder: const StadiumBorder(),
                          onTap: () => onSelected(values[i]),
                          child: Center(
                            child: AnimatedDefaultTextStyle(
                              duration: duration,
                              style: Theme.of(context).textTheme.labelLarge!
                                  .copyWith(
                                    color: i == index ? onPill : Colors.white,
                                  ),
                              child: TintText(
                                label(values[i]),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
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

/// The room's lifelines (on = white) in two columns, and how many times
/// each player may use them in the game.
class _LifelinePicker extends StatelessWidget {
  const _LifelinePicker({
    required this.lifelines,
    required this.selected,
    required this.uses,
    required this.maxUses,
    required this.onSelected,
    required this.onUses,
  });

  final List<LifelineInfo> lifelines;
  final Set<String> selected;
  final int uses;
  final int maxUses;
  final ValueChanged<Set<String>> onSelected;
  final ValueChanged<int> onUses;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TintText(
          context.tc('create.lifelines_pick'),
          style: theme.textTheme.bodySmall?.copyWith(color: p.sub),
        ),
        const SizedBox(height: AppSpacing.sm),
        LayoutBuilder(
          builder: (context, box) {
            final w = (box.maxWidth - AppSpacing.sm) / 2;
            return Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: [
                for (final l in lifelines)
                  SizedBox(
                    width: w,
                    child: Semantics(
                      button: true,
                      selected: selected.contains(l.key),
                      child: Pressable(
                        onTap: () => onSelected(
                          selected.contains(l.key)
                              ? ({...selected}..remove(l.key))
                              : {...selected, l.key},
                        ),
                        child: AnimatedContainer(
                          duration: Motion.quick,
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.md,
                            vertical: AppSpacing.sm + 2,
                          ),
                          decoration: BoxDecoration(
                            color: selected.contains(l.key)
                                ? Colors.white
                                : Colors.white.withValues(alpha: .07),
                            borderRadius: BorderRadius.circular(AppRadius.md),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                selected.contains(l.key)
                                    ? Icons.check_circle_rounded
                                    : Icons.circle_outlined,
                                size: 18,
                                color: selected.contains(l.key)
                                    ? p.accent
                                    : Colors.white54,
                              ),
                              const SizedBox(width: AppSpacing.sm),
                              Expanded(
                                child: TintText(
                                  l.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.labelMedium?.copyWith(
                                    color: selected.contains(l.key)
                                        ? p.ink
                                        : Colors.white,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
        const SizedBox(height: AppSpacing.md),
        _Stepper(
          label: context.tc('create.lifeline_uses'),
          hint: context.tc('create.lifeline_uses_hint'),
          value: uses,
          min: 1,
          max: maxUses,
          onChanged: onUses,
        ),
      ],
    );
  }
}

/// A number with − / + buttons. At the tier limit the + turns into the
/// gold icon, which opens the upgrade page ([onLimit]).
class _Stepper extends StatelessWidget {
  const _Stepper({
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
    this.step = 1,
    this.format,
    this.hint,
    this.onLimit,
  });

  final String label;
  final String? hint;
  final int value;
  final int min;
  final int max;
  final int step;
  final String Function(int)? format;
  final ValueChanged<int> onChanged;
  final VoidCallback? onLimit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = context.palette;
    final atLimit = value + step > max;
    final goldIcon = GameIcons.of(
      context.app.config?.setting<String>('brand.gold_icon', 'crown'),
    );
    Widget round(IconData icon, VoidCallback? onTap, String tip, {Color? bg}) =>
        Tooltip(
          message: tip,
          child: Pressable(
            onTap: onTap,
            child: AnimatedContainer(
              duration: Motion.quick,
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color:
                    bg ??
                    Colors.white.withValues(alpha: onTap == null ? .05 : .14),
              ),
              child: Icon(
                icon,
                size: 22,
                color: onTap == null
                    ? Colors.white38
                    : (bg == null ? Colors.white : p.ink),
              ),
            ),
          ),
        );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs + 2),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TintText(label, style: theme.textTheme.titleSmall),
                if (hint != null)
                  TintText(
                    hint!,
                    style: theme.textTheme.bodySmall?.copyWith(color: p.sub),
                  ),
              ],
            ),
          ),
          round(
            Icons.remove_rounded,
            value - step < min ? null : () => onChanged(value - step),
            '−',
          ),
          SizedBox(
            width: 72,
            child: TintText(
              format?.call(value) ?? '$value',
              textAlign: TextAlign.center,
              style: theme.textTheme.titleLarge?.copyWith(color: Colors.white),
            ),
          ),
          if (atLimit && onLimit != null)
            round(goldIcon, onLimit, context.goldWord, bg: p.gold)
          else
            round(
              Icons.add_rounded,
              atLimit ? null : () => onChanged(value + step),
              '+',
            ),
        ],
      ),
    );
  }
}
