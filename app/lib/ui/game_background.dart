import 'dart:math' as math;

import 'package:brand/brand.dart';
import 'package:material_ui/material_ui.dart';

import 'look.dart';
import 'motion.dart';

/// The background of every page: the palette's deep gradient with a grid
/// of small category tiles. On the first page of a run the tiles pop in and
/// flip for about three seconds, then settle faint at the dashboard opacity
/// (setting theme.bg_opacity).
class GameBackground extends StatefulWidget {
  const GameBackground({super.key, required this.child, this.intro = true});

  final Widget child;

  /// Play the pop-and-flip intro (only the first time in this run).
  final bool intro;

  /// The intro already played in this run.
  static bool introPlayed = false;

  @override
  State<GameBackground> createState() => _GameBackgroundState();
}

class _GameBackgroundState extends State<GameBackground>
    with SingleTickerProviderStateMixin {
  static const _introLength = Duration(milliseconds: 3400);

  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: _introLength,
    value: 1,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (widget.intro && !GameBackground.introPlayed) {
      GameBackground.introPlayed = true;
      if (!Motion.reduced(context)) _c.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: RadialGradient(
          center: const Alignment(0, -.35),
          radius: 1.15,
          colors: [p.bg1, p.bg2],
        ),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Positioned.fill(
            child: ExcludeSemantics(
              child: RepaintBoundary(
                child: CustomPaint(
                  painter: _TilesPainter(
                    progress: _c,
                    colors: p.tiles,
                    restOpacity: context.backgroundOpacity,
                    textDirection: Directionality.of(context),
                  ),
                ),
              ),
            ),
          ),
          widget.child,
        ],
      ),
    );
  }
}

class _TilesPainter extends CustomPainter {
  _TilesPainter({
    required this.progress,
    required this.colors,
    required this.restOpacity,
    required this.textDirection,
  }) : super(repaint: progress);

  final Animation<double> progress;
  final List<Color> colors;
  final double restOpacity;
  final TextDirection textDirection;

  static const _icons = [
    Icons.sports_soccer_rounded,
    Icons.public_rounded,
    Icons.menu_book_rounded,
    Icons.music_note_rounded,
    Icons.science_rounded,
    Icons.movie_rounded,
  ];
  static const _tile = 34.0;
  static const _gap = 10.0;

  final Map<(int, int), TextPainter> _glyphs = {};

  /// Icon glyph at one of 20 opacity steps (cached, no layer per tile).
  TextPainter _glyph(int icon, double opacity) =>
      _glyphs.putIfAbsent((icon, (opacity * 20).round()), () {
        final data = _icons[icon];
        return TextPainter(
          textDirection: textDirection,
          text: TextSpan(
            text: String.fromCharCode(data.codePoint),
            style: TextStyle(
              fontFamily: data.fontFamily,
              package: data.fontPackage,
              fontSize: _tile * .58,
              color: Colors.white.withValues(
                alpha: .9 * (opacity * 20).round() / 20,
              ),
            ),
          ),
        )..layout();
      });

  @override
  void paint(Canvas canvas, Size size) {
    if (colors.isEmpty) return;
    final t = progress.value; // 0..1 over the intro, 1 = settled
    const step = _tile + _gap;
    final cols = (size.width / step).ceil() + 1;
    final rows = (size.height / step).ceil() + 1;
    final offsetX = (size.width - (cols * step - _gap)) / 2;
    final paint = Paint();
    for (var r = 0; r < rows; r++) {
      for (var c = 0; c < cols; c++) {
        final i = r * cols + c;
        // Each tile pops in a little after the one before it (wave from the
        // top), flips a few times, then fades down to the resting opacity.
        final start = ((r + c * .5) / (rows + cols * .5)) * .35;
        final local = ((t - start) / (1 - start)).clamp(0.0, 1.0);
        final pop = Curves.easeOutBack.transform((local / .18).clamp(0, 1));
        final flip = local < .7
            ? math.cos(local / .7 * math.pi * 4)
            : 1.0; // scaleX, 4 half-turns
        final fade = local < .7
            ? 1.0
            : 1 - Curves.easeInOut.transform(((local - .7) / .3).clamp(0, 1));
        final opacity =
            (restOpacity + (1 - restOpacity) * fade) *
            (t >= 1 ? 1 : pop.clamp(0, 1));
        if (opacity <= 0.001) continue;
        final colorIndex = (i * 7) % colors.length;
        final iconIndex = (i * 5) % _icons.length;
        final cx = offsetX + c * step + _tile / 2;
        final cy = r * step + _tile / 2;
        canvas.save();
        canvas.translate(cx, cy);
        canvas.scale(
          flip.abs().clamp(.04, 1) * (t >= 1 ? 1 : pop),
          t >= 1 ? 1 : pop,
        );
        paint.color = colors[colorIndex].withValues(alpha: opacity);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(-_tile / 2, -_tile / 2, _tile, _tile),
            const Radius.circular(AppRadius.sm + 2),
          ),
          paint,
        );
        if (flip > 0) {
          final g = _glyph(iconIndex, opacity);
          g.paint(canvas, Offset(-g.width / 2, -g.height / 2));
        }
        canvas.restore();
      }
    }
  }

  @override
  bool shouldRepaint(_TilesPainter old) =>
      old.colors != colors ||
      old.restOpacity != restOpacity ||
      old.textDirection != textDirection;
}
