import 'package:brand/brand.dart';
import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart' as intl;
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../backend/backend.dart';
import '../core/app_state.dart';
import '../core/texts.dart';
import '../models/models.dart';
import '../ui/look.dart';
import '../ui/motion.dart';
import '../ui/pill_button.dart';
import '../ui/quiz_bot.dart';
import '../ui/soft_card.dart';
import '../ui/tint_text.dart';
import 'game/game_look.dart' show Enter;
import 'rooms/join_identity_screen.dart';
import 'store/ad_reward_card.dart';
import 'store/upgrade_screen.dart';

/// «حسابي»: my bot and name, saving progress (guests), the gold card,
/// my numbers, and the switches and links. What a guest sees besides
/// sign-in and settings is a dashboard choice (account.guest_sections).
class AccountTab extends StatelessWidget {
  const AccountTab({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final account = app.account;
    if (account == null) {
      return const Center(child: CircularProgressIndicator());
    }
    final guestSees = {
      for (final s
          in app.config?.setting<List<dynamic>>(
                'account.guest_sections',
                const [],
              ) ??
              const [])
        '$s',
    };
    bool shows(String section) =>
        !account.isGuest || guestSees.contains(section);
    final reminderAfter = settingNum(
      context,
      'guest.signup_reminder_after_matches',
    );

    final blocks = <Widget>[
      AppText('nav.account', style: Theme.of(context).textTheme.headlineMedium),
      if (account.isGuest &&
          reminderAfter > 0 &&
          account.matchesPlayed >= reminderAfter)
        _Note(text: context.tc('guest.signup_reminder')),
      if (shows('profile')) _ProfileCard(account: account),
      if (account.isGuest) const _SaveProgress(),
      if (shows('gold')) ...[
        _GoldCard(account: account),
        const AdRewardCard(placement: 'account'),
      ],
      if (shows('stats') && account.stats.isNotEmpty)
        _Stats(stats: account.stats),
      _Settings(account: account),
    ];
    return SafeArea(
      child: RefreshIndicator(
        onRefresh: app.refreshAccount,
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
      ),
    );
  }
}

/// A number setting from the dashboard (0 when missing).
int settingNum(BuildContext context, String key) =>
    (context.app.config?.setting<num>(key, 0) ?? 0).toInt();

/// Shows a failure in the player's language.
void showFailure(BuildContext context, Object error) {
  final key = error is BackendFailure && error.notAllowed
      ? 'common.not_allowed'
      : 'common.error';
  ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(content: TintText(context.tc(key))));
}

class _Note extends StatelessWidget {
  const _Note({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) => SoftCard(
    padding: const EdgeInsets.all(AppSpacing.md),
    child: Row(
      children: [
        Icon(Icons.info_rounded, color: context.palette.title),
        const SizedBox(width: AppSpacing.md),
        Expanded(child: TintText(text)),
      ],
    ),
  );
}

class _ProfileCard extends StatelessWidget {
  const _ProfileCard({required this.account});

  final AccountInfo account;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = context.palette;
    final look = BotLook.fromMap(account.bot);
    final color = botMainColor(context, look) ?? p.accent;
    final gold = account.isGold;
    return SoftCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 86,
                height: 86,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [Color.lerp(color, Colors.white, .35)!, color],
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: color.withValues(alpha: .5),
                      blurRadius: 30,
                      spreadRadius: -14,
                      offset: const Offset(0, 14),
                    ),
                  ],
                ),
                child: Center(child: QuizBot(look: look, size: 72)),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: AppSpacing.xs + 2,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        TintText(
                          account.displayName ??
                              context.tc('account.guest_name'),
                          style: theme.textTheme.titleLarge,
                        ),
                        if (gold) const GoldTag(),
                      ],
                    ),
                    if (account.isGuest)
                      TintText(
                        context.tc('account.guest_line'),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: p.sub,
                        ),
                      )
                    else if (account.email != null)
                      TintText(
                        account.email!,
                        textDirection: TextDirection.ltr,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: p.sub,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          PillButton(
            height: 44,
            color: Colors.white.withValues(alpha: .12),
            icon: Icons.edit_rounded,
            label: context.tc('account.edit_identity'),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const JoinIdentityScreen(),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The paid tier's word and icon from the dashboard, as a small tag.
class GoldTag extends StatelessWidget {
  const GoldTag({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
      decoration: ShapeDecoration(shape: const StadiumBorder(), color: p.gold),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(goldIcon(context), size: 13, color: p.ink),
          const SizedBox(width: 3),
          TintText(
            context.goldWord,
            style: Theme.of(context).textTheme.labelSmall
                ?.copyWith(color: p.ink),
          ),
        ],
      ),
    );
  }
}

/// The dashboard's gold icon (brand.gold_icon).
IconData goldIcon(BuildContext context) =>
    switch (context.app.config?.setting<String>('brand.gold_icon', '')) {
      'star' => Icons.star_rounded,
      'diamond' => Icons.diamond_rounded,
      'bolt' => Icons.bolt_rounded,
      _ => Icons.workspace_premium_rounded,
    };

/// A guest's «احفظ تقدّمك» with the sign-in buttons the dashboard turned on.
class _SaveProgress extends StatelessWidget {
  const _SaveProgress();

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final theme = Theme.of(context);
    final p = context.palette;
    final (main, _) = p.mode('by_format', index: 1);
    final google =
        app.config?.setting<bool>('auth.google_enabled', false) ?? false;
    final apple =
        app.config?.setting<bool>('auth.apple_enabled', false) ?? false;
    return Container(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.lg + 4,
        AppSpacing.lg,
        AppSpacing.lg,
      ),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.card + 2),
        gradient: LinearGradient(
          begin: AlignmentDirectional.topStart,
          end: AlignmentDirectional.bottomEnd,
          colors: [main, Color.lerp(main, Colors.black, .35)!],
        ),
        boxShadow: [
          BoxShadow(
            color: main.withValues(alpha: .5),
            blurRadius: 40,
            spreadRadius: -20,
            offset: const Offset(0, 20),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TintText(
            context.tc('account.save_title'),
            textAlign: TextAlign.center,
            style: theme.textTheme.titleLarge,
          ),
          const SizedBox(height: AppSpacing.xs),
          TintText(
            context.tc('account.save_body'),
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: Colors.white.withValues(alpha: .85),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          if (!google && !apple)
            TintText(
              context.tc('account.login_soon'),
              textAlign: TextAlign.center,
            ),
          if (google) const _GoogleButton(),
          if (apple) ...[
            const SizedBox(height: AppSpacing.sm),
            // Sign in with Apple arrives with the iPhone release (step 28).
            PillButton(
              color: const Color(0xFF0D0A14),
              icon: Icons.apple_rounded,
              label: context.tc('account.login_apple'),
              onPressed: null,
            ),
          ],
        ],
      ),
    );
  }
}

class _GoogleButton extends StatefulWidget {
  const _GoogleButton();

  @override
  State<_GoogleButton> createState() => _GoogleButtonState();
}

class _GoogleButtonState extends State<_GoogleButton> {
  bool _busy = false;

  Future<void> _signIn() async {
    final app = context.app;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      final outcome = await app.signInWithGoogle();
      final key = switch (outcome) {
        SignInOutcome.linked => 'account.google_linked',
        SignInOutcome.switchedAccount => 'account.google_switched',
        SignInOutcome.cancelled || SignInOutcome.redirecting => null,
      };
      if (key != null) {
        messenger.showSnackBar(SnackBar(content: TintText(app.t(key))));
      }
    } catch (_) {
      messenger.showSnackBar(
        SnackBar(content: TintText(app.t('account.google_failed'))),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => PillButton(
    light: true,
    icon: Icons.login_rounded,
    label: context.tc('account.login_google'),
    onPressed: _busy ? null : _signIn,
  );
}

/// The gold card: what gold gives, the plans and «اشترك», or until when
/// my subscription runs.
class _GoldCard extends StatefulWidget {
  const _GoldCard({required this.account});

  final AccountInfo account;

  @override
  State<_GoldCard> createState() => _GoldCardState();
}

class _GoldCardState extends State<_GoldCard> {
  late final Future<List<StorePlan>> _plans = context.app.backend.storePlans(
    storeName(),
  );
  int? _picked;
  bool _busy = false;

  Future<void> _subscribe(StorePlan plan) async {
    setState(() => _busy = true);
    try {
      await buyPlan(context, plan);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = context.palette;
    final account = widget.account;
    final gold = account.isGold;
    final until = account.tierExpiresAt;
    final ink = p.ink;
    final text = theme.textTheme.bodyMedium?.copyWith(
      color: ink,
      fontWeight: FontWeight.w600,
    );
    return Container(
      clipBehavior: Clip.antiAlias,
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.card),
        gradient: LinearGradient(
          begin: AlignmentDirectional.topStart,
          end: AlignmentDirectional.bottomEnd,
          colors: [
            Color.lerp(p.gold, Colors.white, .45)!,
            p.gold,
            Color.lerp(p.gold, Colors.black, .18)!,
          ],
        ),
      ),
      child: Stack(
        children: [
          PositionedDirectional(
            top: -24,
            end: -24,
            child: Icon(
              goldIcon(context),
              size: 120,
              color: Colors.white.withValues(alpha: .25),
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(goldIcon(context), color: ink),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: TintText(
                      context.tc(
                        gold ? 'account.gold_you' : 'account.gold_title',
                        {'gold': context.goldWord},
                      ),
                      style: theme.textTheme.titleMedium?.copyWith(color: ink),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.xs),
              TintText(
                gold
                    ? until == null
                          ? context.tc('account.gold_forever')
                          : context.tc('account.gold_until', {
                              'date': intl.DateFormat.yMMMd('ar')
                                  .format(until.toLocal()),
                            })
                    : context.tc('account.gold_text'),
                style: text,
              ),
              if (!gold)
                FutureBuilder<List<StorePlan>>(
                  future: _plans,
                  builder: (context, snap) {
                    final plans = [
                      for (final x in snap.data ?? const <StorePlan>[])
                        if (x.price != null) x,
                    ];
                    if (plans.isEmpty) return const SizedBox.shrink();
                    final best = plans.indexWhere((x) => x.badgeKey != null);
                    final picked = (_picked ?? (best < 0 ? 0 : best)).clamp(
                      0,
                      plans.length - 1,
                    );
                    String price(StorePlan x) => context.tc('store.price', {
                      'price': x.price,
                      'currency': x.currency,
                    });
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const SizedBox(height: AppSpacing.md),
                        Row(
                          children: [
                            for (final (i, x) in plans.indexed) ...[
                              if (i > 0) const SizedBox(width: AppSpacing.sm),
                              Expanded(
                                child: _PlanTile(
                                  name: context.tc('store.plan.${x.plan}'),
                                  price: price(x),
                                  badge: x.badgeKey == null
                                      ? null
                                      : context.tc(x.badgeKey!),
                                  on: i == picked,
                                  onTap: () => setState(() => _picked = i),
                                ),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: AppSpacing.md),
                        PillButton(
                          height: 50,
                          color: p.ink,
                          foreground: Colors.white,
                          label: context.tc('account.subscribe', {
                            'plan': AppTexts.plain(
                              context.tc('store.plan.${plans[picked].plan}'),
                            ),
                            'price': AppTexts.plain(price(plans[picked])),
                          }),
                          onPressed: _busy
                              ? null
                              : () => _subscribe(plans[picked]),
                        ),
                      ],
                    );
                  },
                ),
              const SizedBox(height: AppSpacing.sm),
              Center(
                child: TextButton(
                  style: TextButton.styleFrom(foregroundColor: ink),
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const UpgradeScreen(),
                    ),
                  ),
                  child: TintText(
                    context.tc('account.gold_all'),
                    style: theme.textTheme.labelLarge?.copyWith(color: ink),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PlanTile extends StatelessWidget {
  const _PlanTile({
    required this.name,
    required this.price,
    required this.on,
    required this.onTap,
    this.badge,
  });

  final String name;
  final String price;
  final String? badge;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = context.palette;
    return Semantics(
      button: true,
      selected: on,
      child: Pressable(
        onTap: onTap,
        child: Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.topCenter,
          children: [
            AnimatedContainer(
              duration: Motion.of(context, Motion.fast),
              width: double.infinity,
              padding: const EdgeInsets.symmetric(
                vertical: AppSpacing.sm + 2,
                horizontal: AppSpacing.xs,
              ),
              decoration: BoxDecoration(
                color: on ? Colors.white : Colors.white.withValues(alpha: .35),
                borderRadius: BorderRadius.circular(AppRadius.lg),
                border: Border.all(
                  color: on ? p.ink : Colors.transparent,
                  width: 2,
                ),
              ),
              child: Column(
                children: [
                  TintText(
                    name,
                    style: theme.textTheme.labelMedium?.copyWith(color: p.ink),
                  ),
                  FittedBox(
                    child: TintText(
                      price,
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: p.ink,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (badge != null)
              Positioned(
                top: -9,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.sm,
                  ),
                  decoration: ShapeDecoration(
                    shape: const StadiumBorder(),
                    color: p.ink,
                  ),
                  child: TintText(
                    badge!,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// My numbers: the counts as tiles, the favourites as lines.
class _Stats extends StatelessWidget {
  const _Stats({required this.stats});

  final Map<String, Object?> stats;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = context.palette;
    String value(String key) {
      final v = stats[key];
      if (v == null || (v is String && v.isEmpty)) {
        return context.tc('stats.none');
      }
      return key == 'correct_pct' ? '$v%' : '$v';
    }

    final counts = [
      for (final k in stats.keys)
        if (!k.startsWith('best_')) k,
    ];
    final best = [
      for (final k in stats.keys)
        if (k.startsWith('best_')) k,
    ];
    Color tint(String key) => switch (key) {
      'wins' => p.title,
      'correct_pct' => BrandColors.success,
      _ => Colors.white,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (counts.isNotEmpty)
          Row(
            children: [
              for (final (i, k) in counts.indexed) ...[
                if (i > 0) const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: SoftCard(
                    padding: const EdgeInsets.symmetric(
                      vertical: AppSpacing.md,
                      horizontal: AppSpacing.xs,
                    ),
                    child: Column(
                      children: [
                        FittedBox(
                          child: TintText(
                            value(k),
                            textDirection: TextDirection.ltr,
                            style: theme.textTheme.headlineSmall?.copyWith(
                              color: tint(k),
                            ),
                          ),
                        ),
                        TintText(
                          context.tc('stats.$k'),
                          textAlign: TextAlign.center,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: p.sub,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        for (final k in best) ...[
          const SizedBox(height: AppSpacing.sm),
          SoftCard(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.sm + 2,
            ),
            child: Row(
              children: [
                Expanded(
                  child: TintText(
                    context.tc('stats.$k'),
                    style: theme.textTheme.bodyMedium?.copyWith(color: p.sub),
                  ),
                ),
                Flexible(
                  child: TintText(
                    value(k),
                    textAlign: TextAlign.end,
                    style: theme.textTheme.titleSmall,
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

/// Sounds, vibration, notifications; muted players, privacy, contact and
/// signing out.
class _Settings extends StatelessWidget {
  const _Settings({required this.account});

  final AccountInfo account;

  Future<void> _set(
    BuildContext context, {
    bool? sounds,
    bool? vibration,
    bool? notifications,
  }) async {
    final app = context.app;
    try {
      await app.backend.updateSettings(
        soundsOn: sounds,
        vibrationOn: vibration,
        notifications: notifications,
      );
      await app.refreshAccount();
    } catch (e) {
      if (context.mounted) showFailure(context, e);
    }
  }

  Future<void> _open(BuildContext context, String url) async {
    final messenger = ScaffoldMessenger.of(context);
    final failed = context.tc('account.link_failed');
    final uri = Uri.tryParse(url);
    final ok =
        uri != null &&
        const {'https', 'mailto'}.contains(uri.scheme) &&
        await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok) messenger.showSnackBar(SnackBar(content: TintText(failed)));
  }

  Future<void> _signOut(BuildContext context) async {
    final app = context.app;
    final yes = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        content: TintText(context.tc('account.sign_out_confirm')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: TintText(context.tc('common.cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: TintText(context.tc('account.sign_out')),
          ),
        ],
      ),
    );
    if (yes == true) await app.signOut();
  }

  @override
  Widget build(BuildContext context) {
    final cfg = context.app.config;
    final privacy = cfg?.setting<String>('account.privacy_url', '') ?? '';
    final contact = cfg?.setting<String>('account.contact_url', '') ?? '';
    final danger = Theme.of(context).colorScheme.error;
    final rows = <Widget>[
      _SwitchRow(
        icon: Icons.volume_up_rounded,
        label: context.tc('settings.sounds'),
        value: account.soundsOn,
        onChanged: (v) => _set(context, sounds: v),
      ),
      _SwitchRow(
        icon: Icons.vibration_rounded,
        label: context.tc('settings.vibration'),
        value: account.vibrationOn,
        onChanged: (v) => _set(context, vibration: v),
      ),
      _SwitchRow(
        icon: Icons.notifications_rounded,
        label: context.tc('settings.notifications'),
        value: account.notifications,
        onChanged: (v) => _set(context, notifications: v),
      ),
      if (!account.isGuest)
        _LinkRow(
          icon: Icons.volume_off_rounded,
          label: context.tc('account.muted_title'),
          onTap: () => _showMuted(context),
        ),
      if (privacy.isNotEmpty)
        _LinkRow(
          icon: Icons.shield_rounded,
          label: context.tc('account.privacy'),
          onTap: () => _open(context, privacy),
        ),
      if (contact.isNotEmpty)
        _LinkRow(
          icon: Icons.help_rounded,
          label: context.tc('account.contact'),
          onTap: () => _open(context, contact),
        ),
      if (!account.isGuest)
        _LinkRow(
          icon: Icons.logout_rounded,
          label: context.tc('account.sign_out'),
          color: danger,
          onTap: () => _signOut(context),
        ),
    ];
    return SoftCard(
      padding: EdgeInsets.zero,
      // The rows' press ripple draws on this see-through surface.
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          children: [
            for (final (i, r) in rows.indexed) ...[
              if (i > 0)
                Divider(height: 1, color: Colors.white.withValues(alpha: .1)),
              r,
            ],
          ],
        ),
      ),
    );
  }
}

class _RowIcon extends StatelessWidget {
  const _RowIcon({required this.icon, this.color});

  final IconData icon;
  final Color? color;

  @override
  Widget build(BuildContext context) => Container(
    width: 34,
    height: 34,
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: .1),
      borderRadius: BorderRadius.circular(11),
    ),
    child: Icon(icon, size: 18, color: color ?? Colors.white),
  );
}

class _SwitchRow extends StatelessWidget {
  const _SwitchRow({
    required this.icon,
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final IconData icon;
  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: ListTile(
      minTileHeight: 58,
      leading: _RowIcon(icon: icon),
      title: TintText(label, style: Theme.of(context).textTheme.titleSmall),
      trailing: Switch(value: value, onChanged: onChanged),
      onTap: () => onChanged(!value),
    ),
  );
}

class _LinkRow extends StatelessWidget {
  const _LinkRow({
    required this.icon,
    required this.label,
    required this.onTap,
    this.color,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) => ListTile(
    minTileHeight: 58,
    leading: _RowIcon(icon: icon, color: color),
    title: TintText(
      label,
      style: Theme.of(context).textTheme.titleSmall?.copyWith(color: color),
    ),
    // Points the reading way (mirrors in Arabic).
    trailing: Icon(
      Icons.chevron_right_rounded,
      color: Colors.white.withValues(alpha: .5),
    ),
    onTap: onTap,
  );
}

/// The players I muted, with «إلغاء الكتم».
Future<void> _showMuted(BuildContext context) => showModalBottomSheet<void>(
  context: context,
  showDragHandle: true,
  builder: (_) => AppScope(
    state: context.app,
    child: Builder(
      builder: (context) {
        final app = context.app;
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              0,
              AppSpacing.lg,
              AppSpacing.lg,
            ),
            child: FutureBuilder<List<MutedUser>>(
              key: ValueKey(app.muted.length),
              future: app.backend.mutedUsers(),
              builder: (context, snap) {
                final list = snap.data;
                if (list == null) return const LinearProgressIndicator();
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TintText(
                      context.tc('account.muted_title'),
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    if (list.isEmpty)
                      TintText(context.tc('account.muted_empty'))
                    else
                      for (final m in list)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(Icons.volume_off_rounded),
                          title: TintText(m.name),
                          trailing: TextButton(
                            onPressed: () => app.unmuteUser(m.userId),
                            child: TintText(context.tc('account.unmute')),
                          ),
                        ),
                  ],
                );
              },
            ),
          ),
        );
      },
    ),
  ),
);

/// The store this device buys from.
String storeName() =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS ? 'apple' : 'google';
