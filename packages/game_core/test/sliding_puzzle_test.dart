import 'dart:math' as math;

import 'package:game_core/game_core.dart';
import 'package:test/test.dart';

void main() {
  group('board checks', () {
    test('solved 3x3 board is valid, solvable and solved', () {
      final board = solvedPuzzleBoard();
      expect(board, [0, 1, 2, 3, 4, 5, 6, 7, 8]);
      expect(isValidPuzzleBoard(board), isTrue);
      expect(isPuzzleSolvable(board), isTrue);
      expect(isPuzzleSolved(board), isTrue);
      expect(puzzleTilesInPlace(board), 8);
    });

    test('single swap of two tiles makes 3x3 unsolvable', () {
      final unsolvable = [1, 0, 2, 3, 4, 5, 6, 7, 8];
      expect(isValidPuzzleBoard(unsolvable), isTrue);
      expect(puzzleInversions(unsolvable), 1);
      expect(isPuzzleSolvable(unsolvable), isFalse);
    });

    test('rejects duplicates, out-of-range values and wrong lengths', () {
      expect(isValidPuzzleBoard([0, 0, 2, 3, 4, 5, 6, 7, 8]), isFalse);
      expect(isValidPuzzleBoard([0, 1, 2, 3, 4, 5, 6, 7, 9]), isFalse);
      expect(isValidPuzzleBoard([0, 1, 2, 3]), isFalse);
    });
  });

  group('moves', () {
    test('only orthogonal neighbors of empty slot can slide', () {
      final solved = solvedPuzzleBoard(); // empty at index 8 (2,2)
      expect(validPuzzleMoves(solved), containsAll([5, 7]));
      expect(validPuzzleMoves(solved), hasLength(2));
      expect(canSlideTile(solved, 5), isTrue);
      expect(canSlideTile(solved, 7), isTrue);
      expect(canSlideTile(solved, 4), isFalse); // diagonal
      expect(canSlideTile(solved, 8), isFalse); // empty itself
      expect(canSlideTile(solved, 0), isFalse);
      expect(canSlideTile(solved, -1), isFalse);
      expect(canSlideTile(solved, 9), isFalse);
    });

    test('slideTile returns swapped copy and does not mutate input', () {
      final initial = solvedPuzzleBoard();
      final after = slideTile(initial, 7);
      expect(after, [0, 1, 2, 3, 4, 5, 6, 8, 7]);
      expect(initial, [0, 1, 2, 3, 4, 5, 6, 7, 8]);
      expect(slideTile(initial, 0), isNull);
    });

    test('validatePuzzleMoves replays legal moves to solved state', () {
      final initial = [0, 1, 2, 3, 4, 5, 8, 6, 7];
      final res = validatePuzzleMoves(initial, [7, 8]);
      expect(res.valid, isTrue);
      expect(res.solved, isTrue);
      expect(res.moveCount, 2);
      expect(res.board, solvedPuzzleBoard());
    });

    test('validatePuzzleMoves flags illegal move', () {
      final initial = [0, 1, 2, 3, 4, 5, 8, 6, 7];
      final res = validatePuzzleMoves(initial, [0, 7]);
      expect(res.valid, isFalse);
      expect(res.solved, isFalse);
    });
  });

  group('shuffle', () {
    test('shufflePuzzleBoard is always valid, solvable and not solved', () {
      for (var seed = 0; seed < 50; seed++) {
        final board = shufflePuzzleBoard(
          size: 3,
          steps: 24,
          random: math.Random(seed),
        );
        expect(isValidPuzzleBoard(board), isTrue);
        expect(isPuzzleSolvable(board), isTrue);
        expect(isPuzzleSolved(board), isFalse);
      }
    });
  });

  group('scoring', () {
    test('unsolved scores zero', () {
      expect(slidingPuzzlePoints(solved: false, speedRank: 1), 0);
    });

    test('fastest and fewest moves earn full bonuses', () {
      expect(
        slidingPuzzlePoints(
          solved: true,
          speedRank: 1,
          movesRank: 1,
          basePoints: 10,
          speedBonusTable: const [10, 7, 5],
          movesBonusTable: const [5, 3, 1],
        ),
        25,
      );
    });

    test('rank beyond bonus table keeps base points', () {
      expect(
        slidingPuzzlePoints(
          solved: true,
          speedRank: 10,
          movesRank: 10,
          basePoints: 10,
          speedBonusTable: const [10, 7, 5],
          movesBonusTable: const [5, 3, 1],
        ),
        10,
      );
    });

    test('supports double multiplier', () {
      expect(
        slidingPuzzlePoints(
          solved: true,
          speedRank: 2,
          movesRank: 3,
          basePoints: 10,
          speedBonusTable: const [10, 7, 5],
          movesBonusTable: const [5, 3, 1],
          doubled: true,
        ),
        36, // (10 + 7 + 1) * 2
      );
    });
  });
}
