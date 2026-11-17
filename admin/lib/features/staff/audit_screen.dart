import 'dart:convert';

import 'package:brand/brand.dart';
import 'package:intl/intl.dart' as intl;
import 'package:material_ui/material_ui.dart';

import '../../app/admin_scope.dart';
import '../../backend/admin_backend.dart';
import '../../ui/common.dart';
import '../../ui/users.dart';

/// Every staff action: who, what, when, before/after. The owner can undo.
class AuditScreen extends StatefulWidget {
  const AuditScreen({super.key});

  static const pageSize = 100;

  @override
  State<AuditScreen> createState() => _AuditScreenState();
}

class _AuditScreenState extends State<AuditScreen> {
  String? _table;
  int _version = 0;

  Future<(List<DbRow>, Map<String, String>)> _load(AdminBackend b) async {
    final rows = await b.fetch(
      'audit_log',
      where: {if (_table != null) 'table_name': _table},
      orderBy: const [OrderBy('at', ascending: false)],
      limit: AuditScreen.pageSize,
    );
    final labels = await fetchUserLabels(b, [
      for (final r in rows) ...[
        r['actor_id'] as String?,
        r['reverted_by'] as String?,
      ],
    ]);
    return (rows, labels);
  }

  Future<void> _revert(BuildContext context, DbRow entry) async {
    final l10n = context.l10n;
    final yes = await confirmAction(
      context,
      title: l10n.revertTitle,
      body: l10n.revertBody,
    );
    if (!yes || !context.mounted) return;
    final ok = await runSave(
      context,
      () => context.backend.callFunction('revert_audit', {
        'entry_id': entry['id'],
      }),
    );
    if (ok) setState(() => _version++);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scope = context.scope;
    final theme = Theme.of(context);
    final when = intl.DateFormat('yyyy-MM-dd HH:mm');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PageHeader(
          title: l10n.sectionAudit,
          subtitle: l10n.auditSubtitle(AuditScreen.pageSize),
          actions: [
            SizedBox(
              width: 260,
              child: TextField(
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.filter_list),
                  labelText: l10n.filterByTable,
                ),
                onSubmitted: (v) => setState(() {
                  _table = v.trim().isEmpty ? null : v.trim();
                  _version++;
                }),
              ),
            ),
          ],
        ),
        Expanded(
          child: AsyncLoader<(List<DbRow>, Map<String, String>)>(
            key: ValueKey(_version),
            load: () => _load(scope.backend),
            builder: (context, data, reload) {
              final (rows, labels) = data;
              if (rows.isEmpty) {
                return EmptyState(
                  message: l10n.auditEmpty,
                  icon: Icons.history,
                );
              }
              return ListView.builder(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.xl,
                  0,
                  AppSpacing.xl,
                  AppSpacing.xxl,
                ),
                itemCount: rows.length,
                itemBuilder: (context, i) {
                  final r = rows[i];
                  final at = DateTime.parse(r['at'] as String).toLocal();
                  final reverted = r['reverted_at'] != null;
                  return Card(
                    margin: const EdgeInsets.only(bottom: AppSpacing.sm),
                    child: ExpansionTile(
                      leading: Icon(_actionIcon(r['action'] as String)),
                      title: Text(
                        '${_actionLabel(context, r['action'] as String)} · ${r['table_name']}',
                      ),
                      subtitle: Text(
                        '${labels[r['actor_id']] ?? l10n.unknownUser} · ${when.format(at)}'
                        '${reverted ? ' · ${l10n.revertedBy(labels[r['reverted_by']] ?? '')}' : ''}',
                      ),
                      childrenPadding: const EdgeInsets.all(AppSpacing.lg),
                      expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _Diff(
                          before: (r['before'] as Map?)
                              ?.cast<String, dynamic>(),
                          after: (r['after'] as Map?)?.cast<String, dynamic>(),
                        ),
                        if (scope.isOwner &&
                            !reverted &&
                            r['action'] != 'REVERT')
                          Align(
                            alignment: AlignmentDirectional.centerEnd,
                            child: OutlinedButton.icon(
                              onPressed: () => _revert(context, r),
                              icon: const Icon(Icons.undo),
                              label: Text(l10n.revert),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: theme.colorScheme.error,
                              ),
                            ),
                          ),
                      ],
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }

  IconData _actionIcon(String action) => switch (action) {
    'INSERT' => Icons.add_circle_outline,
    'UPDATE' => Icons.edit_outlined,
    'DELETE' => Icons.delete_outline,
    _ => Icons.undo,
  };

  String _actionLabel(BuildContext context, String action) {
    final l10n = context.l10n;
    return switch (action) {
      'INSERT' => l10n.actionInsert,
      'UPDATE' => l10n.actionUpdate,
      'DELETE' => l10n.actionDelete,
      'REVERT' => l10n.actionRevert,
      _ => action,
    };
  }
}

/// Fields that changed, old value → new value.
class _Diff extends StatelessWidget {
  const _Diff({required this.before, required this.after});

  final Map<String, dynamic>? before;
  final Map<String, dynamic>? after;

  static const _ignored = {'updated_at', 'updated_by'};

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final keys = {...?before?.keys, ...?after?.keys}
        .where((k) => !_ignored.contains(k))
        .where((k) => jsonEncode(before?[k]) != jsonEncode(after?[k]))
        .toList();
    if (keys.isEmpty) {
      return Text(context.l10n.noChanges, style: theme.textTheme.bodySmall);
    }
    String show(Object? v) => v == null ? '—' : jsonEncode(v);
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final k in keys)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.xs),
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(text: '$k: ', style: theme.textTheme.labelLarge),
                    TextSpan(
                      text: show(before?[k]),
                      style: TextStyle(
                        color: theme.colorScheme.error,
                        decoration: TextDecoration.lineThrough,
                      ),
                    ),
                    const TextSpan(text: '  →  '),
                    TextSpan(
                      text: show(after?[k]),
                      style: TextStyle(
                        color: theme.extension<BrandExtras>()!.success,
                      ),
                    ),
                  ],
                ),
                style: theme.textTheme.bodySmall,
              ),
            ),
        ],
      ),
    );
  }
}
