import 'package:brand/brand.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/admin_scope.dart';
import '../../backend/admin_backend.dart';
import '../../ui/common.dart';

/// Roles are data: a name, an optional chat badge, and a set of permissions.
class RolesScreen extends StatelessWidget {
  const RolesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final backend = context.backend;
    return AsyncLoader<(List<DbRow>, List<DbRow>, List<DbRow>)>(
      load: () async => (
        await backend.fetch(
          'staff_roles',
          orderBy: const [OrderBy('created_at')],
        ),
        await backend.fetch('permissions', orderBy: const [OrderBy('sort')]),
        await backend.fetch('role_permissions'),
      ),
      builder: (context, data, reload) {
        final (roles, permissions, links) = data;
        Set<String> permsOf(DbRow role) => {
          for (final l in links)
            if (l['role_id'] == role['id']) l['permission_key'] as String,
        };
        return ListView(
          padding: const EdgeInsets.only(bottom: AppSpacing.xxl),
          children: [
            PageHeader(
              title: l10n.sectionRoles,
              subtitle: l10n.rolesSubtitle,
              actions: [
                FilledButton.icon(
                  onPressed: () =>
                      _edit(context, null, const {}, permissions, reload),
                  icon: const Icon(Icons.add),
                  label: Text(l10n.roleAdd),
                ),
              ],
            ),
            if (roles.isEmpty)
              SizedBox(
                height: 240,
                child: EmptyState(message: l10n.rolesEmpty, icon: Icons.badge),
              ),
            for (final r in roles)
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.xl,
                  0,
                  AppSpacing.xl,
                  AppSpacing.sm,
                ),
                child: Card(
                  child: ListTile(
                    leading: const Icon(Icons.badge),
                    title: Text(arText(r['name'])),
                    subtitle: Text(l10n.permissionsCount(permsOf(r).length)),
                    onTap: () =>
                        _edit(context, r, permsOf(r), permissions, reload),
                    trailing: IconButton(
                      tooltip: l10n.delete,
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () => _delete(context, r, reload),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  Future<void> _delete(
    BuildContext context,
    DbRow role,
    VoidCallback reload,
  ) async {
    final l10n = context.l10n;
    final yes = await confirmAction(
      context,
      title: l10n.roleDeleteTitle,
      body: l10n.roleDeleteBody(arText(role['name'])),
      destructive: true,
    );
    if (!yes || !context.mounted) return;
    final ok = await runSave(
      context,
      () => context.backend.remove('staff_roles', {'id': role['id']}),
    );
    if (ok) reload();
  }

  Future<void> _edit(
    BuildContext context,
    DbRow? role,
    Set<String> current,
    List<DbRow> permissions,
    VoidCallback reload,
  ) async {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final backend = context.backend;
    final name = TextEditingController(text: arText(role?['name']));
    final desc = TextEditingController(text: arText(role?['description']));
    final badge = TextEditingController(text: arText(role?['badge']));
    var showBadge = role?['show_badge'] == true;
    final chosen = Set.of(current);

    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setLocal) => AlertDialog(
          title: Text(role == null ? l10n.roleAdd : l10n.roleEdit),
          content: SizedBox(
            width: 520,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: name,
                    decoration: InputDecoration(labelText: l10n.nameAr),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  TextField(
                    controller: desc,
                    decoration: InputDecoration(labelText: l10n.descriptionAr),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(l10n.showBadge),
                    value: showBadge,
                    onChanged: (v) => setLocal(() => showBadge = v),
                  ),
                  if (showBadge)
                    TextField(
                      controller: badge,
                      decoration: InputDecoration(labelText: l10n.badgeAr),
                    ),
                  const SizedBox(height: AppSpacing.lg),
                  Text(l10n.permissions, style: theme.textTheme.titleSmall),
                  for (final p in permissions)
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      value: chosen.contains(p['key']),
                      onChanged: (v) => setLocal(
                        () => v == true
                            ? chosen.add(p['key'] as String)
                            : chosen.remove(p['key']),
                      ),
                      title: Text(arText(p['description'])),
                      subtitle: p['owner_default'] == true
                          ? Text(
                              l10n.ownerDefaultPermission,
                              style: TextStyle(color: theme.colorScheme.error),
                            )
                          : null,
                    ),
                ],
              ),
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
    if (name.text.trim().isEmpty) {
      showErrorSnack(context, BackendFailure(l10n.fixInvalidFields));
      return;
    }
    final values = {
      'name': withAr(role?['name'], name.text.trim()),
      'description': withAr(role?['description'], desc.text.trim()),
      'show_badge': showBadge,
      'badge': withAr(role?['badge'], badge.text.trim()),
    };
    final saved = await runSave(context, () async {
      final id = role == null
          ? (await backend.insert('staff_roles', values))['id']
          : role['id'];
      if (role != null) {
        await backend.update('staff_roles', {'id': id}, values);
      }
      for (final p in chosen.difference(current)) {
        await backend.insert('role_permissions', {
          'role_id': id,
          'permission_key': p,
        });
      }
      for (final p in current.difference(chosen)) {
        await backend.remove('role_permissions', {
          'role_id': id,
          'permission_key': p,
        });
      }
    });
    if (saved) reload();
  }
}
