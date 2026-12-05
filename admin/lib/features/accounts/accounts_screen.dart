import 'dart:async';

import 'package:brand/brand.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/admin_scope.dart';
import '../../backend/admin_backend.dart';
import '../../ui/common.dart';

/// Every player account: search, details, ban and lift (accounts.manage).
/// Bans go through admin_ban_account / admin_unban_account, which check the
/// permission and write the audit log.
class AccountsScreen extends StatefulWidget {
  const AccountsScreen({super.key});

  @override
  State<AccountsScreen> createState() => _AccountsScreenState();
}

class _AccountsScreenState extends State<AccountsScreen> {
  static const _pageSize = 50;
  static const _filters = ['all', 'registered', 'guest', 'gold', 'banned'];

  final _search = TextEditingController();
  Timer? _debounce;
  String _filter = 'all';
  List<DbRow> _items = const [];
  int _total = 0;
  bool _loading = true;
  Object? _error;
  int _request = 0;

  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      _load();
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<void> _load({bool more = false}) async {
    final request = ++_request;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await context.backend.callFunction('admin_accounts', {
        'search': _search.text.trim(),
        'filter': _filter,
        'lim': _pageSize,
        'off': more ? _items.length : 0,
      }) as Map;
      if (!mounted || request != _request) return;
      final items = (res['items'] as List? ?? const [])
          .map((e) => (e as Map).cast<String, dynamic>())
          .toList();
      setState(() {
        _items = more ? [..._items, ...items] : items;
        _total = (res['total'] as num?)?.toInt() ?? 0;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || request != _request) return;
      setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  void _onSearch(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), _load);
  }

  String _filterLabel(String f) {
    final l10n = context.l10n;
    return switch (f) {
      'registered' => l10n.accountsRegistered,
      'guest' => l10n.accountsGuest,
      'gold' => l10n.accountsGold,
      'banned' => l10n.accountsBannedFilter,
      _ => l10n.accountsAll,
    };
  }

  Future<void> _open(DbRow account) async {
    final backend = context.backend;
    final changed = await showDialog<bool>(
      context: context,
      builder: (_) =>
          AccountDialog(backend: backend, accountId: account['id'] as String),
    );
    if (changed == true && mounted) _load();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PageHeader(
          title: l10n.sectionAccounts,
          subtitle: l10n.accountsSubtitle,
        ),
        Padding(
          padding: const EdgeInsetsDirectional.symmetric(
            horizontal: AppSpacing.xl,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: _search,
                decoration: InputDecoration(
                  labelText: l10n.accountsSearch,
                  prefixIcon: const Icon(Icons.search),
                ),
                onChanged: _onSearch,
                onSubmitted: (_) => _load(),
              ),
              const SizedBox(height: AppSpacing.md),
              Wrap(
                spacing: AppSpacing.sm,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  for (final f in _filters)
                    ChoiceChip(
                      label: Text(_filterLabel(f)),
                      selected: _filter == f,
                      onSelected: (_) {
                        setState(() => _filter = f);
                        _load();
                      },
                    ),
                  const SizedBox(width: AppSpacing.md),
                  Text(l10n.accountsTotal(_total)),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        Expanded(child: _list(context)),
      ],
    );
  }

  Widget _list(BuildContext context) {
    final l10n = context.l10n;
    if (_error != null && _items.isEmpty) {
      return ErrorState(error: _error!, onRetry: _load);
    }
    if (_loading && _items.isEmpty) return const LoadingSkeleton();
    if (_items.isEmpty) return EmptyState(message: l10n.accountsTotal(0));
    return ListView(
      padding: const EdgeInsetsDirectional.fromSTEB(
        AppSpacing.xl,
        0,
        AppSpacing.xl,
        AppSpacing.xl,
      ),
      children: [
        for (final a in _items) _AccountTile(account: a, onTap: () => _open(a)),
        if (_items.length < _total)
          Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Center(
              child: OutlinedButton(
                onPressed: _loading ? null : () => _load(more: true),
                child: Text(l10n.accountsMore),
              ),
            ),
          ),
      ],
    );
  }
}

String formatWhen(Object? iso) {
  final t = DateTime.tryParse('${iso ?? ''}')?.toLocal();
  if (t == null) return '—';
  String two(int v) => v.toString().padLeft(2, '0');
  return '${t.year}-${two(t.month)}-${two(t.day)} ${two(t.hour)}:${two(t.minute)}';
}

/// "محظور حتى …" / "محظور دائماً", or null when not banned.
String? banLabel(BuildContext context, Object? ban) {
  if (ban is! Map) return null;
  final until = ban['until'];
  return until == null
      ? context.l10n.accountsBannedForever
      : context.l10n.accountsBannedUntil(formatWhen(until));
}

String accountName(BuildContext context, Map a) {
  final n = (a['display_name'] as String?)?.trim() ?? '';
  return n.isEmpty ? context.l10n.accountsNoName : n;
}

class _AccountTile extends StatelessWidget {
  const _AccountTile({required this.account, required this.onTap});

  final DbRow account;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    final guest = account['is_anonymous'] == true;
    final ban = banLabel(context, account['ban']);
    final tier = arText(account['tier_name']);
    return Card(
      child: ListTile(
        onTap: onTap,
        leading: Icon(guest ? Icons.person_outline : Icons.person),
        title: Text(accountName(context, account)),
        subtitle: Text(
          [
            guest ? l10n.accountsGuest : (account['email'] as String? ?? ''),
            if (tier.isNotEmpty) tier,
            l10n.accountsJoined(formatWhen(account['created_at'])),
            l10n.accountsLastSeen(formatWhen(account['last_seen_at'])),
          ].where((s) => s.isNotEmpty).join(' · '),
        ),
        trailing: Wrap(
          spacing: AppSpacing.xs,
          children: [
            if (account['is_owner'] == true)
              Chip(label: Text(l10n.accountsOwner)),
            if (ban != null)
              Chip(
                avatar: Icon(Icons.block, color: scheme.onErrorContainer),
                backgroundColor: scheme.errorContainer,
                label: Text(
                  ban,
                  style: TextStyle(color: scheme.onErrorContainer),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// One account in full, with ban / lift. Pops true when something changed.
class AccountDialog extends StatefulWidget {
  const AccountDialog({
    super.key,
    required this.backend,
    required this.accountId,
  });

  final AdminBackend backend;
  final String accountId;

  @override
  State<AccountDialog> createState() => _AccountDialogState();
}

class _AccountDialogState extends State<AccountDialog> {
  int _reloads = 0;
  bool _changed = false;

  String _accountError(BuildContext context, Object e) {
    final l10n = context.l10n;
    if (e is BackendFailure) {
      if (e.message == 'cannot_ban_owner') return l10n.accountsCannotBanOwner;
      if (e.message == 'cannot_ban_self') return l10n.accountsCannotBanSelf;
    }
    return errorMessage(context, e);
  }

  Future<void> _run(Future<void> Function() action) async {
    try {
      await action();
      if (!mounted) return;
      showSavedSnack(context);
      setState(() {
        _changed = true;
        _reloads++;
      });
    } catch (e) {
      if (!mounted) return;
      showErrorSnack(context, UserMessage(_accountError(context, e)));
    }
  }

  Future<void> _ban(DbRow a) async {
    final result = await showDialog<(int?, String)>(
      context: context,
      builder: (_) => _BanDialog(name: accountName(context, a)),
    );
    if (result == null || !mounted) return;
    final (minutes, reason) = result;
    final backend = widget.backend;
    await _run(
      () => backend.callFunction('admin_ban_account', {
        'target': widget.accountId,
        'minutes': minutes,
        'reason': reason,
      }),
    );
  }

  Future<void> _unban(DbRow a) async {
    final l10n = context.l10n;
    final backend = widget.backend;
    final ok = await confirmAction(
      context,
      title: l10n.accountsUnban,
      body: l10n.accountsUnbanConfirm(accountName(context, a)),
    );
    if (!ok || !mounted) return;
    await _run(
      () => backend.callFunction('admin_unban_account', {
        'target': widget.accountId,
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final backend = widget.backend;
    return AlertDialog(
      title: Text(l10n.accountsDetails),
      content: SizedBox(
        width: 560,
        height: 560,
        child: AsyncLoader<DbRow>(
          key: ValueKey(_reloads),
          load: () async {
            final res = await backend.callFunction('admin_account_detail', {
              'target': widget.accountId,
            });
            return (res as Map).cast<String, dynamic>();
          },
          builder: (context, a, _) => _DetailBody(
            account: a,
            onBan: () => _ban(a),
            onUnban: () => _unban(a),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, _changed),
          child: Text(l10n.accountsClose),
        ),
      ],
    );
  }
}

class _DetailBody extends StatelessWidget {
  const _DetailBody({
    required this.account,
    required this.onBan,
    required this.onUnban,
  });

  final DbRow account;
  final VoidCallback onBan;
  final VoidCallback onUnban;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final a = account;
    final stats = (a['stats'] as Map? ?? const {});
    final bans = (a['bans'] as List? ?? const []).cast<Map>();
    final rooms = (a['recent_rooms'] as List? ?? const []).cast<Map>();
    final ban = banLabel(context, a['ban']);
    final guest = a['is_anonymous'] == true;
    final providers = (a['providers'] as List? ?? const []).join('، ');

    Widget row(String label, String value) => Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 170,
            child: Text(
              label,
              style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
            ),
          ),
          Expanded(child: SelectableText(value)),
        ],
      ),
    );

    return ListView(
      children: [
        Text(accountName(context, a), style: theme.textTheme.titleLarge),
        if (ban != null)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.xs),
            child: Text(
              [ban, ?(a['ban'] as Map)['reason'] as String?].join(' · '),
              style: TextStyle(color: theme.colorScheme.error),
            ),
          ),
        const SizedBox(height: AppSpacing.md),
        row(l10n.accountsId, '${a['id']}'),
        row(
          l10n.accountsType,
          guest ? l10n.accountsGuest : l10n.accountsRegistered,
        ),
        if (!guest) row(l10n.accountsEmail, '${a['email'] ?? '—'}'),
        if (providers.isNotEmpty) row(l10n.accountsSignIn, providers),
        row(l10n.accountsTier, arText(a['tier_name'])),
        row(l10n.accountsJoined(''), formatWhen(a['created_at'])),
        row(l10n.accountsLastSeen(''), formatWhen(a['last_seen_at'])),
        const Divider(),
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: [
            for (final (label, value) in [
              (l10n.accountsMatches, stats['matches']),
              (l10n.accountsWins, stats['wins']),
              (
                l10n.accountsAnswers,
                '${stats['answers_correct'] ?? 0}/${stats['answers_total'] ?? 0}',
              ),
              (l10n.accountsRoomsCreated, a['rooms_created']),
              (l10n.accountsRoomsJoined, a['rooms_joined']),
              (l10n.accountsMessages, a['public_messages']),
              (l10n.accountsReports, a['reports_against']),
            ])
              Chip(label: Text('$label: ${value ?? 0}')),
            if (a['chat_restriction'] != null)
              Chip(
                label: Text(
                  '${l10n.accountsChatRestriction}: ${a['chat_restriction']}',
                ),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        if (a['is_owner'] != true)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: ban == null
                ? FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: theme.colorScheme.error,
                      foregroundColor: theme.colorScheme.onError,
                    ),
                    onPressed: onBan,
                    icon: const Icon(Icons.block),
                    label: Text(l10n.accountsBan),
                  )
                : OutlinedButton.icon(
                    onPressed: onUnban,
                    icon: const Icon(Icons.lock_open),
                    label: Text(l10n.accountsUnban),
                  ),
          ),
        const Divider(),
        Text(l10n.accountsBanHistory, style: theme.textTheme.titleSmall),
        if (bans.isEmpty) Text(l10n.accountsNoBans),
        for (final b in bans)
          ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: Text(
              l10n.accountsBanLine(
                formatWhen(b['created_at']),
                b['until'] == null
                    ? l10n.accountsBannedForever
                    : formatWhen(b['until']),
                '${b['created_by'] ?? '—'}',
              ),
            ),
            subtitle: Text(
              [
                ?b['reason'] as String?,
                if (b['lifted_at'] != null)
                  l10n.accountsLifted(formatWhen(b['lifted_at'])),
              ].join(' · '),
            ),
          ),
        const Divider(),
        Text(l10n.accountsRecentRooms, style: theme.textTheme.titleSmall),
        for (final r in rooms)
          ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: Text('${arText(r['mode_name'])} · ${r['code']}'),
            subtitle: Text(
              [
                formatWhen(r['created_at']),
                '${r['status']}',
                if (r['hosted'] == true) l10n.accountsHosted,
              ].join(' · '),
            ),
          ),
      ],
    );
  }
}

class _BanDialog extends StatefulWidget {
  const _BanDialog({required this.name});

  final String name;

  @override
  State<_BanDialog> createState() => _BanDialogState();
}

class _BanDialogState extends State<_BanDialog> {
  final _reason = TextEditingController();

  /// Minutes; null = permanent.
  int? _minutes = 60 * 24;

  static const _durations = <int?>[60 * 24, 60 * 24 * 7, 60 * 24 * 30, null];

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  String _durationLabel(int? m) {
    final l10n = context.l10n;
    return switch (m) {
      null => l10n.modForever,
      1440 => l10n.modDay,
      10080 => l10n.modWeek,
      _ => l10n.accountsBan30,
    };
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    return AlertDialog(
      title: Text(l10n.accountsBanTitle(widget.name)),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              l10n.accountsBanHelp,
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
              maxLength: 300,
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
          style: FilledButton.styleFrom(
            backgroundColor: scheme.error,
            foregroundColor: scheme.onError,
          ),
          onPressed: () =>
              Navigator.pop(context, (_minutes, _reason.text.trim())),
          child: Text(l10n.accountsBan),
        ),
      ],
    );
  }
}
