import 'package:material_ui/material_ui.dart';

/// The game's colours, chosen from the dashboard (table theme_palettes,
/// setting theme.palette). Screens read it with `GamePalette.of(context)`.
///
/// Rule for every palette: one deep background (bg1 in the middle, bg2 at
/// the edges), three mode colours (main + light each), one action colour,
/// one outline/ink colour; the background tiles use only these colours.
@immutable
class GamePalette extends ThemeExtension<GamePalette> {
  const GamePalette({
    required this.bg1,
    required this.bg2,
    required this.title,
    required this.sub,
    required this.accent,
    required this.onAccent,
    required this.ink,
    required this.bar,
    required this.barIcon,
    required this.modes,
    required this.tiles,
    this.podiumFirst = const Color(0xFFFFC83D),
    this.podiumOthers = const Color(0xFFCFD6EE),
    this.gold = const Color(0xFFFFC83D),
  });

  /// «بنفسجي مرح»: the default, used before the server answers and as the
  /// fallback for any colour a palette leaves out.
  static const violet = GamePalette(
    bg1: Color(0xFF3D1B75),
    bg2: Color(0xFF150727),
    title: Color(0xFFFFD23F),
    sub: Color(0xFFD9CCF2),
    accent: Color(0xFFE0287F),
    onAccent: Color(0xFFFFFFFF),
    ink: Color(0xFF1B0936),
    bar: Color(0xFFFFFFFF),
    barIcon: Color(0xFF3A2470),
    modes: {
      'quick': (Color(0xFFD3237A), Color(0xFFFF70B1)),
      'by_format': (Color(0xFF6B3EF0), Color(0xFFA68AFF)),
      'board': (Color(0xFF12A6C8), Color(0xFF62D9F1)),
      'picture_puzzle': (Color(0xFF0FA968), Color(0xFF56DF9E)),
    },
    tiles: [
      Color(0xFFD3237A),
      Color(0xFF6B3EF0),
      Color(0xFF12A6C8),
      Color(0xFF4B2A8A),
      Color(0xFFFFD23F),
      Color(0xFF12A6C8),
    ],
  );

  final Color bg1;
  final Color bg2;

  /// Headings (yellow in the violet palette).
  final Color title;

  /// Secondary text on the background.
  final Color sub;

  /// The main action colour (buttons, selected states).
  final Color accent;
  final Color onAccent;

  /// Dark text on light surfaces, outlines.
  final Color ink;

  /// The bottom bar and its icons.
  final Color bar;
  final Color barIcon;

  /// Mode key -> (main, light).
  final Map<String, (Color, Color)> modes;

  /// Colours of the background tiles.
  final List<Color> tiles;

  /// Points and winner podium: 1st, and 2nd + 3rd.
  final Color podiumFirst;
  final Color podiumOthers;

  /// The paid tier's colour (setting brand.gold_color).
  final Color gold;

  static GamePalette of(BuildContext context) =>
      Theme.of(context).extension<GamePalette>() ?? violet;

  /// Colours of [mode]; an unknown mode borrows one of the three by its
  /// position so a new dashboard mode still looks like part of the set.
  (Color, Color) mode(String mode, {int index = 0}) {
    final known = modes[mode];
    if (known != null) return known;
    final all = modes.values.toList();
    return all.isEmpty ? (accent, accent) : all[index % all.length];
  }

  /// Parses `#rrggbb` / `#aarrggbb`; null when the text is not a colour.
  static Color? parseColor(Object? value) {
    if (value is! String) return null;
    var hex = value.trim();
    if (hex.startsWith('#')) hex = hex.substring(1);
    if (hex.length == 6) hex = 'ff$hex';
    if (hex.length != 8) return null;
    final v = int.tryParse(hex, radix: 16);
    return v == null ? null : Color(v);
  }

  /// A palette row's `colors` json; every missing or broken value falls
  /// back to [violet], so a half-edited palette never breaks the app.
  factory GamePalette.fromJson(
    Map<String, dynamic> json, {
    Color? podiumFirst,
    Color? podiumOthers,
    Color? gold,
  }) {
    const d = violet;
    Color c(String key, Color fallback) => parseColor(json[key]) ?? fallback;
    final modes = <String, (Color, Color)>{...d.modes};
    final rawModes = json['modes'];
    if (rawModes is Map) {
      for (final e in rawModes.entries) {
        final pair = e.value;
        if (pair is List && pair.length >= 2) {
          final main = parseColor(pair[0]);
          final light = parseColor(pair[1]);
          if (main != null && light != null) {
            // The «توب تن» mode became «حسب النمط» (key by_format).
            modes[e.key == 'top_ten' ? 'by_format' : '${e.key}'] = (
              main,
              light,
            );
          }
        }
      }
    }
    final tiles = [
      for (final t
          in (json['tiles'] is List ? json['tiles'] as List : const []))
        ?parseColor(t),
    ];
    return GamePalette(
      bg1: c('bg1', d.bg1),
      bg2: c('bg2', d.bg2),
      title: c('title', d.title),
      sub: c('sub', d.sub),
      accent: c('accent', d.accent),
      onAccent: c('on_accent', d.onAccent),
      ink: c('ink', d.ink),
      bar: c('bar', d.bar),
      barIcon: c('bar_icon', d.barIcon),
      modes: modes,
      tiles: tiles.isEmpty ? d.tiles : tiles,
      podiumFirst: podiumFirst ?? d.podiumFirst,
      podiumOthers: podiumOthers ?? d.podiumOthers,
      gold: gold ?? d.gold,
    );
  }

  @override
  GamePalette copyWith({
    Color? accent,
    Color? podiumFirst,
    Color? podiumOthers,
    Color? gold,
  }) => GamePalette(
    bg1: bg1,
    bg2: bg2,
    title: title,
    sub: sub,
    accent: accent ?? this.accent,
    onAccent: onAccent,
    ink: ink,
    bar: bar,
    barIcon: barIcon,
    modes: modes,
    tiles: tiles,
    podiumFirst: podiumFirst ?? this.podiumFirst,
    podiumOthers: podiumOthers ?? this.podiumOthers,
    gold: gold ?? this.gold,
  );

  @override
  GamePalette lerp(GamePalette? other, double t) {
    if (other == null) return this;
    Color l(Color a, Color b) => Color.lerp(a, b, t)!;
    return GamePalette(
      bg1: l(bg1, other.bg1),
      bg2: l(bg2, other.bg2),
      title: l(title, other.title),
      sub: l(sub, other.sub),
      accent: l(accent, other.accent),
      onAccent: l(onAccent, other.onAccent),
      ink: l(ink, other.ink),
      bar: l(bar, other.bar),
      barIcon: l(barIcon, other.barIcon),
      modes: t < .5 ? modes : other.modes,
      tiles: t < .5 ? tiles : other.tiles,
      podiumFirst: l(podiumFirst, other.podiumFirst),
      podiumOthers: l(podiumOthers, other.podiumOthers),
      gold: l(gold, other.gold),
    );
  }
}
