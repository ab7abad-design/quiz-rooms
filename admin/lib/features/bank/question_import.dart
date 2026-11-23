import 'dart:convert';

import '../../backend/admin_backend.dart';
import '../../ui/common.dart';
import 'questions_screen.dart';

/// One answer as the server stores it.
class ImportAnswer {
  const ImportAnswer(this.text, {this.aliases = const [], this.correct = true});

  final String text;
  final List<String> aliases;
  final bool correct;

  Map<String, Object?> toJson() => {
    'text': text,
    'aliases': aliases,
    'is_correct': correct,
  };
}

/// Why a question cannot be imported. [arg] fills the message.
class ImportProblem {
  const ImportProblem(this.code, [this.arg = '']);

  /// category, format, level, prompt, answers, count, one_correct,
  /// no_modes, duplicate, duplicate_in_file, server
  final String code;
  final String arg;
}

/// One question from the pasted text, checked against the bank.
class ImportItem {
  ImportItem({required this.number, required this.raw});

  /// 1-based place in the file.
  final int number;
  final Map<String, Object?> raw;
  String? categoryId;
  String categoryText = '';
  String format = '';
  int level = 1;
  String prompt = '';
  List<ImportAnswer> answers = const [];
  List<String> modeIds = const [];
  final problems = <ImportProblem>[];

  /// Set after saving: true saved, false refused by the server.
  bool? saved;

  bool get ok => problems.isEmpty;

  /// What admin_save_question receives (the same as the editor sends).
  Map<String, Object?> toSave() => {
    'category_id': categoryId,
    'format_key': format,
    'level': level,
    'prompt': prompt,
    'media_note': '',
    'mode_ids': modeIds,
    'answers': [for (final a in answers) a.toJson()],
  };
}

/// The pasted text was not a list of questions at all.
class ImportFormatException implements Exception {
  const ImportFormatException();
}

/// Reads what an AI chat gave back: a JSON list of questions, or an object
/// with "questions", possibly inside a ```json fence or with words around
/// it. Each question: {"c": "group/category", "f": format, "l": level,
/// "q": prompt, "a": answers, "m"?: mode keys}. In multiple choice the
/// right answer starts with "*"; "text|alias|alias" gives accepted spellings.
List<ImportItem> readImport(String text) {
  var s = text.trim();
  final fence = RegExp(r'```(?:json)?\s*([\s\S]*?)```').firstMatch(s);
  if (fence != null) s = fence.group(1)!.trim();
  final start = s.indexOf(RegExp(r'[\[{]'));
  final end = s.lastIndexOf(RegExp(r'[\]}]'));
  if (start < 0 || end <= start) throw const ImportFormatException();
  Object? data;
  try {
    data = jsonDecode(s.substring(start, end + 1));
  } on FormatException {
    throw const ImportFormatException();
  }
  final list = data is Map ? data['questions'] : data;
  if (list is! List) throw const ImportFormatException();
  return [
    for (final (i, q) in list.indexed)
      ImportItem(
        number: i + 1,
        raw: q is Map ? q.cast<String, Object?>() : const {},
      ),
  ];
}

String _norm(String s) => s.trim().replaceAll(RegExp(r'\s+'), ' ');

/// Fills and checks every item against the bank: categories, formats and
/// their answer counts, levels, which modes take the format, and questions
/// already in the bank ([existing]: category id -> prompts) or twice in the
/// file. The server checks again when saving.
void checkImport(
  List<ImportItem> items,
  BankLookups lookups,
  Map<String, Set<String>> existing,
) {
  final seen = <String>{};
  for (final it in items) {
    it.problems.clear();
    final r = it.raw;

    // Category: "group/category", or a category name used only once.
    it.categoryText = _norm('${r['c'] ?? ''}');
    it.categoryId = findCategory(lookups, it.categoryText);
    if (it.categoryId == null) {
      it.problems.add(ImportProblem('category', it.categoryText));
    }

    it.format = _norm('${r['f'] ?? ''}');
    final format = lookups.format(it.format);
    if (format == null) it.problems.add(ImportProblem('format', it.format));

    final level = r['l'];
    it.level = level is num ? level.toInt() : int.tryParse('$level') ?? 0;
    if (it.level < 1 || it.level > QuestionsScreen.levels) {
      it.problems.add(ImportProblem('level', '${r['l']}'));
    }

    it.prompt = _norm('${r['q'] ?? ''}');
    if (it.prompt.isEmpty) it.problems.add(const ImportProblem('prompt'));

    final raw = r['a'];
    if (raw is! List || raw.isEmpty || raw.any((x) => '$x'.trim().isEmpty)) {
      it.answers = const [];
      it.problems.add(const ImportProblem('answers'));
    } else {
      it.answers = [
        for (final x in raw)
          () {
            var t = '$x'.trim();
            final star = t.startsWith('*');
            if (star) t = t.substring(1).trim();
            final parts = [
              for (final p in t.split('|'))
                if (p.trim().isNotEmpty) p.trim(),
            ];
            return ImportAnswer(
              parts.first,
              aliases: parts.skip(1).toList(),
              correct: it.format == 'mcq' ? star : true,
            );
          }(),
      ];
      final expected = expectedAnswers(format);
      if (expected != null &&
          (it.answers.length < expected.$1 ||
              it.answers.length > expected.$2)) {
        it.problems.add(
          ImportProblem(
            'count',
            expected.$1 == expected.$2
                ? '${expected.$1}'
                : '${expected.$1}-${expected.$2}',
          ),
        );
      }
      if (it.format == 'mcq' &&
          it.answers.where((a) => a.correct).length != 1) {
        it.problems.add(const ImportProblem('one_correct'));
      }
    }

    it.modeIds = _modes(lookups, it, r['m']);
    if (format != null && it.categoryId != null && it.modeIds.isEmpty) {
      it.problems.add(const ImportProblem('no_modes'));
    }

    if (it.categoryId != null && it.prompt.isNotEmpty) {
      final key = '${it.categoryId}|${it.prompt}';
      if (existing[it.categoryId]?.contains(it.prompt) ?? false) {
        it.problems.add(const ImportProblem('duplicate'));
      } else if (!seen.add(key)) {
        it.problems.add(const ImportProblem('duplicate_in_file'));
      }
    }
  }
}

/// The category for "group/category" (or a category name used only once).
String? findCategory(BankLookups lookups, String text) {
  final parts = text.split('/').map(_norm).toList();
  final name = parts.last;
  final group = parts.length > 1 ? parts.first : null;
  final matches = [
    for (final c in lookups.categories)
      if (_norm(arText(c['name'])) == name &&
          (group == null ||
              _norm(
                    arText(
                      lookups.groups
                          .where((g) => g['id'] == c['group_id'])
                          .firstOrNull?['name'],
                    ),
                  ) ==
                  group))
        c['id'] as String,
  ];
  return matches.length == 1 ? matches.single : null;
}

/// How many answers a format takes (min, max), from its dashboard params;
/// null when the format sets no count.
(int, int)? expectedAnswers(DbRow? format) {
  if (format == null) return null;
  final p = (format['params'] as Map? ?? const {}).cast<String, Object?>();
  int? n(String k) => (p[k] as num?)?.toInt();
  return switch (format['key']) {
    'top_ten' => (n('answers') ?? 10, n('answers') ?? 10),
    'order' => (n('min_items') ?? 3, n('max_items') ?? 6),
    'mcq' => (n('options') ?? 4, n('options') ?? 4),
    _ => (1, 1),
  };
}

/// The modes that get the question: those named in "m", else every mode
/// whose rules allow the format (a mode with its own bank only for its own
/// categories).
List<String> _modes(BankLookups lookups, ImportItem it, Object? named) {
  final allowed = lookups.modeFormats[it.format] ?? const <String>{};
  final groupMode = lookups.groups
      .where(
        (g) =>
            g['id'] ==
            lookups.categories
                .where((c) => c['id'] == it.categoryId)
                .firstOrNull?['group_id'],
      )
      .firstOrNull?['mode_id'];
  return [
    for (final m in lookups.modes)
      if (allowed.contains(m['id']) &&
          (named is List
              ? named.map((x) => '$x').contains(m['key'])
              : (m['separate_bank'] != true || groupMode == m['id'])))
        m['id'] as String,
  ];
}

/// Prompts already in the bank for the categories the file uses (read
/// page by page: the server returns at most 1000 rows at a time).
Future<Map<String, Set<String>>> existingPrompts(
  AdminBackend backend,
  Iterable<String> categoryIds,
) async {
  const page = 1000;
  final out = <String, Set<String>>{};
  for (final id in categoryIds.toSet()) {
    final prompts = out[id] = <String>{};
    for (var offset = 0; ; offset += page) {
      final rows = await backend.fetch(
        'questions',
        columns: 'prompt',
        where: {'category_id': id},
        orderBy: const [OrderBy('created_at')],
        limit: page,
        offset: offset,
      );
      prompts.addAll([for (final q in rows) _norm('${q['prompt']}')]);
      if (rows.length < page) break;
    }
  }
  return out;
}

/// A short example for the AI instructions (a format, not text players see).
const importExample =
    '{"questions": [\n'
    '  {"c": "جغرافيا/عواصم", "f": "mcq", "l": 1, "q": "ما عاصمة أستراليا؟", "a": ["سيدني", "*كانبرا", "ملبورن", "بيرث"]},\n'
    '  {"c": "جغرافيا/عواصم", "f": "typed", "l": 2, "q": "ما عاصمة الإمارات؟", "a": ["أبوظبي|ابوظبي"]}\n'
    ']}';
