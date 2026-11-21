import 'package:brand/brand.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/admin_scope.dart';
import '../../backend/admin_backend.dart';
import '../../l10n/app_localizations.dart';
import '../../ui/common.dart';

/// News shown in the app's «آخر الأخبار» page. Drafts stay hidden until
/// published; one featured item heads the page.
class NewsScreen extends StatelessWidget {
  const NewsScreen({super.key});

  static const kinds = ['update', 'contest', 'category', 'gold'];

  /// Where a news button may lead: an app place, or a web address.
  static const places = [
    'rooms',
    'modes',
    'profile',
    'account',
    'chat',
    'store',
  ];

  static String kindLabel(AppLocalizations l10n, String kind) => switch (kind) {
    'contest' => l10n.newsKindContest,
    'category' => l10n.newsKindCategory,
    'gold' => l10n.newsKindGold,
    _ => l10n.newsKindUpdate,
  };

  static String placeLabel(AppLocalizations l10n, String place) =>
      switch (place) {
        'rooms' => l10n.newsTargetRooms,
        'modes' => l10n.newsTargetModes,
        'profile' => l10n.newsTargetProfile,
        'account' => l10n.newsTargetAccount,
        'chat' => l10n.newsTargetChat,
        _ => l10n.newsTargetStore,
      };

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final backend = context.backend;
    return AsyncLoader<List<DbRow>>(
      load: () => backend.fetch(
        'news',
        orderBy: const [OrderBy('publish_at', ascending: false)],
      ),
      builder: (context, rows, reload) => ListView(
        padding: const EdgeInsets.only(bottom: AppSpacing.xxl),
        children: [
          PageHeader(
            title: l10n.sectionNews,
            subtitle: l10n.newsSubtitle,
            actions: [
              FilledButton.icon(
                onPressed: () => _edit(context, null, reload),
                icon: const Icon(Icons.add),
                label: Text(l10n.newsAdd),
              ),
            ],
          ),
          for (final r in rows)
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
                    r['featured'] == true
                        ? Icons.star
                        : Icons.campaign_outlined,
                  ),
                  title: Text(arText(r['title'])),
                  subtitle: Text(
                    [
                      kindLabel(l10n, r['kind'] as String),
                      r['published'] == true ? l10n.newsLive : l10n.newsDraft,
                      if (r['event_at'] != null)
                        '${l10n.newsEventAt}: ${_shortDate(r['event_at'] as String)}',
                    ].join(' · '),
                  ),
                  onTap: () => _edit(context, r, reload),
                  trailing: IconButton(
                    tooltip: l10n.delete,
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () async {
                      final yes = await confirmAction(
                        context,
                        title: l10n.newsDeleteTitle,
                        body: arText(r['title']),
                        destructive: true,
                      );
                      if (!yes || !context.mounted) return;
                      if (await runSave(
                        context,
                        () => backend.remove('news', {'id': r['id']}),
                      )) {
                        reload();
                      }
                    },
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  static String _shortDate(String iso) {
    final d = DateTime.parse(iso).toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${d.year}/${two(d.month)}/${two(d.day)} ${two(d.hour)}:${two(d.minute)}';
  }

  Future<void> _edit(
    BuildContext context,
    DbRow? row,
    VoidCallback reload,
  ) async {
    final backend = context.backend;
    final values = await showDialog<DbRow>(
      context: context,
      builder: (_) => _NewsDialog(row: row),
    );
    if (values == null || !context.mounted) return;
    final ok = await runSave(
      context,
      () => row == null
          ? backend.insert('news', values)
          : backend.update('news', {'id': row['id']}, values),
    );
    if (ok) reload();
  }
}

class _NewsDialog extends StatefulWidget {
  const _NewsDialog({this.row});

  final DbRow? row;

  @override
  State<_NewsDialog> createState() => _NewsDialogState();
}

class _NewsDialogState extends State<_NewsDialog> {
  late final _title = TextEditingController(text: arText(widget.row?['title']));
  late final _body = TextEditingController(text: arText(widget.row?['body']));
  late final _cta = TextEditingController(
    text: widget.row?['cta_label'] == null
        ? ''
        : arText(widget.row?['cta_label']),
  );
  late final _url = TextEditingController(
    text: (widget.row?['cta_target'] as String?)?.startsWith('https://') == true
        ? widget.row!['cta_target'] as String
        : '',
  );
  late String _kind = widget.row?['kind'] as String? ?? 'update';

  /// null = no button, 'url' = a web address, else an app place.
  late String? _target = switch (widget.row?['cta_target'] as String?) {
    null => null,
    final t when t.startsWith('https://') => 'url',
    final t => t,
  };
  late bool _featured = widget.row?['featured'] == true;
  late bool _published = widget.row?['published'] == true;
  late DateTime? _eventAt = widget.row?['event_at'] == null
      ? null
      : DateTime.parse(widget.row!['event_at'] as String).toLocal();

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    _cta.dispose();
    _url.dispose();
    super.dispose();
  }

  Future<void> _pickEvent() async {
    final now = DateTime.now();
    final day = await showDatePicker(
      context: context,
      initialDate: _eventAt ?? now,
      firstDate: now.subtract(const Duration(days: 1)),
      lastDate: now.add(const Duration(days: 365)),
    );
    if (day == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_eventAt ?? DateTime(0, 1, 1, 21)),
    );
    if (!mounted) return;
    setState(
      () => _eventAt = DateTime(
        day.year,
        day.month,
        day.day,
        time?.hour ?? 21,
        time?.minute ?? 0,
      ),
    );
  }

  void _save() {
    final l10n = context.l10n;
    final url = _url.text.trim();
    if (_title.text.trim().isEmpty ||
        (_target == 'url' && !url.startsWith('https://')) ||
        (_target != null && _cta.text.trim().isEmpty)) {
      showErrorSnack(context, UserMessage(l10n.fixInvalidFields));
      return;
    }
    final row = widget.row;
    Navigator.pop(context, <String, dynamic>{
      'kind': _kind,
      'title': withAr(row?['title'], _title.text.trim()),
      'body': withAr(row?['body'], _body.text.trim()),
      'cta_label': _target == null
          ? null
          : withAr(row?['cta_label'], _cta.text.trim()),
      'cta_target': switch (_target) {
        null => null,
        'url' => url,
        final t => t,
      },
      'featured': _featured,
      'published': _published,
      'event_at': _eventAt?.toUtc().toIso8601String(),
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      title: Text(widget.row == null ? l10n.newsAdd : l10n.newsEdit),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DropdownButtonFormField<String>(
                initialValue: _kind,
                decoration: InputDecoration(labelText: l10n.newsKind),
                items: [
                  for (final k in NewsScreen.kinds)
                    DropdownMenuItem(
                      value: k,
                      child: Text(NewsScreen.kindLabel(l10n, k)),
                    ),
                ],
                onChanged: (v) => setState(() => _kind = v!),
              ),
              const SizedBox(height: AppSpacing.sm),
              TextField(
                controller: _title,
                decoration: InputDecoration(labelText: l10n.newsTitle),
              ),
              const SizedBox(height: AppSpacing.sm),
              TextField(
                controller: _body,
                minLines: 3,
                maxLines: 8,
                decoration: InputDecoration(labelText: l10n.newsBody),
              ),
              const SizedBox(height: AppSpacing.sm),
              DropdownButtonFormField<String?>(
                initialValue: _target,
                decoration: InputDecoration(labelText: l10n.newsCtaTarget),
                items: [
                  DropdownMenuItem(
                    value: null,
                    child: Text(l10n.newsTargetNone),
                  ),
                  for (final p in NewsScreen.places)
                    DropdownMenuItem(
                      value: p,
                      child: Text(NewsScreen.placeLabel(l10n, p)),
                    ),
                  DropdownMenuItem(
                    value: 'url',
                    child: Text(l10n.newsTargetUrl),
                  ),
                ],
                onChanged: (v) => setState(() => _target = v),
              ),
              if (_target != null) ...[
                const SizedBox(height: AppSpacing.sm),
                TextField(
                  controller: _cta,
                  decoration: InputDecoration(labelText: l10n.newsCtaLabel),
                ),
              ],
              if (_target == 'url') ...[
                const SizedBox(height: AppSpacing.sm),
                Directionality(
                  textDirection: TextDirection.ltr,
                  child: TextField(
                    controller: _url,
                    decoration: const InputDecoration(labelText: 'https://'),
                  ),
                ),
              ],
              const SizedBox(height: AppSpacing.sm),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(l10n.newsEventAt),
                subtitle: Text(
                  _eventAt == null
                      ? l10n.newsEventNone
                      : NewsScreen._shortDate(
                          _eventAt!.toUtc().toIso8601String(),
                        ),
                ),
                trailing: Wrap(
                  children: [
                    IconButton(
                      icon: const Icon(Icons.event),
                      onPressed: _pickEvent,
                    ),
                    if (_eventAt != null)
                      IconButton(
                        icon: const Icon(Icons.close),
                        onPressed: () => setState(() => _eventAt = null),
                      ),
                  ],
                ),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(l10n.newsFeatured),
                subtitle: Text(l10n.newsFeaturedHelp),
                value: _featured,
                onChanged: (v) => setState(() => _featured = v),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(l10n.newsPublished),
                value: _published,
                onChanged: (v) => setState(() => _published = v),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.cancel),
        ),
        FilledButton(onPressed: _save, child: Text(l10n.save)),
      ],
    );
  }
}
