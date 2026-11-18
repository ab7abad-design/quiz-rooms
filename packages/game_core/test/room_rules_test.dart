import 'package:game_core/game_core.dart';
import 'package:test/test.dart';

void main() {
  group('categoryPickQuota', () {
    test('quick question and top ten: one category each', () {
      expect(categoryPickQuota(board: false, categoryCount: 10, players: 5), 1);
    });

    test('board: categories ÷ players (spec: 10 and 5 → 2)', () {
      expect(categoryPickQuota(board: true, categoryCount: 10, players: 5), 2);
      expect(categoryPickQuota(board: true, categoryCount: 6, players: 4), 1);
    });

    test('board teams: categories ÷ teams', () {
      expect(
        categoryPickQuota(
          board: true,
          categoryCount: 9,
          players: 6,
          teams: true,
          teamCount: 3,
        ),
        3,
      );
    });

    test('never below one', () {
      expect(categoryPickQuota(board: true, categoryCount: 2, players: 8), 1);
      expect(categoryPickQuota(board: true, categoryCount: 4, players: 0), 1);
    });
  });

  group('kick votes (75%)', () {
    test('passes at the threshold, not below', () {
      expect(
        kickPasses(yesVotes: 3, eligibleVoters: 4, thresholdPercent: 75),
        isTrue,
      );
      expect(
        kickPasses(yesVotes: 2, eligibleVoters: 4, thresholdPercent: 75),
        isFalse,
      );
      expect(
        kickPasses(yesVotes: 2, eligibleVoters: 2, thresholdPercent: 75),
        isTrue,
      );
      expect(
        kickPasses(yesVotes: 1, eligibleVoters: 2, thresholdPercent: 75),
        isFalse,
      );
    });

    test('no voters: never passes', () {
      expect(
        kickPasses(yesVotes: 0, eligibleVoters: 0, thresholdPercent: 75),
        isFalse,
      );
    });

    test('votes still needed', () {
      expect(
        kickVotesNeeded(yesVotes: 1, eligibleVoters: 5, thresholdPercent: 75),
        3,
      );
      expect(
        kickVotesNeeded(yesVotes: 4, eligibleVoters: 5, thresholdPercent: 75),
        0,
      );
    });
  });

  group('ServerClock', () {
    test('counts down in server time even when the phone clock is off', () {
      final clock = ServerClock(
        serverNow: DateTime.utc(2026, 1, 1, 12, 0, 0),
        localNow: DateTime.utc(2026, 1, 1, 11, 58, 0), // phone 2 min slow
      );
      final deadline = DateTime.utc(2026, 1, 1, 12, 0, 45);
      expect(
        clock.until(deadline, DateTime.utc(2026, 1, 1, 11, 58, 15)),
        const Duration(seconds: 30),
      );
    });

    test('never negative after the deadline', () {
      final clock = ServerClock(
        serverNow: DateTime.utc(2026),
        localNow: DateTime.utc(2026),
      );
      expect(
        clock.until(DateTime.utc(2026), DateTime.utc(2026, 1, 1, 0, 1)),
        Duration.zero,
      );
    });
  });
}
