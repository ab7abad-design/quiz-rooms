import 'package:brand/brand.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/admin_scope.dart';
import '../../backend/admin_backend.dart';
import '../../ui/common.dart';

/// Game statistics from the admin_stats server function (stats.view):
/// accounts, rooms per mode, matches, questions, and a day-by-day table.
class StatsScreen extends StatefulWidget {
  const StatsScreen({super.key});

  @override
  State<StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends State<StatsScreen> {
  /// Days of the period; null = all time.
  int? _days = 7;
  int _reloads = 0;

  static const _periods = <int?>[1, 7, 30, null];

  String _periodLabel(int? d) {
    final l10n = context.l10n;
    return switch (d) {
      1 => l10n.statsToday,
      7 => l10n.statsWeek,
      30 => l10n.statsMonth,
      _ => l10n.statsAll,
    };
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final backend = context.backend;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PageHeader(
          title: l10n.sectionStats,
          subtitle: l10n.statsSubtitle,
          actions: [
            SegmentedButton<int?>(
              segments: [
                for (final d in _periods)
                  ButtonSegment(value: d, label: Text(_periodLabel(d))),
              ],
              selected: {_days},
              onSelectionChanged: (s) => setState(() => _days = s.single),
            ),
            IconButton(
              tooltip: l10n.statsRefresh,
              icon: const Icon(Icons.refresh),
              onPressed: () => setState(() => _reloads++),
            ),
          ],
        ),
        Expanded(
          child: AsyncLoader<DbRow>(
            key: ValueKey('$_days/$_reloads'),
            load: () async {
              final res = await backend.callFunction('admin_stats', {
                'days': _days,
              });
              return (res as Map).cast<String, dynamic>();
            },
            builder: (context, data, _) => _StatsBody(data: data),
          ),
        ),
      ],
    );
  }
}

int _int(Object? v) => (v as num?)?.toInt() ?? 0;

class _StatsBody extends StatelessWidget {
  const _StatsBody({required this.data});

  final DbRow data;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final accounts = (data['accounts'] as Map? ?? const {});
    final active = (data['active'] as Map? ?? const {});
    final matches = (data['matches'] as Map? ?? const {});
    final questions = (data['questions'] as Map? ?? const {});
    final rooms = (data['rooms'] as List? ?? const []).cast<Map>();
    final daily = (data['daily'] as List? ?? const []).cast<Map>();

    return ListView(
      padding: const EdgeInsetsDirectional.fromSTEB(
        AppSpacing.xl,
        0,
        AppSpacing.xl,
        AppSpacing.xl,
      ),
      children: [
        _Heading(l10n.statsAccounts),
        _Tiles([
          (l10n.statsRegistered, _int(accounts['registered']), Icons.person),
          (l10n.statsGuests, _int(accounts['guests']), Icons.person_outline),
          (
            l10n.statsNewRegistered,
            _int(accounts['new_registered']),
            Icons.person_add,
          ),
          (
            l10n.statsNewGuests,
            _int(accounts['new_guests']),
            Icons.person_add_alt,
          ),
          (l10n.statsActiveDay, _int(active['day']), Icons.bolt),
          (l10n.statsActivePeriod, _int(active['period']), Icons.timeline),
          (l10n.statsGold, _int(data['gold']), Icons.workspace_premium),
          (l10n.statsBanned, _int(data['banned']), Icons.block),
          (l10n.statsAdRewards, _int(data['ad_rewards']), Icons.ondemand_video),
        ]),
        _Heading(l10n.statsRooms),
        Wrap(
          spacing: AppSpacing.md,
          runSpacing: AppSpacing.md,
          children: [for (final m in rooms) _ModeCard(mode: m)],
        ),
        _Heading(l10n.statsMatches),
        _Tiles([
          (
            l10n.statsMatchesFinished,
            _int(matches['finished']),
            Icons.emoji_events,
          ),
          (l10n.statsAvgPlayers, matches['avg_players'] ?? 0, Icons.groups),
        ]),
        _Heading(l10n.statsQuestions),
        _Tiles([
          (l10n.statsApproved, _int(questions['approved']), Icons.check_circle),
          (l10n.statsPending, _int(questions['pending']), Icons.hourglass_top),
          (l10n.statsRejected, _int(questions['rejected']), Icons.cancel),
          (l10n.statsDisabled, _int(questions['disabled']), Icons.pause_circle),
        ]),
        _Heading(l10n.statsDaily),
        Card(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              columns: [
                DataColumn(label: Text(l10n.statsDay)),
                DataColumn(label: Text(l10n.statsRegistered), numeric: true),
                DataColumn(label: Text(l10n.statsGuests), numeric: true),
                DataColumn(label: Text(l10n.statsDailyRooms), numeric: true),
              ],
              rows: [
                for (final d in daily)
                  DataRow(
                    cells: [
                      DataCell(Text('${d['day']}')),
                      DataCell(Text('${_int(d['registered'])}')),
                      DataCell(Text('${_int(d['guests'])}')),
                      DataCell(Text('${_int(d['rooms'])}')),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsetsDirectional.only(
      top: AppSpacing.xl,
      bottom: AppSpacing.md,
    ),
    child: Text(text, style: Theme.of(context).textTheme.titleMedium),
  );
}

/// Number tiles: (label, value, icon).
class _Tiles extends StatelessWidget {
  const _Tiles(this.items);

  final List<(String, Object, IconData)> items;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Wrap(
      spacing: AppSpacing.md,
      runSpacing: AppSpacing.md,
      children: [
        for (final (label, value, icon) in items)
          SizedBox(
            width: 200,
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.lg),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(icon, color: theme.colorScheme.primary),
                    const SizedBox(height: AppSpacing.sm),
                    Text('$value', style: theme.textTheme.headlineSmall),
                    Text(
                      label,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _ModeCard extends StatelessWidget {
  const _ModeCard({required this.mode});

  final Map mode;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final formats = (mode['formats'] as List? ?? const []).cast<Map>();
    return SizedBox(
      width: 300,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(arText(mode['name']), style: theme.textTheme.titleMedium),
              Text(
                '${_int(mode['total'])} ${l10n.statsRoomsTotal}',
                style: theme.textTheme.headlineSmall,
              ),
              const SizedBox(height: AppSpacing.sm),
              Wrap(
                spacing: AppSpacing.xs,
                runSpacing: AppSpacing.xs,
                children: [
                  for (final (label, key) in [
                    (l10n.statsWaiting, 'waiting'),
                    (l10n.statsPlaying, 'playing'),
                    (l10n.statsFinished, 'finished'),
                    (l10n.statsClosed, 'closed'),
                  ])
                    Chip(label: Text('$label: ${_int(mode[key])}')),
                ],
              ),
              if (formats.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.sm),
                Text(l10n.statsFormats, style: theme.textTheme.labelLarge),
                for (final f in formats)
                  Text('${arText(f['name'])}: ${_int(f['total'])}'),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
