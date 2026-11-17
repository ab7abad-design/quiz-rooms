import 'package:brand/brand.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/admin_scope.dart';
import '../../backend/admin_backend.dart';
import '../../ui/common.dart';
import '../../ui/users.dart';

/// Who holds which role (and, for the owner, who the owners are).
class MembersScreen extends StatelessWidget {
  const MembersScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scope = context.scope;
    final backend = scope.backend;
    return AsyncLoader<_MembersData>(
      load: () => _MembersData.load(backend, withOwners: scope.isOwner),
      builder: (context, data, reload) => ListView(
        padding: const EdgeInsets.only(bottom: AppSpacing.xxl),
        children: [
          PageHeader(
            title: l10n.sectionMembers,
            subtitle: l10n.membersSubtitle,
            actions: [
              FilledButton.icon(
                onPressed: data.roles.isEmpty
                    ? null
                    : () => _assign(context, data.roles, reload),
                icon: const Icon(Icons.person_add),
                label: Text(l10n.memberAdd),
              ),
            ],
          ),
          if (data.roles.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
              child: Text(l10n.createRoleFirst),
            ),
          if (data.members.isEmpty && data.roles.isNotEmpty)
            SizedBox(
              height: 200,
              child: EmptyState(message: l10n.membersEmpty, icon: Icons.groups),
            ),
          for (final m in data.members)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.xl,
                0,
                AppSpacing.xl,
                AppSpacing.sm,
              ),
              child: Card(
                child: ListTile(
                  leading: const Icon(Icons.person),
                  title: Text(
                    data.labels[m['user_id']] ?? m['user_id'] as String,
                  ),
                  subtitle: Text(arText(data.roleName(m['role_id']))),
                  trailing: IconButton(
                    tooltip: l10n.revoke,
                    icon: const Icon(Icons.person_remove),
                    onPressed: () => _revoke(context, m, data, reload),
                  ),
                ),
              ),
            ),
          if (scope.isOwner) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.xl,
                AppSpacing.xl,
                AppSpacing.xl,
                AppSpacing.sm,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      l10n.ownersTitle,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => _addOwner(context, reload),
                    icon: const Icon(Icons.add_moderator),
                    label: Text(l10n.ownerAdd),
                  ),
                ],
              ),
            ),
            for (final o in data.owners)
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.xl,
                  0,
                  AppSpacing.xl,
                  AppSpacing.sm,
                ),
                child: Card(
                  child: ListTile(
                    leading: const Icon(Icons.shield),
                    title: Text(
                      data.labels[o['user_id']] ?? o['user_id'] as String,
                    ),
                    trailing: IconButton(
                      tooltip: l10n.ownerRemove,
                      icon: const Icon(Icons.remove_moderator),
                      onPressed: () => _removeOwner(context, o, data, reload),
                    ),
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }

  Future<void> _assign(
    BuildContext context,
    List<DbRow> roles,
    VoidCallback reload,
  ) async {
    final l10n = context.l10n;
    final backend = context.backend;
    DbRow? user;
    String? roleId = roles.first['id'] as String;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setLocal) => AlertDialog(
          title: Text(l10n.memberAdd),
          content: SizedBox(
            width: 480,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (user == null)
                    UserPicker(
                      backend: backend,
                      onPicked: (u) => setLocal(() => user = u),
                    )
                  else
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.person),
                      title: Text(userLabel(user!)),
                      trailing: TextButton(
                        onPressed: () => setLocal(() => user = null),
                        child: Text(l10n.changeUser),
                      ),
                    ),
                  const SizedBox(height: AppSpacing.md),
                  DropdownButtonFormField<String>(
                    isExpanded: true,
                    initialValue: roleId,
                    decoration: InputDecoration(labelText: l10n.role),
                    items: [
                      for (final r in roles)
                        DropdownMenuItem(
                          value: r['id'] as String,
                          child: Text(arText(r['name'])),
                        ),
                    ],
                    onChanged: (v) => setLocal(() => roleId = v),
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
              onPressed: user == null
                  ? null
                  : () => Navigator.pop(context, true),
              child: Text(l10n.assign),
            ),
          ],
        ),
      ),
    );
    if (ok != true || user == null || roleId == null || !context.mounted) {
      return;
    }
    final saved = await runSave(
      context,
      () => backend.insert('staff_members', {
        'user_id': user!['id'],
        'role_id': roleId,
      }),
    );
    if (saved) reload();
  }

  Future<void> _revoke(
    BuildContext context,
    DbRow member,
    _MembersData data,
    VoidCallback reload,
  ) async {
    final l10n = context.l10n;
    final yes = await confirmAction(
      context,
      title: l10n.memberRevokeTitle,
      body: l10n.memberRevokeBody(
        data.labels[member['user_id']] ?? '',
        arText(data.roleName(member['role_id'])),
      ),
      destructive: true,
    );
    if (!yes || !context.mounted) return;
    final saved = await runSave(
      context,
      () => context.backend.update(
        'staff_members',
        {'id': member['id']},
        {'revoked_at': DateTime.now().toUtc().toIso8601String()},
      ),
    );
    if (saved) reload();
  }

  Future<void> _addOwner(BuildContext context, VoidCallback reload) async {
    final l10n = context.l10n;
    final backend = context.backend;
    final user = await showDialog<DbRow>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.ownerAdd),
        content: SizedBox(
          width: 480,
          child: SingleChildScrollView(
            child: UserPicker(
              backend: backend,
              onPicked: (u) => Navigator.pop(context, u),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(l10n.cancel),
          ),
        ],
      ),
    );
    if (user == null || !context.mounted) return;
    final yes = await confirmAction(
      context,
      title: l10n.ownerAdd,
      body: l10n.ownerAddConfirm(userLabel(user)),
    );
    if (!yes || !context.mounted) return;
    final saved = await runSave(
      context,
      () => backend.insert('app_owners', {'user_id': user['id']}),
    );
    if (saved) reload();
  }

  Future<void> _removeOwner(
    BuildContext context,
    DbRow owner,
    _MembersData data,
    VoidCallback reload,
  ) async {
    final l10n = context.l10n;
    final yes = await confirmAction(
      context,
      title: l10n.ownerRemove,
      body: l10n.ownerRemoveConfirm(data.labels[owner['user_id']] ?? ''),
      destructive: true,
    );
    if (!yes || !context.mounted) return;
    final saved = await runSave(
      context,
      () => context.backend.remove('app_owners', {'user_id': owner['user_id']}),
    );
    if (saved) reload();
  }
}

class _MembersData {
  _MembersData(this.roles, this.members, this.owners, this.labels);

  final List<DbRow> roles;
  final List<DbRow> members;
  final List<DbRow> owners;
  final Map<String, String> labels;

  Object? roleName(Object? roleId) =>
      roles.where((r) => r['id'] == roleId).firstOrNull?['name'];

  static Future<_MembersData> load(
    AdminBackend b, {
    required bool withOwners,
  }) async {
    final roles = await b.fetch(
      'staff_roles',
      orderBy: const [OrderBy('created_at')],
    );
    final members = await b.fetch(
      'staff_members',
      where: const {'revoked_at': null},
      orderBy: const [OrderBy('assigned_at', ascending: false)],
    );
    final owners = withOwners ? await b.fetch('app_owners') : const <DbRow>[];
    final labels = await fetchUserLabels(b, [
      for (final m in members) m['user_id'] as String?,
      for (final o in owners) o['user_id'] as String?,
    ]);
    return _MembersData(roles, members, owners, labels);
  }
}
