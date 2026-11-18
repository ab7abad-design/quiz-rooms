/// Quick-question scoring. The server decides every point (game_score_round
/// in the database); these functions state the same rules in plain Dart so
/// the app can explain a rule card and the tests pin the numbers down.
///
/// All numbers come from the dashboard (format / scoring / add-on params);
/// the defaults below are only the shipped values.
library;

/// Points for the [rank]-th correct answer (1 = fastest) under the speed
/// rule. Past the end of [table] the last value applies.
int speedPoints(int rank, {List<int> table = const [10, 8, 6, 5, 4, 3]}) {
  if (table.isEmpty) return 0;
  final i = rank < 1 ? 0 : rank - 1;
  return table[i < table.length ? i : table.length - 1];
}

/// Multiplier for the [rank]-th player under the speed rule in formats that
/// already have their own points (top ten, order).
num speedMultiplier(int rank, {List<num> table = const [1.5, 1.3, 1.2, 1]}) {
  if (table.isEmpty) return 1;
  final i = rank < 1 ? 0 : rank - 1;
  return table[i < table.length ? i : table.length - 1];
}

/// Top ten: each found answer is worth its rank's points (#1 = 1 … #10 = 10).
int topTenPoints(
  Iterable<int> foundPositions, {
  List<int> rankPoints = const [1, 2, 3, 4, 5, 6, 7, 8, 9, 10],
}) {
  var sum = 0;
  for (final p in foundPositions) {
    if (p >= 1 && p <= rankPoints.length) sum += rankPoints[p - 1];
  }
  return sum;
}

/// Order: points per item in its place, plus a bonus for the full order.
int orderPoints({
  required int inPlace,
  required int items,
  int perItem = 2,
  int fullBonus = 5,
}) => inPlace * perItem + (items > 0 && inPlace == items ? fullBonus : 0);

/// Ranks with ties sharing a place (1, 1, 3 …), by time ascending.
List<int> competitionRanks(List<Duration> times) {
  return [for (final t in times) 1 + times.where((o) => o < t).length];
}

/// Rounds half away from zero, like the server's round().
int roundPoints(num value) =>
    value >= 0 ? (value + 0.5).floor() : -((-value + 0.5).floor());

/// One player's result in one question, before the rule is applied.
class QuestionResult {
  const QuestionResult({
    required this.base,
    required this.qualifies,
    this.units = 0,
    this.speedRank = 1,
    this.isFirstCorrect = false,
    this.fixedExtra = 0,
    this.doubled = false,
  });

  /// Format points (e.g. 10 for a correct choice, sum of ranks in top ten).
  final num base;

  /// Counts as a correct answer (enters the speed ranking).
  final bool qualifies;

  /// Correct units for the memory bonus (answers found, items in place …).
  final int units;
  final int speedRank;
  final bool isFirstCorrect;

  /// Bluff: points for fooling others / writing the real answer; never
  /// changed by the speed rule.
  final num fixedExtra;
  final bool doubled;
}

/// Points for one player under a rule: [speed] scoring, the «أول إجابة
/// صحيحة» add-on ([firstCorrect]) and the «الذاكرة» add-on ([memoryBonus]
/// per unit, 0 when off).
int questionPoints(
  QuestionResult r, {
  required String format,
  bool speed = false,
  bool firstCorrect = false,
  int firstCorrectBonus = 5,
  int memoryBonus = 0,
  List<int> speedTable = const [10, 8, 6, 5, 4, 3],
  List<num> multipliers = const [1.5, 1.3, 1.2, 1],
  Set<String> multiplierFormats = const {'top_ten', 'order'},
  num doubleMultiplier = 2,
}) {
  num pts;
  var units = r.units;
  if (firstCorrect && format != 'top_ten') {
    pts = r.isFirstCorrect ? r.base + firstCorrectBonus : 0;
    if (pts == 0) units = 0;
  } else if (speed && r.qualifies) {
    pts = multiplierFormats.contains(format)
        ? r.base * speedMultiplier(r.speedRank, table: multipliers)
        : speedPoints(r.speedRank, table: speedTable);
  } else {
    pts = r.base;
  }
  pts += r.fixedExtra + memoryBonus * units;
  if (r.doubled) pts *= doubleMultiplier;
  return roundPoints(pts);
}

/// Final order: more points, then more correct answers, then faster on
/// average. Returns places with ties sharing a place.
class Standing {
  const Standing(this.id, this.points, this.correct, this.avgMs);

  final String id;
  final int points;
  final int correct;

  /// Average time to a correct answer; null when none.
  final double? avgMs;
}

Map<String, int> places(List<Standing> all) {
  int compare(Standing a, Standing b) {
    if (a.points != b.points) return b.points.compareTo(a.points);
    if (a.correct != b.correct) return b.correct.compareTo(a.correct);
    return (a.avgMs ?? double.infinity).compareTo(b.avgMs ?? double.infinity);
  }

  return {
    for (final s in all) s.id: 1 + all.where((o) => compare(o, s) < 0).length,
  };
}
