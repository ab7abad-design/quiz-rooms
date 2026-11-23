import 'package:material_ui/material_ui.dart';

import 'look.dart';
import 'motion.dart';
import 'haptics.dart';

/// One place in the bottom bar: an icon only (no label); [label] is read by
/// screen readers.
class NotchBarItem {
  const NotchBarItem({
    required this.icon,
    required this.label,
    this.dot = false,
  });

  final IconData icon;
  final String label;

  /// Small unread dot.
  final bool dot;
}

/// The slim bottom bar: icons only; the selected one sits in a round
/// coloured button low inside the bar, under a curved notch, and slides to
/// the tapped icon (250 ms).
class NotchBar extends StatelessWidget {
  const NotchBar({
    super.key,
    required this.items,
    required this.selected,
    required this.onSelected,
    this.buttonColor,
  });

  /// The selected place's round button (null = the action colour).
  final Color? buttonColor;

  final List<NotchBarItem> items;
  final int selected;
  final ValueChanged<int> onSelected;

  static const _barHeight = 62.0;
  static const _button = 50.0;
  static const _lift = 14.0; // how far the button rises above the bar

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final button = buttonColor ?? p.accent;
    final onButton = buttonColor == null
        ? p.onAccent
        : ThemeData.estimateBrightnessForColor(button) == Brightness.light
        ? p.ink
        : Colors.white;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final bottom = MediaQuery.paddingOf(context).bottom;
    final duration = Motion.reduced(context) ? Duration.zero : Motion.fast;
    return SizedBox(
      height: _barHeight + _lift + bottom,
      child: LayoutBuilder(
        builder: (context, box) {
          final slot = box.maxWidth / items.length;
          double centerOf(int i) =>
              rtl ? box.maxWidth - slot * (i + .5) : slot * (i + .5);
          return TweenAnimationBuilder<double>(
            tween: Tween(end: centerOf(selected)),
            duration: duration,
            curve: Motion.smoothOut,
            builder: (context, x, _) => Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned.fill(
                  top: _lift,
                  child: CustomPaint(
                    painter: _BarPainter(color: p.bar, notchX: x),
                  ),
                ),
                for (var i = 0; i < items.length; i++)
                  Positioned(
                    top: _lift,
                    height: _barHeight,
                    left: centerOf(i) - slot / 2,
                    width: slot,
                    child: Semantics(
                      button: true,
                      selected: i == selected,
                      child: Tooltip(
                        message: items[i].label,
                        child: InkResponse(
                          onTap: () {
                            Haptics.selection();
                            onSelected(i);
                          },
                          radius: 28,
                          child: AnimatedOpacity(
                            duration: duration,
                            opacity: i == selected ? 0 : 1,
                            child: _Icon(
                              item: items[i],
                              color: p.barIcon,
                              dotColor: p.accent,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                Positioned(
                  left: x - _button / 2,
                  top: _lift - _button / 2 + 10,
                  width: _button,
                  height: _button,
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: button,
                        boxShadow: [
                          BoxShadow(
                            color: button.withValues(alpha: .5),
                            blurRadius: 18,
                            spreadRadius: -6,
                            offset: const Offset(0, 8),
                          ),
                        ],
                      ),
                      child: AnimatedSwitcher(
                        duration: duration,
                        child: Icon(
                          items[selected].icon,
                          key: ValueKey(selected),
                          color: onButton,
                          size: 26,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _Icon extends StatelessWidget {
  const _Icon({
    required this.item,
    required this.color,
    required this.dotColor,
  });

  final NotchBarItem item;
  final Color color;
  final Color dotColor;

  @override
  Widget build(BuildContext context) => Center(
    child: Stack(
      clipBehavior: Clip.none,
      children: [
        Icon(item.icon, color: color, size: 26),
        if (item.dot)
          PositionedDirectional(
            top: -2,
            end: -4,
            child: Container(
              width: 9,
              height: 9,
              decoration: BoxDecoration(
                color: dotColor,
                shape: BoxShape.circle,
              ),
            ),
          ),
      ],
    ),
  );
}

/// The bar with rounded top corners and a smooth notch around [notchX].
class _BarPainter extends CustomPainter {
  _BarPainter({required this.color, required this.notchX});

  final Color color;
  final double notchX;

  static const _corner = 24.0;
  static const _notchHalf = 40.0; // half width of the notch at the top edge
  static const _depth = 22.0;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final x0 = (notchX - _notchHalf).clamp(_corner, w - _corner);
    final x1 = (notchX + _notchHalf).clamp(_corner, w - _corner);
    final path = Path()
      ..moveTo(0, _corner)
      ..quadraticBezierTo(0, 0, _corner, 0)
      ..lineTo(x0, 0)
      ..cubicTo(
        notchX - _notchHalf * .45,
        0,
        notchX - _notchHalf * .62,
        _depth,
        notchX,
        _depth,
      )
      ..cubicTo(
        notchX + _notchHalf * .62,
        _depth,
        notchX + _notchHalf * .45,
        0,
        x1,
        0,
      )
      ..lineTo(w - _corner, 0)
      ..quadraticBezierTo(w, 0, w, _corner)
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();
    canvas.drawShadow(path, Colors.black, 6, false);
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_BarPainter old) =>
      old.notchX != notchX || old.color != color;
}
