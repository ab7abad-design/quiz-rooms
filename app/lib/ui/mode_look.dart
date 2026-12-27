import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../models/models.dart';
import 'game_icons.dart';
import 'look.dart';

/// Everything a mode looks like: colours, icon and background pattern.
class ModeLook {
  const ModeLook({
    required this.main,
    required this.light,
    required this.icon,
    required this.pattern,
  });

  factory ModeLook.of(BuildContext context, GameModeInfo mode) {
    final (main, light) = context.modeColors(mode);
    return ModeLook(
      main: main,
      light: light,
      icon: GameIcons.of(mode.icon),
      pattern: switch (mode.key) {
        'quick' => ModePattern.speed,
        'by_format' => ModePattern.ranks,
        'picture_puzzle' => ModePattern.puzzle,
        _ when mode.isBoard => ModePattern.grid,
        _ => ModePattern.dots,
      },
    );
  }

  final Color main;
  final Color light;
  final IconData icon;
  final ModePattern pattern;
}

enum ModePattern { speed, ranks, grid, puzzle, dots }

/// The faint pattern drawn behind a mode card: speed lines and bolts
/// (quick), rank numbers and stars (top ten), a grid of point cells (board).
class ModePatternPainter extends CustomPainter {
  ModePatternPainter({required this.pattern, required this.color});

  final ModePattern pattern;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final ink = Paint()
      ..color = color
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    switch (pattern) {
      case ModePattern.speed:
        for (var i = 0; i < 7; i++) {
          final y = size.height * (.15 + i * .13);
          final x = size.width * (.08 + (i % 3) * .1);
          canvas.drawLine(Offset(x, y), Offset(x + size.width * .22, y), ink);
        }
        _glyph(
          canvas,
          Icons.bolt_rounded,
          Offset(size.width * .2, size.height * .62),
          34,
        );
        _glyph(
          canvas,
          Icons.timer_rounded,
          Offset(size.width * .05, size.height * .1),
          26,
        );
      case ModePattern.ranks:
        for (var i = 0; i < 4; i++) {
          _text(
            canvas,
            '${i + 1}',
            Offset(
              size.width * (.04 + i * .09),
              size.height * (.12 + (i % 2) * .45),
            ),
            30,
          );
        }
        _glyph(
          canvas,
          Icons.star_rounded,
          Offset(size.width * .3, size.height * .1),
          24,
        );
        _glyph(
          canvas,
          Icons.star_rounded,
          Offset(size.width * .2, size.height * .7),
          18,
        );
      case ModePattern.grid:
        const cell = 30.0;
        for (var r = 0; r < 3; r++) {
          for (var c = 0; c < 4; c++) {
            final rect = Rect.fromLTWH(
              10 + c * (cell + 8),
              12 + r * (cell + 8),
              cell,
              cell,
            );
            canvas.drawRRect(
              RRect.fromRectAndRadius(rect, const Radius.circular(7)),
              ink..strokeWidth = 2,
            );
            if ((r + c).isEven) {
              _text(
                canvas,
                '${(r + 1) * 300}',
                rect.center - const Offset(12, 6),
                9,
              );
            }
          }
        }
      case ModePattern.puzzle:
        const tile = 26.0;
        const gap = 5.0;
        for (var r = 0; r < 3; r++) {
          for (var c = 0; c < 3; c++) {
            final rect = Rect.fromLTWH(
              14 + c * (tile + gap),
              10 + r * (tile + gap),
              tile,
              tile,
            );
            final rr = RRect.fromRectAndRadius(rect, const Radius.circular(6));
            if (r == 2 && c == 2) {
              canvas.drawRRect(rr, ink..strokeWidth = 2);
            } else {
              canvas.drawRRect(rr, Paint()..color = color);
            }
          }
        }
      case ModePattern.dots:
        final fill = Paint()..color = color;
        for (var i = 0; i < 14; i++) {
          canvas.drawCircle(
            Offset(
              size.width * ((i * 37) % 100) / 260,
              size.height * ((i * 53) % 100) / 100,
            ),
            3 + math.Random(i).nextDouble() * 4,
            fill,
          );
        }
    }
  }

  void _glyph(Canvas canvas, IconData icon, Offset at, double size) {
    final tp = TextPainter(
      textDirection: TextDirection.ltr,
      text: TextSpan(
        text: String.fromCharCode(icon.codePoint),
        style: TextStyle(
          fontFamily: icon.fontFamily,
          package: icon.fontPackage,
          fontSize: size,
          color: color,
        ),
      ),
    )..layout();
    tp.paint(canvas, at);
  }

  void _text(Canvas canvas, String s, Offset at, double size) {
    final tp = TextPainter(
      textDirection: TextDirection.ltr,
      text: TextSpan(
        text: s,
        style: TextStyle(
          fontSize: size,
          fontWeight: FontWeight.w900,
          color: color,
        ),
      ),
    )..layout();
    tp.paint(canvas, at);
  }

  @override
  bool shouldRepaint(ModePatternPainter old) =>
      old.pattern != pattern || old.color != color;
}
