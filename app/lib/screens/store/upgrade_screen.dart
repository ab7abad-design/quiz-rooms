import 'package:brand/brand.dart';
import 'package:intl/intl.dart' as intl;
import 'package:material_ui/material_ui.dart';

import '../../core/app_state.dart';
import '../../models/store.dart';
import '../../ui/tint_text.dart';
import '../rooms/room_ui.dart';
import '../account_tab.dart' show storeName;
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

  Future<(List<StorePlan>, List<TierFeatureRow>)> _load() async {
    final backend = context.app.backend;
    return (
      await backend.storePlans(storeName()),
      await backend.tierComparison(),
    );
  }

  Future<void> _buy(StorePlan plan) async {
    setState(() => _busy = true);
    try {
      await buyPlan(context, plan);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _value(BuildContext context, Object? v) => switch (v) {
    true => context.tc('store.yes'),
    false => context.tc('store.no'),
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
      appBar: AppBar(title: TintText(context.tc('store.title'))),
      body: SafeArea(
        child: FutureBuilder<(List<StorePlan>, List<TierFeatureRow>)>(
          future: _data,
          builder: (context, snap) {
            if (snap.hasError) {
              return Center(
                child: FilledButton(
                  onPressed: () => setState(() => _data = _load()),
                  child: TintText(context.tc('common.retry')),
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
                      title: TintText(context.tc('store.you_are_gold')),
                      subtitle: TintText(
                        until == null
                            ? context.tc('store.forever')
                            : context.tc('account.tier_until', {
                                'date': intl.DateFormat.yMMMd('ar')
                                    .format(until.toLocal()),
                              }),
                      ),
                    ),
                  ),
                TintText(
                  context.tc('store.subtitle'),
                  style: theme.textTheme.bodyLarge,
                ),
                const SizedBox(height: AppSpacing.md),
                for (final p in plans)
                  _PlanCard(plan: p, busy: _busy, onBuy: () => _buy(p)),
                const SizedBox(height: AppSpacing.lg),
                TintText(
                  context.tc('store.compare'),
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
                        TintText(
                          context.tc('store.normal'),
                          textAlign: TextAlign.center,
                          style: theme.textTheme.labelLarge,
                        ),
                        TintText(
                          context.tc('store.gold'),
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
                            child: TintText(f.name),
                          ),
                          TintText(
                            _value(context, f.normal),
                            textAlign: TextAlign.center,
                          ),
                          TintText(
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
    final badge = plan.badgeKey == null ? null : context.tc(plan.badgeKey!);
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
                      TintText(
                        context.tc('store.plan.${plan.plan}'),
                        style: theme.textTheme.titleMedium,
                      ),
                      if (badge != null)
                        Chip(
                          label: TintText(badge),
                          backgroundColor: BrandColors.accent.withValues(
                            alpha: 0.15,
                          ),
                        ),
                    ],
                  ),
                  TintText(
                    context.tc(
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
                  TintText(
                    context.tc('store.price', {
                      'price': plan.strikePrice,
                      'currency': plan.currency,
                    }),
                    style: theme.textTheme.bodySmall?.copyWith(
                      decoration: TextDecoration.lineThrough,
                    ),
                  ),
                if (plan.price != null)
                  TintText(
                    context.tc('store.price', {
                      'price': plan.price,
                      'currency': plan.currency,
                    }),
                    style: theme.textTheme.titleLarge,
                  ),
                const SizedBox(height: AppSpacing.xs),
                FilledButton(
                  onPressed: busy ? null : onBuy,
                  child: TintText(context.tc('store.buy')),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Buys [plan]. Store purchases arrive with the store release; until then
/// test-mode accounts make a test purchase through the same server path.
Future<void> buyPlan(BuildContext context, StorePlan plan) async {
  final app = context.app;
  final account = app.account;
  final messenger = ScaffoldMessenger.of(context);
  void say(String key) => messenger.showSnackBar(
    SnackBar(content: TintText(app.texts.tinted(key))),
  );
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
      title: TintText(context.tc('store.test_title')),
      content: TintText(context.tc('store.test_body')),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialog, false),
          child: TintText(context.tc('common.cancel')),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(dialog, true),
          child: TintText(context.tc('store.test_buy')),
        ),
      ],
    ),
  );
  if (yes != true || !context.mounted) return;
  try {
    await app.backend.testPurchase(plan.id);
    await app.refreshAccount();
    say('store.bought');
  } catch (e) {
    if (context.mounted) showRoomError(context, e);
  }
}
