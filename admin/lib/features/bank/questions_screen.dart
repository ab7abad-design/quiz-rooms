import 'package:brand/brand.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/admin_scope.dart';
import '../../backend/admin_backend.dart';
import '../../l10n/app_localizations.dart';
import '../../ui/common.dart';
import 'question_editor.dart';
import 'question_import_screen.dart';

/// Questions: filter by status / category / format, search, review, open
/// the editor. Writers add; reviewers approve, reject, disable.
class QuestionsScreen extends StatefulWidget {
  const QuestionsScreen({super.key});

  static const pageSize = 50;

  /// Levels offered in the filter and the bulk level menu.
  static const levels = 5;
  static const statuses = ['pending', 'approved', 'rejected', 'disabled'];

  @override
  State<QuestionsScreen> createState() => _QuestionsScreenState();
}

String statusLabel(AppLocalizations l10n, String status) => switch (status) {
  'pending' => l10n.statusPending,
  'approved' => l10n.statusApproved,
  'rejected' => l10n.statusRejected,
  'disabled' => l10n.statusDisabled,
  _ => status,
};

/// Lookup lists the question pages share (categories, formats, modes).
class BankLookups {
  BankLookups(
    this.groups,
    this.categories,
    this.formats,
    this.modes,
    this.modeFormats,
  );

  final List<DbRow> groups;
  final List<DbRow> categories;
  final List<DbRow> formats;
  final List<DbRow> modes;

  /// format key -> ids of modes that allow it
  final Map<String, Set<String>> modeFormats;

  String categoryLabel(Object? id) {
    final c = categories.where((c) => c['id'] == id).firstOrNull;
    if (c == null) return '';
    final g = groups.where((g) => g['id'] == c['group_id']).firstOrNull;
    return '${arText(g?['name'])} › ${arText(c['name'])}';
  }

  String formatLabel(Object? key) =>
      arText(formats.where((f) => f['key'] == key).firstOrNull?['name']);

  DbRow? format(Object? key) =>
      formats.where((f) => f['key'] == key).firstOrNull;

  static Future<BankLookups> load(AdminBackend b) async {
    final comps = await b.fetch(
      'mode_components',
      where: const {'component_kind': 'format', 'enabled': true},
    );
    final modeFormats = <String, Set<String>>{};
    for (final c in comps) {
      (modeFormats[c['component_key'] as String] ??= {}).add(
        c['mode_id'] as String,
      );
    }
    return BankLookups(
      await b.fetch('question_groups', orderBy: const [OrderBy('sort')]),
      await b.fetch('question_categories', orderBy: const [OrderBy('sort')]),
      await b.fetch('question_formats', orderBy: const [OrderBy('sort')]),
      await b.fetch('game_modes', orderBy: const [OrderBy('sort')]),
      modeFormats,
    );
  }
}

class _QuestionsScreenState extends State<QuestionsScreen> {
  String? _status = 'pending';
  String? _categoryId;
  String? _format;
  String? _modeId;
  int? _level;

  /// Worst rated by players first (only questions with a 👎).
  bool _weakFirst = false;
  String _search = '';
  int _page = 0;
  int _version = 0;

  /// Questions ticked for a bulk action (cleared when the filters change).
  final Set<String> _selected = {};

  /// null = list; '' = new question; otherwise the question being edited.
  String? _editing;

  /// The import page is open.
  bool _importing = false;
  BankLookups? _lookups;

  void _refresh() => setState(() => _version++);

  void _filter(VoidCallback change) => setState(() {
    change();
    _page = 0;
    _selected.clear();
  });

  Future<(List<DbRow>, int)> _loadPage(AdminBackend b) async {
    final res = await b.callFunction('admin_question_search', {
      'filters': {
        'status': ?_status,
        'category_id': ?_categoryId,
        'format_key': ?_format,
        'level': ?_level,
        'mode_id': ?_modeId,
        if (_weakFirst) 'sort': 'weak',
        if (_search.trim().isNotEmpty) 'search': _search.trim(),
      },
      'lim': QuestionsScreen.pageSize,
      'off': _page * QuestionsScreen.pageSize,
    });
    final m = (res as Map? ?? const {}).cast<String, dynamic>();
    return (
      [
        for (final r in (m['rows'] as List? ?? const []))
          (r as Map).cast<String, dynamic>(),
      ],
      (m['total'] as num? ?? 0).toInt(),
    );
  }

  Future<void> _setStatus(BuildContext context, DbRow q, String status) async {
    final ok = await runSave(
      context,
      () => context.backend.update(
        'questions',
        {'id': q['id']},
        {'status': status},
      ),
    );
    if (ok) _refresh();
  }

  Future<void> _bulk(
    BuildContext context,
    String action, [
    String? value,
  ]) async {
    final l10n = context.l10n;
    final int changed;
    try {
      final n = await context.backend.callFunction('admin_questions_bulk', {
        'ids': _selected.toList(),
        'action': action,
        'value': value,
      });
      changed = (n as num? ?? 0).toInt();
    } catch (e) {
      if (context.mounted) showErrorSnack(context, e);
      return;
    }
    if (!context.mounted) return;
    // One message with the count (instead of the generic «تم الحفظ»).
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(l10n.bulkDone(changed))));
    setState(() {
      _selected.clear();
      _version++;
    });
  }

  Future<void> _bulkMode(
    BuildContext context,
    BankLookups lookups,
    String action,
  ) async {
    final l10n = context.l10n;
    final mode = await showDialog<String>(
      context: context,
      builder: (dialog) => SimpleDialog(
        title: Text(l10n.chooseMode),
        children: [
          if (action == 'add_mode')
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
              child: Text(l10n.bulkAddModeHelp),
            ),
          for (final m in lookups.modes)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(dialog, m['id'] as String),
              child: Text(arText(m['name'])),
            ),
        ],
      ),
    );
    if (mode != null && context.mounted) await _bulk(context, action, mode);
  }

  Future<void> _bulkLevel(BuildContext context) async {
    final l10n = context.l10n;
    final level = await showDialog<int>(
      context: context,
      builder: (dialog) => SimpleDialog(
        title: Text(l10n.chooseLevel),
        children: [
          for (var i = 1; i <= QuestionsScreen.levels; i++)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(dialog, i),
              child: Text(l10n.levelN(i)),
            ),
        ],
      ),
    );
    if (level != null && context.mounted) {
      await _bulk(context, 'set_level', '$level');
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scope = context.scope;
    final backend = scope.backend;
    final reviewer = scope.can('questions.review');
    final writer = scope.can('questions.write') || reviewer;

    return AsyncLoader<BankLookups>(
      load: () async => _lookups ??= await BankLookups.load(backend),
      builder: (context, lookups, _) {
        if (_importing) {
          return QuestionImportScreen(
            lookups: lookups,
            onClose: (saved) => setState(() {
              _importing = false;
              if (saved > 0) {
                _status = 'pending';
                _page = 0;
                _selected.clear();
              }
              _version++;
            }),
          );
        }
        final editing = _editing;
        if (editing != null) {
          return QuestionEditor(
            questionId: editing.isEmpty ? null : editing,
            lookups: lookups,
            defaultCategoryId: _categoryId,
            onClose: () => setState(() {
              _editing = null;
              _version++;
            }),
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PageHeader(
              title: l10n.sectionQuestions,
              subtitle: l10n.questionsSubtitle,
              actions: [
                if (writer)
                  OutlinedButton.icon(
                    onPressed: () => setState(() => _importing = true),
                    icon: const Icon(Icons.upload_file),
                    label: Text(l10n.importButton),
                  ),
                if (writer)
                  FilledButton.icon(
                    onPressed: () => setState(() => _editing = ''),
                    icon: const Icon(Icons.add),
                    label: Text(l10n.questionAdd),
                  ),
              ],
            ),
            _Filters(
              lookups: lookups,
              status: _status,
              categoryId: _categoryId,
              format: _format,
              modeId: _modeId,
              level: _level,
              weakFirst: _weakFirst,
              onWeakFirst: (v) => _filter(() => _weakFirst = v),
              onStatus: (v) => _filter(() => _status = v),
              onCategory: (v) => _filter(() => _categoryId = v),
              onFormat: (v) => _filter(() => _format = v),
              onMode: (v) => _filter(() => _modeId = v),
              onLevel: (v) => _filter(() => _level = v),
              onSearch: (v) => _filter(() => _search = v),
            ),
            Expanded(
              child: AsyncLoader<(List<DbRow>, int)>(
                key: ValueKey(
                  '$_version|$_status|$_categoryId|$_format|$_modeId|$_level|$_weakFirst|$_search|$_page',
                ),
                load: () => _loadPage(backend),
                builder: (context, data, _) {
                  final (rows, total) = data;
                  if (rows.isEmpty && _page == 0) {
                    return EmptyState(
                      message: l10n.questionsEmpty,
                      icon: Icons.quiz,
                    );
                  }
                  final pageIds = [for (final q in rows) q['id'] as String];
                  final allTicked = pageIds.every(_selected.contains);
                  return ListView(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.xl,
                      0,
                      AppSpacing.xl,
                      AppSpacing.xxl,
                    ),
                    children: [
                      Row(
                        children: [
                          if (writer) ...[
                            InkWell(
                              borderRadius: BorderRadius.circular(AppRadius.sm),
                              onTap: () => setState(
                                () => allTicked
                                    ? _selected.removeAll(pageIds)
                                    : _selected.addAll(pageIds),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Checkbox(
                                    value: allTicked,
                                    onChanged: (v) => setState(
                                      () => v == true
                                          ? _selected.addAll(pageIds)
                                          : _selected.removeAll(pageIds),
                                    ),
                                  ),
                                  Text(l10n.selectPage),
                                  const SizedBox(width: AppSpacing.sm),
                                ],
                              ),
                            ),
                            const SizedBox(width: AppSpacing.lg),
                          ],
                          Text(
                            l10n.questionsTotal(total),
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                        ],
                      ),
                      if (_selected.isNotEmpty)
                        Card(
                          margin: const EdgeInsets.only(bottom: AppSpacing.md),
                          child: Padding(
                            padding: const EdgeInsets.all(AppSpacing.md),
                            child: Wrap(
                              spacing: AppSpacing.sm,
                              runSpacing: AppSpacing.sm,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(l10n.selectedN(_selected.length)),
                                if (reviewer)
                                  FilledButton.icon(
                                    onPressed: () => _bulk(context, 'approve'),
                                    icon: const Icon(Icons.done_all),
                                    label: Text(l10n.bulkApprove),
                                  ),
                                OutlinedButton.icon(
                                  onPressed: () =>
                                      _bulkMode(context, lookups, 'add_mode'),
                                  icon: const Icon(Icons.add_link),
                                  label: Text(l10n.bulkAddMode),
                                ),
                                OutlinedButton.icon(
                                  onPressed: () => _bulkMode(
                                    context,
                                    lookups,
                                    'remove_mode',
                                  ),
                                  icon: const Icon(Icons.link_off),
                                  label: Text(l10n.bulkRemoveMode),
                                ),
                                OutlinedButton.icon(
                                  onPressed: () => _bulkLevel(context),
                                  icon: const Icon(Icons.stairs),
                                  label: Text(l10n.bulkSetLevel),
                                ),
                                TextButton(
                                  onPressed: () =>
                                      setState(() => _selected.clear()),
                                  child: Text(l10n.clearSelection),
                                ),
                              ],
                            ),
                          ),
                        ),
                      for (final q in rows)
                        _QuestionCard(
                          question: q,
                          lookups: lookups,
                          reviewer: reviewer,
                          selected: writer ? _selected.contains(q['id']) : null,
                          onSelected: (v) => setState(
                            () => v
                                ? _selected.add(q['id'] as String)
                                : _selected.remove(q['id']),
                          ),
                          onOpen: () =>
                              setState(() => _editing = q['id'] as String),
                          onStatus: (s) => _setStatus(context, q, s),
                        ),
                      _Pager(
                        page: _page,
                        hasMore: rows.length == QuestionsScreen.pageSize,
                        onPage: (p) => setState(() => _page = p),
                      ),
                    ],
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }
}

class _Filters extends StatelessWidget {
  const _Filters({
    required this.lookups,
    required this.status,
    required this.categoryId,
    required this.format,
    required this.modeId,
    required this.level,
    required this.weakFirst,
    required this.onWeakFirst,
    required this.onStatus,
    required this.onCategory,
    required this.onFormat,
    required this.onMode,
    required this.onLevel,
    required this.onSearch,
  });

  final BankLookups lookups;
  final String? status;
  final String? categoryId;
  final String? format;
  final String? modeId;
  final int? level;
  final bool weakFirst;
  final ValueChanged<bool> onWeakFirst;
  final ValueChanged<String?> onStatus;
  final ValueChanged<String?> onCategory;
  final ValueChanged<String?> onFormat;
  final ValueChanged<String?> onMode;
  final ValueChanged<int?> onLevel;
  final ValueChanged<String> onSearch;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.xl,
        0,
        AppSpacing.xl,
        AppSpacing.md,
      ),
      child: Wrap(
        spacing: AppSpacing.md,
        runSpacing: AppSpacing.md,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          SegmentedButton<String?>(
            showSelectedIcon: false,
            segments: [
              ButtonSegment(value: null, label: Text(l10n.all)),
              for (final s in QuestionsScreen.statuses)
                ButtonSegment(value: s, label: Text(statusLabel(l10n, s))),
            ],
            selected: {status},
            onSelectionChanged: (s) => onStatus(s.single),
          ),
          FilterChip(
            avatar: const Icon(Icons.thumb_down_alt_outlined, size: 16),
            label: Text(l10n.weakestRated),
            selected: weakFirst,
            onSelected: onWeakFirst,
          ),
          SizedBox(
            width: 280,
            child: DropdownButtonFormField<String?>(
              isExpanded: true,
              initialValue: categoryId,
              decoration: InputDecoration(labelText: l10n.category),
              items: [
                DropdownMenuItem(value: null, child: Text(l10n.all)),
                for (final c in lookups.categories)
                  DropdownMenuItem(
                    value: c['id'] as String,
                    child: Text(
                      lookups.categoryLabel(c['id']),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: onCategory,
            ),
          ),
          SizedBox(
            width: 180,
            child: DropdownButtonFormField<String?>(
              isExpanded: true,
              initialValue: format,
              decoration: InputDecoration(labelText: l10n.format),
              items: [
                DropdownMenuItem(value: null, child: Text(l10n.all)),
                for (final f in lookups.formats)
                  DropdownMenuItem(
                    value: f['key'] as String,
                    child: Text(arText(f['name'])),
                  ),
              ],
              onChanged: onFormat,
            ),
          ),
          SizedBox(
            width: 180,
            child: DropdownButtonFormField<String?>(
              isExpanded: true,
              initialValue: modeId,
              decoration: InputDecoration(labelText: l10n.filterMode),
              items: [
                DropdownMenuItem(value: null, child: Text(l10n.all)),
                for (final m in lookups.modes)
                  DropdownMenuItem(
                    value: m['id'] as String,
                    child: Text(arText(m['name'])),
                  ),
              ],
              onChanged: onMode,
            ),
          ),
          SizedBox(
            width: 140,
            child: DropdownButtonFormField<int?>(
              isExpanded: true,
              initialValue: level,
              decoration: InputDecoration(labelText: l10n.level),
              items: [
                DropdownMenuItem(value: null, child: Text(l10n.all)),
                for (var i = 1; i <= QuestionsScreen.levels; i++)
                  DropdownMenuItem(value: i, child: Text(l10n.levelN(i))),
              ],
              onChanged: onLevel,
            ),
          ),
          SizedBox(
            width: 260,
            child: TextField(
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                labelText: l10n.searchQuestions,
              ),
              onSubmitted: onSearch,
            ),
          ),
        ],
      ),
    );
  }
}

class _QuestionCard extends StatelessWidget {
  const _QuestionCard({
    required this.question,
    required this.lookups,
    required this.reviewer,
    required this.onOpen,
    required this.onStatus,
    required this.onSelected,
    this.selected,
  });

  final DbRow question;
  final BankLookups lookups;
  final bool reviewer;
  final VoidCallback onOpen;
  final ValueChanged<String> onStatus;

  /// null: no tick box (no right to bulk-edit).
  final bool? selected;
  final ValueChanged<bool> onSelected;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final status = question['status'] as String;
    final needsMedia =
        question['media_id'] == null &&
        (question['media_note'] as String?)?.isNotEmpty == true;
    final modeIds = {
      for (final m in (question['mode_ids'] as List? ?? const [])) '$m',
    };
    return Card(
      margin: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.lg),
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (selected != null)
                Checkbox(
                  value: selected,
                  onChanged: (v) => onSelected(v ?? false),
                ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      question['prompt'] as String,
                      style: theme.textTheme.bodyLarge,
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Wrap(
                      spacing: AppSpacing.sm,
                      runSpacing: AppSpacing.xs,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        StatusChip(status: status),
                        Chip(
                          label: Text(
                            lookups.formatLabel(question['format_key']),
                          ),
                        ),
                        Chip(
                          label: Text(
                            lookups.categoryLabel(question['category_id']),
                          ),
                        ),
                        Chip(
                          label: Text(l10n.levelN(question['level'] as int)),
                        ),
                        // Players' ratings from the game (👍 / 👎).
                        if (((question['rating_up'] as num?) ?? 0) +
                                ((question['rating_down'] as num?) ?? 0) >
                            0)
                          Chip(
                            avatar: const Icon(
                              Icons.thumbs_up_down_outlined,
                              size: 16,
                            ),
                            label: Text(
                              l10n.ratingCounts(
                                (question['rating_up'] as num?)?.toInt() ?? 0,
                                (question['rating_down'] as num?)?.toInt() ?? 0,
                              ),
                            ),
                          ),
                        for (final m in lookups.modes)
                          if (modeIds.contains(m['id']))
                            Chip(
                              avatar: const Icon(
                                Icons.sports_esports,
                                size: 16,
                              ),
                              label: Text(arText(m['name'])),
                            ),
                        if (question['media_id'] != null)
                          Chip(
                            avatar: const Icon(Icons.perm_media, size: 16),
                            label: Text(l10n.hasMedia),
                          ),
                        if (needsMedia)
                          Chip(
                            avatar: Icon(
                              Icons.image_not_supported,
                              size: 16,
                              color: theme.colorScheme.error,
                            ),
                            label: Text(l10n.needsMedia),
                          ),
                      ],
                    ),
                    if (reviewer)
                      Align(
                        alignment: AlignmentDirectional.centerEnd,
                        child: Wrap(
                          spacing: AppSpacing.sm,
                          children: [
                            if (status != 'approved')
                              FilledButton.tonalIcon(
                                onPressed: () => onStatus('approved'),
                                icon: const Icon(Icons.check),
                                label: Text(l10n.approve),
                              ),
                            if (status == 'pending')
                              OutlinedButton.icon(
                                onPressed: () => onStatus('rejected'),
                                icon: const Icon(Icons.close),
                                label: Text(l10n.reject),
                              ),
                            if (status == 'approved')
                              OutlinedButton.icon(
                                onPressed: () => onStatus('disabled'),
                                icon: const Icon(Icons.pause_circle_outline),
                                label: Text(l10n.disable),
                              ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Coloured status label with an icon (never colour alone).
class StatusChip extends StatelessWidget {
  const StatusChip({super.key, required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final extras = theme.extension<BrandExtras>()!;
    final (icon, color) = switch (status) {
      'approved' => (Icons.check_circle, extras.success),
      'rejected' => (Icons.cancel, theme.colorScheme.error),
      'disabled' => (Icons.pause_circle, theme.colorScheme.outline),
      _ => (Icons.hourglass_top, extras.accent),
    };
    return Chip(
      avatar: Icon(icon, size: 16, color: color),
      label: Text(statusLabel(context.l10n, status)),
      side: BorderSide(color: color),
    );
  }
}

class _Pager extends StatelessWidget {
  const _Pager({
    required this.page,
    required this.hasMore,
    required this.onPage,
  });

  final int page;
  final bool hasMore;
  final ValueChanged<int> onPage;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    if (page == 0 && !hasMore) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.md),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          IconButton(
            tooltip: l10n.previousPage,
            onPressed: page == 0 ? null : () => onPage(page - 1),
            // Mirrors automatically in RTL.
            icon: const Icon(Icons.chevron_left),
          ),
          Text(l10n.pageN(page + 1)),
          IconButton(
            tooltip: l10n.nextPage,
            onPressed: hasMore ? () => onPage(page + 1) : null,
            icon: const Icon(Icons.chevron_right),
          ),
        ],
      ),
    );
  }
}
