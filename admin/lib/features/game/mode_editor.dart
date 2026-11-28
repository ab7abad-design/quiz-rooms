import 'package:brand/brand.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/admin_scope.dart';
import '../../backend/admin_backend.dart';
import '../../l10n/app_localizations.dart';
import '../../platform/media_pick.dart';
import '../bank/question_editor.dart' show mediaFileName;
import '../../ui/common.dart';
import '../../ui/value_fields.dart';

/// Everything that defines one game mode.
class ModeEditor extends StatelessWidget {
  const ModeEditor({super.key, required this.modeId, required this.onClose});

  final String modeId;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final backend = context.backend;
    return AsyncLoader<_ModeData>(
      load: () => _ModeData.load(backend, modeId),
      builder: (context, data, reload) => ListView(
        padding: const EdgeInsets.only(bottom: AppSpacing.xxl),
        children: [
          Padding(
            padding: const EdgeInsetsDirectional.only(
              start: AppSpacing.md,
              top: AppSpacing.md,
            ),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                onPressed: onClose,
                // Mirrors automatically in RTL.
                icon: const Icon(Icons.arrow_back),
                label: Text(context.l10n.backToModes),
              ),
            ),
          ),
          _BasicsCard(mode: data.mode, onSaved: reload),
          _ComponentsCard(data: data, onSaved: reload),
          if (data.mode['delivery'] == 'board_turns' ||
              data.mode['team_delivery'] == 'board_turns')
            _BoardLevelsCard(data: data, onSaved: reload),
        ],
      ),
    );
  }
}

class _ModeData {
  _ModeData(this.mode, this.components, this.catalog, this.levels);

  final DbRow mode;
  final List<DbRow> components;

  /// kind -> rows of formats / scoring types / add-ons / lifelines.
  final Map<String, List<DbRow>> catalog;
  final List<DbRow> levels;

  static const kinds = {
    'format': 'question_formats',
    'scoring': 'scoring_types',
    'addon': 'rule_addons',
    'lifeline': 'lifelines',
  };

  static Future<_ModeData> load(AdminBackend b, String id) async {
    final mode = (await b.fetch('game_modes', where: {'id': id})).single;
    final comps = await b.fetch('mode_components', where: {'mode_id': id});
    final catalog = <String, List<DbRow>>{};
    for (final e in kinds.entries) {
      catalog[e.key] = await b.fetch(e.value, orderBy: const [OrderBy('sort')]);
    }
    final levels = await b.fetch(
      'board_levels',
      where: {'mode_id': id},
      orderBy: const [OrderBy('level')],
    );
    return _ModeData(mode, comps, catalog, levels);
  }

  DbRow? component(String kind, String key) => components
      .where((c) => c['component_kind'] == kind && c['component_key'] == key)
      .firstOrNull;
}

class _Card extends StatelessWidget {
  const _Card({required this.title, required this.child, this.subtitle});

  final String title;
  final String? subtitle;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.xl,
        AppSpacing.md,
        AppSpacing.xl,
        0,
      ),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(title, style: theme.textTheme.titleMedium),
              if (subtitle != null)
                Text(subtitle!, style: theme.textTheme.bodySmall),
              const SizedBox(height: AppSpacing.md),
              child,
            ],
          ),
        ),
      ),
    );
  }
}

/// Room settings a creator may be allowed to change.
const creatorOptionKeys = [
  'categories',
  'format',
  'question_time',
  'rounds',
  'category_count',
  'max_players',
  'lifelines',
  'private',
  'teams',
];

String creatorOptionLabel(AppLocalizations l10n, String key) => switch (key) {
  'categories' => l10n.optCategories,
  'question_time' => l10n.optQuestionTime,
  'rounds' => l10n.optRounds,
  'category_count' => l10n.optCategoryCount,
  'max_players' => l10n.optMaxPlayers,
  'lifelines' => l10n.optLifelines,
  'private' => l10n.optPrivate,
  'teams' => l10n.optTeams,
  'format' => l10n.optFormat,
  _ => key,
};

class _BasicsCard extends StatefulWidget {
  const _BasicsCard({required this.mode, required this.onSaved});

  final DbRow mode;
  final VoidCallback onSaved;

  @override
  State<_BasicsCard> createState() => _BasicsCardState();
}

class _BasicsCardState extends State<_BasicsCard> {
  late final _name = TextEditingController(text: arText(widget.mode['name']));
  late final _desc = TextEditingController(
    text: arText(widget.mode['description']),
  );

  /// «كيف تلعب»: one step per line.
  late final _steps = TextEditingController(
    text: [
      for (final s in (widget.mode['how_steps'] as List? ?? const []))
        arText(s),
    ].join('\n'),
  );
  late String? _cover = widget.mode['cover_path'] as String?;
  bool _uploading = false;
  late final _sort = TextEditingController(text: '${widget.mode['sort']}');
  late String _delivery = widget.mode['delivery'] as String;
  late String _teamDelivery = widget.mode['team_delivery'] as String;
  late String _ruleMode = widget.mode['rule_mode'] as String;
  late bool _separateBank = widget.mode['separate_bank'] == true;
  late String _icon = widget.mode['icon'] as String? ?? 'bolt';
  late Object? _color = widget.mode['color'] as String?;

  /// Icons a mode may use (drawn by the app).
  static const icons = [
    'bolt',
    'cup',
    'grid',
    'star',
    'target',
    'brain',
    'flag',
  ];
  late final Set<String> _options = {
    for (final o in (widget.mode['creator_options'] as List? ?? const []))
      o as String,
  };

  /// Top-ten numbers per mode are edited in «القوانين والنقاط».
  late final Map<String, dynamic> _allParams =
      (widget.mode['params'] as Map?)?.cast<String, dynamic>() ?? {};
  late final Map<String, dynamic> _shownParams = {
    for (final e in _allParams.entries)
      if (!e.key.startsWith('top_ten_')) e.key: e.value,
  };
  late Map<String, dynamic>? _params = _shownParams;

  @override
  void dispose() {
    _name.dispose();
    _desc.dispose();
    _steps.dispose();
    _sort.dispose();
    super.dispose();
  }

  /// The picture on the mode's full page: upload (saved at once) or remove.
  Widget _coverField(BuildContext context) {
    final l10n = context.l10n;
    final backend = context.backend;
    final cover = _cover;
    return SizedBox(
      width: 400,
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(AppRadius.md),
            child: SizedBox(
              width: 96,
              height: 54,
              child: cover == null
                  ? ColoredBox(
                      color: Theme.of(context).colorScheme.surfaceContainer,
                      child: const Icon(Icons.image_outlined),
                    )
                  : Image.network(
                      backend.fileUrl('app-assets', cover),
                      fit: BoxFit.cover,
                    ),
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Wrap(
              spacing: AppSpacing.sm,
              children: [
                OutlinedButton.icon(
                  onPressed: _uploading ? null : () => _upload(context),
                  icon: const Icon(Icons.upload),
                  label: Text(l10n.modeCover),
                ),
                if (cover != null)
                  TextButton(
                    onPressed: _uploading ? null : () => _setCover(null),
                    child: Text(l10n.modeCoverRemove),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _setCover(String? path) async {
    final ok = await runSave(
      context,
      () => context.backend.update(
        'game_modes',
        {'id': widget.mode['id']},
        {'cover_path': path},
      ),
    );
    if (ok && mounted) setState(() => _cover = path);
  }

  Future<void> _upload(BuildContext context) async {
    final l10n = context.l10n;
    final backend = context.backend;
    final PickedMedia? picked;
    try {
      picked = await pickMedia(video: false);
    } catch (_) {
      if (context.mounted) {
        showErrorSnack(context, UserMessage(l10n.mediaUnreadable));
      }
      return;
    }
    if (picked == null || !context.mounted) return;
    final limit = await backend.fetch(
      'app_settings',
      where: const {'key': 'media.image_max_bytes'},
    );
    if (!context.mounted) return;
    final max = limit.isEmpty ? null : limit.first['value'] as num?;
    if (max != null && picked.bytes.length > max) {
      showErrorSnack(
        context,
        UserMessage(
          l10n.mediaTooBig(
            (picked.bytes.length / (1024 * 1024)).toStringAsFixed(1),
            (max / (1024 * 1024)).toStringAsFixed(1),
          ),
        ),
      );
      return;
    }
    final path = 'modes/${mediaFileName(picked.extension)}';
    setState(() => _uploading = true);
    try {
      await backend.uploadFile(
        'app-assets',
        path,
        picked.bytes,
        contentType: picked.mimeType,
      );
      await _setCover(path);
    } catch (err) {
      if (context.mounted) showErrorSnack(context, err);
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _save() async {
    final l10n = context.l10n;
    final sort = int.tryParse(_sort.text.trim());
    if (_name.text.trim().isEmpty ||
        sort == null ||
        _params == null ||
        identical(_color, invalid)) {
      showErrorSnack(context, UserMessage(l10n.fixInvalidFields));
      return;
    }
    final ok = await runSave(
      context,
      () => context.backend.update(
        'game_modes',
        {'id': widget.mode['id']},
        {
          'name': withAr(widget.mode['name'], _name.text.trim()),
          'description': withAr(widget.mode['description'], _desc.text.trim()),
          'how_steps': [
            for (final line in _steps.text.split('\n'))
              if (line.trim().isNotEmpty) {'ar': line.trim()},
          ],
          'delivery': _delivery,
          'team_delivery': _teamDelivery,
          'rule_mode': _ruleMode,
          'icon': _icon,
          'color': (_color as String?)?.isEmpty ?? true ? null : _color,
          'separate_bank': _separateBank,
          'sort': sort,
          'creator_options': [
            for (final k in creatorOptionKeys)
              if (_options.contains(k)) k,
          ],
          'params': {
            for (final e in _allParams.entries)
              if (e.key.startsWith('top_ten_')) e.key: e.value,
            ..._params!,
          },
        },
      ),
    );
    if (ok) widget.onSaved();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final deliveries = {
      'all': l10n.deliveryAll,
      'board_turns': l10n.deliveryBoard,
    };
    final teamDeliveries = {
      ...deliveries,
      'team_rotation': l10n.deliveryTeamRotation,
    };
    final ruleModes = {
      'random_draw': l10n.ruleModeDraw,
      'fixed': l10n.ruleModeFixed,
    };
    Widget dropdown(
      String label,
      String value,
      Map<String, String> items,
      ValueChanged<String> onChanged,
    ) => SizedBox(
      width: 260,
      child: DropdownButtonFormField<String>(
        isExpanded: true,
        initialValue: value,
        decoration: InputDecoration(labelText: label),
        items: [
          for (final e in items.entries)
            DropdownMenuItem(value: e.key, child: Text(e.value)),
        ],
        onChanged: (v) => setState(() => onChanged(v!)),
      ),
    );

    return _Card(
      title: l10n.modeBasics,
      subtitle: l10n.modeKeyLabel(widget.mode['key'] as String),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: AppSpacing.lg,
            runSpacing: AppSpacing.md,
            children: [
              SizedBox(
                width: 260,
                child: TextField(
                  controller: _name,
                  decoration: InputDecoration(labelText: l10n.nameAr),
                ),
              ),
              SizedBox(
                width: 400,
                child: TextField(
                  controller: _desc,
                  minLines: 2,
                  maxLines: 8,
                  decoration: InputDecoration(labelText: l10n.descriptionAr),
                ),
              ),
              SizedBox(
                width: 400,
                child: TextField(
                  controller: _steps,
                  minLines: 3,
                  maxLines: 10,
                  decoration: InputDecoration(
                    labelText: l10n.modeSteps,
                    helperText: l10n.modeStepsHelp,
                  ),
                ),
              ),
              _coverField(context),
              SizedBox(
                width: 120,
                child: Directionality(
                  textDirection: TextDirection.ltr,
                  child: TextField(
                    controller: _sort,
                    decoration: InputDecoration(labelText: l10n.sortOrder),
                  ),
                ),
              ),
              dropdown(
                l10n.delivery,
                _delivery,
                deliveries,
                (v) => _delivery = v,
              ),
              dropdown(
                l10n.teamDelivery,
                _teamDelivery,
                teamDeliveries,
                (v) => _teamDelivery = v,
              ),
              dropdown(
                l10n.ruleMode,
                _ruleMode,
                ruleModes,
                (v) => _ruleMode = v,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Wrap(
            spacing: AppSpacing.lg,
            runSpacing: AppSpacing.md,
            children: [
              SizedBox(
                width: 260,
                child: ChoiceDropdown(
                  label: l10n.modeIcon,
                  value: _icon,
                  choices: [
                    for (final i in icons)
                      Choice(i, switch (i) {
                        'cup' => l10n.iconCup,
                        'grid' => l10n.iconGrid,
                        'star' => l10n.iconStar,
                        'target' => l10n.iconTarget,
                        'brain' => l10n.iconBrain,
                        'flag' => l10n.iconFlag,
                        _ => l10n.iconBolt,
                      }),
                  ],
                  onChanged: (v) => setState(() => _icon = v),
                ),
              ),
              SizedBox(
                width: 320,
                child: ColorField(
                  label: l10n.modeColor,
                  value: _color as String?,
                  onChanged: (v) => _color = v,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(l10n.separateBank),
            subtitle: Text(l10n.separateBankHelp),
            value: _separateBank,
            onChanged: (v) => setState(() => _separateBank = v),
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            l10n.creatorOptions,
            style: Theme.of(context).textTheme.titleSmall,
          ),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              for (final k in creatorOptionKeys)
                FilterChip(
                  label: Text(creatorOptionLabel(l10n, k)),
                  selected: _options.contains(k),
                  onSelected: (v) =>
                      setState(() => v ? _options.add(k) : _options.remove(k)),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          Text(l10n.modeParams, style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: AppSpacing.sm),
          ParamsEditor(params: _shownParams, onChanged: (p) => _params = p),
          const SizedBox(height: AppSpacing.md),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: FilledButton(onPressed: _save, child: Text(l10n.save)),
          ),
        ],
      ),
    );
  }
}

/// Which formats, scoring types, add-ons and lifelines this mode uses, and
/// how likely each is in the rule draw.
class _ComponentsCard extends StatefulWidget {
  const _ComponentsCard({required this.data, required this.onSaved});

  final _ModeData data;
  final VoidCallback onSaved;

  @override
  State<_ComponentsCard> createState() => _ComponentsCardState();
}

class _ComponentsCardState extends State<_ComponentsCard> {
  late final Map<(String, String), bool> _on = {
    for (final e in widget.data.catalog.entries)
      for (final r in e.value)
        (
          e.key,
          r['key'] as String,
        ): widget.data.component(e.key, r['key'] as String)?['enabled'] == true,
  };
  late final Map<(String, String), TextEditingController> _weights = {
    for (final e in widget.data.catalog.entries)
      for (final r in e.value)
        (e.key, r['key'] as String): TextEditingController(
          text:
              '${widget.data.component(e.key, r['key'] as String)?['draw_weight'] ?? 1}',
        ),
  };

  @override
  void dispose() {
    for (final c in _weights.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final l10n = context.l10n;
    final rows = <DbRow>[];
    for (final entry in _on.entries) {
      final weight = num.tryParse(_weights[entry.key]!.text.trim());
      if (weight == null || weight < 0) {
        showErrorSnack(context, UserMessage(l10n.invalidNumber));
        return;
      }
      rows.add({
        'mode_id': widget.data.mode['id'],
        'component_kind': entry.key.$1,
        'component_key': entry.key.$2,
        'enabled': entry.value,
        'draw_weight': weight,
      });
    }
    final ok = await runSave(
      context,
      () => context.backend.upsert(
        'mode_components',
        rows,
        onConflict: 'mode_id,component_kind,component_key',
      ),
    );
    if (ok) widget.onSaved();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final kindLabels = {
      'format': l10n.kindFormats,
      'scoring': l10n.kindScoring,
      'addon': l10n.kindAddons,
      'lifeline': l10n.kindLifelines,
    };
    final showWeights = widget.data.mode['rule_mode'] == 'random_draw';
    return _Card(
      title: l10n.modeComponents,
      subtitle: showWeights ? l10n.modeComponentsHelp : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final e in widget.data.catalog.entries) ...[
            Text(kindLabels[e.key]!, style: theme.textTheme.titleSmall),
            const SizedBox(height: AppSpacing.xs),
            Wrap(
              spacing: AppSpacing.lg,
              runSpacing: AppSpacing.xs,
              children: [
                for (final r in e.value)
                  SizedBox(
                    width: 280,
                    child: Row(
                      children: [
                        Checkbox(
                          value: _on[(e.key, r['key'] as String)],
                          onChanged: (v) => setState(
                            () => _on[(e.key, r['key'] as String)] = v!,
                          ),
                        ),
                        Expanded(child: Text(arText(r['name']))),
                        if (showWeights && e.key != 'lifeline')
                          SizedBox(
                            width: 72,
                            child: Directionality(
                              textDirection: TextDirection.ltr,
                              child: TextField(
                                controller:
                                    _weights[(e.key, r['key'] as String)],
                                decoration: InputDecoration(
                                  labelText: l10n.weight,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
          ],
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: FilledButton(onPressed: _save, child: Text(l10n.save)),
          ),
        ],
      ),
    );
  }
}

/// Points of one board level, saved with its own button.
class _LevelPoints extends StatefulWidget {
  const _LevelPoints({super.key, required this.level});

  final DbRow level;

  @override
  State<_LevelPoints> createState() => _LevelPointsState();
}

class _LevelPointsState extends State<_LevelPoints> {
  late Object? _saved = widget.level['points'];
  late Object? _draft = _saved;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final dirty = !identical(_draft, invalid) && _draft != _saved;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: 160,
          child: ValueEditor(
            value: _saved,
            kind: ValueKind.int,
            label: l10n.points,
            onChanged: (v) => setState(() => _draft = v),
          ),
        ),
        IconButton(
          tooltip: l10n.save,
          icon: const Icon(Icons.check),
          onPressed: !dirty
              ? null
              : () async {
                  final value = _draft;
                  final ok = await runSave(
                    context,
                    () => context.backend.update(
                      'board_levels',
                      {'id': widget.level['id']},
                      {'points': value},
                    ),
                  );
                  if (ok && mounted) setState(() => _saved = value);
                },
        ),
      ],
    );
  }
}

class _BoardLevelsCard extends StatelessWidget {
  const _BoardLevelsCard({required this.data, required this.onSaved});

  final _ModeData data;
  final VoidCallback onSaved;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final backend = context.backend;
    final levels = data.levels;
    return _Card(
      title: l10n.boardLevels,
      subtitle: l10n.boardLevelsHelp,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final lv in levels)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: Row(
                children: [
                  SizedBox(
                    width: 96,
                    child: Text(l10n.levelN(lv['level'] as int)),
                  ),
                  _LevelPoints(key: ValueKey(lv['id']), level: lv),
                  const SizedBox(width: AppSpacing.sm),
                  if (lv == levels.last)
                    IconButton(
                      tooltip: l10n.delete,
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () async {
                        final yes = await confirmAction(
                          context,
                          title: l10n.levelDeleteTitle,
                          body: l10n.levelDeleteBody(lv['level'] as int),
                          destructive: true,
                        );
                        if (!yes || !context.mounted) return;
                        final ok = await runSave(
                          context,
                          () =>
                              backend.remove('board_levels', {'id': lv['id']}),
                        );
                        if (ok) onSaved();
                      },
                    ),
                ],
              ),
            ),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: OutlinedButton.icon(
              icon: const Icon(Icons.add),
              label: Text(l10n.levelAdd),
              onPressed: () async {
                final ok = await runSave(
                  context,
                  () => backend.insert('board_levels', {
                    'mode_id': data.mode['id'],
                    'level': levels.isEmpty
                        ? 1
                        : (levels.last['level'] as int) + 1,
                    'points': levels.isEmpty ? 0 : levels.last['points'],
                  }),
                );
                if (ok) onSaved();
              },
            ),
          ),
        ],
      ),
    );
  }
}
