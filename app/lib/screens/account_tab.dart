import 'package:brand/brand.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart' as intl;
import 'package:material_ui/material_ui.dart';

import '../backend/backend.dart';
import '../core/app_state.dart';
import '../ui/look.dart';
import '../ui/tint_text.dart';
import 'store/ad_reward_card.dart';
import 'store/upgrade_screen.dart';
import '../models/models.dart';

/// My account: profile, statistics, sign-in, subscription, settings.
class AccountTab extends StatelessWidget {
  const AccountTab({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final account = app.account;
    if (account == null) {
      return const Center(child: CircularProgressIndicator());
    }
    final reminderAfter =
        (app.config?.setting<num>('guest.signup_reminder_after_matches', 0) ??
                0)
            .toInt();
    // A guest sees only sign-in and settings; everything else appears once
    // they sign in (owner's request).
    final children = account.isGuest
        ? [
            if (reminderAfter > 0 &&
                account.matchesPlayed >= reminderAfter) ...[
              _ReminderCard(text: context.tc('guest.signup_reminder')),
              const SizedBox(height: AppSpacing.md),
            ],
            _LoginCard(account: account),
            const SizedBox(height: AppSpacing.md),
            const _SettingsButton(),
          ]
        : [
            _ProfileCard(account: account),
            const SizedBox(height: AppSpacing.md),
            _StatsCard(stats: account.stats),
            const SizedBox(height: AppSpacing.md),
            _SubscriptionCard(account: account),
            const SizedBox(height: AppSpacing.md),
            _Section(
              title: context.tc('account.muted_title'),
              // Rebuilds when the mute list changes (app.muted).
              child: FutureBuilder<List<MutedUser>>(
                key: ValueKey(app.muted.length),
                future: app.backend.mutedUsers(),
                builder: (context, snap) {
                  final list = snap.data;
                  if (list == null) return const LinearProgressIndicator();
                  if (list.isEmpty) {
                    return TintText(context.tc('account.muted_empty'));
                  }
                  return Column(
                    children: [
                      for (final m in list)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(Icons.volume_off_outlined),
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
            const SizedBox(height: AppSpacing.md),
            const _SettingsButton(),
            const SizedBox(height: AppSpacing.md),
            _LoginCard(account: account),
          ];
    return RefreshIndicator(
      onRefresh: app.refreshAccount,
      child: ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: children,
      ),
    );
  }
}

/// Opens the settings in a bottom sheet.
class _SettingsButton extends StatelessWidget {
  const _SettingsButton();

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ListTile(
        leading: const Icon(Icons.settings_outlined),
        title: TintText(context.tc('account.settings_title')),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => showModalBottomSheet<void>(
          context: context,
          showDragHandle: true,
          builder: (sheetContext) => SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                0,
                AppSpacing.lg,
                AppSpacing.lg,
              ),
              // Rebuilds with the account after each change.
              child: Builder(
                builder: (context) {
                  final account = context.app.account;
                  return account == null
                      ? const SizedBox.shrink()
                      : _SettingsCard(account: account);
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Shows a failure in the player's language.
void showFailure(BuildContext context, Object error) {
  final key = error is BackendFailure && error.notAllowed
      ? 'common.not_allowed'
      : 'common.error';
  ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(content: TintText(context.tc(key))));
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TintText(title, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: AppSpacing.md),
            child,
          ],
        ),
      ),
    );
  }
}

class PlayerAvatar extends StatelessWidget {
  const PlayerAvatar({super.key, this.url, this.radius = 40});

  final String? url;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return CircleAvatar(
      radius: radius,
      backgroundColor: scheme.primaryContainer,
      foregroundImage: url == null ? null : NetworkImage(url!),
      child: Icon(Icons.person, size: radius, color: scheme.onPrimaryContainer),
    );
  }
}

class _ProfileCard extends StatelessWidget {
  const _ProfileCard({required this.account});

  final AccountInfo account;

  Future<void> _editName(BuildContext context) async {
    final app = context.app;
    final maxLen =
        (app.config?.setting<num>('profile.name_max_length', 20) ?? 20).toInt();
    final name = await showDialog<String>(
      context: context,
      builder: (_) =>
          _NameDialog(initial: account.displayName ?? '', maxLength: maxLen),
    );
    if (name == null || !context.mounted) return;
    try {
      await app.backend.updateProfile(displayName: name);
      await app.refreshAccount();
    } catch (e) {
      if (context.mounted) showFailure(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final extras = theme.extension<BrandExtras>()!;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Row(
          children: [
            Stack(
              children: [
                PlayerAvatar(url: account.pictureUrl),
                PositionedDirectional(
                  end: 0,
                  bottom: 0,
                  child: IconButton.filledTonal(
                    tooltip: context.t('account.change_picture'),
                    iconSize: 18,
                    visualDensity: VisualDensity.compact,
                    onPressed: () => showModalBottomSheet<void>(
                      context: context,
                      showDragHandle: true,
                      builder: (_) => AppScope(
                        state: context.app,
                        child: _PictureSheet(account: account),
                      ),
                    ),
                    icon: const Icon(Icons.photo_camera_outlined),
                  ),
                ),
              ],
            ),
            const SizedBox(width: AppSpacing.lg),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: TintText(
                          account.displayName ??
                              context.tc('account.guest_name'),
                          style: theme.textTheme.titleLarge,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      IconButton(
                        tooltip: context.t('account.edit_name'),
                        onPressed: () => _editName(context),
                        icon: const Icon(Icons.edit_outlined),
                      ),
                    ],
                  ),
                  Wrap(
                    spacing: AppSpacing.sm,
                    children: [
                      Chip(
                        avatar: Icon(
                          Icons.workspace_premium,
                          size: 18,
                          color: extras.accent,
                        ),
                        label: TintText(account.tierBadge ?? account.tierName),
                      ),
                      if (account.isGuest)
                        Chip(
                          label: TintText(context.tc('account.guest_badge')),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NameDialog extends StatefulWidget {
  const _NameDialog({required this.initial, required this.maxLength});

  final String initial;
  final int maxLength;

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final _c = TextEditingController(text: widget.initial);
  String? _error;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _c.text.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (name.isEmpty) {
      setState(() => _error = context.t('account.name_empty'));
      return;
    }
    if (name.characters.length > widget.maxLength) {
      setState(
        () => _error = context.t('account.name_too_long', {
          'max': widget.maxLength,
        }),
      );
      return;
    }
    Navigator.pop(context, name);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: TintText(context.tc('account.edit_name')),
      content: TextField(
        controller: _c,
        autofocus: true,
        maxLength: widget.maxLength,
        onSubmitted: (_) => _submit(),
        decoration: InputDecoration(
          labelText: context.t('account.name_label'),
          labelStyle: TextStyle(color: context.textColor('account.name_label')),
          errorText: _error,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: TintText(context.tc('common.cancel')),
        ),
        FilledButton(
          onPressed: _submit,
          child: TintText(context.tc('common.save')),
        ),
      ],
    );
  }
}

/// Ready-made avatars, plus own photo for registered players.
class _PictureSheet extends StatefulWidget {
  const _PictureSheet({required this.account});

  final AccountInfo account;

  @override
  State<_PictureSheet> createState() => _PictureSheetState();
}

class _PictureSheetState extends State<_PictureSheet> {
  late final Future<List<AvatarInfo>> _avatars = context.app.backend.avatars();
  bool _busy = false;

  Future<void> _run(Future<void> Function() action) async {
    setState(() => _busy = true);
    final app = context.app;
    try {
      await action();
      await app.refreshAccount();
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) showFailure(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _uploadPhoto() async {
    final app = context.app;
    final maxBytes =
        (app.config?.setting<num>('media.avatar_max_bytes', 0) ?? 0).toInt();
    final file = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 512,
      maxHeight: 512,
      imageQuality: 85,
    );
    if (file == null || !mounted) return;
    final bytes = await file.readAsBytes();
    if (maxBytes > 0 && bytes.length > maxBytes) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: TintText(
            context.tc('account.photo_too_big', {
              'max': (maxBytes / (1024 * 1024)).toStringAsFixed(1),
            }),
          ),
        ),
      );
      return;
    }
    final name = file.name.toLowerCase();
    final ext = name.contains('.') ? name.split('.').last : 'jpg';
    final type = file.mimeType ?? (ext == 'png' ? 'image/png' : 'image/jpeg');
    await _run(() async {
      final path = await app.backend.uploadProfilePhoto(
        bytes,
        extension: ext,
        contentType: type,
      );
      await app.backend.updateProfile(customAvatarPath: path);
    });
  }

  @override
  Widget build(BuildContext context) {
    final account = widget.account;
    final backend = context.app.backend;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          0,
          AppSpacing.lg,
          AppSpacing.lg,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TintText(
              context.tc('account.avatars_title'),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: AppSpacing.md),
            FutureBuilder<List<AvatarInfo>>(
              future: _avatars,
              builder: (context, snap) {
                if (!snap.hasData) {
                  return const SizedBox(
                    height: 80,
                    child: Center(child: CircularProgressIndicator()),
                  );
                }
                final list = snap.data!;
                if (list.isEmpty) {
                  return TintText(context.tc('account.avatars_empty'));
                }
                return Wrap(
                  spacing: AppSpacing.md,
                  runSpacing: AppSpacing.md,
                  children: [
                    for (final a in list)
                      InkWell(
                        customBorder: const CircleBorder(),
                        onTap: _busy
                            ? null
                            : () => _run(
                                () => backend.updateProfile(
                                  avatarId: a.id,
                                  clearCustomAvatar: true,
                                ),
                              ),
                        child: Container(
                          padding: const EdgeInsets.all(AppSpacing.xs),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              width: 3,
                              color:
                                  a.id == account.avatarId &&
                                      account.customAvatarUrl == null
                                  ? Theme.of(context).colorScheme.primary
                                  : Colors.transparent,
                            ),
                          ),
                          child: PlayerAvatar(url: a.url, radius: 28),
                        ),
                      ),
                  ],
                );
              },
            ),
            const SizedBox(height: AppSpacing.lg),
            if (account.isGuest)
              TintText(context.tc('account.upload_photo_guest'))
            else ...[
              OutlinedButton.icon(
                onPressed: _busy ? null : _uploadPhoto,
                icon: const Icon(Icons.upload),
                label: TintText(context.tc('account.upload_photo')),
              ),
              if (account.customAvatarUrl != null)
                TextButton(
                  onPressed: _busy
                      ? null
                      : () => _run(
                          () => backend.updateProfile(clearCustomAvatar: true),
                        ),
                  child: TintText(context.tc('account.remove_photo')),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ReminderCard extends StatelessWidget {
  const _ReminderCard({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      color: scheme.tertiaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Row(
          children: [
            Icon(Icons.info_outline, color: scheme.onTertiaryContainer),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: TintText(
                text,
                style: TextStyle(color: scheme.onTertiaryContainer),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatsCard extends StatelessWidget {
  const _StatsCard({required this.stats});

  final Map<String, Object?> stats;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    String value(String key) {
      final v = stats[key];
      if (v == null || (v is String && v.isEmpty)) {
        return context.tc('stats.none');
      }
      return key == 'correct_pct' ? '$v%' : '$v';
    }

    return _Section(
      title: context.tc('account.stats_title'),
      child: Wrap(
        spacing: AppSpacing.md,
        runSpacing: AppSpacing.md,
        children: [
          for (final key in stats.keys)
            SizedBox(
              width: 140,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Numbers read left-to-right inside the Arabic layout.
                  TintText(
                    value(key),
                    textDirection: stats[key] is num ? TextDirection.ltr : null,
                    style: theme.textTheme.headlineSmall,
                  ),
                  TintText(
                    context.tc('stats.$key'),
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _LoginCard extends StatelessWidget {
  const _LoginCard({required this.account});

  final AccountInfo account;

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    if (!account.isGuest) {
      return _Section(
        title: context.tc('account.login_title'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TintText(
              context.tc('account.signed_in_as', {
                'email': account.email ?? '',
              }),
            ),
            const SizedBox(height: AppSpacing.md),
            OutlinedButton.icon(
              icon: const Icon(Icons.logout),
              label: TintText(context.tc('account.sign_out')),
              onPressed: () async {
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
              },
            ),
          ],
        ),
      );
    }
    final google =
        app.config?.setting<bool>('auth.google_enabled', false) ?? false;
    final apple =
        app.config?.setting<bool>('auth.apple_enabled', false) ?? false;
    return _Section(
      title: context.tc('account.login_title'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TintText(context.tc('account.login_hint')),
          const SizedBox(height: AppSpacing.md),
          if (!google && !apple) TintText(context.tc('account.login_soon')),
          if (google) const _GoogleButton(),
          if (apple) ...[
            const SizedBox(height: AppSpacing.sm),
            FilledButton.icon(
              onPressed: null,
              icon: const Icon(Icons.apple),
              label: TintText(context.tc('account.login_apple')),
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
  Widget build(BuildContext context) {
    return FilledButton.icon(
      onPressed: _busy ? null : _signIn,
      icon: _busy
          ? const SizedBox.square(
              dimension: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : const Icon(Icons.login),
      label: TintText(context.tc('account.login_google')),
    );
  }
}

class _SubscriptionCard extends StatelessWidget {
  const _SubscriptionCard({required this.account});

  final AccountInfo account;

  @override
  Widget build(BuildContext context) {
    final until = account.tierExpiresAt;
    return _Section(
      title: context.tc('account.subscription_title'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TintText(context.tc('account.tier', {'tier': account.tierName})),
          if (until != null)
            TintText(
              context.tc('account.tier_until', {
                'date': intl.DateFormat.yMMMd('ar').format(until.toLocal()),
              }),
            ),
          const SizedBox(height: AppSpacing.md),
          FilledButton.tonalIcon(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const UpgradeScreen()),
            ),
            icon: const Icon(Icons.workspace_premium),
            label: TintText(context.tc('account.upgrade')),
          ),
          const SizedBox(height: AppSpacing.md),
          const AdRewardCard(placement: 'account'),
        ],
      ),
    );
  }
}

class _SettingsCard extends StatelessWidget {
  const _SettingsCard({required this.account});

  final AccountInfo account;

  Future<void> _set(
    BuildContext context, {
    bool? sounds,
    bool? notifications,
  }) async {
    final app = context.app;
    try {
      await app.backend.updateSettings(
        soundsOn: sounds,
        notifications: notifications,
      );
      await app.refreshAccount();
    } catch (e) {
      if (context.mounted) showFailure(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    return _Section(
      title: context.tc('account.settings_title'),
      child: Column(
        children: [
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            secondary: const Icon(Icons.volume_up_outlined),
            title: TintText(context.tc('settings.sounds')),
            value: account.soundsOn,
            onChanged: (v) => _set(context, sounds: v),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            secondary: const Icon(Icons.notifications_outlined),
            title: TintText(context.tc('settings.notifications')),
            value: account.notifications,
            onChanged: (v) => _set(context, notifications: v),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.language),
            title: TintText(context.tc('settings.language')),
            trailing: TintText(context.tc('settings.language_ar')),
          ),
        ],
      ),
    );
  }
}
