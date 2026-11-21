import 'package:brand/brand.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/admin_scope.dart';
import '../../backend/admin_backend.dart';
import '../../ui/common.dart';
import '../../ui/value_fields.dart';

/// Every word the app shows, in one place. Search, edit, add, delete.
class TextsScreen extends StatefulWidget {
  const TextsScreen({super.key});

  static const String locale = 'ar';
  static final RegExp keyPattern = RegExp(r'^[a-z0-9_]+(\.[a-z0-9_]+)+$');

  @override
  State<TextsScreen> createState() => _TextsScreenState();
}

class _TextsScreenState extends State<TextsScreen> {
  String _query = '';

  Future<void> _edit(
    BuildContext context,
    DbRow? row,
    VoidCallback reload,
  ) async {
    final l10n = context.l10n;
    final backend = context.backend;
    final keyCtl = TextEditingController(text: row?['key'] as String? ?? '');
    final valueCtl = TextEditingController(
      text: row?['value'] as String? ?? '',
    );
    final noteCtl = TextEditingController(text: row?['note'] as String? ?? '');
    String? keyError;
    Object? color = row?['color'] as String?;
    var hidden = row?['hidden'] == true;
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setLocal) => AlertDialog(
          title: Text(row == null ? l10n.textAdd : l10n.textEdit),
          content: SizedBox(
            width: 520,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Directionality(
                  textDirection: TextDirection.ltr,
                  child: TextField(
                    controller: keyCtl,
                    enabled: row == null,
                    decoration: InputDecoration(
                      labelText: l10n.textKey,
                      helperText: l10n.textKeyHelp,
                      errorText: keyError,
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                TextField(
                  controller: valueCtl,
                  minLines: 2,
                  maxLines: 6,
                  decoration: InputDecoration(
                    labelText: l10n.textValue,
                    helperText: l10n.textPlaceholdersHelp,
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                TextField(
                  controller: noteCtl,
                  decoration: InputDecoration(labelText: l10n.textNote),
                ),
                const SizedBox(height: AppSpacing.md),
                ColorField(
                  label: l10n.textColor,
                  value: color as String?,
                  onChanged: (v) => color = v,
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(l10n.textHidden),
                  value: hidden,
                  onChanged: (v) => setLocal(() => hidden = v),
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
              onPressed: () {
                if (identical(color, invalid)) return;
                if (!TextsScreen.keyPattern.hasMatch(keyCtl.text.trim())) {
                  setLocal(() => keyError = l10n.textKeyInvalid);
                  return;
                }
                Navigator.pop(context, true);
              },
              child: Text(l10n.save),
            ),
          ],
        ),
      ),
    );
    if (saved != true || !context.mounted) return;
    final values = {
      'value': valueCtl.text,
      'note': noteCtl.text.trim().isEmpty ? null : noteCtl.text.trim(),
      'color': (color as String?)?.isEmpty ?? true ? null : color,
      'hidden': hidden,
    };
    final ok = await runSave(
      context,
      () => row == null
          ? backend.insert('ui_texts', {
              'key': keyCtl.text.trim(),
              'locale': TextsScreen.locale,
              ...values,
            })
          : backend.update('ui_texts', {
              'key': row['key'],
              'locale': TextsScreen.locale,
            }, values),
    );
    if (ok) reload();
  }

  Future<void> _delete(
    BuildContext context,
    DbRow row,
    VoidCallback reload,
  ) async {
    final l10n = context.l10n;
    final backend = context.backend;
    final yes = await confirmAction(
      context,
      title: l10n.textDeleteTitle,
      body: l10n.textDeleteBody(row['key'] as String),
      destructive: true,
    );
    if (!yes || !context.mounted) return;
    final ok = await runSave(
      context,
      () => backend.remove('ui_texts', {
        'key': row['key'],
        'locale': TextsScreen.locale,
      }),
    );
    if (ok) reload();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final backend = context.backend;
    return AsyncLoader<List<DbRow>>(
      load: () => backend.fetch(
        'ui_texts',
        where: const {'locale': TextsScreen.locale},
        orderBy: const [OrderBy('key')],
      ),
      builder: (context, rows, reload) {
        final q = _query.trim().toLowerCase();
        final shown = q.isEmpty
            ? rows
            : rows
                  .where(
                    (r) =>
                        (r['key'] as String).toLowerCase().contains(q) ||
                        (r['value'] as String).toLowerCase().contains(q),
                  )
                  .toList();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PageHeader(
              title: l10n.sectionTexts,
              subtitle: l10n.textsSubtitle(rows.length),
              actions: [
                FilledButton.icon(
                  onPressed: () => _edit(context, null, reload),
                  icon: const Icon(Icons.add),
                  label: Text(l10n.textAdd),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
              child: TextField(
                onChanged: (v) => setState(() => _query = v),
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.search),
                  hintText: l10n.search,
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            Expanded(
              child: shown.isEmpty
                  ? EmptyState(message: l10n.nothingFound)
                  : ListView.separated(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.xl,
                      ),
                      itemCount: shown.length,
                      separatorBuilder: (_, _) => const Divider(),
                      itemBuilder: (context, i) {
                        final r = shown[i];
                        return ListTile(
                          title: Text(
                            r['value'] as String,
                            style: r['hidden'] == true
                                ? const TextStyle(
                                    decoration: TextDecoration.lineThrough,
                                  )
                                : null,
                          ),
                          subtitle: KeyLabel(r['key'] as String),
                          leading: r['color'] == null
                              ? null
                              : CircleAvatar(
                                  radius: 8,
                                  backgroundColor: ColorField.parse(
                                    r['color'] as String?,
                                  ),
                                ),

                          onTap: () => _edit(context, r, reload),
                          trailing: IconButton(
                            tooltip: l10n.delete,
                            icon: const Icon(Icons.delete_outline),
                            onPressed: () => _delete(context, r, reload),
                          ),
                        );
                      },
                    ),
            ),
          ],
        );
      },
    );
  }
}
