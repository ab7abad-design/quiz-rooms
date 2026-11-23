import 'package:brand/brand.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/admin_scope.dart';
import '../../backend/admin_backend.dart';
import '../../platform/media_pick.dart';
import '../../ui/common.dart';
import 'question_editor.dart' show mediaFileName;

/// Groups (تصنيفات) and categories (فئات): add, rename, reorder, move, copy,
/// turn off and delete. Shared tree by default; a mode with a separate bank
/// has its own tree.
class BankTreeScreen extends StatefulWidget {
  const BankTreeScreen({super.key});

  @override
  State<BankTreeScreen> createState() => _BankTreeScreenState();
}

class _BankData {
  _BankData(
    this.groups,
    this.categories,
    this.counts,
    this.separateModes,
    this.tiers,
  );

  final List<DbRow> groups;
  final List<DbRow> categories;

  /// category id -> status -> count
  final Map<String, Map<String, int>> counts;
  final List<DbRow> separateModes;

  /// Tiers a category can be reserved for (lowest rank first).
  final List<DbRow> tiers;

  DbRow? tier(Object? id) => tiers.where((t) => t['id'] == id).firstOrNull;

  List<DbRow> categoriesOf(DbRow group) => [
    for (final c in categories)
      if (c['group_id'] == group['id']) c,
  ];

  int count(String categoryId, [String? status]) {
    final byStatus = counts[categoryId] ?? const {};
    return status == null
        ? byStatus.values.fold(0, (a, b) => a + b)
        : byStatus[status] ?? 0;
  }

  static Future<_BankData> load(AdminBackend b) async {
    final groups = await b.fetch(
      'question_groups',
      orderBy: const [OrderBy('sort')],
    );
    final cats = await b.fetch(
      'question_categories',
      orderBy: const [OrderBy('sort')],
    );
    final rows = await b.callFunction('admin_bank_counts');
    final counts = <String, Map<String, int>>{};
    for (final r in (rows as List? ?? const [])) {
      final m = (r as Map).cast<String, dynamic>();
      (counts[m['category_id'] as String] ??= {})[m['status'] as String] =
          (m['n'] as num).toInt();
    }
    final modes = await b.fetch(
      'game_modes',
      where: const {'separate_bank': true},
      orderBy: const [OrderBy('sort')],
    );
    final tiers = await b.fetch('tiers', orderBy: const [OrderBy('rank')]);
    return _BankData(groups, cats, counts, modes, tiers);
  }
}

class _BankTreeScreenState extends State<BankTreeScreen> {
  /// null = the shared tree; otherwise a mode id with a separate bank.
  String? _modeId;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final backend = context.backend;
    return AsyncLoader<_BankData>(
      load: () => _BankData.load(backend),
      builder: (context, data, reload) {
        final groups = [
          for (final g in data.groups)
            if (g['mode_id'] == _modeId) g,
        ];
        return ListView(
          padding: const EdgeInsets.only(bottom: AppSpacing.xxl),
          children: [
            PageHeader(
              title: l10n.sectionBank,
              subtitle: l10n.bankSubtitle,
              actions: [
                if (data.separateModes.isNotEmpty)
                  SizedBox(
                    width: 220,
                    child: DropdownButtonFormField<String?>(
                      isExpanded: true,
                      initialValue: _modeId,
                      decoration: InputDecoration(labelText: l10n.bankTree),
                      items: [
                        DropdownMenuItem(
                          value: null,
                          child: Text(l10n.bankShared),
                        ),
                        for (final m in data.separateModes)
                          DropdownMenuItem(
                            value: m['id'] as String,
                            child: Text(arText(m['name'])),
                          ),
                      ],
                      onChanged: (v) => setState(() => _modeId = v),
                    ),
                  ),
                FilledButton.icon(
                  onPressed: () => _addGroup(context, groups, reload),
                  icon: const Icon(Icons.create_new_folder_outlined),
                  label: Text(l10n.groupAdd),
                ),
              ],
            ),
            if (groups.isEmpty)
              SizedBox(
                height: 240,
                child: EmptyState(
                  message: l10n.bankEmpty,
                  icon: Icons.account_tree,
                ),
              ),
            for (final (i, g) in groups.indexed)
              _GroupCard(
                key: ValueKey(g['id']),
                group: g,
                isFirst: i == 0,
                isLast: i == groups.length - 1,
                siblings: groups,
                data: data,
                allGroups: data.groups,
                onChanged: reload,
              ),
          ],
        );
      },
    );
  }

  Future<void> _addGroup(
    BuildContext context,
    List<DbRow> groups,
    VoidCallback reload,
  ) async {
    final l10n = context.l10n;
    final backend = context.backend;
    final name = await askName(context, title: l10n.groupAdd);
    if (name == null || !context.mounted) return;
    final ok = await runSave(
      context,
      () => backend.insert('question_groups', {
        'name': {'ar': name},
        'mode_id': _modeId,
        'sort': nextSort(groups),
      }),
    );
    if (ok) reload();
  }
}

/// Sort value after the last sibling.
int nextSort(List<DbRow> siblings) =>
    siblings.fold<int>(
      0,
      (m, r) => (r['sort'] as int) > m ? r['sort'] as int : m,
    ) +
    10;

/// Asks for an Arabic name. Returns null when cancelled or empty.
Future<String?> askName(
  BuildContext context, {
  required String title,
  String initial = '',
}) async {
  final name = await showDialog<String>(
    context: context,
    builder: (_) => _NameDialog(title: title, initial: initial),
  );
  final t = name?.trim() ?? '';
  return t.isEmpty ? null : t;
}

/// Asks for a longer Arabic text (may be emptied). Returns null when
/// cancelled.
Future<String?> askText(
  BuildContext context, {
  required String title,
  required String label,
  String initial = '',
}) async {
  final text = await showDialog<String>(
    context: context,
    builder: (_) => _NameDialog(
      title: title,
      initial: initial,
      label: label,
      multiline: true,
    ),
  );
  return text?.trim();
}

/// Owns its text controller so it is disposed only after the dialog's
/// closing animation, not while the field is still on screen.
class _NameDialog extends StatefulWidget {
  const _NameDialog({
    required this.title,
    required this.initial,
    this.label,
    this.multiline = false,
  });

  final String title;
  final String initial;
  final String? label;
  final bool multiline;

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final _c = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      title: Text(widget.title),
      content: SizedBox(
        width: widget.multiline ? 480 : 360,
        child: TextField(
          controller: _c,
          autofocus: true,
          minLines: widget.multiline ? 3 : 1,
          maxLines: widget.multiline ? 8 : 1,
          decoration: InputDecoration(labelText: widget.label ?? l10n.nameAr),
          onSubmitted: widget.multiline
              ? null
              : (v) => Navigator.pop(context, v),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, _c.text),
          child: Text(l10n.save),
        ),
      ],
    );
  }
}

/// Swaps the sort values of two rows of [table].
Future<void> swapSort(
  AdminBackend b,
  String table,
  DbRow a,
  DbRow other,
) async {
  await b.update(table, {'id': a['id']}, {'sort': other['sort']});
  await b.update(table, {'id': other['id']}, {'sort': a['sort']});
}

class _GroupCard extends StatelessWidget {
  const _GroupCard({
    super.key,
    required this.group,
    required this.isFirst,
    required this.isLast,
    required this.siblings,
    required this.data,
    required this.allGroups,
    required this.onChanged,
  });

  final DbRow group;
  final bool isFirst;
  final bool isLast;
  final List<DbRow> siblings;
  final _BankData data;
  final List<DbRow> allGroups;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final backend = context.backend;
    final cats = data.categoriesOf(group);
    final total = cats.fold(0, (a, c) => a + data.count(c['id'] as String));
    final enabled = group['enabled'] == true;
    final index = siblings.indexOf(group);

    Future<void> act(Future<void> Function() f) async {
      if (await runSave(context, f)) onChanged();
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.xl,
        0,
        AppSpacing.xl,
        AppSpacing.md,
      ),
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: ExpansionTile(
          initiallyExpanded: true,
          leading: Icon(
            enabled ? Icons.folder : Icons.folder_off,
            color: enabled ? theme.colorScheme.primary : theme.disabledColor,
          ),
          title: Text(arText(group['name'])),
          subtitle: Text(l10n.groupSummary(cats.length, total)),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Switch(
                value: enabled,
                onChanged: (v) => act(
                  () => backend.update(
                    'question_groups',
                    {'id': group['id']},
                    {'enabled': v},
                  ),
                ),
              ),
              PopupMenuButton<String>(
                tooltip: l10n.more,
                onSelected: (v) async {
                  switch (v) {
                    case 'rename':
                      final name = await askName(
                        context,
                        title: l10n.rename,
                        initial: arText(group['name']),
                      );
                      if (name != null && context.mounted) {
                        await act(
                          () => backend.update(
                            'question_groups',
                            {'id': group['id']},
                            {'name': withAr(group['name'], name)},
                          ),
                        );
                      }
                    case 'up':
                      await act(
                        () => swapSort(
                          backend,
                          'question_groups',
                          group,
                          siblings[index - 1],
                        ),
                      );
                    case 'down':
                      await act(
                        () => swapSort(
                          backend,
                          'question_groups',
                          group,
                          siblings[index + 1],
                        ),
                      );
                    case 'add':
                      final name = await askName(
                        context,
                        title: l10n.categoryAdd,
                      );
                      if (name != null && context.mounted) {
                        await act(
                          () => backend.insert('question_categories', {
                            'group_id': group['id'],
                            'name': {'ar': name},
                            'sort': nextSort(cats),
                          }),
                        );
                      }
                    case 'delete':
                      if (cats.isNotEmpty) {
                        showErrorSnack(
                          context,
                          UserMessage(l10n.groupNotEmpty),
                        );
                        return;
                      }
                      final yes = await confirmAction(
                        context,
                        title: l10n.groupDeleteTitle,
                        body: l10n.groupDeleteBody(arText(group['name'])),
                        destructive: true,
                      );
                      if (yes && context.mounted) {
                        await act(
                          () => backend.remove('question_groups', {
                            'id': group['id'],
                          }),
                        );
                      }
                  }
                },
                itemBuilder: (context) => [
                  PopupMenuItem(value: 'add', child: Text(l10n.categoryAdd)),
                  PopupMenuItem(value: 'rename', child: Text(l10n.rename)),
                  if (!isFirst)
                    PopupMenuItem(value: 'up', child: Text(l10n.moveUp)),
                  if (!isLast)
                    PopupMenuItem(value: 'down', child: Text(l10n.moveDown)),
                  PopupMenuItem(value: 'delete', child: Text(l10n.delete)),
                ],
              ),
            ],
          ),
          children: [
            if (cats.isEmpty)
              Padding(
                padding: const EdgeInsets.all(AppSpacing.lg),
                child: Text(l10n.groupEmpty),
              ),
            for (final (i, c) in cats.indexed)
              _CategoryTile(
                category: c,
                siblings: cats,
                index: i,
                data: data,
                groups: [
                  for (final g in allGroups)
                    if (g['mode_id'] == group['mode_id']) g,
                ],
                onChanged: onChanged,
              ),
          ],
        ),
      ),
    );
  }
}

class _CategoryTile extends StatelessWidget {
  const _CategoryTile({
    required this.category,
    required this.siblings,
    required this.index,
    required this.data,
    required this.groups,
    required this.onChanged,
  });

  final DbRow category;
  final List<DbRow> siblings;
  final int index;
  final _BankData data;
  final List<DbRow> groups;
  final VoidCallback onChanged;

  /// Who may pick this category: '' = everyone, else a tier id.
  Future<String?> _pickTier(BuildContext context) async {
    final l10n = context.l10n;
    String chosen = category['required_tier_id'] as String? ?? '';
    return showDialog<String>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setLocal) => AlertDialog(
          title: Text(l10n.categoryTier),
          content: SizedBox(
            width: 360,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l10n.categoryTierHelp),
                const SizedBox(height: AppSpacing.md),
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue: chosen,
                  items: [
                    DropdownMenuItem(value: '', child: Text(l10n.everyone)),
                    for (final t in data.tiers)
                      if (t['default_for'] == null)
                        DropdownMenuItem(
                          value: t['id'] as String,
                          child: Text(l10n.tierAndAbove(arText(t['name']))),
                        ),
                  ],
                  onChanged: (v) => setLocal(() => chosen = v ?? ''),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(l10n.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, chosen),
              child: Text(l10n.save),
            ),
          ],
        ),
      ),
    );
  }

  Future<String?> _pickGroup(BuildContext context, String title) async {
    final l10n = context.l10n;
    String? chosen = category['group_id'] as String;
    return showDialog<String>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setLocal) => AlertDialog(
          title: Text(title),
          content: SizedBox(
            width: 360,
            child: DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue: chosen,
              decoration: InputDecoration(labelText: l10n.group),
              items: [
                for (final g in groups)
                  DropdownMenuItem(
                    value: g['id'] as String,
                    child: Text(arText(g['name'])),
                  ),
              ],
              onChanged: (v) => setLocal(() => chosen = v),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(l10n.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, chosen),
              child: Text(l10n.confirm),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final backend = context.backend;
    final id = category['id'] as String;
    final enabled = category['enabled'] == true;

    Future<void> act(Future<void> Function() f) async {
      if (await runSave(context, f)) onChanged();
    }

    return ListTile(
      contentPadding: const EdgeInsetsDirectional.only(
        start: AppSpacing.xxl,
        end: AppSpacing.sm,
      ),
      leading: category['icon_path'] is String
          ? ClipRRect(
              borderRadius: BorderRadius.circular(AppRadius.sm),
              child: Opacity(
                opacity: enabled ? 1 : .4,
                child: Image.network(
                  backend.fileUrl(
                    'app-assets',
                    category['icon_path'] as String,
                  ),
                  width: 40,
                  height: 40,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => const Icon(Icons.broken_image),
                ),
              ),
            )
          : Icon(
              enabled ? Icons.label_outline : Icons.label_off_outlined,
              color: enabled ? null : theme.disabledColor,
            ),
      title: Text(arText(category['name'])),
      subtitle: Text(
        [
          l10n.categoryCounts(
            data.count(id, 'approved'),
            data.count(id, 'pending'),
          ),
          if (data.tier(category['required_tier_id']) != null)
            l10n.categoryTierOnly(
              arText(data.tier(category['required_tier_id'])!['name']),
            ),
          if (arText(category['description']).isNotEmpty) l10n.categoryHasInfo,
        ].join(' · '),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Switch(
            value: enabled,
            onChanged: (v) => act(
              () => backend.update(
                'question_categories',
                {'id': id},
                {'enabled': v},
              ),
            ),
          ),
          PopupMenuButton<String>(
            tooltip: l10n.more,
            onSelected: (v) async {
              switch (v) {
                case 'rename':
                  final name = await askName(
                    context,
                    title: l10n.rename,
                    initial: arText(category['name']),
                  );
                  if (name != null && context.mounted) {
                    await act(
                      () => backend.update(
                        'question_categories',
                        {'id': id},
                        {'name': withAr(category['name'], name)},
                      ),
                    );
                  }
                case 'info':
                  final text = await askText(
                    context,
                    title: l10n.categoryInfo,
                    label: l10n.categoryInfoLabel,
                    initial: arText(category['description']),
                  );
                  if (text != null && context.mounted) {
                    await act(
                      () => backend.update(
                        'question_categories',
                        {'id': id},
                        {'description': withAr(category['description'], text)},
                      ),
                    );
                  }
                case 'image':
                  final PickedMedia? picked;
                  try {
                    picked = await pickMedia(video: false);
                  } catch (_) {
                    if (context.mounted) {
                      showErrorSnack(
                        context,
                        UserMessage(l10n.mediaUnreadable),
                      );
                    }
                    return;
                  }
                  if (picked == null || !context.mounted) return;
                  final limit = await backend.fetch(
                    'app_settings',
                    where: const {'key': 'media.image_max_bytes'},
                  );
                  if (!context.mounted) return;
                  final max = limit.isEmpty
                      ? null
                      : limit.first['value'] as num?;
                  if (max != null && picked.bytes.length > max) {
                    showErrorSnack(
                      context,
                      UserMessage(
                        l10n.mediaTooBig(
                          (picked.bytes.length / (1024 * 1024)).toStringAsFixed(
                            1,
                          ),
                          (max / (1024 * 1024)).toStringAsFixed(1),
                        ),
                      ),
                    );
                    return;
                  }
                  final path = 'categories/${mediaFileName(picked.extension)}';
                  await act(() async {
                    await backend.uploadFile(
                      'app-assets',
                      path,
                      picked!.bytes,
                      contentType: picked.mimeType,
                    );
                    await backend.update(
                      'question_categories',
                      {'id': id},
                      {'icon_path': path},
                    );
                  });
                case 'image_remove':
                  await act(
                    () => backend.update(
                      'question_categories',
                      {'id': id},
                      {'icon_path': null},
                    ),
                  );
                case 'up':
                  await act(
                    () => swapSort(
                      backend,
                      'question_categories',
                      category,
                      siblings[index - 1],
                    ),
                  );
                case 'down':
                  await act(
                    () => swapSort(
                      backend,
                      'question_categories',
                      category,
                      siblings[index + 1],
                    ),
                  );
                case 'move':
                  final target = await _pickGroup(context, l10n.categoryMove);
                  if (target != null &&
                      target != category['group_id'] &&
                      context.mounted) {
                    await act(
                      () => backend.update(
                        'question_categories',
                        {'id': id},
                        {'group_id': target},
                      ),
                    );
                  }
                case 'tier':
                  final choice = await _pickTier(context);
                  if (choice != null && context.mounted) {
                    await act(
                      () => backend.update(
                        'question_categories',
                        {'id': id},
                        {'required_tier_id': choice.isEmpty ? null : choice},
                      ),
                    );
                  }
                case 'copy':
                  final target = await _pickGroup(context, l10n.categoryCopy);
                  if (target != null && context.mounted) {
                    await act(
                      () => backend.callFunction('copy_category', {
                        'source_id': id,
                        'target_group_id': target,
                      }),
                    );
                  }
                case 'delete':
                  if (data.count(id) > 0) {
                    showErrorSnack(
                      context,
                      UserMessage(l10n.categoryNotEmpty(data.count(id))),
                    );
                    return;
                  }
                  final yes = await confirmAction(
                    context,
                    title: l10n.categoryDeleteTitle,
                    body: l10n.categoryDeleteBody(arText(category['name'])),
                    destructive: true,
                  );
                  if (yes && context.mounted) {
                    await act(
                      () => backend.remove('question_categories', {'id': id}),
                    );
                  }
              }
            },
            itemBuilder: (context) => [
              PopupMenuItem(value: 'rename', child: Text(l10n.rename)),
              PopupMenuItem(value: 'image', child: Text(l10n.categoryImage)),
              if (category['icon_path'] is String)
                PopupMenuItem(
                  value: 'image_remove',
                  child: Text(l10n.categoryImageRemove),
                ),
              PopupMenuItem(value: 'info', child: Text(l10n.categoryInfo)),
              if (index > 0)
                PopupMenuItem(value: 'up', child: Text(l10n.moveUp)),
              if (index < siblings.length - 1)
                PopupMenuItem(value: 'down', child: Text(l10n.moveDown)),
              PopupMenuItem(value: 'tier', child: Text(l10n.categoryTier)),
              PopupMenuItem(value: 'move', child: Text(l10n.categoryMove)),
              PopupMenuItem(value: 'copy', child: Text(l10n.categoryCopy)),
              PopupMenuItem(value: 'delete', child: Text(l10n.delete)),
            ],
          ),
        ],
      ),
    );
  }
}
