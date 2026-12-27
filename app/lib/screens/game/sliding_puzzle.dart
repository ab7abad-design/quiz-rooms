import 'package:brand/brand.dart';
import 'package:game_core/game_core.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/app_state.dart';
import '../../models/game.dart';
import '../../ui/haptics.dart';
import '../../ui/look.dart';
import '../../ui/motion.dart';
import '../../ui/soft_card.dart';
import '../../ui/tint_text.dart';
import 'game_widgets.dart';

/// Interactive 3×3 sliding picture puzzle.
///
/// The board is always laid out in LTR so tile `(row, col)` aligns exactly
/// with the image crop regardless of the app's RTL text direction.
/// Every legal tap appends the tapped board index to [_moves]; when the board
/// reaches the solved order, the full move list is sent to the server, which
/// replays and verifies every single move.
class SlidingPuzzleInput extends StatefulWidget {
  const SlidingPuzzleInput({super.key, required this.ctx});

  final PhaseContext ctx;

  @override
  State<SlidingPuzzleInput> createState() => _SlidingPuzzleInputState();
}

class _SlidingPuzzleInputState extends State<SlidingPuzzleInput> {
  late PuzzleData _puzzle;
  late List<int> _board;
  final List<int> _moves = [];
  bool _submitting = false;
  bool _solvedLocally = false;
  bool _showNumbers = true;
  bool _showPreview = false;

  int get _size => _puzzle.size;
  int get _emptyVal => puzzleEmptyValue(size: _size);

  @override
  void initState() {
    super.initState();
    _initFromState();
  }

  @override
  void didUpdateWidget(covariant SlidingPuzzleInput oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldKey = oldWidget.ctx.state.phaseKey;
    final newKey = widget.ctx.state.phaseKey;
    final nextPuzzle = widget.ctx.state.question?.puzzle;
    if (oldKey != newKey ||
        (nextPuzzle != null && nextPuzzle.imageId != _puzzle.imageId)) {
      _initFromState();
    }
  }

  void _initFromState() {
    _puzzle =
        widget.ctx.state.question?.puzzle ??
        const PuzzleData(
          imageId: '',
          title: '',
          path: '',
          size: 3,
          initialBoard: [0, 1, 2, 3, 4, 5, 6, 7, 8],
        );
    final initial = _puzzle.initialBoard;
    _board = isValidPuzzleBoard(initial, size: _size)
        ? List<int>.of(initial)
        : solvedPuzzleBoard(size: _size);
    _moves.clear();
    _submitting = false;
    _solvedLocally = widget.ctx.state.me?.correct == true;
    _showPreview = false;
  }

  Future<void> _tapTile(int tileId) async {
    final me = widget.ctx.state.me ?? const GameMe();
    if (_submitting || _solvedLocally || me.finished || !widget.ctx.canAnswer) {
      return;
    }
    if (_showPreview) return;
    final idx = _board.indexOf(tileId);
    final next = slideTile(_board, idx, size: _size);
    if (next == null) return;

    Haptics.selection();
    setState(() {
      _moves.add(idx);
      _board = next;
    });

    if (isPuzzleSolved(_board, size: _size)) {
      Haptics.medium();
      setState(() {
        _solvedLocally = true;
        _submitting = true;
      });
      final outcome = await widget.ctx.onAnswer(
        PuzzleAnswer(List<int>.of(_moves)),
      );
      if (!mounted) return;
      setState(() {
        _submitting = false;
        if (outcome == null || outcome.result != 'correct') {
          _solvedLocally = widget.ctx.state.me?.correct == true;
        }
      });
    }
  }

  void _reset() {
    final me = widget.ctx.state.me ?? const GameMe();
    if (_submitting || _solvedLocally || me.finished) return;
    Haptics.selection();
    setState(() {
      _board = isValidPuzzleBoard(_puzzle.initialBoard, size: _size)
          ? List<int>.of(_puzzle.initialBoard)
          : solvedPuzzleBoard(size: _size);
      _moves.clear();
    });
  }

  String _imageUrl() {
    final fn = widget.ctx.puzzleImageUrl;
    if (fn == null || _puzzle.path.isEmpty) return '';
    return fn(_puzzle.path);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = context.palette;
    final (modeMain, modeLight) = widget.ctx.colors(context);
    final me = widget.ctx.state.me ?? const GameMe();
    final done = me.finished || _solvedLocally;
    final inPlace = done
        ? (_size * _size - 1)
        : puzzleTilesInPlace(_board, size: _size);
    final totalTiles = _size * _size - 1;
    final moveCount = done
        ? (me.puzzleMoveCount ?? _moves.length)
        : _moves.length;
    final url = _imageUrl();
    final good = theme.extension<BrandExtras>()?.success ?? BrandColors.success;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Live status chips: moves, progress, quick controls.
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.xs,
          children: [
            _StatChip(
              icon: Icons.touch_app_rounded,
              label: context.tc('game.puzzle.moves', {'n': moveCount}),
              color: modeMain,
            ),
            _StatChip(
              icon: Icons.check_circle_outline_rounded,
              label: context.tc('game.puzzle.in_place', {
                'n': inPlace,
                'm': totalTiles,
              }),
              color: done ? good : p.title,
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),

        // Puzzle board (centered, capped for tablet/desktop readability).
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 380),
            child: AspectRatio(
              aspectRatio: 1,
              child: Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: p.bg2,
                  borderRadius: BorderRadius.circular(AppRadius.card),
                  border: Border.all(
                    color: done ? good : modeMain.withValues(alpha: .65),
                    width: 3,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: (done ? good : modeMain).withValues(alpha: .35),
                      blurRadius: 22,
                      spreadRadius: -10,
                      offset: const Offset(0, 12),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(AppRadius.card - 6),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (done || _showPreview)
                        PuzzleFullImage(
                          url: url,
                          title: _puzzle.title,
                          accent: modeMain,
                          light: modeLight,
                        )
                      else
                        Directionality(
                          textDirection: TextDirection.ltr,
                          child: LayoutBuilder(
                            builder: (context, constraints) {
                              final boardSize = constraints.maxWidth;
                              const gap = 3.0;
                              final cellSize =
                                  (boardSize - gap * (_size - 1)) / _size;
                              final dur = Motion.reduced(context)
                                  ? Duration.zero
                                  : const Duration(milliseconds: 140);

                              return Stack(
                                children: [
                                  for (var tileId = 0;
                                      tileId < _emptyVal;
                                      tileId++)
                                    _buildTile(
                                      context,
                                      tileId: tileId,
                                      cellSize: cellSize,
                                      gap: gap,
                                      duration: dur,
                                      url: url,
                                      main: modeMain,
                                      light: modeLight,
                                    ),
                                ],
                              );
                            },
                          ),
                        ),
                      if (done)
                        Positioned(
                          left: 0,
                          right: 0,
                          bottom: AppSpacing.md,
                          child: Center(
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: AppSpacing.lg,
                                vertical: AppSpacing.sm,
                              ),
                              decoration: ShapeDecoration(
                                color: good,
                                shape: StadiumBorder(
                                  side: BorderSide(color: p.bg2, width: 3),
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.celebration_rounded,
                                    color: p.ink,
                                    size: 20,
                                  ),
                                  const SizedBox(width: AppSpacing.xs),
                                  TintText(
                                    context.tc(
                                      _submitting
                                          ? 'game.puzzle.verifying'
                                          : 'game.puzzle.solved',
                                    ),
                                    style: theme.textTheme.titleSmall?.copyWith(
                                      color: p.ink,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      if (_showPreview && !done)
                        Positioned(
                          top: AppSpacing.sm,
                          left: AppSpacing.sm,
                          right: AppSpacing.sm,
                          child: Center(
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: AppSpacing.md,
                                vertical: 4,
                              ),
                              decoration: ShapeDecoration(
                                color: Colors.black.withValues(alpha: .72),
                                shape: const StadiumBorder(),
                              ),
                              child: TintText(
                                context.tc('game.puzzle.previewing'),
                                style: theme.textTheme.labelMedium?.copyWith(
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),

        if (!done) ...[
          const SizedBox(height: AppSpacing.md),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            children: [
              _ActionPill(
                icon: _showPreview
                    ? Icons.grid_view_rounded
                    : Icons.visibility_rounded,
                label: context.tc(
                  _showPreview ? 'game.puzzle.back' : 'game.puzzle.preview',
                ),
                active: _showPreview,
                onTap: () => setState(() => _showPreview = !_showPreview),
              ),
              _ActionPill(
                icon: Icons.pin_outlined,
                label: context.tc('game.puzzle.numbers'),
                active: _showNumbers,
                onTap: () => setState(() => _showNumbers = !_showNumbers),
              ),
              _ActionPill(
                icon: Icons.restart_alt_rounded,
                label: context.tc('game.puzzle.reset'),
                onTap: _moves.isEmpty ? null : _reset,
              ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _buildTile(
    BuildContext context, {
    required int tileId,
    required double cellSize,
    required double gap,
    required Duration duration,
    required String url,
    required Color main,
    required Color light,
  }) {
    final pos = _board.indexOf(tileId);
    final row = pos ~/ _size;
    final col = pos % _size;
    final srcRow = tileId ~/ _size;
    final srcCol = tileId % _size;
    final movable = canSlideTile(_board, pos, size: _size);
    final rightSpot = pos == tileId;
    final fullBoard = cellSize * _size;

    return AnimatedPositioned(
      key: ValueKey('tile_$tileId'),
      duration: duration,
      curve: Curves.easeOutCubic,
      left: col * (cellSize + gap),
      top: row * (cellSize + gap),
      width: cellSize,
      height: cellSize,
      child: Semantics(
        button: movable,
        label: '${tileId + 1}',
        child: GestureDetector(
          onTap: movable ? () => _tapTile(tileId) : null,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(AppRadius.md - 2),
            child: Stack(
              fit: StackFit.expand,
              children: [
                // Crop the exact tile region from the full image.
                if (url.isNotEmpty)
                  OverflowBox(
                    alignment: Alignment.topLeft,
                    minWidth: fullBoard,
                    maxWidth: fullBoard,
                    minHeight: fullBoard,
                    maxHeight: fullBoard,
                    child: Transform.translate(
                      offset: Offset(-srcCol * cellSize, -srcRow * cellSize),
                      child: SizedBox.square(
                        dimension: fullBoard,
                        child: Image.network(
                          url,
                          fit: BoxFit.cover,
                          gaplessPlayback: true,
                          errorBuilder: (_, _, _) => _FallbackTile(
                            number: tileId + 1,
                            main: main,
                            light: light,
                          ),
                        ),
                      ),
                    ),
                  )
                else
                  _FallbackTile(number: tileId + 1, main: main, light: light),

                // Subtle outline emphasizing movable or correctly placed tiles.
                DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(AppRadius.md - 2),
                    border: Border.all(
                      color: movable
                          ? Colors.white.withValues(alpha: .75)
                          : rightSpot
                          ? light.withValues(alpha: .65)
                          : Colors.black.withValues(alpha: .28),
                      width: movable ? 2 : 1,
                    ),
                  ),
                ),

                // Optional small number badge to help on abstract photos.
                if (_showNumbers)
                  Positioned(
                    top: 4,
                    left: 4,
                    child: Container(
                      width: 22,
                      height: 22,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: rightSpot
                            ? main.withValues(alpha: .9)
                            : Colors.black.withValues(alpha: .58),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: TintText(
                        '${tileId + 1}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Full unscrambled puzzle image (used during preview and reveal).
class PuzzleFullImage extends StatelessWidget {
  const PuzzleFullImage({
    super.key,
    required this.url,
    required this.title,
    required this.accent,
    required this.light,
  });

  final String url;
  final String title;
  final Color accent;
  final Color light;

  @override
  Widget build(BuildContext context) {
    if (url.isEmpty) {
      return _FallbackBoard(accent: accent, light: light, title: title);
    }
    return Image.network(
      url,
      fit: BoxFit.cover,
      gaplessPlayback: true,
      semanticLabel: title,
      errorBuilder: (_, _, _) =>
          _FallbackBoard(accent: accent, light: light, title: title),
    );
  }
}

class _FallbackTile extends StatelessWidget {
  const _FallbackTile({
    required this.number,
    required this.main,
    required this.light,
  });

  final int number;
  final Color main;
  final Color light;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Color.lerp(main, light, number / 9)!,
          Color.lerp(main, Colors.black, .22)!,
        ],
      ),
    ),
    child: Center(
      child: TintText(
        '$number',
        style: const TextStyle(
          color: Colors.white,
          fontSize: 32,
          fontWeight: FontWeight.w900,
        ),
      ),
    ),
  );
}

class _FallbackBoard extends StatelessWidget {
  const _FallbackBoard({
    required this.accent,
    required this.light,
    required this.title,
  });

  final Color accent;
  final Color light;
  final String title;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [light, accent],
      ),
    ),
    child: Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.extension_rounded, color: Colors.white, size: 48),
            if (title.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.sm),
              TintText(
                title,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleMedium
                    ?.copyWith(color: Colors.white),
              ),
            ],
          ],
        ),
      ),
    ),
  );
}

class _StatChip extends StatelessWidget {
  const _StatChip({
    required this.icon,
    required this.label,
    required this.color,
  });

  final IconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(
      horizontal: AppSpacing.md,
      vertical: AppSpacing.xs + 2,
    ),
    decoration: ShapeDecoration(
      color: color.withValues(alpha: .18),
      shape: StadiumBorder(
        side: BorderSide(color: color.withValues(alpha: .55)),
      ),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16, color: color),
        const SizedBox(width: AppSpacing.xs),
        TintText(label, style: Theme.of(context).textTheme.labelLarge),
      ],
    ),
  );
}

class _ActionPill extends StatelessWidget {
  const _ActionPill({
    required this.icon,
    required this.label,
    this.active = false,
    this.onTap,
  });

  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final enabled = onTap != null;
    return Opacity(
      opacity: enabled ? 1 : .45,
      child: SoftCard(
        radius: 999,
        color: active ? p.title : Colors.white.withValues(alpha: .1),
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.xs + 2,
        ),
        onTap: onTap,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 16,
              color: active ? p.ink : Colors.white,
            ),
            const SizedBox(width: AppSpacing.xs),
            TintText(
              label,
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                color: active ? p.ink : Colors.white,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Formats solve duration in seconds (e.g. `12.4 ث`).
String formatPuzzleTime(BuildContext context, int ms) {
  final secs = (ms / 1000).toStringAsFixed(1);
  return context.tc('game.puzzle.time_sec', {'s': secs});
}
