import 'package:brand/brand.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/app_state.dart';
import '../../models/models.dart';
import '../store/ad_reward_card.dart';
import 'join_identity_screen.dart';
import 'room_ui.dart';

/// The creator's settings. Only what the mode allows is shown, and every
/// number stays inside the player's tier limits (the server checks again).
class CreateRoomScreen extends StatefulWidget {
  const CreateRoomScreen({super.key, required this.mode});

  final GameModeInfo mode;

  @override
  State<CreateRoomScreen> createState() => _CreateRoomScreenState();
}

class _CreateRoomScreenState extends State<CreateRoomScreen> {
  late final Future<List<CategoryGroup>> _groups = context.app.backend
      .categoryTree(widget.mode.key);
  final Set<String> _groupIds = {};
  int? _timeMs;
  int? _rounds;
  int? _categories;
  int? _players;
  bool _lifelines = true;
  bool _private = false;
  bool _busy = false;

  Future<void> _create() async {
    final app = context.app;
    final mode = widget.mode;
    setState(() => _busy = true);
    try {
      final code = await app.backend.createRoom(
        mode.key,
        RoomSettings(
          groupIds: _groupIds.toList(),
          questionTimeMs: _timeMs!,
          rounds: mode.isBoard ? null : _rounds,
          categoryCount: mode.isBoard ? _categories : null,
          maxPlayers: _players!,
          lifelines: mode.hasLifelines && _lifelines,
          isPrivate: _private,
        ),
      );
      if (!mounted) return;
      await Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(builder: (_) => JoinIdentityScreen(code: code)),
      );
    } catch (e) {
      if (mounted) showRoomError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final mode = widget.mode;
    final account = context.app.account;
    final minPlayers = settingInt(context, 'room.min_players', 2);
    final maxPlayers = account?.limit('max_players', minPlayers) ?? minPlayers;
    final minTime = settingInt(context, 'room.question_time_min_ms', 5000);
    final maxTime = settingInt(context, 'room.question_time_max_ms', 120000);
    final stepTime = settingInt(context, 'room.question_time_step_ms', 5000);
    final maxRounds = account?.limit('max_rounds', 1) ?? 1;
    final maxCats = account?.limit('board_categories', 1) ?? 1;
    _timeMs ??= settingInt(
      context,
      'room.question_time_default_ms',
      minTime,
    ).clamp(minTime, maxTime);
    _rounds ??= settingInt(
      context,
      'room.rounds_default',
      1,
    ).clamp(1, maxRounds);
    _categories ??= settingInt(
      context,
      'room.category_count_default',
      1,
    ).clamp(1, maxCats);
    _players ??= maxPlayers;

    return Scaffold(
      appBar: AppBar(title: Text(context.t('create.title'))),
      body: SafeArea(
        child: FutureBuilder<List<CategoryGroup>>(
          future: _groups,
          builder: (context, snap) {
            if (snap.hasError) {
              return Center(child: Text(context.t('common.error')));
            }
            if (!snap.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            final groups = snap.data!;
            return ListView(
              padding: const EdgeInsets.all(AppSpacing.lg),
              children: [
                const AdRewardCard(placement: 'create_room'),
                Text(
                  context.t('create.groups'),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                Text(context.t('create.groups_hint')),
                const SizedBox(height: AppSpacing.sm),
                Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.sm,
                  children: [
                    for (final g in groups)
                      FilterChip(
                        label: Text(g.name),
                        selected: _groupIds.contains(g.id),
                        onSelected: (v) => setState(
                          () =>
                              v ? _groupIds.add(g.id) : _groupIds.remove(g.id),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: AppSpacing.lg),
                if (mode.allows('question_time'))
                  _Stepper(
                    label: context.t('create.question_time'),
                    value: _timeMs!,
                    min: minTime,
                    max: maxTime,
                    step: stepTime,
                    format: (v) =>
                        context.t('create.seconds', {'n': v ~/ 1000}),
                    onChanged: (v) => setState(() => _timeMs = v),
                  ),
                if (!mode.isBoard && mode.allows('rounds'))
                  _Stepper(
                    label: context.t('create.rounds'),
                    hint: context.t('create.limit_hint', {'max': maxRounds}),
                    value: _rounds!,
                    min: 1,
                    max: maxRounds,
                    onChanged: (v) => setState(() => _rounds = v),
                  ),
                if (mode.isBoard && mode.allows('category_count'))
                  _Stepper(
                    label: context.t('create.category_count'),
                    hint: context.t('create.limit_hint', {'max': maxCats}),
                    value: _categories!,
                    min: 1,
                    max: maxCats,
                    onChanged: (v) => setState(() => _categories = v),
                  ),
                if (mode.allows('max_players'))
                  _Stepper(
                    label: context.t('create.max_players'),
                    hint: context.t('create.limit_hint', {'max': maxPlayers}),
                    value: _players!,
                    min: minPlayers,
                    max: maxPlayers,
                    onChanged: (v) => setState(() => _players = v),
                  ),
                if (mode.hasLifelines && mode.allows('lifelines'))
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(context.t('create.lifelines')),
                    value: _lifelines,
                    onChanged: (v) => setState(() => _lifelines = v),
                  ),
                if (mode.allows('private'))
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(context.t('create.private')),
                    subtitle: Text(context.t('create.private_hint')),
                    value: _private,
                    onChanged: (v) => setState(() => _private = v),
                  ),
                const SizedBox(height: AppSpacing.xl),
                FilledButton(
                  onPressed: _busy || _groupIds.isEmpty ? null : _create,
                  child: Text(context.t('create.submit')),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// A number with − / + buttons (free counter within the allowed range).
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
  });

  final String label;
  final String? hint;
  final int value;
  final int min;
  final int max;
  final int step;
  final String Function(int)? format;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: theme.textTheme.titleSmall),
                if (hint != null) Text(hint!, style: theme.textTheme.bodySmall),
              ],
            ),
          ),
          IconButton.outlined(
            tooltip: '−',
            onPressed: value - step < min
                ? null
                : () => onChanged(value - step),
            icon: const Icon(Icons.remove),
          ),
          SizedBox(
            width: 88,
            child: Text(
              format?.call(value) ?? '$value',
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium,
            ),
          ),
          IconButton.outlined(
            tooltip: '+',
            onPressed: value + step > max
                ? null
                : () => onChanged(value + step),
            icon: const Icon(Icons.add),
          ),
        ],
      ),
    );
  }
}
