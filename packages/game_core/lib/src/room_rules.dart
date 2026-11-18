/// Room rules shared by the app's screens. The server decides (these mirror
/// its functions so the app can show the right state before asking).
library;

/// How many categories one player (or team leader) picks in the waiting room.
/// Quick question and top ten: one each. Category board: the board's
/// categories divided by players (or by teams in team mode), at least one;
/// the remainder is filled at random by the server.
int categoryPickQuota({
  required bool board,
  required int categoryCount,
  required int players,
  bool teams = false,
  int teamCount = 2,
}) {
  if (!board) return 1;
  final divisor = teams ? teamCount : players;
  if (divisor <= 0) return 1;
  final quota = categoryCount ~/ divisor;
  return quota < 1 ? 1 : quota;
}

/// A kick passes when at least [thresholdPercent]% of the eligible voters
/// (everyone but the target; only the target's team in team mode) said yes.
bool kickPasses({
  required int yesVotes,
  required int eligibleVoters,
  required int thresholdPercent,
}) {
  if (eligibleVoters <= 0) return false;
  return yesVotes * 100 >= thresholdPercent * eligibleVoters;
}

/// Yes votes still needed for a kick to pass.
int kickVotesNeeded({
  required int yesVotes,
  required int eligibleVoters,
  required int thresholdPercent,
}) {
  final needed = (thresholdPercent * eligibleVoters + 99) ~/ 100;
  final left = needed - yesVotes;
  return left < 0 ? 0 : left;
}

/// The server's clock as seen from this device. Countdowns use server time
/// so every phone shows the same seconds even if its own clock is wrong.
class ServerClock {
  ServerClock({required DateTime serverNow, required DateTime localNow})
    : offset = serverNow.difference(localNow);

  /// server time − device time.
  final Duration offset;

  DateTime now(DateTime localNow) => localNow.add(offset);

  /// Time left until [deadline] (server time), never negative.
  Duration until(DateTime deadline, DateTime localNow) {
    final left = deadline.difference(now(localNow));
    return left.isNegative ? Duration.zero : left;
  }
}
