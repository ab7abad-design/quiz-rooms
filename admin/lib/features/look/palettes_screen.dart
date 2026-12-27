import 'package:brand/brand.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/admin_scope.dart';
import '../../backend/admin_backend.dart';
import '../../l10n/app_localizations.dart';
import '../../ui/common.dart';
import '../../ui/value_fields.dart';

/// The app's colour palettes: pick the one in use, edit, copy, add.
class PalettesScreen extends StatelessWidget {
  const PalettesScreen({super.key});

  /// The single colours of a palette, in the editor's order.
  static const colorKeys = [
    'bg1',
    'bg2',
    'title',
    'sub',
    'accent',
    'on_accent',
    'ink',
    'bar',
    'bar_icon',
  ];
  static const modes = ['quick', 'by_format', 'board', 'picture_puzzle'];

  static String colorLabel(AppLocalizations l10n, String key) => switch (key) {
    'bg1' => l10n.paletteBg1,
    'bg2' => l10n.paletteBg2,
    'title' => l10n.paletteTitle,
    'sub' => l10n.paletteSub,
    'accent' => l10n.paletteAccent,
    'on_accent' => l10n.paletteOnAccent,
    'ink' => l10n.paletteInk,
    'bar' => l10n.paletteBar,
    _ => l10n.paletteBarIcon,
  };

  static String modeLabel(AppLocalizations l10n, String key) => switch (key) {
    'by_format' => l10n.modeByFormat,
    'board' => l10n.modeBoard,
    'picture_puzzle' => l10n.modePicturePuzzle,
    _ => l10n.modeQuick,
  };

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final backend = context.backend;
    return AsyncLoader<(List<DbRow>, String)>(
      load: () async {
        final rows = await backend.fetch(
          'theme_palettes',
          orderBy: const [OrderBy('sort')],
        );
        final current = await backend.fetch(
          'app_settings',
          where: const {'key': 'theme.palette'},
        );
        return (
          rows,
          current.isEmpty ? 'violet' : current.first['value'] as String,
        );
      },
      builder: (context, data, reload) {
        final (rows, current) = data;
        return ListView(
          padding: const EdgeInsets.only(bottom: AppSpacing.xxl),
          children: [
            PageHeader(
              title: l10n.sectionPalettes,
              subtitle: l10n.palettesSubtitle,
            ),
            for (final r in rows)
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.xl,
                  0,
                  AppSpacing.xl,
                  AppSpacing.sm,
                ),
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Text(
                                    arText(r['name']),
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium,
                                  ),
                                  if (r['key'] == current) ...[
                                    const SizedBox(width: AppSpacing.sm),
                                    Chip(label: Text(l10n.paletteInUse)),
                                  ],
                                  if (r['enabled'] != true) ...[
                                    const SizedBox(width: AppSpacing.sm),
                                    Chip(label: Text(l10n.disabled)),
                                  ],
                                ],
                              ),
                              const SizedBox(height: AppSpacing.xs),
                              _Swatches(
                                colors: (r['colors'] as Map)
                                    .cast<String, dynamic>(),
                              ),
                            ],
                          ),
                        ),
                        if (r['key'] != current)
                          TextButton(
                            onPressed: () async {
                              if (await runSave(
                                context,
                                () => backend.update(
                                  'app_settings',
                                  {'key': 'theme.palette'},
                                  {'value': r['key']},
                                ),
                              )) {
                                reload();
                              }
                            },
                            child: Text(l10n.paletteUse),
                          ),
                        IconButton(
                          tooltip: l10n.paletteCopy,
                          icon: const Icon(Icons.copy_outlined),
                          onPressed: () =>
                              _edit(context, r, reload, copy: true),
                        ),
                        IconButton(
                          tooltip: l10n.edit,
                          icon: const Icon(Icons.edit_outlined),
                          onPressed: () => _edit(context, r, reload),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  Future<void> _edit(
    BuildContext context,
    DbRow row,
    VoidCallback reload, {
    bool copy = false,
  }) async {
    final backend = context.backend;
    final values = await showDialog<DbRow>(
      context: context,
      builder: (_) => _PaletteDialog(row: row, copy: copy),
    );
    if (values == null || !context.mounted) return;
    final ok = await runSave(
      context,
      () => copy
          ? backend.insert('theme_palettes', {
              ...values,
              'key': 'p${DateTime.now().millisecondsSinceEpoch}',
              'sort': (row['sort'] as int) + 1,
            })
          : backend.update('theme_palettes', {'key': row['key']}, values),
    );
    if (ok) reload();
  }
}

class _Swatches extends StatelessWidget {
  const _Swatches({required this.colors});

  final Map<String, dynamic> colors;

  @override
  Widget build(BuildContext context) {
    final list = <String>[
      for (final k in PalettesScreen.colorKeys)
        if (colors[k] is String) colors[k] as String,
      for (final m in PalettesScreen.modes)
        ...((colors['modes'] as Map?)?[m] as List? ?? const []).cast<String>(),
    ];
    return Wrap(
      spacing: 3,
      runSpacing: 3,
      children: [
        for (final c in list)
          Container(
            width: 20,
            height: 20,
            decoration: BoxDecoration(
              color: ColorField.parse(c),
              borderRadius: BorderRadius.circular(5),
              border: Border.all(
                color: Theme.of(context).colorScheme.outlineVariant,
              ),
            ),
          ),
      ],
    );
  }
}

class _PaletteDialog extends StatefulWidget {
  const _PaletteDialog({required this.row, required this.copy});

  final DbRow row;
  final bool copy;

  @override
  State<_PaletteDialog> createState() => _PaletteDialogState();
}

class _PaletteDialogState extends State<_PaletteDialog> {
  late final _name = TextEditingController(
    text: widget.copy ? '' : arText(widget.row['name']),
  );
  late final Map<String, dynamic> _colors = _deepCopy(
    (widget.row['colors'] as Map).cast<String, dynamic>(),
  );
  late bool _enabled = widget.row['enabled'] as bool? ?? true;
  bool _invalid = false;

  static Map<String, dynamic> _deepCopy(Map<String, dynamic> m) => {
    for (final e in m.entries)
      e.key: switch (e.value) {
        final Map v => _deepCopy(v.cast<String, dynamic>()),
        final List v => [...v],
        final v => v,
      },
  };

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Widget _color(String label, String? value, ValueChanged<String> set) =>
      SizedBox(
        width: 230,
        child: ColorField(
          label: label,
          value: value,
          onChanged: (v) {
            if (identical(v, invalid) || v == '') {
              setState(() => _invalid = true);
            } else {
              _invalid = false;
              set(v! as String);
            }
          },
        ),
      );

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final modes = (_colors['modes'] as Map).cast<String, dynamic>();
    final tiles = (_colors['tiles'] as List).cast<String>();
    return AlertDialog(
      title: Text(widget.copy ? l10n.paletteCopy : l10n.paletteEdit),
      content: SizedBox(
        width: 760,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: _name,
                decoration: InputDecoration(labelText: l10n.nameAr),
              ),
              const SizedBox(height: AppSpacing.md),
              Wrap(
                spacing: AppSpacing.md,
                runSpacing: AppSpacing.md,
                children: [
                  for (final k in PalettesScreen.colorKeys)
                    _color(
                      PalettesScreen.colorLabel(l10n, k),
                      _colors[k] as String?,
                      (v) => _colors[k] = v,
                    ),
                ],
              ),
              const SizedBox(height: AppSpacing.lg),
              Text(
                l10n.paletteModes,
                style: Theme.of(context).textTheme.titleSmall,
              ),
              const SizedBox(height: AppSpacing.sm),
              Wrap(
                spacing: AppSpacing.md,
                runSpacing: AppSpacing.md,
                children: [
                  for (final m in PalettesScreen.modes)
                    for (var i = 0; i < 2; i++)
                      _color(
                        '${PalettesScreen.modeLabel(l10n, m)} · ${i == 0 ? l10n.paletteMain : l10n.paletteLight}',
                        (modes[m] as List)[i] as String,
                        (v) => (modes[m] as List)[i] = v,
                      ),
                ],
              ),
              const SizedBox(height: AppSpacing.lg),
              Text(
                l10n.paletteTiles,
                style: Theme.of(context).textTheme.titleSmall,
              ),
              const SizedBox(height: AppSpacing.sm),
              Wrap(
                spacing: AppSpacing.md,
                runSpacing: AppSpacing.md,
                children: [
                  for (var i = 0; i < tiles.length; i++)
                    _color(
                      '${l10n.paletteTile} ${i + 1}',
                      tiles[i],
                      (v) => tiles[i] = v,
                    ),
                ],
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(l10n.enabled),
                value: _enabled,
                onChanged: (v) => setState(() => _enabled = v),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          onPressed: () {
            if (_name.text.trim().isEmpty || _invalid) {
              showErrorSnack(context, UserMessage(l10n.fixInvalidFields));
              return;
            }
            _colors['tiles'] = tiles;
            Navigator.pop(context, <String, dynamic>{
              'name': widget.copy
                  ? {'ar': _name.text.trim()}
                  : withAr(widget.row['name'], _name.text.trim()),
              'colors': _colors,
              'enabled': _enabled,
            });
          },
          child: Text(l10n.save),
        ),
      ],
    );
  }
}
