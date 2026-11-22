import 'dart:async';

import 'package:brand/brand.dart';
import 'package:intl/intl.dart' as intl;
import 'package:material_ui/material_ui.dart';

import '../../ads/ad_provider.dart';
import '../../core/app_state.dart';
import '../../models/store.dart';
import '../../ui/tint_text.dart';

/// «شاهد إعلاناً»: opt-in rewarded ads where the dashboard places them
/// (create_room, upgrade, account). Shows progress for the day, the active
/// reward, or the daily limit. The server grants the reward only after the
/// ad network confirms the view; the card just waits for it.
class AdRewardCard extends StatefulWidget {
  const AdRewardCard({super.key, required this.placement});

  final String placement;

  @override
  State<AdRewardCard> createState() => _AdRewardCardState();
}

class _AdRewardCardState extends State<AdRewardCard> {
  AdStatus? _status;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    try {
      final s = await context.app.backend.adStatus();
      if (mounted) setState(() => _status = s);
    } catch (_) {
      // Ads are optional: no card when the status cannot load.
    }
  }

  void _say(String key) =>
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: TintText(context.tc(key))));

  Future<void> _watch() async {
    final app = context.app;
    final before = _status;
    if (_busy || before == null) return;
    setState(() => _busy = true);
    try {
      final testMode = app.account?.testMode ?? false;
      final ads = app.ads;
      if (!ads.supported && !testMode) {
        _say('ads.phone_only');
        return;
      }
      final outcome = ads.supported
          ? await ads.showRewarded(userId: app.backend.session!.userId)
          : AdOutcome.earned; // test accounts on the web preview
      if (!mounted) return;
      switch (outcome) {
        case AdOutcome.failed:
          _say('ads.failed');
          return;
        case AdOutcome.dismissed:
          _say('ads.dismissed');
          return;
        case AdOutcome.earned:
          break;
      }
      AdStatus after;
      if (testMode) {
        after = await app.backend.recordTestAdView();
      } else {
        // The network confirms to the server within seconds.
        after = before;
        for (var i = 0; i < 8; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 1500));
          after = await app.backend.adStatus();
          if (after.watched != before.watched ||
              after.rewardsToday != before.rewardsToday) {
            break;
          }
        }
      }
      if (!mounted) return;
      setState(() => _status = after);
      if (after.rewardsToday > before.rewardsToday) {
        _say('ads.rewarded');
        await app.refreshAccount();
      } else if (after.watched == before.watched) {
        _say('ads.pending');
      }
    } catch (_) {
      if (mounted) _say('ads.failed');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = _status;
    if (s == null || !s.shows(widget.placement)) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final active = s.active;
    final String title;
    final String? body;
    if (active != null) {
      title = active.kind == 'minutes' && active.endsAt != null
          ? context.tc('ads.active_minutes', {
              'time': intl.DateFormat.jm('ar').format(active.endsAt!.toLocal()),
            })
          : context.tc(
              active.inRoom ? 'ads.active_in_room' : 'ads.active_match',
            );
      body = null;
    } else if (s.limitReached) {
      title = context.tc('ads.limit');
      body = null;
    } else {
      title = context.tc('ads.title');
      body = context.tc(
        s.rewardKind == 'minutes' ? 'ads.offer_minutes' : 'ads.offer_match',
        {'n': s.required, 'minutes': s.rewardMinutes},
      );
    }
    final canWatch = active == null && !s.limitReached;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(
                  active != null
                      ? Icons.workspace_premium
                      : Icons.smart_display,
                  color: active != null
                      ? BrandColors.accent
                      : theme.colorScheme.primary,
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: TintText(title, style: theme.textTheme.titleSmall),
                ),
              ],
            ),
            if (body != null) ...[
              const SizedBox(height: AppSpacing.xs),
              TintText(body, style: theme.textTheme.bodyMedium),
            ],
            if (canWatch) ...[
              const SizedBox(height: AppSpacing.sm),
              LinearProgressIndicator(
                value: s.required == 0 ? 0 : s.watched / s.required,
              ),
              const SizedBox(height: AppSpacing.sm),
              FilledButton.tonalIcon(
                onPressed: _busy ? null : _watch,
                icon: _busy
                    ? const SizedBox.square(
                        dimension: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.play_circle),
                label: TintText(
                  context.tc('ads.watch', {'n': s.watched, 'm': s.required}),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
