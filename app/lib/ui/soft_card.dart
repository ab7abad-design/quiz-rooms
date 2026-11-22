import 'package:brand/brand.dart';
import 'package:material_ui/material_ui.dart';

import 'pill_button.dart';

/// The soft translucent surface (white 7% with a faint 1px line) used for
/// every card on the game background. Tappable cards shrink when pressed.
class SoftCard extends StatelessWidget {
  const SoftCard({
    super.key,
    required this.child,
    this.onTap,
    this.padding = const EdgeInsets.all(AppSpacing.lg),
    this.color,
    this.radius = AppRadius.card,
  });

  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;

  /// Solid colour instead of the translucent white (e.g. a mode card).
  final Color? color;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final box = Container(
      padding: padding,
      decoration: BoxDecoration(
        color: color ?? Colors.white.withValues(alpha: .07),
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: Colors.white.withValues(alpha: .10)),
      ),
      child: child,
    );
    if (onTap == null) return box;
    return Pressable(onTap: onTap, scale: .97, child: box);
  }
}

/// A filled icon on a rounded coloured tile (mode icons, category icons).
class IconTile extends StatelessWidget {
  const IconTile({
    super.key,
    required this.icon,
    required this.color,
    this.size = 48,
    this.iconColor = Colors.white,
  });

  final IconData icon;
  final Color color;
  final double size;
  final Color iconColor;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(size * .32),
    ),
    child: Icon(icon, color: iconColor, size: size * .56),
  );
}
