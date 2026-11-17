import 'dart:math';

import 'package:brand/brand.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/admin_scope.dart';
import '../../backend/admin_backend.dart';
import '../../l10n/app_localizations.dart';
import '../../platform/media_pick.dart';
import '../../ui/common.dart';
import 'answer_rules.dart';
import 'questions_screen.dart';

/// Largest random bound that is safe in browsers. Dart on the web uses
/// 32-bit shifts, so `1 << 32` is 0 there and `nextInt(0)` throws.
const _maxRandom = 0x7fffffff;

/// Unique name for an uploaded file: time + random part + extension.
String mediaFileName(String extension, {DateTime? now, Random? random}) {
  final t = (now ?? DateTime.now()).toUtc().millisecondsSinceEpoch;
  final r = (random ?? Random.secure()).nextInt(_maxRandom).toRadixString(16);
  return extension.isEmpty ? '$t-$r' : '$t-$r.$extension';
}

/// Adds or edits one question: text, format, answers, modes, media.
/// Saving goes through the server function `admin_save_question`, which
/// checks the answers again and applies the caller's permissions.
class QuestionEditor extends StatelessWidget {
  const QuestionEditor({
    super.key,
    required this.questionId,
    required this.lookups,
    required this.onClose,
    this.defaultCategoryId,
  });

  /// null = a new question.
  final String? questionId;
  final BankLookups lookups;
  final VoidCallback onClose;
  final String? defaultCategoryId;

  @override
  Widget build(BuildContext context) {
    final backend = context.backend;
    return AsyncLoader<_Loaded>(
      load: () => _Loaded.load(backend, questionId),
      builder: (context, loaded, _) => _EditorBody(
        loaded: loaded,
        lookups: lookups,
        onClose: onClose,
        defaultCategoryId: defaultCategoryId,
      ),
    );
  }
}

class _Loaded {
  _Loaded(this.question, this.answers, this.modeIds, this.media, this.limits);

  final DbRow? question;
  final List<DbRow> answers;
  final Set<String> modeIds;
  final DbRow? media;

  /// Upload limits from app_settings (media.*).
  final Map<String, num> limits;

  static Future<_Loaded> load(AdminBackend b, String? id) async {
    final settings = await b.fetch(
      'app_settings',
      where: const {'section': 'media'},
    );
    final limits = {
      for (final s in settings)
        if (s['value'] is num) s['key'] as String: s['value'] as num,
    };
    if (id == null) return _Loaded(null, const [], {}, null, limits);
    final q = (await b.fetch('questions', where: {'id': id})).single;
    final answers = await b.fetch(
      'question_answers',
      where: {'question_id': id},
      orderBy: const [OrderBy('position')],
    );
    final modes = await b.fetch('question_modes', where: {'question_id': id});
    final media = q['media_id'] == null
        ? null
        : (await b.fetch('media', where: {'id': q['media_id']})).firstOrNull;
    return _Loaded(
      q,
      answers,
      {for (final m in modes) m['mode_id'] as String},
      media,
      limits,
    );
  }
}

/// Type an answer and see whether the server accepts it, using the same
/// matching the game uses (normalisation + allowed spelling mistakes).
/// Checks the saved answers, so edits must be saved first.
class _TryAnswer extends StatefulWidget {
  const _TryAnswer({required this.questionId});

  static const formats = {'typed', 'bluff', 'top_ten'};

  final String questionId;

  @override
  State<_TryAnswer> createState() => _TryAnswerState();
}

class _TryAnswerState extends State<_TryAnswer> {
  final _input = TextEditingController();
  DbRow? _result;
  bool _tried = false;

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  Future<void> _try() async {
    if (_input.text.trim().isEmpty) return;
    try {
      final rows = await context.backend.callFunction('admin_try_answer', {
        'question': widget.questionId,
        'input': _input.text,
      });
      final list = rows as List? ?? const [];
      setState(() {
        _tried = true;
        _result = list.isEmpty
            ? null
            : (list.first as Map).cast<String, dynamic>();
      });
    } catch (e) {
      if (mounted) showErrorSnack(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final r = _result;
    final accepted = r?['matched'] == true;
    final color = accepted
        ? theme.extension<BrandExtras>()!.success
        : theme.colorScheme.error;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _input,
                onSubmitted: (_) => _try(),
                decoration: InputDecoration(labelText: l10n.tryAnswerInput),
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            FilledButton.tonal(onPressed: _try, child: Text(l10n.tryAnswer)),
          ],
        ),
        if (_tried) ...[
          const SizedBox(height: AppSpacing.md),
          Row(
            children: [
              Icon(accepted ? Icons.check_circle : Icons.cancel, color: color),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  r == null
                      ? l10n.tryAnswerNoMatch
                      : accepted
                      ? l10n.tryAnswerAccepted(
                          r['answer_text'] as String,
                          r['distance'] as int,
                        )
                      : l10n.tryAnswerRejected(
                          r['answer_text'] as String,
                          r['distance'] as int,
                          r['allowed'] as int,
                        ),
                  style: theme.textTheme.bodyLarge?.copyWith(color: color),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

/// Text fields of one answer row.
class _AnswerRow {
  _AnswerRow(AnswerDraft d)
    : text = TextEditingController(text: d.text),
      aliases = TextEditingController(text: d.aliases.join('، ')),
      correct = d.correct;

  final TextEditingController text;
  final TextEditingController aliases;
  bool correct;

  AnswerDraft get draft => AnswerDraft(
    text: text.text,
    aliases: parseAliases(aliases.text),
    correct: correct,
  );

  void dispose() {
    text.dispose();
    aliases.dispose();
  }
}

class _EditorBody extends StatefulWidget {
  const _EditorBody({
    required this.loaded,
    required this.lookups,
    required this.onClose,
    this.defaultCategoryId,
  });

  final _Loaded loaded;
  final BankLookups lookups;
  final VoidCallback onClose;
  final String? defaultCategoryId;

  @override
  State<_EditorBody> createState() => _EditorBodyState();
}

class _EditorBodyState extends State<_EditorBody> {
  DbRow? get _q => widget.loaded.question;

  late String? _categoryId =
      _q?['category_id'] as String? ??
      widget.defaultCategoryId ??
      widget.lookups.categories.firstOrNull?['id'] as String?;
  late String _format =
      _q?['format_key'] as String? ??
      widget.lookups.formats.first['key'] as String;
  late final _prompt = TextEditingController(
    text: _q?['prompt'] as String? ?? '',
  );
  late final _level = TextEditingController(text: '${_q?['level'] ?? 1}');
  late final _mediaNote = TextEditingController(
    text: _q?['media_note'] as String? ?? '',
  );
  late final _emoji = TextEditingController(
    text: widget.loaded.media?['emoji_text'] as String? ?? '',
  );
  late Set<String> _modes = widget.loaded.question == null
      ? {...?widget.lookups.modeFormats[_format]}
      : {...widget.loaded.modeIds};
  late DbRow? _media = widget.loaded.media;
  late List<_AnswerRow> _rows;
  bool _busy = false;

  AnswerRule get _rule => ruleFor(
    _format,
    (widget.lookups.format(_format)?['params'] as Map?)
            ?.cast<String, dynamic>() ??
        {},
  );

  @override
  void initState() {
    super.initState();
    final drafts = [
      for (final a in widget.loaded.answers)
        AnswerDraft(
          text: a['text'] as String,
          aliases: [
            for (final x in (a['aliases'] as List? ?? const [])) x as String,
          ],
          correct: a['is_correct'] == true,
        ),
    ];
    _rows = [for (final d in fitAnswers(drafts, _rule)) _AnswerRow(d)];
  }

  @override
  void dispose() {
    _prompt.dispose();
    _level.dispose();
    _mediaNote.dispose();
    _emoji.dispose();
    for (final r in _rows) {
      r.dispose();
    }
    super.dispose();
  }

  void _setFormat(String format) {
    final drafts = [for (final r in _rows) r.draft];
    for (final r in _rows) {
      r.dispose();
    }
    setState(() {
      _format = format;
      _rows = [for (final d in fitAnswers(drafts, _rule)) _AnswerRow(d)];
      final allowed = widget.lookups.modeFormats[format] ?? const {};
      _modes = _modes.intersection(allowed);
      if (_modes.isEmpty) _modes = {...allowed};
    });
  }

  String _reasonText(AppLocalizations l10n, String reason) => switch (reason) {
    'answers_count' => l10n.reasonAnswersCount(_rule.min, _rule.max),
    'empty_text' => l10n.reasonEmptyText,
    'one_correct' => l10n.reasonOneCorrect,
    'no_modes' => l10n.reasonNoModes,
    'mode_format' => l10n.reasonModeFormat,
    'unknown_format' => l10n.reasonUnknownFormat,
    'no_prompt' => l10n.reasonNoPrompt,
    'no_category' => l10n.reasonNoCategory,
    'bad_level' => l10n.reasonBadLevel,
    _ => reason,
  };

  Future<void> _save() async {
    final l10n = context.l10n;
    final drafts = [for (final r in _rows) r.draft];
    final level = int.tryParse(_level.text.trim());
    final reason = _prompt.text.trim().isEmpty
        ? 'no_prompt'
        : _categoryId == null
        ? 'no_category'
        : (level == null || level < 1)
        ? 'bad_level'
        : _modes.isEmpty
        ? 'no_modes'
        : checkAnswers(drafts, _rule);
    if (reason != null) {
      showErrorSnack(context, UserMessage(_reasonText(l10n, reason)));
      return;
    }
    setState(() => _busy = true);
    try {
      await context.backend.callFunction('admin_save_question', {
        'q': {
          'id': _q?['id'],
          'category_id': _categoryId,
          'format_key': _format,
          'level': level,
          'prompt': _prompt.text.trim(),
          'media_id': _media?['id'],
          'media_note': _mediaNote.text.trim(),
          'mode_ids': _modes.toList(),
          'answers': [for (final d in drafts) d.toJson(_rule)],
        },
      });
      if (!mounted) return;
      showSavedSnack(context);
      widget.onClose();
    } on BackendFailure catch (e) {
      if (!mounted) return;
      showErrorSnack(
        context,
        e.code == '22023' ? UserMessage(_reasonText(l10n, e.message)) : e,
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _setStatus(String status) async {
    final ok = await runSave(
      context,
      () => context.backend.update(
        'questions',
        {'id': _q!['id']},
        {'status': status},
      ),
    );
    if (ok) widget.onClose();
  }

  Future<void> _delete() async {
    final l10n = context.l10n;
    final yes = await confirmAction(
      context,
      title: l10n.questionDeleteTitle,
      body: l10n.questionDeleteBody,
      destructive: true,
    );
    if (!yes || !mounted) return;
    final ok = await runSave(
      context,
      () => context.backend.remove('questions', {'id': _q!['id']}),
    );
    if (ok) widget.onClose();
  }

  Future<void> _upload({required bool video}) async {
    final l10n = context.l10n;
    final backend = context.backend;
    final limits = widget.loaded.limits;
    final PickedMedia? picked;
    try {
      picked = await pickMedia(video: video);
    } catch (e) {
      if (mounted) {
        showErrorSnack(context, UserMessage(l10n.mediaUnreadable));
      }
      return;
    }
    if (picked == null || !mounted) return;
    final maxBytes =
        limits[video ? 'media.video_max_bytes' : 'media.image_max_bytes'];
    final maxMs = limits['media.video_max_ms'];
    if (maxBytes != null && picked.bytes.length > maxBytes) {
      showErrorSnack(
        context,
        BackendFailure(
          l10n.mediaTooBig(_mb(picked.bytes.length), _mb(maxBytes.toInt())),
        ),
      );
      return;
    }
    if (video && maxMs != null && (picked.durationMs ?? 0) > maxMs) {
      showErrorSnack(
        context,
        BackendFailure(
          l10n.mediaTooLong(_sec(picked.durationMs!), _sec(maxMs.toInt())),
        ),
      );
      return;
    }
    setState(() => _busy = true);
    try {
      final path = mediaFileName(picked.extension);
      await backend.uploadFile(
        'question-media',
        path,
        picked.bytes,
        contentType: picked.mimeType,
      );
      final row = await backend.insert('media', {
        'kind': picked.isVideo ? 'video' : 'image',
        'file_path': path,
        'size_bytes': picked.bytes.length,
        'width': picked.width,
        'height': picked.height,
        'duration_ms': picked.durationMs,
      });
      if (mounted) setState(() => _media = row);
    } catch (e) {
      if (mounted) showErrorSnack(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _setEmoji() async {
    final text = _emoji.text.trim();
    if (text.isEmpty) return;
    try {
      final row = await context.backend.insert('media', {
        'kind': 'emoji',
        'emoji_text': text,
      });
      if (mounted) setState(() => _media = row);
    } catch (e) {
      if (mounted) showErrorSnack(context, e);
    }
  }

  static String _mb(int bytes) => (bytes / (1024 * 1024)).toStringAsFixed(1);
  static String _sec(int ms) => (ms / 1000).toStringAsFixed(1);

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scope = context.scope;
    final reviewer = scope.can('questions.review');
    final q = _q;
    final status = q?['status'] as String?;
    final canEdit = q == null || reviewer || status == 'pending';

    return Stack(
      children: [
        ListView(
          padding: const EdgeInsets.only(bottom: AppSpacing.xxl * 3),
          children: [
            Padding(
              padding: const EdgeInsetsDirectional.only(
                start: AppSpacing.md,
                top: AppSpacing.md,
              ),
              child: Row(
                children: [
                  TextButton.icon(
                    onPressed: widget.onClose,
                    icon: const Icon(Icons.arrow_back),
                    label: Text(l10n.backToQuestions),
                  ),
                  const Spacer(),
                  if (status != null) StatusChip(status: status),
                  const SizedBox(width: AppSpacing.xl),
                ],
              ),
            ),
            if (!canEdit)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
                child: Text(l10n.questionLocked),
              ),
            _section(context, l10n.questionSection, _questionFields(context)),
            _section(
              context,
              l10n.answersSection,
              _answersFields(context),
              subtitle: _answersHelp(l10n),
            ),
            if (_TryAnswer.formats.contains(_format))
              _section(
                context,
                l10n.tryAnswerSection,
                q == null
                    ? Text(l10n.tryAnswerSaveFirst)
                    : _TryAnswer(questionId: q['id'] as String),
                subtitle: l10n.tryAnswerHelp,
              ),
            _section(context, l10n.modesSection, _modeFields(context)),
            _section(context, l10n.mediaSection, _mediaFields(context)),
          ],
        ),
        PositionedDirectional(
          start: 0,
          end: 0,
          bottom: 0,
          child: Material(
            elevation: 3,
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Wrap(
                alignment: WrapAlignment.end,
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                children: [
                  if (reviewer &&
                      q != null &&
                      (q['times_used'] as int? ?? 0) == 0)
                    TextButton.icon(
                      onPressed: _busy ? null : _delete,
                      icon: const Icon(Icons.delete_outline),
                      label: Text(l10n.delete),
                    ),
                  if (reviewer && q != null && status == 'pending')
                    OutlinedButton(
                      onPressed: _busy ? null : () => _setStatus('rejected'),
                      child: Text(l10n.reject),
                    ),
                  if (reviewer && q != null && status == 'approved')
                    OutlinedButton(
                      onPressed: _busy ? null : () => _setStatus('disabled'),
                      child: Text(l10n.disable),
                    ),
                  if (reviewer && q != null && status != 'approved')
                    FilledButton.tonal(
                      onPressed: _busy ? null : () => _setStatus('approved'),
                      child: Text(l10n.approve),
                    ),
                  FilledButton(
                    onPressed: _busy || !canEdit ? null : _save,
                    child: Text(l10n.save),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _section(
    BuildContext context,
    String title,
    Widget child, {
    String? subtitle,
  }) {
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
                Text(subtitle, style: theme.textTheme.bodySmall),
              const SizedBox(height: AppSpacing.md),
              child,
            ],
          ),
        ),
      ),
    );
  }

  Widget _questionFields(BuildContext context) {
    final l10n = context.l10n;
    final lookups = widget.lookups;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: AppSpacing.lg,
          runSpacing: AppSpacing.md,
          children: [
            SizedBox(
              width: 320,
              child: DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: _categoryId,
                decoration: InputDecoration(labelText: l10n.category),
                items: [
                  for (final c in lookups.categories)
                    DropdownMenuItem(
                      value: c['id'] as String,
                      child: Text(
                        lookups.categoryLabel(c['id']),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: (v) => setState(() => _categoryId = v),
              ),
            ),
            SizedBox(
              width: 200,
              child: DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: _format,
                decoration: InputDecoration(labelText: l10n.format),
                items: [
                  for (final f in lookups.formats)
                    DropdownMenuItem(
                      value: f['key'] as String,
                      child: Text(arText(f['name'])),
                    ),
                ],
                onChanged: (v) => _setFormat(v!),
              ),
            ),
            SizedBox(
              width: 120,
              child: Directionality(
                textDirection: TextDirection.ltr,
                child: TextField(
                  controller: _level,
                  decoration: InputDecoration(
                    labelText: l10n.level,
                    helperText: l10n.levelHelp,
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        TextField(
          controller: _prompt,
          minLines: 2,
          maxLines: 5,
          decoration: InputDecoration(labelText: l10n.prompt),
        ),
      ],
    );
  }

  String _answersHelp(AppLocalizations l10n) => switch (_format) {
    'top_ten' => l10n.answersHelpTopTen,
    'order' => l10n.answersHelpOrder,
    'mcq' => l10n.answersHelpMcq,
    'bluff' => l10n.answersHelpBluff,
    _ => l10n.answersHelpTyped,
  };

  Widget _answersFields(BuildContext context) {
    final l10n = context.l10n;
    final rule = _rule;
    // The radio group marks the one correct option (multiple choice).
    return RadioGroup<int>(
      groupValue: _rows.indexWhere((r) => r.correct),
      onChanged: (v) => setState(() {
        for (final (i, r) in _rows.indexed) {
          r.correct = i == v;
        }
      }),
      child: _answerRows(context, l10n, rule),
    );
  }

  Widget _answerRows(
    BuildContext context,
    AppLocalizations l10n,
    AnswerRule rule,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, row) in _rows.indexed)
          Padding(
            key: ObjectKey(row),
            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 48,
                  child: rule.singleCorrect
                      ? Radio<int>(value: i)
                      : Padding(
                          padding: const EdgeInsets.only(top: AppSpacing.md),
                          child: Text(
                            rule.ranked || rule.ordered ? '#${i + 1}' : '',
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                        ),
                ),
                Expanded(
                  flex: 3,
                  child: TextField(
                    controller: row.text,
                    decoration: InputDecoration(
                      labelText: rule.singleCorrect
                          ? l10n.optionN(i + 1)
                          : l10n.answer,
                    ),
                  ),
                ),
                if (rule.aliases) ...[
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    flex: 3,
                    child: TextField(
                      controller: row.aliases,
                      decoration: InputDecoration(
                        labelText: l10n.aliases,
                        helperText: i == 0 ? l10n.aliasesHelp : null,
                      ),
                    ),
                  ),
                ],
                if (rule.ordered) ...[
                  IconButton(
                    tooltip: l10n.moveUp,
                    onPressed: i == 0
                        ? null
                        : () => setState(() {
                            _rows.insert(i - 1, _rows.removeAt(i));
                          }),
                    icon: const Icon(Icons.arrow_upward),
                  ),
                  IconButton(
                    tooltip: l10n.moveDown,
                    onPressed: i == _rows.length - 1
                        ? null
                        : () => setState(() {
                            _rows.insert(i + 1, _rows.removeAt(i));
                          }),
                    icon: const Icon(Icons.arrow_downward),
                  ),
                  IconButton(
                    tooltip: l10n.delete,
                    onPressed: _rows.length <= rule.min
                        ? null
                        : () => setState(() => _rows.removeAt(i).dispose()),
                    icon: const Icon(Icons.remove_circle_outline),
                  ),
                ],
              ],
            ),
          ),
        if (rule.ordered && _rows.length < rule.max)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: OutlinedButton.icon(
              onPressed: () =>
                  setState(() => _rows.add(_AnswerRow(AnswerDraft()))),
              icon: const Icon(Icons.add),
              label: Text(l10n.addItem),
            ),
          ),
      ],
    );
  }

  Widget _modeFields(BuildContext context) {
    final l10n = context.l10n;
    final allowed = widget.lookups.modeFormats[_format] ?? const {};
    final modes = [
      for (final m in widget.lookups.modes)
        if (allowed.contains(m['id'])) m,
    ];
    if (modes.isEmpty) return Text(l10n.noModeForFormat);
    return Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.sm,
      children: [
        for (final m in modes)
          FilterChip(
            label: Text(arText(m['name'])),
            selected: _modes.contains(m['id']),
            onSelected: (v) => setState(
              () => v ? _modes.add(m['id'] as String) : _modes.remove(m['id']),
            ),
          ),
      ],
    );
  }

  Widget _mediaFields(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final backend = context.backend;
    final canUpload = context.scope.can('media.upload');
    final media = _media;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (media != null)
          Row(
            children: [
              switch (media['kind']) {
                'image' => ClipRRect(
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                  child: Image.network(
                    backend.fileUrl(
                      'question-media',
                      media['file_path'] as String,
                    ),
                    height: 120,
                    semanticLabel: l10n.mediaImage,
                    errorBuilder: (_, _, _) =>
                        const Icon(Icons.broken_image, size: 48),
                  ),
                ),
                'video' => Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.movie, size: 48),
                    const SizedBox(width: AppSpacing.sm),
                    Text(
                      l10n.videoSeconds(
                        _sec((media['duration_ms'] as num? ?? 0).toInt()),
                      ),
                    ),
                  ],
                ),
                _ => Text(
                  media['emoji_text'] as String? ?? '',
                  style: theme.textTheme.displaySmall,
                ),
              },
              const SizedBox(width: AppSpacing.lg),
              TextButton.icon(
                onPressed: () => setState(() => _media = null),
                icon: const Icon(Icons.link_off),
                label: Text(l10n.mediaRemove),
              ),
            ],
          )
        else
          Text(l10n.noMedia, style: theme.textTheme.bodySmall),
        const SizedBox(height: AppSpacing.md),
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (canUpload) ...[
              OutlinedButton.icon(
                onPressed: _busy ? null : () => _upload(video: false),
                icon: const Icon(Icons.image),
                label: Text(l10n.uploadImage),
              ),
              OutlinedButton.icon(
                onPressed: _busy ? null : () => _upload(video: true),
                icon: const Icon(Icons.movie),
                label: Text(l10n.uploadVideo),
              ),
            ],
            SizedBox(
              width: 180,
              child: TextField(
                controller: _emoji,
                decoration: InputDecoration(labelText: l10n.emojiContent),
              ),
            ),
            TextButton(onPressed: _setEmoji, child: Text(l10n.useEmoji)),
          ],
        ),
        if (!canUpload)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.sm),
            child: Text(
              l10n.noUploadPermission,
              style: theme.textTheme.bodySmall,
            ),
          ),
        const SizedBox(height: AppSpacing.md),
        TextField(
          controller: _mediaNote,
          decoration: InputDecoration(
            labelText: l10n.mediaNote,
            helperText: l10n.mediaNoteHelp,
          ),
        ),
      ],
    );
  }
}
