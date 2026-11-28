import 'package:material_ui/material_ui.dart';

import 'palette.dart';
import 'theme.dart';
import 'tokens.dart';

/// Alexandria for headings and labels, Readex Pro for body text.
TextTheme twoFontTextTheme(TextTheme t, Color body, Color heading) {
  TextStyle? title(TextStyle? s, FontWeight w) => s?.copyWith(
    fontFamily: BrandFont.title,
    package: BrandFont.package,
    fontWeight: w,
    color: heading,
    height: 1.35,
  );
  TextStyle? label(TextStyle? s) => s?.copyWith(
    fontFamily: BrandFont.title,
    package: BrandFont.package,
    fontWeight: FontWeight.w700,
  );
  final b = t.apply(
    fontFamily: BrandFont.family,
    package: BrandFont.package,
    bodyColor: body,
    displayColor: heading,
  );
  return b.copyWith(
    displayLarge: title(b.displayLarge, FontWeight.w800),
    displayMedium: title(b.displayMedium, FontWeight.w800),
    displaySmall: title(b.displaySmall, FontWeight.w800),
    headlineLarge: title(b.headlineLarge, FontWeight.w800),
    headlineMedium: title(b.headlineMedium, FontWeight.w800),
    headlineSmall: title(b.headlineSmall, FontWeight.w700),
    titleLarge: title(b.titleLarge, FontWeight.w700),
    titleMedium: title(b.titleMedium, FontWeight.w700)?.copyWith(color: body),
    titleSmall: title(b.titleSmall, FontWeight.w700)?.copyWith(color: body),
    labelLarge: label(b.labelLarge),
    labelMedium: label(b.labelMedium),
    labelSmall: label(b.labelSmall),
    bodyLarge: b.bodyLarge?.copyWith(height: 1.5),
    bodyMedium: b.bodyMedium?.copyWith(height: 1.5),
    bodySmall: b.bodySmall?.copyWith(height: 1.45),
  );
}

/// The game app's theme: always the dark game look, coloured by [p] (the
/// palette chosen in the dashboard). Clean flat style: pill buttons in one
/// solid colour, soft translucent cards with a faint line, no outlines.
///
/// Pages are transparent: the app paints one shared background (gradient +
/// category tiles) behind every route, so routes fade over it.
ThemeData buildGameTheme(GamePalette p) {
  const white = Colors.white;
  final soft = white.withValues(alpha: .07);
  final line = white.withValues(alpha: .10);
  final scheme = ColorScheme(
    brightness: Brightness.dark,
    primary: p.accent,
    onPrimary: p.onAccent,
    primaryContainer: p.bg1,
    onPrimaryContainer: white,
    secondary: p.title,
    onSecondary: p.ink,
    tertiary: p.mode('by_format').$1,
    onTertiary: white,
    error: const Color(0xFFFF5C6C),
    onError: white,
    surface: p.bg2,
    onSurface: white,
    onSurfaceVariant: p.sub,
    surfaceContainerLowest: p.bg2,
    surfaceContainerLow: Color.alphaBlend(white.withValues(alpha: .04), p.bg2),
    surfaceContainer: Color.alphaBlend(white.withValues(alpha: .06), p.bg1),
    surfaceContainerHigh: Color.alphaBlend(white.withValues(alpha: .09), p.bg1),
    surfaceContainerHighest: Color.alphaBlend(
      white.withValues(alpha: .13),
      p.bg1,
    ),
    outline: white.withValues(alpha: .22),
    outlineVariant: line,
    inverseSurface: white,
    onInverseSurface: p.ink,
    inversePrimary: p.accent,
    shadow: Colors.black,
    scrim: Colors.black,
  );
  final base = ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    brightness: Brightness.dark,
    fontFamily: BrandFont.family,
    package: BrandFont.package,
  );
  final text = twoFontTextTheme(base.textTheme, white, p.title);
  const pill = StadiumBorder();
  const buttonText = TextStyle(
    fontFamily: BrandFont.title,
    package: BrandFont.package,
    fontWeight: FontWeight.w800,
    fontSize: 16,
  );
  OutlineInputBorder field(Color c, [double w = 1]) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(AppRadius.field),
    borderSide: BorderSide(color: c, width: w),
  );
  return base.copyWith(
    textTheme: text,
    scaffoldBackgroundColor: Colors.transparent,
    pageTransitionsTheme: PageTransitionsTheme(
      builders: <TargetPlatform, PageTransitionsBuilder>{
        for (final t in TargetPlatform.values)
          t: const FadeForwardsPageTransitionsBuilder(
            backgroundColor: Colors.transparent,
          ),
      },
    ),
    canvasColor: p.bg2,
    appBarTheme: AppBarTheme(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      foregroundColor: white,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: true,
      titleTextStyle: text.titleLarge?.copyWith(color: white),
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      color: soft,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.card),
        side: BorderSide(color: line),
      ),
      margin: EdgeInsets.zero,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        shape: pill,
        minimumSize: const Size(64, 52),
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
        textStyle: buttonText,
        backgroundColor: p.accent,
        foregroundColor: p.onAccent,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        shape: pill,
        minimumSize: const Size(64, 52),
        textStyle: buttonText,
        foregroundColor: white,
        side: BorderSide(color: white.withValues(alpha: .25)),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        shape: pill,
        textStyle: buttonText.copyWith(fontSize: 14),
        foregroundColor: p.title,
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: white.withValues(alpha: .08),
      hintStyle: TextStyle(color: p.sub.withValues(alpha: .7)),
      labelStyle: TextStyle(color: p.sub),
      contentPadding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg + 2,
        vertical: AppSpacing.md + 2,
      ),
      border: field(line),
      enabledBorder: field(line),
      focusedBorder: field(p.accent, 1.6),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: soft,
      selectedColor: white,
      side: BorderSide(color: line),
      shape: pill,
      labelStyle: text.labelLarge?.copyWith(color: white),
      secondaryLabelStyle: text.labelLarge?.copyWith(color: p.ink),
      checkmarkColor: p.ink,
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: SegmentedButton.styleFrom(
        backgroundColor: soft,
        foregroundColor: white,
        selectedBackgroundColor: white,
        selectedForegroundColor: p.ink,
        side: BorderSide(color: line),
        shape: pill,
        textStyle: buttonText.copyWith(fontSize: 14),
      ),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: const WidgetStatePropertyAll(white),
      trackColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected)
            ? p.accent
            : white.withValues(alpha: .18),
      ),
      trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: p.bg1,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      dragHandleColor: white.withValues(alpha: .3),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppRadius.sheet),
        ),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: p.bg1,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.sheet),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: white,
      contentTextStyle: text.bodyMedium?.copyWith(
        color: p.ink,
        fontWeight: FontWeight.w600,
      ),
      actionTextColor: p.accent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.lg + 4),
      ),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: p.title,
      linearTrackColor: white.withValues(alpha: .12),
    ),
    listTileTheme: ListTileThemeData(
      iconColor: p.sub,
      textColor: white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.lg),
      ),
    ),
    dividerTheme: DividerThemeData(color: line, space: 1),
    extensions: [
      p,
      BrandExtras(
        success: const Color(0xFF2FD279),
        onSuccess: p.ink,
        accent: p.gold,
        onAccent: p.ink,
      ),
    ],
  );
}
