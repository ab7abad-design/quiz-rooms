import 'package:brand/brand.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/admin_scope.dart';
import '../../backend/admin_backend.dart';
import '../../l10n/app_localizations.dart';
import '../../ui/common.dart';
import '../../ui/value_fields.dart';

/// Top ten per way of playing. Questions stay one bank; each mode that uses
/// top ten keeps its own numbers as mode params named "top_ten_<param>"
/// (the server lets them override the format's numbers in that mode).
class TopTenByMode extends StatelessWidget {
  const TopTenByMode({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final backend = context.backend;
    return AsyncLoader<(List<DbRow>, Set<String>, Map<String, dynamic>)>(
      load: () async {
        final modes = await backend.fetch(
          'game_modes',
          orderBy: const [OrderBy('sort')],
        );
        final comps = await backend.fetch(
          'mode_components',
          where: {
            'component_kind': 'format',
            'component_key': 'top_ten',
            'enabled': true,
          },
        );
        final format = await backend.fetch(
          'question_formats',
          where: {'key': 'top_ten'},
        );
        return (
          modes,
          {for (final c in comps) c['mode_id'] as String},
          format.isEmpty
              ? <String, dynamic>{}
              : (format.single['params'] as Map).cast<String, dynamic>(),
        );
      },
      builder: (context, data, reload) {
        final (modes, withTopTen, defaults) = data;
        return ListView(
          padding: const EdgeInsets.all(AppSpacing.xl),
          children: [
            Text(l10n.topTenByModeSubtitle),
            const SizedBox(height: AppSpacing.lg),
            for (final m in modes)
              if (withTopTen.contains(m['id']))
                _ModeCard(
                  key: ValueKey(m['id']),
                  mode: m,
                  defaults: defaults,
                  onSaved: reload,
                ),
          ],
        );
      },
    );
  }
}

typedef _Field = (String key, ValueKind kind, String label);

List<_Field> _soloFields(AppLocalizations l) => [
  ('read_ms', ValueKind.int, l.ttReadMs),
  ('attempts', ValueKind.int, l.ttAttempts),
  ('count_wrong_only', ValueKind.bool, l.ttCountWrongOnly),
  ('rank_points', ValueKind.json, l.ttRankPoints),
  ('lock', ValueKind.bool, l.ttLock),
  ('live_reveal', ValueKind.bool, l.ttLiveReveal),
];

List<_Field> _teamFields(AppLocalizations l) => [
  ('team_attempts', ValueKind.json, l.ttTeamAttempts),
  ('team_rank_points', ValueKind.json, l.ttTeamRankPoints),
  ('team_duplicate_costs_attempt', ValueKind.bool, l.ttTeamDuplicate),
];

class _ModeCard extends StatefulWidget {
  const _ModeCard({
    super.key,
    required this.mode,
    required this.defaults,
    required this.onSaved,
  });

  final DbRow mode;
  final Map<String, dynamic> defaults;
  final VoidCallback onSaved;

  @override
  State<_ModeCard> createState() => _ModeCardState();
}

class _ModeCardState extends State<_ModeCard> {
  late final Map<String, dynamic> _params =
      (widget.mode['params'] as Map?)?.cast<String, dynamic>() ?? {};
  late final Map<String, Object?> _values = {};
  final Set<String> _invalid = {};

  bool get _teams => widget.mode['team_delivery'] == 'team_rotation';

  Object? _value(String key) {
    if (_values.containsKey(key)) return _values[key];
    return _params['top_ten_$key'] ??
        widget.defaults[key] ??
        switch (key) {
          'lock' || 'team_duplicate_costs_attempt' => false,
          'live_reveal' => true,
          'read_ms' => 0,
          _ => null,
        };
  }

  void _set(String key, Object? v) => setState(() {
    if (identical(v, invalid)) {
      _invalid.add(key);
    } else {
      _invalid.remove(key);
      _values[key] = v;
    }
  });

  Future<void> _save() async {
    if (_invalid.isNotEmpty) {
      showErrorSnack(context, UserMessage(context.l10n.fixInvalidFields));
      return;
    }
    final ok = await runSave(
      context,
      () => context.backend.update(
        'game_modes',
        {'id': widget.mode['id']},
        {
          'params': {
            ..._params,
            for (final e in _values.entries) 'top_ten_${e.key}': e.value,
          },
        },
      ),
    );
    if (ok) widget.onSaved();
  }

  Widget _rows(List<_Field> fields) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final (key, kind, label) in fields)
        Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.sm),
          child: Row(
            children: [
              SizedBox(width: 260, child: Text(label)),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: ValueEditor(
                    value: _value(key),
                    kind: kind,
                    onChanged: (v) => _set(key, v),
                  ),
                ),
              ),
            ],
          ),
        ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return Card(
      margin: const EdgeInsets.only(bottom: AppSpacing.lg),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              arText(widget.mode['name']),
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: AppSpacing.md),
            Text(l10n.ttSolo, style: theme.textTheme.titleSmall),
            const SizedBox(height: AppSpacing.sm),
            _rows(_soloFields(l10n)),
            if (_teams) ...[
              const Divider(height: AppSpacing.xl),
              Text(l10n.ttTeams, style: theme.textTheme.titleSmall),
              const SizedBox(height: AppSpacing.sm),
              _rows(_teamFields(l10n)),
            ],
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: FilledButton(onPressed: _save, child: Text(l10n.save)),
            ),
          ],
        ),
      ),
    );
  }
}
