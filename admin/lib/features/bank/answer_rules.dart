/// What a format expects from a question's answers. Mirrors the server's
/// `validate_question` so the editor can warn before saving; the server
/// still decides. Numbers come from the format's params (dashboard data).
class AnswerRule {
  const AnswerRule({
    required this.min,
    required this.max,
    this.singleCorrect = false,
    this.ordered = false,
    this.ranked = false,
    this.aliases = true,
  });

  final int min;
  final int max;

  /// Exactly one answer is marked correct (multiple choice).
  final bool singleCorrect;

  /// The admin writes the items in the correct order (order format).
  final bool ordered;

  /// Rows are ranks #1..#n (top ten).
  final bool ranked;

  /// Accepted alternative spellings are allowed.
  final bool aliases;

  bool get fixedCount => min == max;
}

int _param(Map<String, dynamic> p, String key, int fallback) =>
    (p[key] as num?)?.toInt() ?? fallback;

AnswerRule ruleFor(String format, Map<String, dynamic> params) =>
    switch (format) {
      'top_ten' => AnswerRule(
        min: _param(params, 'answers', 1),
        max: _param(params, 'answers', 1),
        ranked: true,
      ),
      'order' => AnswerRule(
        min: _param(params, 'min_items', 1),
        max: _param(params, 'max_items', 1),
        ordered: true,
        aliases: false,
      ),
      'mcq' => AnswerRule(
        min: _param(params, 'options', 1),
        max: _param(params, 'options', 1),
        singleCorrect: true,
        aliases: false,
      ),
      _ => const AnswerRule(min: 1, max: 1),
    };

class AnswerDraft {
  AnswerDraft({this.text = '', List<String>? aliases, this.correct = false})
    : aliases = aliases ?? [];

  String text;
  List<String> aliases;
  bool correct;

  Map<String, dynamic> toJson(AnswerRule rule) => {
    'text': text.trim(),
    'aliases': rule.aliases ? aliases : const <String>[],
    'is_correct': rule.singleCorrect ? correct : true,
  };
}

/// Grows or shrinks [answers] to fit [rule], keeping what was typed.
List<AnswerDraft> fitAnswers(List<AnswerDraft> answers, AnswerRule rule) {
  final out = [...answers];
  while (out.length < rule.min) {
    out.add(AnswerDraft());
  }
  if (out.length > rule.max) out.removeRange(rule.max, out.length);
  if (rule.singleCorrect && out.where((a) => a.correct).length != 1) {
    for (final (i, a) in out.indexed) {
      a.correct = i == 0;
    }
  }
  return out;
}

/// Same reason codes as the server: answers_count, empty_text, one_correct.
String? checkAnswers(List<AnswerDraft> answers, AnswerRule rule) {
  if (answers.length < rule.min || answers.length > rule.max) {
    return 'answers_count';
  }
  if (answers.any((a) => a.text.trim().isEmpty)) return 'empty_text';
  if (rule.singleCorrect && answers.where((a) => a.correct).length != 1) {
    return 'one_correct';
  }
  return null;
}

/// Splits "الهلال، نادي الهلال, Al Hilal" into separate spellings.
List<String> parseAliases(String text) => [
  for (final part in text.split(RegExp(r'[,،\n]')))
    if (part.trim().isNotEmpty) part.trim(),
];
