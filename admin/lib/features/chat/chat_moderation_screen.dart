import 'package:brand/brand.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/admin_scope.dart';
import '../../backend/admin_backend.dart';
import '../../ui/common.dart';

/// Public chat moderation: open reports, active mutes/bans, recent messages.
/// Every action goes through a server function that checks chat.moderate
/// and is written to the audit log.
class ChatModerationScreen extends StatelessWidget {
  const ChatModerationScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return DefaultTabController(
      length: 3,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PageHeader(
            title: l10n.sectionChatModeration,
            subtitle: l10n.chatModerationSubtitle,
          ),
          TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: [
              Tab(text: l10n.modReports),
              Tab(text: l10n.modRestrictions),
              Tab(text: l10n.modRecent),
            ],
          ),
          const Expanded(
            child: TabBarView(
              children: [_ReportsTab(), _RestrictionsTab(), _RecentTab()],
            ),
          ),
        ],
      ),
    );
  }
}

/// Display names for player ids (profiles are readable by staff).
Future<Map<String, String>> _names(
  AdminBackend backend,
  Iterable<Object?> ids,
) async {
  final unique = {
    for (final id in ids)
      if (id is String) id,
  }.toList();
  if (unique.isEmpty) return {};
  final rows = await backend.fetch(
    'profiles',
    columns: 'id,display_name',
    inList: {'id': unique},
  );
  return {
    for (final r in rows)
      r['id'] as String: (r['display_name'] as String?)?.trim() ?? '',
  };
}

String _nameOf(BuildContext context, Map<String, String> names, Object? id) {
  final n = names[id];
  return (n == null || n.isEmpty) ? context.l10n.modNoName : n;
}

String _when(Object? iso) {
  final t = DateTime.tryParse('$iso')?.toLocal();
  if (t == null) return '';
  String two(int v) => v.toString().padLeft(2, '0');
  return '${t.year}-${two(t.month)}-${two(t.day)} ${two(t.hour)}:${two(t.minute)}';
}

/// Mute or ban [userId] for a chosen time, with an optional reason.
Future<bool> _restrict(BuildContext context, String userId, String name) async {
  final backend = context.backend;
  final result = await showDialog<(String, int?, String)>(
    context: context,
    builder: (_) => _RestrictDialog(name: name),
  );
  if (result == null || !context.mounted) return false;
  final (kind, minutes, reason) = result;
  return runSave(
    context,
    () => backend.callFunction('mod_restrict_user', {
      'target': userId,
      'kind': kind,
      'minutes': minutes,
      'reason': reason,
    }),
  );
}

Future<bool> _deleteMessage(BuildContext context, DbRow message) async {
  final l10n = context.l10n;
  final backend = context.backend;
  final yes = await confirmAction(
    context,
    title: l10n.modDeleteTitle,
    body: '${message['body']}',
    destructive: true,
  );
  if (!yes || !context.mounted) return false;
  return runSave(
    context,
    () =>
        backend.callFunction('mod_delete_message', {'message': message['id']}),
  );
}

class _ReportsData {
  _ReportsData(this.reports, this.messages, this.names);

  final List<DbRow> reports;
  final Map<Object?, DbRow> messages;
  final Map<String, String> names;
}

class _ReportsTab extends StatelessWidget {
  const _ReportsTab();

  Future<_ReportsData> _load(AdminBackend backend) async {
    final reports = await backend.fetch(
      'chat_reports',
      where: {'status': 'open'},
      orderBy: const [OrderBy('created_at', ascending: false)],
      limit: 100,
    );
    final ids = {for (final r in reports) r['message_id'] as Object};
    final messages = ids.isEmpty
        ? const <DbRow>[]
        : await backend.fetch('public_messages', inList: {'id': ids.toList()});
    final names = await _names(backend, [
      for (final r in reports) r['reporter_id'],
      for (final m in messages) m['user_id'],
    ]);
    return _ReportsData(reports, {for (final m in messages) m['id']: m}, names);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final backend = context.backend;
    return AsyncLoader<_ReportsData>(
      load: () => _load(backend),
      builder: (context, data, reload) {
        if (data.reports.isEmpty) {
          return EmptyState(message: l10n.modNoReports, icon: Icons.flag);
        }
        // One card per reported message, listing everyone who reported it.
        final byMessage = <Object?, List<DbRow>>{};
        for (final r in data.reports) {
          (byMessage[r['message_id']] ??= []).add(r);
        }
        return ListView(
          padding: const EdgeInsets.all(AppSpacing.xl),
          children: [
            for (final entry in byMessage.entries)
              if (data.messages[entry.key] case final m?)
                _ReportCard(
                  message: m,
                  reports: entry.value,
                  names: data.names,
                  reload: reload,
                ),
          ],
        );
      },
    );
  }
}

class _ReportCard extends StatelessWidget {
  const _ReportCard({
    required this.message,
    required this.reports,
    required this.names,
    required this.reload,
  });

  final DbRow message;
  final List<DbRow> reports;
  final Map<String, String> names;
  final VoidCallback reload;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final backend = context.backend;
    final theme = Theme.of(context);
    final sender = _nameOf(context, names, message['user_id']);
    final deleted = message['deleted_at'] != null;
    return Card(
      margin: const EdgeInsets.only(bottom: AppSpacing.md),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(sender, style: theme.textTheme.titleSmall),
            const SizedBox(height: AppSpacing.xs),
            Text(
              '${message['body']}',
              style: theme.textTheme.bodyLarge?.copyWith(
                decoration: deleted ? TextDecoration.lineThrough : null,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              l10n.modReportedBy(
                reports
                    .map((r) {
                      final who = _nameOf(context, names, r['reporter_id']);
                      final why = (r['reason'] as String?)?.trim();
                      return why == null || why.isEmpty ? who : '$who: $why';
                    })
                    .join('، '),
              ),
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: AppSpacing.md),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: [
                if (!deleted)
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: theme.colorScheme.error,
                      foregroundColor: theme.colorScheme.onError,
                    ),
                    onPressed: () async {
                      if (await _deleteMessage(context, message)) reload();
                    },
                    icon: const Icon(Icons.delete_outline),
                    label: Text(l10n.modDeleteMessage),
                  ),
                OutlinedButton.icon(
                  onPressed: () async {
                    if (await _restrict(
                      context,
                      message['user_id'] as String,
                      sender,
                    )) {
                      reload();
                    }
                  },
                  icon: const Icon(Icons.gavel),
                  label: Text(l10n.modRestrictSender),
                ),
                TextButton(
                  onPressed: () async {
                    final ok = await runSave(context, () async {
                      for (final r in reports) {
                        await backend.callFunction('mod_dismiss_report', {
                          'report': r['id'],
                        });
                      }
                    });
                    if (ok) reload();
                  },
                  child: Text(l10n.modDismiss),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _RestrictionsTab extends StatelessWidget {
  const _RestrictionsTab();

  Future<(List<DbRow>, Map<String, String>)> _load(AdminBackend backend) async {
    final now = DateTime.now().toUtc();
    final rows =
        (await backend.fetch(
          'chat_bans',
          where: {'lifted_at': null},
          orderBy: const [OrderBy('created_at', ascending: false)],
          limit: 200,
        )).where((r) {
          final until = DateTime.tryParse('${r['until']}');
          return until == null || until.isAfter(now);
        }).toList();
    final names = await _names(backend, [for (final r in rows) r['user_id']]);
    return (rows, names);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final backend = context.backend;
    return AsyncLoader<(List<DbRow>, Map<String, String>)>(
      load: () => _load(backend),
      builder: (context, data, reload) {
        final (rows, names) = data;
        if (rows.isEmpty) {
          return EmptyState(
            message: l10n.modNoRestrictions,
            icon: Icons.verified_user,
          );
        }
        return ListView(
          padding: const EdgeInsets.all(AppSpacing.xl),
          children: [
            for (final r in rows)
              Card(
                child: ListTile(
                  leading: Icon(
                    r['kind'] == 'ban' ? Icons.block : Icons.voice_over_off,
                  ),
                  title: Text(
                    '${_nameOf(context, names, r['user_id'])} · '
                    '${r['kind'] == 'ban' ? l10n.modBan : l10n.modMute}',
                  ),
                  subtitle: Text(
                    [
                      r['until'] == null
                          ? l10n.modForever
                          : l10n.modUntil(_when(r['until'])),
                      if ((r['reason'] as String?)?.isNotEmpty ?? false)
                        r['reason'] as String,
                    ].join(' · '),
                  ),
                  trailing: TextButton(
                    onPressed: () async {
                      if (await runSave(
                        context,
                        () => backend.callFunction('mod_lift_restriction', {
                          'restriction': r['id'],
                        }),
                      )) {
                        reload();
                      }
                    },
                    child: Text(l10n.modLift),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _RecentTab extends StatelessWidget {
  const _RecentTab();

  Future<(List<DbRow>, Map<String, String>)> _load(AdminBackend backend) async {
    final rows = await backend.fetch(
      'public_messages',
      where: {'deleted_at': null},
      orderBy: const [OrderBy('id', ascending: false)],
      limit: 100,
    );
    final names = await _names(backend, [for (final r in rows) r['user_id']]);
    return (rows, names);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final backend = context.backend;
    return AsyncLoader<(List<DbRow>, Map<String, String>)>(
      load: () => _load(backend),
      builder: (context, data, reload) {
        final (rows, names) = data;
        if (rows.isEmpty) {
          return EmptyState(message: l10n.modNoMessages, icon: Icons.forum);
        }
        return ListView(
          padding: const EdgeInsets.all(AppSpacing.xl),
          children: [
            for (final m in rows)
              Card(
                child: ListTile(
                  title: Text('${m['body']}'),
                  subtitle: Text(
                    '${_nameOf(context, names, m['user_id'])} · '
                    '${_when(m['created_at'])}',
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: l10n.modRestrictSender,
                        icon: const Icon(Icons.gavel),
                        onPressed: () async {
                          if (await _restrict(
                            context,
                            m['user_id'] as String,
                            _nameOf(context, names, m['user_id']),
                          )) {
                            reload();
                          }
                        },
                      ),
                      IconButton(
                        tooltip: l10n.modDeleteMessage,
                        icon: const Icon(Icons.delete_outline),
                        onPressed: () async {
                          if (await _deleteMessage(context, m)) reload();
                        },
                      ),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _RestrictDialog extends StatefulWidget {
  const _RestrictDialog({required this.name});

  final String name;

  @override
  State<_RestrictDialog> createState() => _RestrictDialogState();
}

class _RestrictDialogState extends State<_RestrictDialog> {
  final _reason = TextEditingController();
  String _kind = 'mute';

  /// Minutes; null = until lifted.
  int? _minutes = 60;

  static const _durations = <int?>[60, 60 * 24, 60 * 24 * 7, null];

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  String _durationLabel(int? m) {
    final l10n = context.l10n;
    return switch (m) {
      null => l10n.modForever,
      60 => l10n.modHour,
      1440 => l10n.modDay,
      _ => l10n.modWeek,
    };
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      title: Text(l10n.modRestrictTitle(widget.name)),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SegmentedButton<String>(
              segments: [
                ButtonSegment(
                  value: 'mute',
                  icon: const Icon(Icons.voice_over_off),
                  label: Text(l10n.modMute),
                ),
                ButtonSegment(
                  value: 'ban',
                  icon: const Icon(Icons.block),
                  label: Text(l10n.modBan),
                ),
              ],
              selected: {_kind},
              onSelectionChanged: (s) => setState(() => _kind = s.single),
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              _kind == 'ban' ? l10n.modBanHelp : l10n.modMuteHelp,
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: AppSpacing.md),
            Wrap(
              spacing: AppSpacing.sm,
              children: [
                for (final d in _durations)
                  ChoiceChip(
                    label: Text(_durationLabel(d)),
                    selected: _minutes == d,
                    onSelected: (_) => setState(() => _minutes = d),
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            TextField(
              controller: _reason,
              decoration: InputDecoration(labelText: l10n.modReason),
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
          onPressed: () =>
              Navigator.pop(context, (_kind, _minutes, _reason.text.trim())),
          child: Text(l10n.confirm),
        ),
      ],
    );
  }
}
