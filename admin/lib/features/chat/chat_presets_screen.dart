import 'package:brand/brand.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/admin_scope.dart';
import '../../backend/admin_backend.dart';
import '../../ui/common.dart';

/// Room chat texts. Exclusive ones are for tiers with exclusive_chat (gold).
class ChatPresetsScreen extends StatelessWidget {
  const ChatPresetsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final backend = context.backend;
    return AsyncLoader<List<DbRow>>(
      load: () =>
          backend.fetch('chat_presets', orderBy: const [OrderBy('sort')]),
      builder: (context, rows, reload) => ListView(
        padding: const EdgeInsets.only(bottom: AppSpacing.xxl),
        children: [
          PageHeader(
            title: l10n.sectionChatPresets,
            subtitle: l10n.chatPresetsSubtitle,
            actions: [
              FilledButton.icon(
                onPressed: () => _edit(context, null, rows, reload),
                icon: const Icon(Icons.add),
                label: Text(l10n.presetAdd),
              ),
            ],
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
                  leading: Icon(
                    r['exclusive'] == true
                        ? Icons.workspace_premium
                        : Icons.chat_bubble_outline,
                  ),
                  title: Text(arText(r['text'])),
                  subtitle: Text(
                    [
                      if (r['exclusive'] == true) l10n.presetExclusive,
                      r['enabled'] == true ? l10n.enabled : l10n.disabled,
                    ].join(' · '),
                  ),
                  onTap: () => _edit(context, r, rows, reload),
                  trailing: IconButton(
                    tooltip: l10n.delete,
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () async {
                      final yes = await confirmAction(
                        context,
                        title: l10n.presetDeleteTitle,
                        body: arText(r['text']),
                        destructive: true,
                      );
                      if (!yes || !context.mounted) return;
                      if (await runSave(
                        context,
                        () => backend.remove('chat_presets', {'id': r['id']}),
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
    final result = await showDialog<(String, bool, bool)>(
      context: context,
      builder: (_) => _PresetDialog(row: row),
    );
    if (result == null || !context.mounted) return;
    final (text, exclusive, enabled) = result;
    final values = {
      'text': withAr(row?['text'], text),
      'exclusive': exclusive,
      'enabled': enabled,
    };
    final ok = await runSave(
      context,
      () => row == null
          ? backend.insert('chat_presets', {
              ...values,
              'sort':
                  rows.fold<int>(
                    0,
                    (m, r) => (r['sort'] as int) > m ? r['sort'] as int : m,
                  ) +
                  10,
            })
          : backend.update('chat_presets', {'id': row['id']}, values),
    );
    if (ok) reload();
  }
}

class _PresetDialog extends StatefulWidget {
  const _PresetDialog({this.row});

  final DbRow? row;

  @override
  State<_PresetDialog> createState() => _PresetDialogState();
}

class _PresetDialogState extends State<_PresetDialog> {
  late final _text = TextEditingController(text: arText(widget.row?['text']));
  late bool _exclusive = widget.row?['exclusive'] == true;
  late bool _enabled = widget.row?['enabled'] as bool? ?? true;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      title: Text(widget.row == null ? l10n.presetAdd : l10n.presetEdit),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _text,
              autofocus: true,
              decoration: InputDecoration(labelText: l10n.presetText),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(l10n.presetExclusive),
              subtitle: Text(l10n.presetExclusiveHelp),
              value: _exclusive,
              onChanged: (v) => setState(() => _exclusive = v),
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
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          onPressed: () {
            if (_text.text.trim().isEmpty) return;
            Navigator.pop(context, (_text.text.trim(), _exclusive, _enabled));
          },
          child: Text(l10n.save),
        ),
      ],
    );
  }
}
