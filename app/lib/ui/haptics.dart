import 'package:flutter/services.dart';

/// Every vibration in the app goes through here, so the player's
/// «الاهتزاز» switch turns them all off.
abstract final class Haptics {
  static bool on = true;

  static void selection() {
    if (on) HapticFeedback.selectionClick();
  }

  static void light() {
    if (on) HapticFeedback.lightImpact();
  }

  static void medium() {
    if (on) HapticFeedback.mediumImpact();
  }

  static void heavy() {
    if (on) HapticFeedback.heavyImpact();
  }
}
