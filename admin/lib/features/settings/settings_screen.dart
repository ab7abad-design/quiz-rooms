import 'package:brand/brand.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/admin_scope.dart';
import '../../backend/admin_backend.dart';
import '../../l10n/app_localizations.dart';
import '../../ui/common.dart';
import '../../ui/value_fields.dart';

/// Every single setting (timers, limits, retention, ads, media...) grouped by
/// section, plus forced-update versions.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  static String sectionName(AppLocalizations l10n, String section) =>
      switch (section) {
        'timers' => l10n.settingsSectionTimers,
        'rooms' => l10n.settingsSectionRooms,
        'answers' => l10n.settingsSectionAnswers,
        'chat' => l10n.settingsSectionChat,
        'retention' => l10n.settingsSectionRetention,
        'accounts' => l10n.settingsSectionAccounts,
        'subscriptions' => l10n.settingsSectionSubscriptions,
        'ads' => l10n.settingsSectionAds,
        'media' => l10n.settingsSectionMedia,
        'staff' => l10n.settingsSectionStaff,
        _ => section,
      };

  @override
  Widget build(BuildContext context) {
    final backend = context.backend;
    final l10n = context.l10n;
    return AsyncLoader<(List<DbRow>, List<DbRow>)>(
      load: () async => (
        await backend.fetch(
          'app_settings',
          orderBy: const [OrderBy('section'), OrderBy('key')],
        ),
        await backend.fetch(
          'app_versions',
          orderBy: const [OrderBy('platform')],
        ),
      ),
      builder: (context, data, reload) {
        final (settings, versions) = data;
        final bySection = <String, List<DbRow>>{};
        for (final s in settings) {
          bySection.putIfAbsent(s['section'] as String, () => []).add(s);
        }
        return ListView(
          padding: const EdgeInsets.only(bottom: AppSpacing.xxl),
          children: [
            PageHeader(
              title: l10n.sectionSettings,
              subtitle: l10n.settingsSubtitle,
            ),
            for (final entry in bySection.entries)
              _SectionCard(
                title: sectionName(l10n, entry.key),
                children: [
                  for (final s in entry.value)
                    SettingTile(key: ValueKey(s['key']), setting: s),
                ],
              ),
            _SectionCard(
              title: l10n.appVersionsTitle,
              subtitle: l10n.appVersionsSubtitle,
              children: [
                for (final v in versions)
                  _VersionTile(key: ValueKey(v['platform']), row: v),
              ],
            ),
          ],
        );
      },
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({
    required this.title,
    required this.children,
    this.subtitle,
  });

  final String title;
  final String? subtitle;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.xl,
        AppSpacing.md,
        AppSpacing.xl,
        0,
      ),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(title, style: theme.textTheme.titleMedium),
              if (subtitle != null)
                Text(subtitle!, style: theme.textTheme.bodySmall),
              const SizedBox(height: AppSpacing.sm),
              ...children,
            ],
          ),
        ),
      ),
    );
  }
}

/// One setting: its description, key and an editor with its own save button.
class SettingTile extends StatefulWidget {
  const SettingTile({super.key, required this.setting});

  final DbRow setting;

  @override
  State<SettingTile> createState() => _SettingTileState();
}

class _SettingTileState extends State<SettingTile> {
  late Object? _saved = widget.setting['value'];
  late Object? _draft = _saved;
  bool _saving = false;

  String get _key => widget.setting['key'] as String;
  ValueKind get _kind => valueKindOf(widget.setting['value_type'] as String);
  bool get _dirty =>
      !identical(_draft, invalid) && _draft.toString() != _saved.toString();

  Future<void> _save(Object? value) async {
    setState(() => _saving = true);
    final ok = await runSave(
      context,
      () => context.backend.update(
        'app_settings',
        {'key': _key},
        {'value': value},
      ),
    );
    if (!mounted) return;
    setState(() {
      _saving = false;
      if (ok) _saved = value;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final description = arText(widget.setting['description']);
    final editor = ValueEditor(
      value: _kind == ValueKind.bool ? _draft : _saved,
      kind: _kind,
      onChanged: (v) {
        setState(() => _draft = v);
        if (_kind == ValueKind.bool) _save(v);
      },
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      child: Wrap(
        spacing: AppSpacing.lg,
        runSpacing: AppSpacing.sm,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          SizedBox(
            width: 320,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  description.isEmpty ? _key : description,
                  style: theme.textTheme.bodyLarge,
                ),
                KeyLabel(_key),
              ],
            ),
          ),
          SizedBox(
            width: _kind == ValueKind.json ? 420 : 200,
            child: _kind == ValueKind.bool
                ? Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: editor,
                  )
                : editor,
          ),
          if (_kind != ValueKind.bool)
            FilledButton.tonal(
              onPressed: _dirty && !_saving ? () => _save(_draft) : null,
              child: Text(l10n.save),
            ),
        ],
      ),
    );
  }
}

class _VersionTile extends StatefulWidget {
  const _VersionTile({super.key, required this.row});

  final DbRow row;

  @override
  State<_VersionTile> createState() => _VersionTileState();
}

class _VersionTileState extends State<_VersionTile> {
  late final _min = TextEditingController(
    text: widget.row['min_version'] as String,
  );
  late final _latest = TextEditingController(
    text: widget.row['latest_version'] as String,
  );
  late final _url = TextEditingController(
    text: widget.row['store_url'] as String? ?? '',
  );
  static final _semver = RegExp(r'^\d+\.\d+\.\d+$');

  @override
  void dispose() {
    _min.dispose();
    _latest.dispose();
    _url.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    Widget ltr(Widget w) =>
        Directionality(textDirection: TextDirection.ltr, child: w);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      child: Wrap(
        spacing: AppSpacing.md,
        runSpacing: AppSpacing.sm,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          SizedBox(
            width: 80,
            child: KeyLabel(widget.row['platform'] as String),
          ),
          SizedBox(
            width: 140,
            child: ltr(
              TextField(
                controller: _min,
                decoration: InputDecoration(labelText: l10n.minVersion),
              ),
            ),
          ),
          SizedBox(
            width: 140,
            child: ltr(
              TextField(
                controller: _latest,
                decoration: InputDecoration(labelText: l10n.latestVersion),
              ),
            ),
          ),
          SizedBox(
            width: 320,
            child: ltr(
              TextField(
                controller: _url,
                decoration: InputDecoration(labelText: l10n.storeUrl),
              ),
            ),
          ),
          FilledButton.tonal(
            onPressed: () {
              if (!_semver.hasMatch(_min.text.trim()) ||
                  !_semver.hasMatch(_latest.text.trim())) {
                showErrorSnack(context, BackendFailure(l10n.invalidVersion));
                return;
              }
              runSave(
                context,
                () => context.backend.update(
                  'app_versions',
                  {'platform': widget.row['platform']},
                  {
                    'min_version': _min.text.trim(),
                    'latest_version': _latest.text.trim(),
                    'store_url': _url.text.trim().isEmpty
                        ? null
                        : _url.text.trim(),
                  },
                ),
              );
            },
            child: Text(l10n.save),
          ),
        ],
      ),
    );
  }
}
