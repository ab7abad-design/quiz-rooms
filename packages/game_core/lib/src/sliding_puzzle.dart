/// 3×3 (or N×N) sliding puzzle rules and scoring in pure Dart.
///
/// Representation: a flat row-major list of length `size * size`.
/// - Values `0 .. size*size - 2` are the image tiles (where tile `v` belongs
///   at index `v`, representing column `v % size` and row `v ~/ size` of the
///   source image).
/// - Value `size * size - 1` (8 on a 3×3 grid) is the empty slot.
///
/// The server decides every board, validates every move list and scores every
/// round (SQL functions `game_puzzle_*`); these functions state the same rules
/// in plain Dart for the app UI and unit tests.
library;

import 'dart:math' as math;

import 'scoring.dart' show roundPoints;

/// The solved board `[0, 1, ..., size*size - 1]`.
List<int> solvedPuzzleBoard({int size = 3}) =>
    List<int>.generate(size * size, (i) => i);

/// The value representing the empty slot (`8` for a 3×3 puzzle).
int puzzleEmptyValue({int size = 3}) => size * size - 1;

/// True when [board] contains every integer `0 .. size*size - 1` exactly once.
bool isValidPuzzleBoard(List<int> board, {int size = 3}) {
  final n = size * size;
  if (size < 2 || board.length != n) return false;
  final seen = List<bool>.filled(n, false);
  for (final v in board) {
    if (v < 0 || v >= n || seen[v]) return false;
    seen[v] = true;
  }
  return true;
}

/// True when [board] is in the exact solved order.
bool isPuzzleSolved(List<int> board, {int size = 3}) {
  final n = size * size;
  if (board.length != n) return false;
  for (var i = 0; i < n; i++) {
    if (board[i] != i) return false;
  }
  return true;
}

/// Number of inversions among non-empty tiles.
int puzzleInversions(List<int> board, {int size = 3}) {
  final empty = puzzleEmptyValue(size: size);
  var inv = 0;
  for (var i = 0; i < board.length; i++) {
    final a = board[i];
    if (a == empty) continue;
    for (var j = i + 1; j < board.length; j++) {
      final b = board[j];
      if (b != empty && a > b) inv++;
    }
  }
  return inv;
}

/// True when [board] can legally be solved by sliding tiles into the empty slot.
bool isPuzzleSolvable(List<int> board, {int size = 3}) {
  if (!isValidPuzzleBoard(board, size: size)) return false;
  final inv = puzzleInversions(board, size: size);
  if (size.isOdd) {
    return inv.isEven;
  }
  final emptyIdx = board.indexOf(puzzleEmptyValue(size: size));
  final emptyRowFromBottom = size - (emptyIdx ~/ size);
  return emptyRowFromBottom.isEven ? inv.isOdd : inv.isEven;
}

/// Indices orthogonally adjacent to the empty slot (legal moves).
List<int> validPuzzleMoves(List<int> board, {int size = 3}) {
  final emptyIdx = board.indexOf(puzzleEmptyValue(size: size));
  if (emptyIdx < 0) return const [];
  final er = emptyIdx ~/ size;
  final ec = emptyIdx % size;
  final out = <int>[];
  if (er > 0) out.add((er - 1) * size + ec);
  if (er < size - 1) out.add((er + 1) * size + ec);
  if (ec > 0) out.add(er * size + (ec - 1));
  if (ec < size - 1) out.add(er * size + (ec + 1));
  return out;
}

/// True when the tile at [index] is orthogonally adjacent to the empty slot.
bool canSlideTile(List<int> board, int index, {int size = 3}) {
  if (index < 0 || index >= board.length) return false;
  final emptyIdx = board.indexOf(puzzleEmptyValue(size: size));
  if (emptyIdx < 0 || index == emptyIdx) return false;
  final r1 = index ~/ size;
  final c1 = index % size;
  final r2 = emptyIdx ~/ size;
  final c2 = emptyIdx % size;
  return (r1 - r2).abs() + (c1 - c2).abs() == 1;
}

/// Slides the tile at [index] into the empty slot, returning a new board list.
/// Returns `null` when the move is illegal.
List<int>? slideTile(List<int> board, int index, {int size = 3}) {
  if (!canSlideTile(board, index, size: size)) return null;
  final emptyIdx = board.indexOf(puzzleEmptyValue(size: size));
  final next = List<int>.of(board);
  next[emptyIdx] = next[index];
  next[index] = puzzleEmptyValue(size: size);
  return next;
}

/// Generates a shuffled, guaranteed-solvable, non-solved board by applying
/// [steps] random legal slides from the solved state.
List<int> shufflePuzzleBoard({
  int size = 3,
  int steps = 24,
  math.Random? random,
}) {
  final rng = random ?? math.Random();
  final board = solvedPuzzleBoard(size: size);
  var prevEmpty = -1;
  var emptyIdx = board.length - 1;
  final count = math.max(1, steps);

  for (var i = 0; i < count; i++) {
    final neighbors = validPuzzleMoves(board, size: size);
    final candidates = [
      for (final idx in neighbors)
        if (idx != prevEmpty) idx,
    ];
    final pool = candidates.isEmpty ? neighbors : candidates;
    final pick = pool[rng.nextInt(pool.length)];
    board[emptyIdx] = board[pick];
    board[pick] = puzzleEmptyValue(size: size);
    prevEmpty = emptyIdx;
    emptyIdx = pick;
  }

  // Ensure the player never receives an already-solved puzzle.
  if (isPuzzleSolved(board, size: size)) {
    final neighbors = validPuzzleMoves(board, size: size);
    final pick = neighbors.first;
    board[emptyIdx] = board[pick];
    board[pick] = puzzleEmptyValue(size: size);
  }
  return board;
}

/// Result of replaying a sequence of tile-index moves from an initial board.
class PuzzleMoveResult {
  const PuzzleMoveResult({
    required this.valid,
    required this.solved,
    required this.moveCount,
    required this.board,
  });

  final bool valid;
  final bool solved;
  final int moveCount;
  final List<int> board;
}

/// Replays [moves] (each entry is a tile index `0 .. size*size - 1`) starting
/// from [initial]. Stops with `valid: false` on the first illegal move.
PuzzleMoveResult validatePuzzleMoves(
  List<int> initial,
  List<int> moves, {
  int size = 3,
}) {
  if (!isValidPuzzleBoard(initial, size: size)) {
    return PuzzleMoveResult(
      valid: false,
      solved: false,
      moveCount: 0,
      board: List<int>.of(initial),
    );
  }
  var board = List<int>.of(initial);
  for (final idx in moves) {
    final next = slideTile(board, idx, size: size);
    if (next == null) {
      return PuzzleMoveResult(
        valid: false,
        solved: false,
        moveCount: moves.length,
        board: board,
      );
    }
    board = next;
  }
  return PuzzleMoveResult(
    valid: true,
    solved: isPuzzleSolved(board, size: size),
    moveCount: moves.length,
    board: board,
  );
}

/// Count of non-empty tiles currently sitting in their correct final position.
int puzzleTilesInPlace(List<int> board, {int size = 3}) {
  final empty = puzzleEmptyValue(size: size);
  var count = 0;
  for (var i = 0; i < board.length && i < size * size; i++) {
    if (board[i] != empty && board[i] == i) count++;
  }
  return count;
}

/// Bonus value at [rank] (1-based) from [table]; 0 when [table] is empty or
/// [rank] is past the end (Wait: matches speed bonus tables where trailing
/// ranks get 0 if not listed, or last element? We use 0 past the end for
/// optional rank bonuses, keeping base points for every solver).
int _rankBonus(int rank, List<int> table) {
  if (rank < 1 || table.isEmpty || rank > table.length) return 0;
  return table[rank - 1];
}

/// Points for one player in a sliding puzzle round:
/// - Unsolved: `0`
/// - Solved: `basePoints` + speed rank bonus + fewest-moves rank bonus.
///
/// Mirrors the server's `game_score_round` branch for `sliding_puzzle`.
int slidingPuzzlePoints({
  required bool solved,
  int speedRank = 1,
  int movesRank = 1,
  int basePoints = 10,
  List<int> speedBonusTable = const [10, 7, 5, 3, 2, 1],
  List<int> movesBonusTable = const [5, 3, 2, 1],
  bool doubled = false,
  num doubleMultiplier = 2,
}) {
  if (!solved) return 0;
  num pts =
      basePoints +
      _rankBonus(speedRank, speedBonusTable) +
      _rankBonus(movesRank, movesBonusTable);
  if (doubled) pts *= doubleMultiplier;
  return roundPoints(pts);
}
