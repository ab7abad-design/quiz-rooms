import 'package:brand/brand.dart';
import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart' as intl;
import 'package:material_ui/material_ui.dart';

import '../../core/app_state.dart';
import '../../models/store.dart';
import '../rooms/room_ui.dart';
import 'ad_reward_card.dart';

/// «الترقية للذهبي»: the gold plans, what gold adds, and the rewarded-ad card.
/// Store purchases are wired when the app is published; until then
/// test-mode accounts can make a test purchase through the same server path.
class UpgradeScreen extends StatefulWidget {
  const UpgradeScreen({super.key});

  @override
  State<UpgradeScreen> createState() => _UpgradeScreenState();
}

class _UpgradeScreenState extends State<UpgradeScreen> {
  late Future<(List<StorePlan>, List<TierFeatureRow>)> _data = _load();
  bool _busy = false;

  String get _store => !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS
      ? 'apple'
      : 'google';

  Future<(List<StorePlan>, List<TierFeatureRow>)> _load() async {
    final backend = context.app.backend;
    return (await backend.storePlans(_store), await backend.tierComparison());
  }

  Future<void> _buy(StorePlan plan) async {
    final app = context.app;
    final account = app.account;
    void say(String key) =>
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(context.t(key))));
    if (account == null || account.isGuest) {
      say('store.sign_in_first');
      return;
    }
    if (!account.testMode) {
      say('store.coming_with_release');
      return;
    }
    final yes = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(context.t('store.test_title')),
        content: Text(context.t('store.test_body')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: Text(context.t('common.cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: Text(context.t('store.test_buy')),
          ),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await app.backend.testPurchase(plan.id);
      await app.refreshAccount();
      if (mounted) say('store.bought');
    } catch (e) {
      if (mounted) showRoomError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _value(BuildContext context, Object? v) => switch (v) {
    true => context.t('store.yes'),
    false => context.t('store.no'),
    null => '—',
    _ => '$v',
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final account = context.app.account;
    final until = account?.tierExpiresAt;
    final isGold = (account?.tierRank ?? 0) >= 20;
    return Scaffold(
      appBar: AppBar(title: Text(context.t('store.title'))),
      body: SafeArea(
        child: FutureBuilder<(List<StorePlan>, List<TierFeatureRow>)>(
          future: _data,
          builder: (context, snap) {
            if (snap.hasError) {
              return Center(
                child: FilledButton(
                  onPressed: () => setState(() => _data = _load()),
                  child: Text(context.t('common.retry')),
                ),
              );
            }
            final data = snap.data;
            if (data == null) {
              return const Center(child: CircularProgressIndicator());
            }
            final (plans, features) = data;
            return ListView(
              padding: const EdgeInsets.all(AppSpacing.lg),
              children: [
                if (isGold)
                  Card(
                    child: ListTile(
                      leading: const Icon(
                        Icons.workspace_premium,
                        color: BrandColors.accent,
                      ),
                      title: Text(context.t('store.you_are_gold')),
                      subtitle: Text(
                        until == null
                            ? context.t('store.forever')
                            : context.t('account.tier_until', {
                                'date': intl.DateFormat.yMMMd('ar')
                                    .format(until.toLocal()),
                              }),
                      ),
                    ),
                  ),
                Text(
                  context.t('store.subtitle'),
                  style: theme.textTheme.bodyLarge,
                ),
                const SizedBox(height: AppSpacing.md),
                for (final p in plans)
                  _PlanCard(plan: p, busy: _busy, onBuy: () => _buy(p)),
                const SizedBox(height: AppSpacing.lg),
                Text(
                  context.t('store.compare'),
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: AppSpacing.sm),
                Table(
                  columnWidths: const {0: FlexColumnWidth(2)},
                  defaultVerticalAlignment: TableCellVerticalAlignment.middle,
                  children: [
                    TableRow(
                      children: [
                        const SizedBox.shrink(),
                        Text(
                          context.t('store.normal'),
                          textAlign: TextAlign.center,
                          style: theme.textTheme.labelLarge,
                        ),
                        Text(
                          context.t('store.gold'),
                          textAlign: TextAlign.center,
                          style: theme.textTheme.labelLarge?.copyWith(
                            color: BrandColors.accent,
                          ),
                        ),
                      ],
                    ),
                    for (final f in features)
                      TableRow(
                        children: [
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              vertical: AppSpacing.sm,
                            ),
                            child: Text(f.name),
                          ),
                          Text(
                            _value(context, f.normal),
                            textAlign: TextAlign.center,
                          ),
                          Text(
                            _value(context, f.gold),
                            textAlign: TextAlign.center,
                            style: theme.textTheme.titleSmall,
                          ),
                        ],
                      ),
                  ],
                ),
                const SizedBox(height: AppSpacing.lg),
                const AdRewardCard(placement: 'upgrade'),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _PlanCard extends StatelessWidget {
  const _PlanCard({
    required this.plan,
    required this.busy,
    required this.onBuy,
  });

  final StorePlan plan;
  final bool busy;
  final VoidCallback onBuy;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final badge = plan.badgeKey == null ? null : context.t(plan.badgeKey!);
    return Card(
      shape: badge == null
          ? null
          : RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadius.lg),
              side: const BorderSide(color: BrandColors.accent, width: 2),
            ),
      margin: const EdgeInsets.only(bottom: AppSpacing.md),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: AppSpacing.sm,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        context.t('store.plan.${plan.plan}'),
                        style: theme.textTheme.titleMedium,
                      ),
                      if (badge != null)
                        Chip(
                          label: Text(badge),
                          backgroundColor: BrandColors.accent.withValues(
                            alpha: 0.15,
                          ),
                        ),
                    ],
                  ),
                  Text(
                    context.t(
                      plan.renewing ? 'store.renewing' : 'store.one_time',
                      {'days': plan.durationDays ?? 0},
                    ),
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                if (plan.strikePrice != null)
                  Text(
                    context.t('store.price', {
                      'price': plan.strikePrice,
                      'currency': plan.currency,
                    }),
                    style: theme.textTheme.bodySmall?.copyWith(
                      decoration: TextDecoration.lineThrough,
                    ),
                  ),
                if (plan.price != null)
                  Text(
                    context.t('store.price', {
                      'price': plan.price,
                      'currency': plan.currency,
                    }),
                    style: theme.textTheme.titleLarge,
                  ),
                const SizedBox(height: AppSpacing.xs),
                FilledButton(
                  onPressed: busy ? null : onBuy,
                  child: Text(context.t('store.buy')),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
