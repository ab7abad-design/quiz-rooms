import 'package:material_ui/material_ui.dart';

/// The motion scale (same values as the prototype's transitions.dev tokens).
/// Closes are faster than opens; total stagger stays under ~300 ms.
abstract final class Motion {
  static const stagger = Duration(milliseconds: 40);
  static const micro = Duration(milliseconds: 80);
  static const quick = Duration(milliseconds: 150);
  static const fast = Duration(milliseconds: 250);
  static const medium = Duration(milliseconds: 350);
  static const slow = Duration(milliseconds: 400);
  static const verySlow = Duration(milliseconds: 500);

  /// Default for opening/closing, slides and position changes.
  static const smoothOut = Cubic(0.22, 1, 0.36, 1);

  /// Pop-ins (badges, numbers). Entrances only, never on a close.
  static const bounce = Cubic(0.34, 1.36, 0.64, 1);

  /// [d], or almost nothing when the device asked for less motion. Never
  /// exactly zero: some widgets (AnimatedSize) break on a zero duration.
  static Duration of(BuildContext context, Duration d) =>
      reduced(context) ? const Duration(milliseconds: 1) : d;

  /// The device asked for less motion.
  static bool reduced(BuildContext context) =>
      MediaQuery.maybeDisableAnimationsOf(context) ?? false;
}
