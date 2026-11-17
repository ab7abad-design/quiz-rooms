import 'package:brand/brand.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/admin_scope.dart';
import '../../backend/admin_backend.dart';
import '../../ui/common.dart';
import '../../ui/value_fields.dart';

/// Account tiers and what each one may do: one column per tier, one row per
/// feature. A new feature appears in every tier with its default value.
class TiersScreen extends StatelessWidget {
  const TiersScreen({super.key});

  static final keyPattern = RegExp(r'^[a-z][a-z0-9_]*$');

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final backend = context.backend;
    return AsyncLoader<(List<DbRow>, List<DbRow>, List<DbRow>)>(
      load: () async => (
        await backend.fetch('tiers', orderBy: const [OrderBy('rank')]),
        await backend.fetch('tier_features', orderBy: const [OrderBy('sort')]),
        await backend.fetch('tier_feature_values'),
      ),
      builder: (context, data, reload) {
        final (tiers, features, values) = data;
        Object? valueOf(DbRow tier, DbRow feature) => values
            .where(
              (v) =>
                  v['tier_id'] == tier['id'] &&
                  v['feature_key'] == feature['key'],
            )
            .firstOrNull?['value'];

        return ListView(
          padding: const EdgeInsets.only(bottom: AppSpacing.xxl),
          children: [
            PageHeader(
              title: l10n.sectionTiers,
              subtitle: l10n.tiersSubtitle,
              actions: [
                OutlinedButton.icon(
                  onPressed: () => _addFeature(context, reload),
                  icon: const Icon(Icons.playlist_add),
                  label: Text(l10n.featureAdd),
                ),
                FilledButton.icon(
                  onPressed: () => _addTier(context, tiers, reload),
                  icon: const Icon(Icons.add),
                  label: Text(l10n.tierAdd),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
              child: Card(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: DataTable(
                    columns: [
                      DataColumn(label: Text(l10n.feature)),
                      for (final t in tiers)
                        DataColumn(
                          label: InkWell(
                            onTap: () => _editTier(context, t, reload),
                            child: Row(
                              children: [
                                Text(arText(t['name'])),
                                const SizedBox(width: AppSpacing.xs),
                                Icon(
                                  t['enabled'] == true
                                      ? Icons.edit_outlined
                                      : Icons.visibility_off_outlined,
                                  size: 16,
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                    rows: [
                      for (final f in features)
                        DataRow(
                          cells: [
                            DataCell(
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Text(arText(f['name'])),
                                  KeyLabel(f['key'] as String),
                                ],
                              ),
                            ),
                            for (final t in tiers)
                              _valueCell(
                                context,
                                tier: t,
                                feature: f,
                                stored: valueOf(t, f),
                                reload: reload,
                              ),
                          ],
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

  DataCell _valueCell(
    BuildContext context, {
    required DbRow tier,
    required DbRow feature,
    required Object? stored,
    required VoidCallback reload,
  }) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final isDefault = stored == null;
    final value = stored ?? feature['default_value'];
    final kind = valueKindOf(feature['value_type'] as String);
    final shown = kind == ValueKind.bool
        ? (value == true ? l10n.yes : l10n.no)
        : '$value';
    return DataCell(
      Text(
        isDefault ? l10n.defaultValue(shown) : shown,
        style: isDefault
            ? theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              )
            : null,
      ),
      showEditIcon: true,
      onTap: () async {
        Object? draft = value;
        final ok = await showDialog<bool>(
          context: context,
          builder: (context) => StatefulBuilder(
            builder: (context, setLocal) => AlertDialog(
              title: Text(
                '${arText(feature['name'])} · ${arText(tier['name'])}',
              ),
              content: SizedBox(
                width: 280,
                child: ValueEditor(
                  value: draft,
                  kind: kind,
                  onChanged: (v) => setLocal(() => draft = v),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: Text(l10n.cancel),
                ),
                FilledButton(
                  onPressed: identical(draft, invalid)
                      ? null
                      : () => Navigator.pop(context, true),
                  child: Text(l10n.save),
                ),
              ],
            ),
          ),
        );
        if (ok != true || !context.mounted) return;
        final saved = await runSave(
          context,
          () => context.backend.upsert('tier_feature_values', [
            {
              'tier_id': tier['id'],
              'feature_key': feature['key'],
              'value': draft,
            },
          ], onConflict: 'tier_id,feature_key'),
        );
        if (saved) reload();
      },
    );
  }

  Future<void> _editTier(
    BuildContext context,
    DbRow tier,
    VoidCallback reload,
  ) async {
    final l10n = context.l10n;
    final name = TextEditingController(text: arText(tier['name']));
    final badge = TextEditingController(text: arText(tier['badge']));
    final rank = TextEditingController(text: '${tier['rank']}');
    var enabled = tier['enabled'] == true;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setLocal) => AlertDialog(
          title: Text(l10n.tierEdit),
          content: SizedBox(
            width: 380,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                KeyLabel(tier['key'] as String),
                TextField(
                  controller: name,
                  decoration: InputDecoration(labelText: l10n.nameAr),
                ),
                const SizedBox(height: AppSpacing.md),
                TextField(
                  controller: badge,
                  decoration: InputDecoration(labelText: l10n.badgeAr),
                ),
                const SizedBox(height: AppSpacing.md),
                Directionality(
                  textDirection: TextDirection.ltr,
                  child: TextField(
                    controller: rank,
                    decoration: InputDecoration(
                      labelText: l10n.tierRank,
                      helperText: l10n.tierRankHelp,
                    ),
                  ),
                ),
                if (tier['default_for'] == null)
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(l10n.enabled),
                    value: enabled,
                    onChanged: (v) => setLocal(() => enabled = v),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(l10n.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(l10n.save),
            ),
          ],
        ),
      ),
    );
    if (ok != true || !context.mounted) return;
    final r = int.tryParse(rank.text.trim());
    if (r == null || name.text.trim().isEmpty) {
      showErrorSnack(context, BackendFailure(l10n.fixInvalidFields));
      return;
    }
    final saved = await runSave(
      context,
      () => context.backend.update(
        'tiers',
        {'id': tier['id']},
        {
          'name': withAr(tier['name'], name.text.trim()),
          'badge': withAr(tier['badge'], badge.text.trim()),
          'rank': r,
          'enabled': enabled,
        },
      ),
    );
    if (saved) reload();
  }

  Future<void> _addTier(
    BuildContext context,
    List<DbRow> tiers,
    VoidCallback reload,
  ) async {
    final l10n = context.l10n;
    final key = TextEditingController();
    final name = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.tierAdd),
        content: SizedBox(
          width: 380,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: name,
                decoration: InputDecoration(labelText: l10n.nameAr),
              ),
              const SizedBox(height: AppSpacing.md),
              Directionality(
                textDirection: TextDirection.ltr,
                child: TextField(
                  controller: key,
                  decoration: InputDecoration(
                    labelText: l10n.key,
                    helperText: l10n.keyHelp,
                  ),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(l10n.create),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    if (!keyPattern.hasMatch(key.text.trim()) || name.text.trim().isEmpty) {
      showErrorSnack(context, BackendFailure(l10n.keyInvalid));
      return;
    }
    final topRank = tiers.fold<int>(
      0,
      (m, t) => (t['rank'] as int) > m ? t['rank'] as int : m,
    );
    final saved = await runSave(
      context,
      () => context.backend.insert('tiers', {
        'key': key.text.trim(),
        'name': {'ar': name.text.trim()},
        'rank': topRank + 1,
      }),
    );
    if (saved) reload();
  }

  Future<void> _addFeature(BuildContext context, VoidCallback reload) async {
    final l10n = context.l10n;
    final key = TextEditingController();
    final name = TextEditingController();
    var type = 'int';
    Object? defaultValue = 0;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setLocal) => AlertDialog(
          title: Text(l10n.featureAdd),
          content: SizedBox(
            width: 380,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: name,
                  decoration: InputDecoration(labelText: l10n.nameAr),
                ),
                const SizedBox(height: AppSpacing.md),
                Directionality(
                  textDirection: TextDirection.ltr,
                  child: TextField(
                    controller: key,
                    decoration: InputDecoration(
                      labelText: l10n.key,
                      helperText: l10n.featureKeyHelp,
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                SegmentedButton<String>(
                  segments: [
                    ButtonSegment(value: 'int', label: Text(l10n.typeNumber)),
                    ButtonSegment(value: 'bool', label: Text(l10n.typeYesNo)),
                  ],
                  selected: {type},
                  onSelectionChanged: (s) => setLocal(() {
                    type = s.single;
                    defaultValue = type == 'bool' ? false : 0;
                  }),
                ),
                const SizedBox(height: AppSpacing.md),
                Row(
                  children: [
                    Text(l10n.defaultValueLabel),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: ValueEditor(
                        key: ValueKey(type),
                        value: defaultValue,
                        kind: valueKindOf(type),
                        onChanged: (v) => setLocal(() => defaultValue = v),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(l10n.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(l10n.create),
            ),
          ],
        ),
      ),
    );
    if (ok != true || !context.mounted) return;
    if (!keyPattern.hasMatch(key.text.trim()) ||
        name.text.trim().isEmpty ||
        identical(defaultValue, invalid)) {
      showErrorSnack(context, BackendFailure(l10n.keyInvalid));
      return;
    }
    final saved = await runSave(
      context,
      () => context.backend.insert('tier_features', {
        'key': key.text.trim(),
        'name': {'ar': name.text.trim()},
        'value_type': type,
        'default_value': defaultValue,
      }),
    );
    if (saved) reload();
  }
}
