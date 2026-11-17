import 'package:brand/brand.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/admin_scope.dart';
import '../../backend/admin_backend.dart';
import '../../ui/common.dart';
import 'mode_editor.dart';

/// Game modes: list, turn on/off, create, and open one to edit.
class ModesScreen extends StatefulWidget {
  const ModesScreen({super.key});

  @override
  State<ModesScreen> createState() => _ModesScreenState();
}

class _ModesScreenState extends State<ModesScreen> {
  String? _openId;

  Future<void> _create(BuildContext context, VoidCallback reload) async {
    final l10n = context.l10n;
    final backend = context.backend;
    final keyCtl = TextEditingController();
    final nameCtl = TextEditingController();
    final keyPattern = RegExp(r'^[a-z][a-z0-9_]*$');
    String? keyError;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setLocal) => AlertDialog(
          title: Text(l10n.modeCreate),
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameCtl,
                  decoration: InputDecoration(labelText: l10n.nameAr),
                ),
                const SizedBox(height: AppSpacing.md),
                Directionality(
                  textDirection: TextDirection.ltr,
                  child: TextField(
                    controller: keyCtl,
                    decoration: InputDecoration(
                      labelText: l10n.key,
                      helperText: l10n.keyHelp,
                      errorText: keyError,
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
              onPressed: () {
                if (!keyPattern.hasMatch(keyCtl.text.trim()) ||
                    nameCtl.text.trim().isEmpty) {
                  setLocal(() => keyError = l10n.keyInvalid);
                  return;
                }
                Navigator.pop(context, true);
              },
              child: Text(l10n.create),
            ),
          ],
        ),
      ),
    );
    if (ok != true || !context.mounted) return;
    DbRow? created;
    final saved = await runSave(context, () async {
      created = await backend.insert('game_modes', {
        'key': keyCtl.text.trim(),
        'name': {'ar': nameCtl.text.trim()},
        'delivery': 'all',
        'team_delivery': 'all',
        'rule_mode': 'random_draw',
        'enabled': false,
      });
    });
    if (saved) {
      reload();
      setState(() => _openId = created?['id'] as String?);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final backend = context.backend;
    final open = _openId;
    if (open != null) {
      return ModeEditor(
        modeId: open,
        onClose: () => setState(() => _openId = null),
      );
    }
    return AsyncLoader<List<DbRow>>(
      load: () => backend.fetch('game_modes', orderBy: const [OrderBy('sort')]),
      builder: (context, modes, reload) => ListView(
        padding: const EdgeInsets.only(bottom: AppSpacing.xxl),
        children: [
          PageHeader(
            title: l10n.sectionModes,
            subtitle: l10n.modesSubtitle,
            actions: [
              FilledButton.icon(
                onPressed: () => _create(context, reload),
                icon: const Icon(Icons.add),
                label: Text(l10n.modeCreate),
              ),
            ],
          ),
          for (final m in modes)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.xl,
                0,
                AppSpacing.xl,
                AppSpacing.md,
              ),
              child: Card(
                child: ListTile(
                  contentPadding: const EdgeInsetsDirectional.symmetric(
                    horizontal: AppSpacing.lg,
                    vertical: AppSpacing.sm,
                  ),
                  leading: const Icon(Icons.sports_esports),
                  title: Text(arText(m['name'])),
                  subtitle: Text(arText(m['description'])),
                  onTap: () => setState(() => _openId = m['id'] as String),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(m['enabled'] == true ? l10n.enabled : l10n.disabled),
                      const SizedBox(width: AppSpacing.sm),
                      Switch(
                        value: m['enabled'] == true,
                        onChanged: (v) async {
                          final ok = await runSave(
                            context,
                            () => backend.update(
                              'game_modes',
                              {'id': m['id']},
                              {'enabled': v},
                            ),
                          );
                          if (ok) reload();
                        },
                      ),
                      // Mirrors automatically in RTL (points to the end).
                      const Icon(Icons.chevron_right),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
