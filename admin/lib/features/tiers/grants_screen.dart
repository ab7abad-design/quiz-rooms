import 'package:brand/brand.dart';
import 'package:intl/intl.dart' as intl;
import 'package:material_ui/material_ui.dart';

import '../../app/admin_scope.dart';
import '../../backend/admin_backend.dart';
import '../../ui/common.dart';
import '../../ui/users.dart';

/// Give any account any tier for N days or forever, and take it back.
class GrantsScreen extends StatefulWidget {
  const GrantsScreen({super.key});

  static const recentLimit = 50;

  @override
  State<GrantsScreen> createState() => _GrantsScreenState();
}

class _GrantsData {
  _GrantsData(this.tiers, this.grants, this.labels);

  final List<DbRow> tiers;
  final List<DbRow> grants;
  final Map<String, String> labels;
}

class _GrantsScreenState extends State<GrantsScreen> {
  DbRow? _user;
  int _version = 0;

  Future<_GrantsData> _load(AdminBackend backend) async {
    final tiers = await backend.fetch(
      'tiers',
      orderBy: const [OrderBy('rank')],
    );
    final grants = await backend.fetch(
      'tier_grants',
      where: {if (_user != null) 'user_id': _user!['id']},
      orderBy: const [OrderBy('created_at', ascending: false)],
      limit: GrantsScreen.recentLimit,
    );
    final labels = await fetchUserLabels(backend, [
      for (final g in grants) ...[
        g['user_id'] as String?,
        g['granted_by'] as String?,
      ],
    ]);
    return _GrantsData(tiers, grants, labels);
  }

  Future<void> _grant(BuildContext context, List<DbRow> tiers) async {
    final l10n = context.l10n;
    final user = _user;
    if (user == null) return;
    final grantable = [
      for (final t in tiers)
        if (t['default_for'] == null) t,
    ];
    String? tierKey = grantable.firstOrNull?['key'] as String?;
    final days = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setLocal) => AlertDialog(
          title: Text(l10n.grantTitle(userLabel(user))),
          content: SizedBox(
            width: 380,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue: tierKey,
                  decoration: InputDecoration(labelText: l10n.tier),
                  items: [
                    for (final t in grantable)
                      DropdownMenuItem(
                        value: t['key'] as String,
                        child: Text(arText(t['name'])),
                      ),
                  ],
                  onChanged: (v) => setLocal(() => tierKey = v),
                ),
                const SizedBox(height: AppSpacing.md),
                Directionality(
                  textDirection: TextDirection.ltr,
                  child: TextField(
                    controller: days,
                    decoration: InputDecoration(
                      labelText: l10n.days,
                      helperText: l10n.daysForeverHelp,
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
              child: Text(l10n.grant),
            ),
          ],
        ),
      ),
    );
    if (ok != true || !context.mounted) return;
    final d = days.text.trim().isEmpty ? null : int.tryParse(days.text.trim());
    if (tierKey == null ||
        (days.text.trim().isNotEmpty && (d == null || d <= 0))) {
      showErrorSnack(context, UserMessage(l10n.fixInvalidFields));
      return;
    }
    final saved = await runSave(
      context,
      () => context.backend.callFunction('grant_tier', {
        'target_user': user['id'],
        'tier_key': tierKey,
        'days': d,
      }),
    );
    if (saved) setState(() => _version++);
  }

  Future<void> _revoke(BuildContext context, DbRow grant) async {
    final l10n = context.l10n;
    final yes = await confirmAction(
      context,
      title: l10n.revokeTitle,
      body: l10n.revokeBody,
      destructive: true,
    );
    if (!yes || !context.mounted) return;
    final saved = await runSave(
      context,
      () => context.backend.callFunction('revoke_tier_grant', {
        'grant_id': grant['id'],
      }),
    );
    if (saved) setState(() => _version++);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final backend = context.backend;
    final dateFormat = intl.DateFormat.yMMMd('ar');
    String date(Object? iso) => iso == null
        ? l10n.forever
        : dateFormat.format(DateTime.parse(iso as String).toLocal());

    return ListView(
      padding: const EdgeInsets.only(bottom: AppSpacing.xxl),
      children: [
        PageHeader(title: l10n.sectionGrants, subtitle: l10n.grantsSubtitle),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: _user == null
                  ? UserPicker(
                      backend: backend,
                      onPicked: (u) => setState(() {
                        _user = u;
                        _version++;
                      }),
                    )
                  : Row(
                      children: [
                        const Icon(Icons.person),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(child: Text(userLabel(_user!))),
                        TextButton(
                          onPressed: () => setState(() {
                            _user = null;
                            _version++;
                          }),
                          child: Text(l10n.changeUser),
                        ),
                      ],
                    ),
            ),
          ),
        ),
        AsyncLoader<_GrantsData>(
          key: ValueKey(_version),
          load: () => _load(backend),
          builder: (context, data, reload) => Padding(
            padding: const EdgeInsets.all(AppSpacing.xl),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        _user == null ? l10n.recentGrants : l10n.userGrants,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                    if (_user != null)
                      FilledButton.icon(
                        onPressed: () => _grant(context, data.tiers),
                        icon: const Icon(Icons.card_giftcard),
                        label: Text(l10n.grant),
                      ),
                  ],
                ),
                const SizedBox(height: AppSpacing.md),
                if (data.grants.isEmpty)
                  Text(l10n.noGrants)
                else
                  for (final g in data.grants)
                    Card(
                      margin: const EdgeInsets.only(bottom: AppSpacing.sm),
                      child: ListTile(
                        title: Text(
                          '${arText(data.tiers.where((t) => t['id'] == g['tier_id']).firstOrNull?['name'])}'
                          ' · ${data.labels[g['user_id']] ?? g['user_id']}',
                        ),
                        subtitle: Text(
                          l10n.grantLine(
                            _sourceLabel(context, g['source'] as String),
                            date(g['starts_at']),
                            date(g['ends_at']),
                            g['revoked_at'] == null
                                ? ''
                                : l10n.revokedOn(date(g['revoked_at'])),
                          ),
                        ),
                        trailing: g['revoked_at'] == null
                            ? IconButton(
                                tooltip: l10n.revoke,
                                icon: const Icon(Icons.block),
                                onPressed: () => _revoke(context, g),
                              )
                            : null,
                      ),
                    ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  String _sourceLabel(BuildContext context, String source) {
    final l10n = context.l10n;
    return switch (source) {
      'purchase' => l10n.sourcePurchase,
      'admin' => l10n.sourceAdmin,
      'trial' => l10n.sourceTrial,
      _ => source,
    };
  }
}
