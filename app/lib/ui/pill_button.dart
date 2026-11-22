import 'package:brand/brand.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'look.dart';
import 'motion.dart';
import 'tint_text.dart';

/// The clean flat button: a pill in one solid colour, a soft coloured glow
/// under it, and a slight shrink when pressed. [color] defaults to the
/// palette's action colour; [light] gives the white variant.
class PillButton extends StatelessWidget {
  const PillButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.color,
    this.foreground,
    this.light = false,
    this.height = 56,
    this.expand = true,
    this.progress,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final Color? color;
  final Color? foreground;
  final bool light;
  final double height;

  /// Full width (the usual bottom action) or just as wide as the label.
  final bool expand;

  /// 0..1 fill shown inside the button (e.g. «جاهز (2/5)»).
  final double? progress;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final bg = light ? Colors.white : (color ?? p.accent);
    final fg = foreground ?? (light ? p.ink : p.onAccent);
    final enabled = onPressed != null;
    final textStyle = Theme.of(context).textTheme.titleMedium?.copyWith(
      color: fg,
      fontWeight: FontWeight.w800,
      fontSize: height >= 56 ? 18 : 15,
    );
    final content = Row(
      mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (icon != null) ...[
          Icon(icon, color: fg, size: height * .4),
          const SizedBox(width: AppSpacing.sm),
        ],
        Flexible(
          child: TintText(
            label,
            style: textStyle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
    return Semantics(
      button: true,
      enabled: enabled,
      child: Pressable(
        onTap: enabled
            ? () {
                HapticFeedback.selectionClick();
                onPressed!();
              }
            : null,
        child: AnimatedOpacity(
          duration: Motion.fast,
          opacity: enabled ? 1 : .5,
          child: Container(
            height: height,
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
            decoration: ShapeDecoration(
              shape: const StadiumBorder(),
              color: bg,
              shadows: [
                if (enabled && !light)
                  BoxShadow(
                    color: bg.withValues(alpha: .55),
                    blurRadius: 30,
                    spreadRadius: -12,
                    offset: const Offset(0, 16),
                  ),
              ],
            ),
            child: progress == null
                ? content
                : Stack(
                    alignment: Alignment.center,
                    children: [
                      Positioned.fill(
                        child: Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: TweenAnimationBuilder<double>(
                            tween: Tween(end: progress!.clamp(0, 1)),
                            duration: Motion.slow,
                            curve: Motion.smoothOut,
                            builder: (_, v, _) => FractionallySizedBox(
                              widthFactor: v,
                              heightFactor: 1,
                              child: DecoratedBox(
                                decoration: ShapeDecoration(
                                  shape: const StadiumBorder(),
                                  color: Colors.white.withValues(alpha: .18),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      content,
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

/// Shrinks its child slightly while pressed (scale .96), the press feel of
/// every tappable card and button.
class Pressable extends StatefulWidget {
  const Pressable({
    super.key,
    required this.child,
    this.onTap,
    this.scale = .96,
  });

  final Widget child;
  final VoidCallback? onTap;
  final double scale;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;

  void _set(bool v) {
    if (_down != v) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) {
    final tap = widget.onTap;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: tap == null ? null : (_) => _set(true),
      onTapUp: tap == null ? null : (_) => _set(false),
      onTapCancel: tap == null ? null : () => _set(false),
      onTap: tap,
      child: AnimatedScale(
        scale: _down ? widget.scale : 1,
        duration: _down ? Motion.micro : Motion.quick,
        curve: Motion.smoothOut,
        child: widget.child,
      ),
    );
  }
}
