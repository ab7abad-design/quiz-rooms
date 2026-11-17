import 'package:material_ui/material_ui.dart';

import 'tokens.dart';

/// Extra semantic colours that Material's [ColorScheme] does not carry.
@immutable
class BrandExtras extends ThemeExtension<BrandExtras> {
  const BrandExtras({
    required this.success,
    required this.onSuccess,
    required this.accent,
    required this.onAccent,
  });

  final Color success;
  final Color onSuccess;
  final Color accent;
  final Color onAccent;

  @override
  BrandExtras copyWith({
    Color? success,
    Color? onSuccess,
    Color? accent,
    Color? onAccent,
  }) => BrandExtras(
    success: success ?? this.success,
    onSuccess: onSuccess ?? this.onSuccess,
    accent: accent ?? this.accent,
    onAccent: onAccent ?? this.onAccent,
  );

  @override
  BrandExtras lerp(BrandExtras? other, double t) {
    if (other == null) return this;
    return BrandExtras(
      success: Color.lerp(success, other.success, t)!,
      onSuccess: Color.lerp(onSuccess, other.onSuccess, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      onAccent: Color.lerp(onAccent, other.onAccent, t)!,
    );
  }
}

/// Builds the shared theme. [dense] gives the admin dashboard its tighter
/// layout; the game app uses the default comfortable density.
ThemeData buildBrandTheme(Brightness brightness, {bool dense = false}) {
  final scheme = ColorScheme.fromSeed(
    seedColor: BrandColors.seed,
    brightness: brightness,
    error: BrandColors.error,
  );
  final base = ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    brightness: brightness,
    fontFamily: BrandFont.family,
    package: BrandFont.package,
    visualDensity: dense ? VisualDensity.compact : VisualDensity.standard,
  );
  final text = base.textTheme.apply(
    fontFamily: BrandFont.family,
    package: BrandFont.package,
    bodyColor: scheme.onSurface,
    displayColor: scheme.onSurface,
  );
  final shape = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(AppRadius.md),
  );
  return base.copyWith(
    textTheme: text.copyWith(
      bodyLarge: text.bodyLarge?.copyWith(height: 1.5),
      bodyMedium: text.bodyMedium?.copyWith(height: 1.5),
      bodySmall: text.bodySmall?.copyWith(height: 1.45),
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.lg),
        side: BorderSide(color: scheme.outlineVariant),
      ),
      margin: EdgeInsets.zero,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(shape: shape),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(shape: shape),
    ),
    inputDecorationTheme: InputDecorationTheme(
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.sm),
      ),
      isDense: dense,
    ),
    dividerTheme: DividerThemeData(color: scheme.outlineVariant, space: 1),
    extensions: [
      BrandExtras(
        success: brightness == Brightness.light
            ? BrandColors.success
            : Color.lerp(BrandColors.success, Colors.white, 0.35)!,
        onSuccess: Colors.white,
        accent: BrandColors.accent,
        onAccent: Colors.black,
      ),
    ],
  );
}
