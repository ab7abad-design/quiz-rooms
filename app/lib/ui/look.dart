import 'package:brand/brand.dart';
import 'package:material_ui/material_ui.dart';

import '../core/app_state.dart';
import '../models/models.dart';
import 'tint_text.dart';

/// The dashboard's look settings, read in one place: the palette in use,
/// the background opacity, podium and gold colours, mode icons and colours.
extension LookX on BuildContext {
  GamePalette get palette => GamePalette.of(this);

  /// Opacity of the faint category-tile background (setting theme.bg_opacity,
  /// 0 to 0.4, default 0.1).
  double get backgroundOpacity {
    final v = app.config?.setting<num>('theme.bg_opacity', 0.1) ?? 0.1;
    return v.toDouble().clamp(0, 0.4);
  }

  /// A mode's (main, light) colours: the dashboard colour if set, otherwise
  /// the palette's colours for that mode.
  (Color, Color) modeColors(GameModeInfo mode) {
    final p = palette;
    final modes = app.config?.modes ?? const <GameModeInfo>[];
    final own = GamePalette.parseColor(mode.color);
    final fromPalette = p.mode(
      mode.key,
      index: modes.indexWhere((m) => m.key == mode.key).clamp(0, 99),
    );
    if (own == null) return fromPalette;
    return (own, Color.lerp(own, Colors.white, .35)!);
  }

  /// The colour the dashboard gave a text, if any.
  Color? textColor(String key) => GamePalette.parseColor(app.texts.colors[key]);

  /// The paid tier's word (setting brand.gold_word, e.g. «ذهبي»).
  String get goldWord =>
      app.config?.setting<String>('brand.gold_word', '') ?? '';
}

/// Builds the game theme from the dashboard: the palette named by the
/// setting theme.palette (violet when missing), plus the podium and gold
/// colours settings.
ThemeData gameThemeFrom(AppConfig? config) {
  if (config == null) return buildGameTheme(GamePalette.violet);
  final key = config.setting<String>('theme.palette', 'violet');
  final colors = config.palettes[key] ?? config.palettes['violet'];
  Color? c(String k) => GamePalette.parseColor(config.settings[k]);
  final p = colors == null
      ? GamePalette.violet.copyWith(
          podiumFirst: c('theme.podium_first'),
          podiumOthers: c('theme.podium_others'),
          gold: c('brand.gold_color'),
        )
      : GamePalette.fromJson(
          colors,
          podiumFirst: c('theme.podium_first'),
          podiumOthers: c('theme.podium_others'),
          gold: c('brand.gold_color'),
        );
  return buildGameTheme(p);
}

/// A text from the dashboard by [textKey]: draws nothing when the dashboard
/// hid it, and uses the dashboard colour when one is set.
class AppText extends StatelessWidget {
  const AppText(
    this.textKey, {
    super.key,
    this.params = const {},
    this.style,
    this.textAlign,
    this.maxLines,
    this.overflow,
  });

  final String textKey;
  final Map<String, Object?> params;
  final TextStyle? style;
  final TextAlign? textAlign;
  final int? maxLines;
  final TextOverflow? overflow;

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    if (app.texts.hidden.contains(textKey)) return const SizedBox.shrink();
    final color = context.textColor(textKey);
    return TintText(
      app.t(textKey, params),
      style: color == null
          ? style
          : (style ?? const TextStyle()).copyWith(color: color),
      textAlign: textAlign,
      maxLines: maxLines,
      overflow: overflow,
    );
  }
}
