import 'package:brand/brand.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/admin_scope.dart';
import '../../l10n/app_localizations.dart';
import '../../platform/text_pick.dart';
import '../../ui/common.dart';
import 'question_import.dart';
import 'questions_screen.dart';

/// «استيراد أسئلة»: copy ready instructions for any AI chat, paste (or pick
/// a file with) what it gives back, see every question checked, then save
/// the good ones as pending through admin_save_question, like the editor.
class QuestionImportScreen extends StatefulWidget {
  const QuestionImportScreen({
    super.key,
    required this.lookups,
    required this.onClose,
  });

  final BankLookups lookups;

  /// Back to the list; [saved] = how many were imported.
  final void Function(int saved) onClose;

  @override
  State<QuestionImportScreen> createState() => _QuestionImportScreenState();
}

class _QuestionImportScreenState extends State<QuestionImportScreen> {
  final _text = TextEditingController();
  List<ImportItem>? _items;
  bool _badText = false;
  bool _busy = false;
  int _done = 0;
  int _saved = 0;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  /// The instructions for the AI: the format, the rules, and the bank's
  /// own categories and formats (so it never invents one).
  String _instructions(AppLocalizations l10n) {
    final lk = widget.lookups;
    final categories = [
      for (final c in lk.categories)
        if (c['enabled'] != false)
          '- ${arText(lk.groups.where((g) => g['id'] == c['group_id']).firstOrNull?['name'])}/${arText(c['name'])}',
    ].join('\n');
    final formats = [
      for (final f in lk.formats)
        if (f['enabled'] != false)
          '- ${f['key']}: ${arText(f['name'])} (${switch (expectedAnswers(f)) {
            (final a, final b) when a == b && a == 1 => l10n.importFormatOne,
            (final a, final b) when a == b => l10n.importFormatCount(a),
            (final a, final b) => l10n.importFormatRange(a, b),
            null => l10n.importFormatOne,
          }})',
    ].join('\n');
    return '${l10n.importPromptIntro}\n\n$importExample\n\n'
        '${l10n.importPromptRules(categories, formats)}';
  }

  Future<void> _copy(AppLocalizations l10n) async {
    await Clipboard.setData(ClipboardData(text: _instructions(l10n)));
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(l10n.importCopied)));
    }
  }

  Future<void> _pickFile() async {
    final text = await pickTextFile();
    if (text == null || !mounted) return;
    _text.text = text;
    await _check();
  }

  Future<void> _check() async {
    final backend = context.backend;
    List<ImportItem> items;
    try {
      items = readImport(_text.text);
    } on ImportFormatException {
      setState(() {
        _badText = true;
        _items = null;
      });
      return;
    }
    setState(() => _busy = true);
    try {
      // First pass finds the categories, then the bank's prompts for them.
      checkImport(items, widget.lookups, const {});
      final existing = await existingPrompts(backend, [
        for (final it in items) ?it.categoryId,
      ]);
      checkImport(items, widget.lookups, existing);
      if (!mounted) return;
      setState(() {
        _badText = false;
        _items = items;
        _done = 0;
        _saved = 0;
      });
    } catch (e) {
      if (mounted) showErrorSnack(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save() async {
    final items = _items?.where((i) => i.ok && i.saved == null).toList();
    if (items == null || items.isEmpty) return;
    final backend = context.backend;
    setState(() {
      _busy = true;
      _done = 0;
    });
    for (final it in items) {
      try {
        await backend.callFunction('admin_save_question', {'q': it.toSave()});
        it.saved = true;
        _saved++;
      } catch (e) {
        it.saved = false;
        it.problems.add(ImportProblem('server', '$e'));
      }
      if (!mounted) return;
      setState(() => _done++);
    }
    setState(() => _busy = false);
  }

  String _problem(AppLocalizations l10n, ImportProblem p) => switch (p.code) {
    'category' => l10n.importErrCategory(p.arg),
    'format' => l10n.importErrFormat(p.arg),
    'level' => l10n.importErrLevel(QuestionsScreen.levels),
    'prompt' => l10n.importErrPrompt,
    'answers' => l10n.importErrAnswers,
    'count' => l10n.importErrCount(p.arg),
    'one_correct' => l10n.importErrOneCorrect,
    'no_modes' => l10n.importErrNoModes,
    'duplicate' => l10n.importErrDuplicate,
    'duplicate_in_file' => l10n.importErrDuplicateInFile,
    _ => l10n.importErrServer(p.arg),
  };

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final items = _items;
    final good = items?.where((i) => i.ok).length ?? 0;
    final bad = (items?.length ?? 0) - good;
    final waiting = items?.where((i) => i.ok && i.saved == null).length ?? 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PageHeader(
          title: l10n.importTitle,
          subtitle: l10n.importSubtitle,
          actions: [
            OutlinedButton.icon(
              onPressed: _busy ? null : () => widget.onClose(_saved),
              icon: const Icon(Icons.arrow_back),
              label: Text(l10n.importBack),
            ),
          ],
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.xl,
              0,
              AppSpacing.xl,
              AppSpacing.xxl,
            ),
            children: [
              _Step(
                number: 1,
                title: l10n.importStep1,
                body: l10n.importStep1Body,
                child: Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.sm,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    FilledButton.icon(
                      onPressed: () => _copy(l10n),
                      icon: const Icon(Icons.copy),
                      label: Text(l10n.importCopy),
                    ),
                    TextButton(
                      onPressed: () => showDialog<void>(
                        context: context,
                        builder: (dialog) => AlertDialog(
                          title: Text(l10n.importStep1),
                          content: SizedBox(
                            width: 640,
                            child: SingleChildScrollView(
                              child: SelectableText(_instructions(l10n)),
                            ),
                          ),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(dialog),
                              child: Text(l10n.importClose),
                            ),
                          ],
                        ),
                      ),
                      child: Text(l10n.importShowInstructions),
                    ),
                  ],
                ),
              ),
              _Step(
                number: 2,
                title: l10n.importStep2,
                body: l10n.importStep2Body,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextField(
                      controller: _text,
                      minLines: 6,
                      maxLines: 14,
                      decoration: InputDecoration(
                        hintText: l10n.importPasteHint,
                        errorText: _badText ? l10n.importErrJson : null,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Wrap(
                      spacing: AppSpacing.sm,
                      children: [
                        FilledButton.icon(
                          onPressed: _busy ? null : _check,
                          icon: const Icon(Icons.fact_check),
                          label: Text(l10n.importCheck),
                        ),
                        OutlinedButton.icon(
                          onPressed: _busy ? null : _pickFile,
                          icon: const Icon(Icons.upload_file),
                          label: Text(l10n.importPickFile),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              if (items != null)
                _Step(
                  number: 3,
                  title: l10n.importStep3,
                  body: l10n.importSummary(good, bad),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (_busy && _done > 0) ...[
                        LinearProgressIndicator(
                          value: _done / (_done + waiting).clamp(1, 1 << 30),
                        ),
                        const SizedBox(height: AppSpacing.sm),
                      ],
                      if (_saved > 0)
                        Padding(
                          padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                          child: Text(
                            l10n.importSaved(_saved),
                            style: theme.textTheme.titleSmall?.copyWith(
                              color: theme.colorScheme.primary,
                            ),
                          ),
                        ),
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: FilledButton.icon(
                          onPressed: _busy || waiting == 0 ? null : _save,
                          icon: const Icon(Icons.save),
                          label: Text(l10n.importSave(waiting)),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      for (final it in items)
                        _Row(
                          item: it,
                          lookups: widget.lookups,
                          problems: [
                            for (final p in it.problems) _problem(l10n, p),
                          ],
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Step extends StatelessWidget {
  const _Step({
    required this.number,
    required this.title,
    required this.body,
    required this.child,
  });

  final int number;
  final String title;
  final String body;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: const EdgeInsets.only(bottom: AppSpacing.md),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                CircleAvatar(radius: 14, child: Text('$number')),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(title, style: theme.textTheme.titleMedium),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(body, style: theme.textTheme.bodySmall),
            const SizedBox(height: AppSpacing.md),
            child,
          ],
        ),
      ),
    );
  }
}

/// One question: its place, category, format, level, text, answers, and
/// what is wrong with it (or that it was saved).
class _Row extends StatelessWidget {
  const _Row({
    required this.item,
    required this.lookups,
    required this.problems,
  });

  final ImportItem item;
  final BankLookups lookups;
  final List<String> problems;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final error = theme.colorScheme.error;
    final (icon, color) = item.saved == true
        ? (Icons.check_circle, theme.colorScheme.primary)
        : item.ok
        ? (Icons.radio_button_unchecked, theme.colorScheme.outline)
        : (Icons.error, error);
    final answers = [
      for (final a in item.answers)
        a.correct && item.format == 'mcq' ? l10n.importCorrect(a.text) : a.text,
    ].join('، ');
    return Container(
      margin: const EdgeInsets.only(bottom: AppSpacing.xs),
      padding: const EdgeInsets.all(AppSpacing.sm),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(
          color: item.ok ? theme.dividerColor : error.withValues(alpha: .6),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(width: AppSpacing.sm),
          SizedBox(
            width: 28,
            child: Text('${item.number}', style: theme.textTheme.labelMedium),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.prompt.isEmpty ? '—' : item.prompt,
                  style: theme.textTheme.titleSmall,
                ),
                Text(
                  [
                    if (item.categoryId != null)
                      lookups.categoryLabel(item.categoryId)
                    else
                      item.categoryText,
                    lookups.formatLabel(item.format).isEmpty
                        ? item.format
                        : lookups.formatLabel(item.format),
                    l10n.importLevel(item.level),
                  ].join(' · '),
                  style: theme.textTheme.bodySmall,
                ),
                if (answers.isNotEmpty)
                  Text(
                    answers,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall,
                  ),
                for (final p in problems)
                  Text(
                    p,
                    style: theme.textTheme.bodySmall?.copyWith(color: error),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
