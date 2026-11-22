import 'package:material_ui/material_ui.dart';

/// Spacing scale. Widgets use these instead of raw numbers.
abstract final class AppSpacing {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
  static const double xxl = 32;
}

/// Corner radii.
abstract final class AppRadius {
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;

  /// Text fields.
  static const double field = 18;

  /// Game cards (soft translucent surfaces).
  static const double card = 26;

  /// Bottom sheets and dialogs.
  static const double sheet = 28;
}

/// Brand colours. Only this file holds raw colour values.
abstract final class BrandColors {
  /// Deep teal: the brand colour (seed of the colour scheme).
  static const Color seed = Color(0xFF0F766E);

  /// Gold accent for wins, gold tier and highlights.
  static const Color accent = Color(0xFFD99A06);

  /// "Correct" feedback.
  static const Color success = Color(0xFF15803D);

  /// "Wrong" feedback / destructive actions.
  static const Color error = Color(0xFFC62828);
}

/// The two bundled font families (never fetched at runtime): Alexandria for
/// titles and buttons, Readex Pro for body text.
abstract final class BrandFont {
  /// Body text.
  static const String family = 'ReadexPro';

  /// Titles, buttons, numbers that should stand out.
  static const String title = 'Alexandria';
  static const String package = 'brand';
}
