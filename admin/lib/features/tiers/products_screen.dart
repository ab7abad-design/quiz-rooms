import 'package:brand/brand.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/admin_scope.dart';
import '../../backend/admin_backend.dart';
import '../../ui/common.dart';

/// Store plans (daily / monthly / yearly) linked to tiers. The real price is
/// set in Google Play / App Store; here: the product id, crossed-out price,
/// discount and badge shown in the app.
class ProductsScreen extends StatelessWidget {
  const ProductsScreen({super.key});

  static const currency = 'SAR';
  static const stores = ['google', 'apple'];

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final backend = context.backend;
    return AsyncLoader<(List<DbRow>, List<DbRow>)>(
      load: () async => (
        await backend.fetch(
          'store_products',
          orderBy: const [OrderBy('sort'), OrderBy('store')],
        ),
        await backend.fetch('tiers', orderBy: const [OrderBy('rank')]),
      ),
      builder: (context, data, reload) {
        final (products, tiers) = data;
        final tierName = {
          for (final t in tiers) t['id'] as String: arText(t['name']),
        };
        return ListView(
          padding: const EdgeInsets.only(bottom: AppSpacing.xxl),
          children: [
            PageHeader(
              title: l10n.sectionProducts,
              subtitle: l10n.productsSubtitle,
              actions: [
                FilledButton.icon(
                  onPressed: () => _edit(context, null, tiers, reload),
                  icon: const Icon(Icons.add),
                  label: Text(l10n.productAdd),
                ),
              ],
            ),
            if (products.isEmpty)
              SizedBox(
                height: 240,
                child: EmptyState(
                  message: l10n.productsEmpty,
                  icon: Icons.sell,
                ),
              ),
            for (final p in products)
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.xl,
                  0,
                  AppSpacing.xl,
                  AppSpacing.sm,
                ),
                child: Card(
                  child: ListTile(
                    leading: Icon(
                      p['store'] == 'apple' ? Icons.apple : Icons.shop,
                    ),
                    title: Text(
                      '${tierName[p['tier_id']] ?? ''} · ${p['plan']}',
                    ),
                    subtitle: KeyLabel(p['product_id'] as String),
                    trailing: Text(
                      p['enabled'] == true ? l10n.enabled : l10n.disabled,
                    ),
                    onTap: () => _edit(context, p, tiers, reload),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  Future<void> _edit(
    BuildContext context,
    DbRow? row,
    List<DbRow> tiers,
    VoidCallback reload,
  ) async {
    final l10n = context.l10n;
    final backend = context.backend;
    final plan = TextEditingController(text: row?['plan'] as String? ?? '');
    final productId = TextEditingController(
      text: row?['product_id'] as String? ?? '',
    );
    final days = TextEditingController(
      text: row?['duration_days']?.toString() ?? '',
    );
    final price = TextEditingController(
      text: (row?['price'] as Map?)?[currency]?.toString() ?? '',
    );
    final strike = TextEditingController(
      text: (row?['strike_price'] as Map?)?[currency]?.toString() ?? '',
    );
    final discount = TextEditingController(
      text: row?['discount_pct']?.toString() ?? '',
    );
    final badge = TextEditingController(
      text: row?['badge_text_key'] as String? ?? '',
    );
    final sort = TextEditingController(text: '${row?['sort'] ?? 0}');
    String? tierId =
        row?['tier_id'] as String? ??
        tiers.where((t) => t['default_for'] == null).firstOrNull?['id']
            as String?;
    String store = row?['store'] as String? ?? stores.first;
    bool renewing = row?['renewing'] as bool? ?? true;
    bool enabled = row?['enabled'] as bool? ?? true;

    Widget ltrField(TextEditingController c, String label, {String? help}) =>
        Directionality(
          textDirection: TextDirection.ltr,
          child: TextField(
            controller: c,
            decoration: InputDecoration(labelText: label, helperText: help),
          ),
        );

    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setLocal) => AlertDialog(
          title: Text(row == null ? l10n.productAdd : l10n.productEdit),
          content: SizedBox(
            width: 460,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<String>(
                    isExpanded: true,
                    initialValue: tierId,
                    decoration: InputDecoration(labelText: l10n.tier),
                    items: [
                      for (final t in tiers)
                        DropdownMenuItem(
                          value: t['id'] as String,
                          child: Text(arText(t['name'])),
                        ),
                    ],
                    onChanged: (v) => setLocal(() => tierId = v),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  DropdownButtonFormField<String>(
                    isExpanded: true,
                    initialValue: store,
                    decoration: InputDecoration(labelText: l10n.store),
                    items: [
                      DropdownMenuItem(
                        value: 'google',
                        child: Text(l10n.storeGoogle),
                      ),
                      DropdownMenuItem(
                        value: 'apple',
                        child: Text(l10n.storeApple),
                      ),
                    ],
                    onChanged: (v) => setLocal(() => store = v!),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  ltrField(plan, l10n.plan, help: l10n.planHelp),
                  const SizedBox(height: AppSpacing.md),
                  ltrField(productId, l10n.productId),
                  const SizedBox(height: AppSpacing.md),
                  ltrField(
                    days,
                    l10n.durationDays,
                    help: l10n.durationDaysHelp,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  ltrField(
                    price,
                    l10n.displayPrice(currency),
                    help: l10n.displayPriceHelp,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  ltrField(strike, l10n.strikePrice(currency)),
                  const SizedBox(height: AppSpacing.md),
                  ltrField(discount, l10n.discountPct),
                  const SizedBox(height: AppSpacing.md),
                  ltrField(
                    badge,
                    l10n.badgeTextKey,
                    help: l10n.badgeTextKeyHelp,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  ltrField(sort, l10n.sortOrder),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(l10n.renewing),
                    value: renewing,
                    onChanged: (v) => setLocal(() => renewing = v),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(l10n.enabled),
                    value: enabled,
                    onChanged: (v) => setLocal(() => enabled = v),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(l10n.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(l10n.save),
            ),
          ],
        ),
      ),
    );
    if (ok != true || !context.mounted) return;

    int? optInt(String s) => s.trim().isEmpty ? null : int.tryParse(s.trim());
    num? optNum(String s) => s.trim().isEmpty ? null : num.tryParse(s.trim());
    final badInput =
        tierId == null ||
        plan.text.trim().isEmpty ||
        productId.text.trim().isEmpty ||
        int.tryParse(sort.text.trim()) == null ||
        (days.text.trim().isNotEmpty && optInt(days.text) == null) ||
        (price.text.trim().isNotEmpty && optNum(price.text) == null) ||
        (strike.text.trim().isNotEmpty && optNum(strike.text) == null) ||
        (discount.text.trim().isNotEmpty && optNum(discount.text) == null);
    if (badInput) {
      showErrorSnack(context, UserMessage(l10n.fixInvalidFields));
      return;
    }
    final values = <String, dynamic>{
      'tier_id': tierId,
      'store': store,
      'plan': plan.text.trim(),
      'product_id': productId.text.trim(),
      'duration_days': optInt(days.text),
      'price': {if (optNum(price.text) != null) currency: optNum(price.text)},
      'strike_price': {
        if (optNum(strike.text) != null) currency: optNum(strike.text),
      },
      'discount_pct': optNum(discount.text),
      'badge_text_key': badge.text.trim().isEmpty ? null : badge.text.trim(),
      'sort': int.parse(sort.text.trim()),
      'renewing': renewing,
      'enabled': enabled,
    };
    final saved = await runSave(
      context,
      () => row == null
          ? backend.insert('store_products', values)
          : backend.update('store_products', {'id': row['id']}, values),
    );
    if (saved) reload();
  }
}
