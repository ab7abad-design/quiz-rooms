import 'package:flutter_test/flutter_test.dart';
import 'package:quiz_rooms_admin/features/bank/answer_rules.dart';

void main() {
  const topTenParams = {'answers': 10, 'attempts': 3};
  const orderParams = {'min_items': 4, 'max_items': 6};
  const mcqParams = {'options': 4, 'points': 10};

  test('rules read their counts from the format params', () {
    expect(ruleFor('top_ten', topTenParams).min, 10);
    expect(ruleFor('top_ten', topTenParams).ranked, isTrue);
    expect(ruleFor('order', orderParams).min, 4);
    expect(ruleFor('order', orderParams).max, 6);
    expect(ruleFor('mcq', mcqParams).singleCorrect, isTrue);
    expect(ruleFor('typed', const {}).max, 1);
    expect(ruleFor('bluff', const {}).aliases, isTrue);
  });

  test('fitAnswers keeps typed text when switching formats', () {
    final typed = [AnswerDraft(text: 'الرياض')];
    final mcq = fitAnswers(typed, ruleFor('mcq', mcqParams));
    expect(mcq.length, 4);
    expect(mcq.first.text, 'الرياض');
    expect(mcq.where((a) => a.correct).length, 1);

    final back = fitAnswers(mcq, ruleFor('typed', const {}));
    expect(back.single.text, 'الرياض');
  });

  test('checkAnswers reports the same reasons as the server', () {
    final rule = ruleFor('mcq', mcqParams);
    final answers = fitAnswers([], rule);
    expect(checkAnswers(answers, rule), 'empty_text');
    for (final (i, a) in answers.indexed) {
      a.text = 'خيار $i';
    }
    expect(checkAnswers(answers, rule), isNull);
    answers[1].correct = true;
    expect(checkAnswers(answers, rule), 'one_correct');

    final order = ruleFor('order', orderParams);
    expect(
      checkAnswers([
        for (var i = 0; i < 3; i++) AnswerDraft(text: '$i'),
      ], order),
      'answers_count',
    );
  });

  test('aliases split on Arabic and Latin commas and new lines', () {
    expect(parseAliases('الهلال، نادي الهلال, Al Hilal\n  \nزعيم'), [
      'الهلال',
      'نادي الهلال',
      'Al Hilal',
      'زعيم',
    ]);
  });

  test('order and mcq answers send no aliases', () {
    final a = AnswerDraft(text: 'x', aliases: ['y']);
    expect(a.toJson(ruleFor('order', orderParams))['aliases'], isEmpty);
    expect(a.toJson(ruleFor('typed', const {}))['aliases'], ['y']);
  });
}
