import 'package:brand/brand.dart';
import 'package:intl/intl.dart' as intl;
import 'package:material_ui/material_ui.dart';

import '../../core/app_state.dart';
import '../../models/models.dart';
import '../../ui/look.dart';
import '../../ui/motion.dart';
import '../../ui/pill_button.dart';
import '../../ui/soft_card.dart';
import '../../ui/tint_text.dart';
import '../rooms/room_ui.dart';

/// «آخر الأخبار»: news written in the dashboard. The featured item sits on
/// top with «ذكّرني»; the others open like an accordion.
class NewsTab extends StatefulWidget {
  const NewsTab({super.key});

  @override
  State<NewsTab> createState() => _NewsTabState();
}

class _NewsTabState extends State<NewsTab> {
  late Future<List<NewsItem>> _news = context.app.backend.newsFeed();
  String? _open;
  final Set<String> _reminded = {};

  Future<void> _reload() async {
    final f = context.app.backend.newsFeed();
    setState(() => _news = f);
    await f;
  }

  Future<void> _remind(NewsItem n) async {
    final wants = !(n.reminded || _reminded.contains(n.id));
    try {
      await context.app.backend.remindNews(n.id, wants: wants);
      setState(() => wants ? _reminded.add(n.id) : _reminded.remove(n.id));
    } catch (e) {
      if (mounted) showRoomError(context, e);
    }
  }

  static IconData _icon(String kind) => switch (kind) {
    'contest' => Icons.emoji_events_rounded,
    'category' => Icons.category_rounded,
    'gold' => Icons.workspace_premium_rounded,
    _ => Icons.auto_awesome_rounded,
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = context.palette;
    return SafeArea(
      child: FutureBuilder<List<NewsItem>>(
        future: _news,
        builder: (context, snap) {
          final items = snap.data;
          return RefreshIndicator(
            onRefresh: _reload,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.lg,
                AppSpacing.lg,
                AppSpacing.xl,
              ),
              children: [
                AppText('news.title', style: theme.textTheme.headlineMedium),
                const SizedBox(height: AppSpacing.lg),
                if (snap.hasError)
                  Center(
                    child: TextButton.icon(
                      onPressed: _reload,
                      icon: const Icon(Icons.refresh_rounded),
                      label: TintText(context.tc('common.retry')),
                    ),
                  )
                else if (items == null)
                  const Padding(
                    padding: EdgeInsets.all(AppSpacing.xxl),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (items.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(AppSpacing.xxl),
                    child: AppText(
                      'news.empty',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyLarge?.copyWith(color: p.sub),
                    ),
                  )
                else
                  for (final n in items)
                    Padding(
                      padding: const EdgeInsets.only(bottom: AppSpacing.md),
                      child: n.featured
                          ? _Featured(
                              item: n,
                              reminded: n.reminded || _reminded.contains(n.id),
                              onRemind: () => _remind(n),
                            )
                          : _NewsCard(
                              item: n,
                              icon: _icon(n.kind),
                              open: _open == n.id,
                              onTap: () => setState(
                                () => _open = _open == n.id ? null : n.id,
                              ),
                            ),
                    ),
              ],
            ),
          );
        },
      ),
    );
  }
}

String _date(BuildContext context, DateTime d) =>
    intl.DateFormat.MMMd('ar').format(d.toLocal());

class _Featured extends StatelessWidget {
  const _Featured({
    required this.item,
    required this.reminded,
    required this.onRemind,
  });

  final NewsItem item;
  final bool reminded;
  final VoidCallback onRemind;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.card),
        gradient: LinearGradient(
          begin: AlignmentDirectional.topStart,
          end: AlignmentDirectional.bottomEnd,
          colors: [p.accent, p.mode('top_ten').$1],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TintText(
            item.title,
            style: theme.textTheme.titleLarge?.copyWith(color: Colors.white),
          ),
          const SizedBox(height: AppSpacing.xs),
          TintText(
            item.body,
            style: theme.textTheme.bodyMedium?.copyWith(color: Colors.white),
          ),
          if (item.eventAt != null) ...[
            const SizedBox(height: AppSpacing.md),
            PillButton(
              expand: false,
              height: 44,
              light: true,
              icon: reminded
                  ? Icons.notifications_active_rounded
                  : Icons.notifications_none_rounded,
              label: context.tc(reminded ? 'news.reminded' : 'news.remind'),
              onPressed: onRemind,
            ),
          ],
        ],
      ),
    );
  }
}

class _NewsCard extends StatelessWidget {
  const _NewsCard({
    required this.item,
    required this.icon,
    required this.open,
    required this.onTap,
  });

  final NewsItem item;
  final IconData icon;
  final bool open;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = context.palette;
    return SoftCard(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IconTile(icon: icon, color: p.accent, size: 40),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TintText(item.title, style: theme.textTheme.titleMedium),
                    TintText(
                      _date(context, item.publishAt),
                      style: theme.textTheme.bodySmall?.copyWith(color: p.sub),
                    ),
                  ],
                ),
              ),
              AnimatedRotation(
                turns: open ? .5 : 0,
                duration: Motion.fast,
                child: const Icon(Icons.expand_more_rounded),
              ),
            ],
          ),
          AnimatedSize(
            duration: Motion.of(context, Motion.fast),
            curve: Motion.smoothOut,
            alignment: AlignmentDirectional.topStart,
            child: open
                ? Padding(
                    padding: const EdgeInsets.only(top: AppSpacing.md),
                    child: TintText(
                      item.body,
                      style: theme.textTheme.bodyMedium,
                    ),
                  )
                : const SizedBox(width: double.infinity),
          ),
        ],
      ),
    );
  }
}
