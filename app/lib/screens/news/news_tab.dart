import 'package:brand/brand.dart';
import 'package:intl/intl.dart' as intl;
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/app_state.dart';
import '../../core/local_prefs.dart';
import '../../models/models.dart';
import '../../ui/look.dart';
import '../../ui/motion.dart';
import '../../ui/pill_button.dart';
import '../../ui/quiz_bot.dart';
import '../../ui/soft_card.dart';
import '../../ui/tint_text.dart';
import '../game/game_look.dart' show Enter;
import '../home_screen.dart';
import '../rooms/join_identity_screen.dart';
import '../rooms/room_ui.dart';
import '../store/upgrade_screen.dart';

/// Which news this device has opened. A news item is new for
/// news.new_days days unless opened; the bottom bar shows a dot meanwhile.
abstract final class NewsSeen {
  static final unread = ValueNotifier<int>(0);
  static Set<String>? _read;

  static Future<Set<String>> _load() async => _read ??= {
    for (final id in (await LocalPrefs.read(LocalPrefs.newsRead) ?? '').split(
      ',',
    ))
      if (id.isNotEmpty) id,
  };

  static bool isNew(NewsItem n, int days) =>
      !(_read?.contains(n.id) ?? false) &&
      DateTime.now().difference(n.publishAt) < Duration(days: days);

  static Future<void> count(List<NewsItem> items, int days) async {
    await _load();
    unread.value = items.where((n) => isNew(n, days)).length;
  }

  static Future<void> open(NewsItem n, List<NewsItem> items, int days) async {
    final read = await _load();
    if (!read.add(n.id)) return;
    // Only ids still in the feed are kept.
    final ids = {for (final x in items) x.id};
    read.removeWhere((id) => !ids.contains(id));
    await LocalPrefs.write(LocalPrefs.newsRead, read.join(','));
    unread.value = items.where((x) => isNew(x, days)).length;
  }

  /// Loads the feed only to count (the home screen, at start and resume).
  static Future<void> refresh(AppState app) async {
    try {
      final items = await app.backend.newsFeed();
      await count(items, _days(app));
    } catch (_) {
      // The dot is a hint; it waits for the next try.
    }
  }

  static int _days(AppState app) =>
      (app.config?.setting<num>('news.new_days', 7) ?? 7).toInt();
}

/// «آخر الأخبار»: news written in the dashboard. The featured item sits on
/// top with «ذكّرني»; the others open like an accordion, with a button that
/// leads into the app.
class NewsTab extends StatefulWidget {
  const NewsTab({super.key});

  @override
  State<NewsTab> createState() => _NewsTabState();
}

class _NewsTabState extends State<NewsTab> {
  late Future<List<NewsItem>> _news = _load();
  String? _open;
  String _filter = 'all';
  final Set<String> _reminded = {};
  final Set<String> _notReminded = {};

  int get _days => NewsSeen._days(context.app);

  Future<List<NewsItem>> _load() async {
    final app = context.app;
    final items = await app.backend.newsFeed();
    // The list does not wait for the device memory of what was read.
    NewsSeen.count(items, NewsSeen._days(app)).then((_) {
      if (mounted) setState(() {});
    }).ignore();
    return items;
  }

  Future<void> _reload() async {
    final f = _load();
    setState(() => _news = f);
    await f;
  }

  bool _isReminded(NewsItem n) =>
      !_notReminded.contains(n.id) && (n.reminded || _reminded.contains(n.id));

  Future<void> _remind(NewsItem n) async {
    final wants = !_isReminded(n);
    try {
      await context.app.backend.remindNews(n.id, wants: wants);
      setState(() {
        if (wants) {
          _reminded.add(n.id);
          _notReminded.remove(n.id);
        } else {
          _reminded.remove(n.id);
          _notReminded.add(n.id);
        }
      });
    } catch (e) {
      if (mounted) showRoomError(context, e);
    }
  }

  Future<void> _go(String target) async {
    final place = switch (target) {
      'rooms' => HomePlace.rooms,
      'modes' => HomePlace.modes,
      'chat' => HomePlace.chat,
      'account' => HomePlace.account,
      _ => null,
    };
    if (place != null) {
      HomeShell.requests.value = place;
      return;
    }
    if (target == 'profile' || target == 'store') {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => target == 'profile'
              ? const JoinIdentityScreen()
              : const UpgradeScreen(),
        ),
      );
      return;
    }
    final uri = Uri.tryParse(target);
    if (uri != null && uri.scheme == 'https') {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = context.palette;
    return SafeArea(
      child: FutureBuilder<List<NewsItem>>(
        future: _news,
        builder: (context, snap) {
          final items = snap.data;
          final featured = items?.where((n) => n.featured).firstOrNull;
          final rest = [
            for (final n in items ?? const <NewsItem>[])
              if (n != featured && (_filter == 'all' || n.kind == _filter)) n,
          ];
          final kinds = {
            for (final n in items ?? const <NewsItem>[])
              if (n != featured) n.kind,
          };
          final blocks = <Widget>[
            Row(
              children: [
                Expanded(
                  child: AppText(
                    'news.title',
                    style: theme.textTheme.headlineMedium,
                  ),
                ),
                ValueListenableBuilder<int>(
                  valueListenable: NewsSeen.unread,
                  builder: (context, n, _) => Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                      vertical: AppSpacing.xs,
                    ),
                    decoration: ShapeDecoration(
                      shape: const StadiumBorder(),
                      color: p.accent.withValues(alpha: .2),
                    ),
                    child: TintText(
                      n > 0
                          ? context.tc('news.unread', {'n': n})
                          : context.tc('news.no_unread'),
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: Color.lerp(p.accent, Colors.white, .45),
                      ),
                    ),
                  ),
                ),
              ],
            ),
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
            else ...[
              if (featured != null)
                _Hero(
                  item: featured,
                  reminded: _isReminded(featured),
                  onRemind: () => _remind(featured),
                  onGo: featured.ctaTarget == null
                      ? null
                      : () => _go(featured.ctaTarget!),
                ),
              if (kinds.length > 1)
                SizedBox(
                  height: 40,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    children: [
                      for (final k in ['all', ...kinds])
                        Padding(
                          padding: const EdgeInsetsDirectional.only(
                            end: AppSpacing.sm,
                          ),
                          child: ChoiceChip(
                            showCheckmark: false,
                            selected: _filter == k,
                            onSelected: (_) => setState(() => _filter = k),
                            label: TintText(
                              context.tc(
                                k == 'all' ? 'news.all' : 'news.kind.$k',
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              for (final n in rest)
                _NewsCard(
                  item: n,
                  isNew: NewsSeen.isNew(n, _days),
                  open: _open == n.id,
                  onTap: () {
                    setState(() => _open = _open == n.id ? null : n.id);
                    NewsSeen.open(n, items, _days).then((_) {
                      if (mounted) setState(() {});
                    });
                  },
                  onGo: n.ctaTarget == null ? null : () => _go(n.ctaTarget!),
                ),
            ],
          ];
          return RefreshIndicator(
            onRefresh: _reload,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.lg,
                AppSpacing.lg,
                AppSpacing.lg,
              ),
              children: [
                for (final (i, b) in blocks.indexed)
                  Enter(
                    index: i,
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: AppSpacing.md),
                      child: b,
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

String _date(BuildContext context, DateTime d) {
  final local = d.toLocal();
  final now = DateTime.now();
  final day = DateTime(local.year, local.month, local.day);
  final today = DateTime(now.year, now.month, now.day);
  if (day == today) return context.tc('chat.today');
  if (day == today.subtract(const Duration(days: 1))) {
    return context.tc('chat.yesterday');
  }
  return intl.DateFormat.MMMd('ar').format(local);
}

/// A news kind's icon and colour (from the palette).
(IconData, Color) _kindLook(BuildContext context, String kind) {
  final p = context.palette;
  return switch (kind) {
    'contest' => (Icons.emoji_events_rounded, p.accent),
    'category' => (Icons.auto_awesome_rounded, p.mode('board', index: 2).$1),
    'gold' => (Icons.workspace_premium_rounded, p.gold),
    _ => (Icons.settings_rounded, p.mode('top_ten', index: 1).$1),
  };
}

class _Hero extends StatelessWidget {
  const _Hero({
    required this.item,
    required this.reminded,
    required this.onRemind,
    this.onGo,
  });

  final NewsItem item;
  final bool reminded;
  final VoidCallback onRemind;
  final VoidCallback? onGo;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final theme = Theme.of(context);
    final (main, _) = p.mode('top_ten', index: 1);
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.card + 2),
        gradient: LinearGradient(
          begin: AlignmentDirectional.topEnd,
          end: AlignmentDirectional.bottomStart,
          colors: [Color.lerp(p.accent, Colors.white, .3)!, p.accent, main],
          stops: const [0, .35, 1],
        ),
        boxShadow: [
          BoxShadow(
            color: p.accent.withValues(alpha: .5),
            blurRadius: 40,
            spreadRadius: -20,
            offset: const Offset(0, 20),
          ),
        ],
      ),
      child: Stack(
        children: [
          PositionedDirectional(
            end: 4,
            bottom: -6,
            child: ExcludeSemantics(
              child: QuizBot(
                look: const BotLook(color: 'yellow', face: 'stars'),
                size: 118,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(
              AppSpacing.lg,
              AppSpacing.lg,
              120,
              AppSpacing.lg,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.sm + 2,
                    vertical: 2,
                  ),
                  decoration: ShapeDecoration(
                    shape: const StadiumBorder(),
                    color: Colors.black.withValues(alpha: .25),
                  ),
                  child: TintText(
                    context.tc('news.kind.${item.kind}'),
                    style: theme.textTheme.labelSmall,
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                TintText(item.title, style: theme.textTheme.titleLarge),
                const SizedBox(height: AppSpacing.xs),
                TintText(
                  item.body,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: Colors.white.withValues(alpha: .92),
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.sm,
                  children: [
                    if (item.eventAt != null)
                      PillButton(
                        expand: false,
                        height: 40,
                        light: !reminded,
                        color: reminded
                            ? Colors.white.withValues(alpha: .25)
                            : null,
                        icon: reminded
                            ? Icons.notifications_active_rounded
                            : Icons.notifications_rounded,
                        label: context.tc(
                          reminded ? 'news.reminded' : 'news.remind',
                        ),
                        onPressed: onRemind,
                      ),
                    if (onGo != null && (item.ctaLabel ?? '').isNotEmpty)
                      PillButton(
                        expand: false,
                        height: 40,
                        color: Colors.white.withValues(alpha: .2),
                        label: item.ctaLabel!,
                        onPressed: onGo,
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _NewsCard extends StatelessWidget {
  const _NewsCard({
    required this.item,
    required this.isNew,
    required this.open,
    required this.onTap,
    this.onGo,
  });

  final NewsItem item;
  final bool isNew;
  final bool open;
  final VoidCallback onTap;
  final VoidCallback? onGo;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = context.palette;
    final (icon, color) = _kindLook(context, item.kind);
    return AnimatedContainer(
      duration: Motion.of(context, Motion.fast),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.lg + 6),
        border: Border.all(
          color: Colors.white.withValues(alpha: open ? .25 : 0),
        ),
      ),
      child: SoftCard(
        padding: const EdgeInsets.all(AppSpacing.md),
        radius: AppRadius.lg + 6,
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                        color: color,
                        borderRadius: BorderRadius.circular(15),
                      ),
                      child: Icon(icon, color: Colors.white),
                    ),
                    if (isNew)
                      PositionedDirectional(
                        top: -3,
                        end: -3,
                        child: Semantics(
                          label: context.t('news.new'),
                          child: Container(
                            width: 12,
                            height: 12,
                            decoration: BoxDecoration(
                              color: p.accent,
                              shape: BoxShape.circle,
                              border: Border.all(color: p.bg2, width: 2),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      TintText(
                        context.tc('news.meta', {
                          'kind': context.t('news.kind.${item.kind}'),
                          'date': _date(context, item.publishAt),
                        }),
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: p.sub,
                        ),
                      ),
                      TintText(item.title, style: theme.textTheme.titleSmall),
                    ],
                  ),
                ),
                AnimatedRotation(
                  turns: open ? .5 : 0,
                  duration: Motion.of(context, Motion.fast),
                  curve: Motion.smoothOut,
                  child: Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: .08),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.expand_more_rounded, size: 18),
                  ),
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
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          TintText(
                            item.body,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: p.sub,
                              height: 1.8,
                            ),
                          ),
                          if (onGo != null &&
                              (item.ctaLabel ?? '').isNotEmpty) ...[
                            const SizedBox(height: AppSpacing.sm),
                            PillButton(
                              expand: false,
                              height: 40,
                              color: color,
                              label: item.ctaLabel!,
                              onPressed: onGo,
                            ),
                          ],
                        ],
                      ),
                    )
                  : const SizedBox(width: double.infinity),
            ),
          ],
        ),
      ),
    );
  }
}
