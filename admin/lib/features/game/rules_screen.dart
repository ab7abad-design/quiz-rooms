import 'package:brand/brand.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/admin_scope.dart';
import '../../backend/admin_backend.dart';
import '../../ui/common.dart';
import 'catalog_card.dart';
import 'top_ten_by_mode.dart';

/// Question formats, scoring types, add-ons and which go together.
class RulesScreen extends StatelessWidget {
  const RulesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return DefaultTabController(
      length: 5,
      child: Column(
        children: [
          TabBar(
            isScrollable: true,
            tabs: [
              Tab(text: l10n.kindFormats),
              Tab(text: l10n.kindScoring),
              Tab(text: l10n.kindAddons),
              Tab(text: l10n.compatibility),
              Tab(text: l10n.tabTopTenByMode),
            ],
          ),
          Expanded(
            child: TabBarView(
              children: [
                _CatalogList(
                  table: 'question_formats',
                  subtitle: l10n.formatsSubtitle,
                ),
                _CatalogList(
                  table: 'scoring_types',
                  subtitle: l10n.scoringSubtitle,
                ),
                _CatalogList(
                  table: 'rule_addons',
                  subtitle: l10n.addonsSubtitle,
                  numberFields: {'draw_chance': l10n.drawChance},
                ),
                const _CompatibilityMatrix(),
                const TopTenByMode(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CatalogList extends StatelessWidget {
  const _CatalogList({
    required this.table,
    required this.subtitle,
    this.numberFields = const {},
  });

  final String table;
  final String subtitle;
  final Map<String, String> numberFields;

  @override
  Widget build(BuildContext context) {
    final backend = context.backend;
    return AsyncLoader<List<DbRow>>(
      load: () => backend.fetch(table, orderBy: const [OrderBy('sort')]),
      builder: (context, rows, reload) => ListView(
        padding: const EdgeInsets.only(bottom: AppSpacing.xxl),
        children: [
          Padding(
            padding: const EdgeInsets.all(AppSpacing.xl),
            child: Text(
              subtitle,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ),
          for (final r in rows)
            CatalogCard(
              key: ValueKey(r['key']),
              table: table,
              row: r,
              numberFields: numberFields,
              onSaved: reload,
            ),
        ],
      ),
    );
  }
}

class _CompatibilityMatrix extends StatelessWidget {
  const _CompatibilityMatrix();

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final backend = context.backend;
    return AsyncLoader<(List<DbRow>, List<DbRow>, List<DbRow>, List<DbRow>)>(
      load: () async => (
        await backend.fetch(
          'question_formats',
          orderBy: const [OrderBy('sort')],
        ),
        await backend.fetch('scoring_types', orderBy: const [OrderBy('sort')]),
        await backend.fetch('rule_addons', orderBy: const [OrderBy('sort')]),
        await backend.fetch('rule_compatibility'),
      ),
      builder: (context, data, reload) {
        final (formats, scoring, addons, compat) = data;
        final columns = [
          for (final s in scoring) ('scoring', s),
          for (final a in addons) ('addon', a),
        ];
        DbRow? cell(String format, String kind, String key) => compat
            .where(
              (c) =>
                  c['format_key'] == format &&
                  c['component_kind'] == kind &&
                  c['component_key'] == key,
            )
            .firstOrNull;
        return ListView(
          padding: const EdgeInsets.all(AppSpacing.xl),
          children: [
            Text(
              l10n.compatibilitySubtitle,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: AppSpacing.lg),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(
                columns: [
                  DataColumn(label: Text(l10n.kindFormats)),
                  for (final (_, c) in columns)
                    DataColumn(label: Text(arText(c['name']))),
                ],
                rows: [
                  for (final f in formats)
                    DataRow(
                      cells: [
                        DataCell(Text(arText(f['name']))),
                        for (final (kind, c) in columns)
                          DataCell(
                            Builder(
                              builder: (context) {
                                final row = cell(
                                  f['key'] as String,
                                  kind,
                                  c['key'] as String,
                                );
                                final note = arText(row?['note']);
                                final box = Checkbox(
                                  value: row?['allowed'] == true,
                                  onChanged: (v) async {
                                    final ok = await runSave(
                                      context,
                                      () => backend.upsert(
                                        'rule_compatibility',
                                        [
                                          {
                                            'format_key': f['key'],
                                            'component_kind': kind,
                                            'component_key': c['key'],
                                            'allowed': v,
                                          },
                                        ],
                                        onConflict: 'format_key,component_kind,component_key',
                                      ),
                                    );
                                    if (ok) reload();
                                  },
                                );
                                return note.isEmpty
                                    ? box
                                    : Tooltip(message: note, child: box);
                              },
                            ),
                          ),
                      ],
                    ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}
