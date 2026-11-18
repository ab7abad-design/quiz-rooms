import 'package:quiz_rooms/backend/backend.dart';

/// In-memory gold plans and ad progress for widget tests (the rules are
/// tested on the server).
mixin FakeStore {
  final storeCalls = <String>[];
  AdStatus ads = const AdStatus();

  Future<List<StorePlan>> storePlans(String store) async => [
    StorePlan(
      id: 'p1',
      plan: 'daily',
      productId: 'gold_daily',
      store: store,
      durationDays: 1,
      renewing: false,
      price: 6,
    ),
    StorePlan(
      id: 'p2',
      plan: 'monthly',
      productId: 'gold_monthly',
      store: store,
      durationDays: 30,
      price: 23,
    ),
    StorePlan(
      id: 'p3',
      plan: 'yearly',
      productId: 'gold_yearly',
      store: store,
      durationDays: 365,
      price: 99,
      badgeKey: 'store.badge.best_value',
    ),
  ];

  Future<List<TierFeatureRow>> tierComparison() async => const [
    TierFeatureRow(key: 'max_teams', name: 'أقصى عدد فرق', normal: 2, gold: 6),
    TierFeatureRow(
      key: 'exclusive_chat',
      name: 'نصوص دردشة حصرية',
      normal: false,
      gold: true,
    ),
  ];

  Future<void> testPurchase(String productId) async =>
      storeCalls.add('buy $productId');

  Future<AdStatus> adStatus() async => ads;

  Future<AdStatus> recordTestAdView() async {
    storeCalls.add('ad view');
    final watched = ads.watched + 1;
    final done = watched >= ads.required;
    ads = AdStatus(
      enabled: ads.enabled,
      eligible: ads.eligible,
      required: ads.required,
      watched: done ? 0 : watched,
      rewardsToday: ads.rewardsToday + (done ? 1 : 0),
      dailyLimit: ads.dailyLimit,
      rewardKind: ads.rewardKind,
      placements: ads.placements,
      active: done ? const AdReward(kind: 'match') : null,
    );
    return ads;
  }
}
