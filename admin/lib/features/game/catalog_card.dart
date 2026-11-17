import 'package:brand/brand.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/admin_scope.dart';
import '../../backend/admin_backend.dart';
import '../../ui/common.dart';
import '../../ui/value_fields.dart';

/// Edits one row of a "catalog" table keyed by `key` (question formats,
/// scoring types, add-ons, lifelines): Arabic name, optional description,
/// on/off, order, numeric fields and its params object.
class CatalogCard extends StatefulWidget {
  const CatalogCard({
    super.key,
    required this.table,
    required this.row,
    required this.onSaved,
    this.withDescription = false,
    this.numberFields = const {},
    this.boolFields = const {},
    this.footer,
  });

  final String table;
  final DbRow row;
  final VoidCallback onSaved;
  final bool withDescription;

  /// Extra numeric columns: column -> label.
  final Map<String, String> numberFields;

  /// Extra on/off columns: column -> label.
  final Map<String, String> boolFields;

  /// Extra content under the params (e.g. a lifeline's formats).
  final Widget? footer;

  @override
  State<CatalogCard> createState() => _CatalogCardState();
}

class _CatalogCardState extends State<CatalogCard> {
  late final _name = TextEditingController(text: arText(widget.row['name']));
  late final _desc = TextEditingController(
    text: arText(widget.row['description']),
  );
  late final _sort = TextEditingController(text: '${widget.row['sort']}');
  late final Map<String, Object?> _numbers = {
    for (final k in widget.numberFields.keys) k: widget.row[k],
  };
  late final Map<String, bool> _bools = {
    for (final k in widget.boolFields.keys) k: widget.row[k] == true,
  };
  late bool _enabled = widget.row['enabled'] == true;
  late Map<String, dynamic>? _params =
      (widget.row['params'] as Map?)?.cast<String, dynamic>() ?? {};

  @override
  void dispose() {
    _name.dispose();
    _desc.dispose();
    _sort.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final l10n = context.l10n;
    final sort = int.tryParse(_sort.text.trim());
    final badNumber = _numbers.values.any((v) => identical(v, invalid));
    if (_name.text.trim().isEmpty ||
        sort == null ||
        _params == null ||
        badNumber) {
      showErrorSnack(context, BackendFailure(l10n.fixInvalidFields));
      return;
    }
    final ok = await runSave(
      context,
      () => context.backend.update(
        widget.table,
        {'key': widget.row['key']},
        {
          'name': withAr(widget.row['name'], _name.text.trim()),
          if (widget.withDescription)
            'description': withAr(widget.row['description'], _desc.text.trim()),
          'enabled': _enabled,
          'sort': sort,
          'params': _params,
          ..._numbers,
          ..._bools,
        },
      ),
    );
    if (ok) widget.onSaved();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.xl,
        0,
        AppSpacing.xl,
        AppSpacing.md,
      ),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          arText(widget.row['name']),
                          style: theme.textTheme.titleMedium,
                        ),
                        KeyLabel(widget.row['key'] as String),
                      ],
                    ),
                  ),
                  Text(_enabled ? l10n.enabled : l10n.disabled),
                  Switch(
                    value: _enabled,
                    onChanged: (v) => setState(() => _enabled = v),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              Wrap(
                spacing: AppSpacing.lg,
                runSpacing: AppSpacing.md,
                children: [
                  SizedBox(
                    width: 240,
                    child: TextField(
                      controller: _name,
                      decoration: InputDecoration(labelText: l10n.nameAr),
                    ),
                  ),
                  if (widget.withDescription)
                    SizedBox(
                      width: 380,
                      child: TextField(
                        controller: _desc,
                        decoration: InputDecoration(
                          labelText: l10n.descriptionAr,
                        ),
                      ),
                    ),
                  SizedBox(
                    width: 100,
                    child: Directionality(
                      textDirection: TextDirection.ltr,
                      child: TextField(
                        controller: _sort,
                        decoration: InputDecoration(labelText: l10n.sortOrder),
                      ),
                    ),
                  ),
                  for (final e in widget.numberFields.entries)
                    SizedBox(
                      width: 160,
                      child: ValueEditor(
                        value: widget.row[e.key],
                        kind: inferKind(widget.row[e.key]) == ValueKind.int
                            ? ValueKind.int
                            : ValueKind.number,
                        label: e.value,
                        onChanged: (v) => _numbers[e.key] = v,
                      ),
                    ),
                ],
              ),
              for (final e in widget.boolFields.entries)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(e.value),
                  value: _bools[e.key]!,
                  onChanged: (v) => setState(() => _bools[e.key] = v),
                ),
              const SizedBox(height: AppSpacing.md),
              Text(l10n.params, style: theme.textTheme.titleSmall),
              const SizedBox(height: AppSpacing.sm),
              ParamsEditor(
                params:
                    (widget.row['params'] as Map?)?.cast<String, dynamic>() ??
                    {},
                onChanged: (p) => _params = p,
              ),
              if (widget.footer != null) ...[
                const SizedBox(height: AppSpacing.md),
                widget.footer!,
              ],
              const SizedBox(height: AppSpacing.md),
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: FilledButton(onPressed: _save, child: Text(l10n.save)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
