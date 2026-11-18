/// Gold plans, the tier comparison and rewarded-ad progress.
library;

String _ar(Object? json) =>
    json is Map ? (json['ar'] as String? ?? '') : (json as String? ?? '');

/// One plan of one store. The store's own price wins once it is known;
/// [price] is what the dashboard says until then.
class StorePlan {
  const StorePlan({
    required this.id,
    required this.plan,
    required this.productId,
    required this.store,
    this.durationDays,
    this.renewing = true,
    this.price,
    this.currency = 'SAR',
    this.strikePrice,
    this.discountPct,
    this.badgeKey,
  });

  factory StorePlan.fromJson(Map<String, dynamic> j) {
    final price = (j['price'] as Map? ?? const {}).cast<String, dynamic>();
    final strike = (j['strike_price'] as Map? ?? const {})
        .cast<String, dynamic>();
    final currency = price.keys.firstOrNull ?? 'SAR';
    return StorePlan(
      id: j['id'] as String,
      plan: j['plan'] as String,
      productId: j['product_id'] as String,
      store: j['store'] as String,
      durationDays: (j['duration_days'] as num?)?.toInt(),
      renewing: j['renewing'] != false,
      price: price[currency] as num?,
      currency: currency,
      strikePrice: strike[currency] as num?,
      discountPct: j['discount_pct'] as num?,
      badgeKey: j['badge_text_key'] as String?,
    );
  }

  final String id;

  /// daily | monthly | yearly (texts: `store.plan.<plan>`)
  final String plan;
  final String productId;
  final String store;
  final int? durationDays;
  final bool renewing;
  final num? price;
  final String currency;
  final num? strikePrice;
  final num? discountPct;
  final String? badgeKey;
}

/// One tier feature, as the normal and the gold tier have it.
class TierFeatureRow {
  const TierFeatureRow({
    required this.key,
    required this.name,
    required this.normal,
    required this.gold,
  });

  final String key;
  final String name;
  final Object? normal;
  final Object? gold;
}

class AdReward {
  const AdReward({required this.kind, this.endsAt, this.inRoom = false});

  /// match | minutes
  final String kind;
  final DateTime? endsAt;

  /// A one-match reward already used by an open room.
  final bool inRoom;
}

class AdStatus {
  const AdStatus({
    this.enabled = false,
    this.eligible = false,
    this.required = 0,
    this.watched = 0,
    this.rewardsToday = 0,
    this.dailyLimit = 0,
    this.rewardKind = 'match',
    this.rewardMinutes = 0,
    this.placements = const [],
    this.active,
  });

  factory AdStatus.fromJson(Map<String, dynamic> j) {
    final a = j['active'] as Map?;
    return AdStatus(
      enabled: j['enabled'] == true,
      eligible: j['eligible'] == true,
      required: (j['required'] as num? ?? 0).toInt(),
      watched: (j['watched'] as num? ?? 0).toInt(),
      rewardsToday: (j['rewards_today'] as num? ?? 0).toInt(),
      dailyLimit: (j['daily_limit'] as num? ?? 0).toInt(),
      rewardKind: j['reward_kind'] as String? ?? 'match',
      rewardMinutes: (j['reward_minutes'] as num? ?? 0).toInt(),
      placements: [
        for (final p in (j['placements'] as List? ?? const [])) '$p',
      ],
      active: a == null
          ? null
          : AdReward(
              kind: a['kind'] as String? ?? 'match',
              endsAt: a['ends_at'] == null
                  ? null
                  : DateTime.parse(a['ends_at'] as String),
              inRoom: a['in_room'] == true,
            ),
    );
  }

  final bool enabled;
  final bool eligible;
  final int required;
  final int watched;
  final int rewardsToday;
  final int dailyLimit;
  final String rewardKind;
  final int rewardMinutes;
  final List<String> placements;
  final AdReward? active;

  bool get limitReached => dailyLimit > 0 && rewardsToday >= dailyLimit;

  bool shows(String placement) =>
      enabled && eligible && placements.contains(placement);
}

String featureName(Object? json) => _ar(json);
