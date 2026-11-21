import 'package:brand/brand.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/admin_scope.dart';
import '../../backend/admin_backend.dart';
import '../../l10n/app_localizations.dart';
import '../../ui/common.dart';
import '../../ui/value_fields.dart';

/// The quiz-bot character's parts: colours, faces and extras. Each can be
/// free or gold-only, and switched off.
class CharacterPartsScreen extends StatefulWidget {
  const CharacterPartsScreen({super.key});

  static const kinds = ['color', 'face', 'extra'];

  static String kindLabel(AppLocalizations l10n, String kind) => switch (kind) {
    'face' => l10n.partFaces,
    'extra' => l10n.partExtras,
    _ => l10n.partColors,
  };

  @override
  State<CharacterPartsScreen> createState() => _CharacterPartsScreenState();
}

class _CharacterPartsScreenState extends State<CharacterPartsScreen> {
  String _kind = 'color';

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final backend = context.backend;
    return AsyncLoader<List<DbRow>>(
      key: ValueKey(_kind),
      load: () => backend.fetch(
        'avatar_parts',
        where: {'kind': _kind},
        orderBy: const [OrderBy('sort')],
      ),
      builder: (context, rows, reload) => ListView(
        padding: const EdgeInsets.only(bottom: AppSpacing.xxl),
        children: [
          PageHeader(
            title: l10n.sectionCharacterParts,
            subtitle: l10n.characterPartsSubtitle,
            actions: [
              FilledButton.icon(
                onPressed: () => _edit(context, null, rows, reload),
                icon: const Icon(Icons.add),
                label: Text(l10n.partAdd),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.xl,
              0,
              AppSpacing.xl,
              AppSpacing.md,
            ),
            child: SegmentedButton<String>(
              showSelectedIcon: false,
              segments: [
                for (final k in CharacterPartsScreen.kinds)
                  ButtonSegment(
                    value: k,
                    label: Text(CharacterPartsScreen.kindLabel(l10n, k)),
                  ),
              ],
              selected: {_kind},
              onSelectionChanged: (s) => setState(() => _kind = s.single),
            ),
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
                child: ListTile(
                  leading: _kind == 'color'
                      ? CircleAvatar(
                          backgroundColor: ColorField.parse(
                            (r['data'] as Map)['main'] as String?,
                          ),
                        )
                      : const Icon(Icons.face_retouching_natural),
                  title: Text(arText(r['name'])),
                  subtitle: Text(
                    [
                      r['key'] as String,
                      if (r['gold'] == true) l10n.partGold else l10n.partFree,
                      if (r['enabled'] != true) l10n.disabled,
                    ].join(' · '),
                  ),
                  onTap: () => _edit(context, r, rows, reload),
                  trailing: Switch(
                    value: r['enabled'] == true,
                    onChanged: (v) async {
                      if (await runSave(
                        context,
                        () => backend.update(
                          'avatar_parts',
                          {'id': r['id']},
                          {'enabled': v},
                        ),
                      )) {
                        reload();
                      }
                    },
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _edit(
    BuildContext context,
    DbRow? row,
    List<DbRow> rows,
    VoidCallback reload,
  ) async {
    final backend = context.backend;
    final values = await showDialog<DbRow>(
      context: context,
      builder: (_) => _PartDialog(kind: _kind, row: row),
    );
    if (values == null || !context.mounted) return;
    final ok = await runSave(
      context,
      () => row == null
          ? backend.insert('avatar_parts', {
              ...values,
              'kind': _kind,
              'sort':
                  rows.fold<int>(
                    0,
                    (m, r) => (r['sort'] as int) > m ? r['sort'] as int : m,
                  ) +
                  10,
            })
          : backend.update('avatar_parts', {'id': row['id']}, values),
    );
    if (ok) reload();
  }
}

class _PartDialog extends StatefulWidget {
  const _PartDialog({required this.kind, this.row});

  final String kind;
  final DbRow? row;

  @override
  State<_PartDialog> createState() => _PartDialogState();
}

class _PartDialogState extends State<_PartDialog> {
  static final _keyPattern = RegExp(r'^[a-z0-9_]+$');

  late final _key = TextEditingController(
    text: widget.row?['key'] as String? ?? '',
  );
  late final _name = TextEditingController(text: arText(widget.row?['name']));
  late final Map<String, dynamic> _data = {
    ...((widget.row?['data'] as Map?)?.cast<String, dynamic>() ?? const {}),
  };
  late final _svg = TextEditingController(text: _data['svg'] as String? ?? '');
  late bool _gold = widget.row?['gold'] == true;
  bool _invalid = false;

  @override
  void dispose() {
    _key.dispose();
    _name.dispose();
    _svg.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final isColor = widget.kind == 'color';
    return AlertDialog(
      title: Text(widget.row == null ? l10n.partAdd : l10n.partEdit),
      content: SizedBox(
        width: 560,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Directionality(
                textDirection: TextDirection.ltr,
                child: TextField(
                  controller: _key,
                  enabled: widget.row == null,
                  decoration: InputDecoration(
                    labelText: l10n.partKey,
                    helperText: l10n.partKeyHelp,
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              TextField(
                controller: _name,
                decoration: InputDecoration(labelText: l10n.nameAr),
              ),
              const SizedBox(height: AppSpacing.md),
              if (isColor)
                Wrap(
                  spacing: AppSpacing.md,
                  runSpacing: AppSpacing.md,
                  children: [
                    for (final (k, label) in [
                      ('main', l10n.partColorMain),
                      ('light', l10n.partColorLight),
                      ('dark', l10n.partColorDark),
                    ])
                      SizedBox(
                        width: 240,
                        child: ColorField(
                          label: label,
                          value: _data[k] as String?,
                          onChanged: (v) {
                            if (identical(v, invalid) || v == '') {
                              _invalid = true;
                            } else {
                              _invalid = false;
                              _data[k] = v;
                            }
                          },
                        ),
                      ),
                  ],
                )
              else
                Directionality(
                  textDirection: TextDirection.ltr,
                  child: TextField(
                    controller: _svg,
                    minLines: 3,
                    maxLines: 8,
                    decoration: InputDecoration(
                      labelText: l10n.partDrawing,
                      helperText: l10n.partDrawingHelp,
                    ),
                  ),
                ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(l10n.partGold),
                subtitle: Text(l10n.partGoldHelp),
                value: _gold,
                onChanged: (v) => setState(() => _gold = v),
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
            final key = _key.text.trim();
            final missingColor =
                isColor &&
                !['main', 'light', 'dark'].every((k) => _data[k] is String);
            if (!_keyPattern.hasMatch(key) ||
                _name.text.trim().isEmpty ||
                _invalid ||
                missingColor) {
              showErrorSnack(context, UserMessage(l10n.fixInvalidFields));
              return;
            }
            if (!isColor) _data['svg'] = _svg.text.trim();
            Navigator.pop(context, <String, dynamic>{
              if (widget.row == null) 'key': key,
              'name': withAr(widget.row?['name'], _name.text.trim()),
              'data': _data,
              'gold': _gold,
            });
          },
          child: Text(l10n.save),
        ),
      ],
    );
  }
}
