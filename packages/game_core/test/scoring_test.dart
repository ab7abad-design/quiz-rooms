import 'package:game_core/game_core.dart';
import 'package:test/test.dart';

void main() {
  test('speed points fall with rank and stop at the minimum', () {
    expect(
      [for (var r = 1; r <= 8; r++) speedPoints(r)],
      [10, 8, 6, 5, 4, 3, 3, 3],
    );
  });

  test('speed multipliers for top ten and order', () {
    expect(speedMultiplier(1), 1.5);
    expect(speedMultiplier(4), 1);
    expect(speedMultiplier(9), 1);
  });

  test('top ten: rarest three answers give the 27 maximum', () {
    expect(topTenPoints([8, 9, 10]), 27);
    expect(topTenPoints([1, 5]), 6);
  });

  test('order: 2 per item in place, +5 for the full order', () {
    expect(orderPoints(inPlace: 3, items: 5), 6);
    expect(orderPoints(inPlace: 5, items: 5), 15);
  });

  test('ties share a place', () {
    const s = Duration(seconds: 1);
    expect(competitionRanks([s * 3, s, s, s * 2]), [4, 1, 1, 3]);
  });

  test('speed rule replaces the base in choices and typing', () {
    const r = QuestionResult(base: 10, qualifies: true, speedRank: 2, units: 1);
    expect(questionPoints(r, format: 'mcq', speed: true), 8);
    expect(questionPoints(r, format: 'mcq'), 10);
  });

  test('speed rule multiplies top ten points, rounded', () {
    const r = QuestionResult(base: 7, qualifies: true, speedRank: 2, units: 2);
    expect(questionPoints(r, format: 'top_ten', speed: true), 9); // 9.1
  });

  test('first correct: only the first scores, with the bonus', () {
    const first = QuestionResult(
      base: 10,
      qualifies: true,
      isFirstCorrect: true,
      units: 1,
    );
    const later = QuestionResult(base: 10, qualifies: true, units: 1);
    expect(questionPoints(first, format: 'typed', firstCorrect: true), 15);
    expect(questionPoints(later, format: 'typed', firstCorrect: true), 0);
  });

  test('memory adds per correct unit; double doubles everything', () {
    const r = QuestionResult(base: 6, qualifies: true, units: 3, doubled: true);
    expect(questionPoints(r, format: 'order', memoryBonus: 2), 24);
  });

  test('bluff: fooling points are not changed by the speed rule', () {
    const r = QuestionResult(
      base: 10,
      qualifies: true,
      speedRank: 3,
      fixedExtra: 6,
      units: 1,
    );
    expect(questionPoints(r, format: 'bluff', speed: true), 12);
  });

  test('final places: points, then correct answers, then speed', () {
    final p = places(const [
      Standing('a', 30, 3, 4000),
      Standing('b', 30, 3, 2500),
      Standing('c', 30, 4, 9000),
      Standing('d', 10, 1, 100),
    ]);
    expect(p, {'c': 1, 'b': 2, 'a': 3, 'd': 4});
  });
}
