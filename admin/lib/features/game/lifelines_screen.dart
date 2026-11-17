import 'package:brand/brand.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/admin_scope.dart';
import '../../backend/admin_backend.dart';
import '../../ui/common.dart';
import 'catalog_card.dart';

/// Lifelines: name, description, uses, numbers, and which formats they work with.
class LifelinesScreen extends StatelessWidget {
  const LifelinesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final backend = context.backend;
    return AsyncLoader<(List<DbRow>, List<DbRow>, List<DbRow>)>(
      load: () async => (
        await backend.fetch('lifelines', orderBy: const [OrderBy('sort')]),
        await backend.fetch(
          'question_formats',
          orderBy: const [OrderBy('sort')],
        ),
        await backend.fetch('lifeline_formats'),
      ),
      builder: (context, data, reload) {
        final (lifelines, formats, links) = data;
        return ListView(
          padding: const EdgeInsets.only(bottom: AppSpacing.xxl),
          children: [
            PageHeader(
              title: l10n.sectionLifelines,
              subtitle: l10n.lifelinesSubtitle,
            ),
            for (final l in lifelines)
              CatalogCard(
                key: ValueKey(l['key']),
                table: 'lifelines',
                row: l,
                withDescription: true,
                numberFields: {'uses_per_match': l10n.usesPerMatch},
                boolFields: {'affects_others': l10n.affectsOthers},
                onSaved: reload,
                footer: _FormatChips(
                  lifelineKey: l['key'] as String,
                  formats: formats,
                  linked: {
                    for (final link in links)
                      if (link['lifeline_key'] == l['key'])
                        link['format_key'] as String,
                  },
                ),
              ),
          ],
        );
      },
    );
  }
}

/// Formats a lifeline works with; each chip saves immediately.
class _FormatChips extends StatefulWidget {
  const _FormatChips({
    required this.lifelineKey,
    required this.formats,
    required this.linked,
  });

  final String lifelineKey;
  final List<DbRow> formats;
  final Set<String> linked;

  @override
  State<_FormatChips> createState() => _FormatChipsState();
}

class _FormatChipsState extends State<_FormatChips> {
  late final Set<String> _linked = Set.of(widget.linked);

  Future<void> _toggle(String format, bool on) async {
    final backend = context.backend;
    final ok = await runSave(
      context,
      () => on
          ? backend.insert('lifeline_formats', {
              'lifeline_key': widget.lifelineKey,
              'format_key': format,
            })
          : backend.remove('lifeline_formats', {
              'lifeline_key': widget.lifelineKey,
              'format_key': format,
            }),
    );
    if (ok && mounted) {
      setState(() => on ? _linked.add(format) : _linked.remove(format));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          context.l10n.worksWithFormats,
          style: Theme.of(context).textTheme.titleSmall,
        ),
        const SizedBox(height: AppSpacing.sm),
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: [
            for (final f in widget.formats)
              FilterChip(
                label: Text(arText(f['name'])),
                selected: _linked.contains(f['key']),
                onSelected: (v) => _toggle(f['key'] as String, v),
              ),
          ],
        ),
      ],
    );
  }
}
