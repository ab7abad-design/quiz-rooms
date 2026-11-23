import 'package:brand/brand.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../core/app_state.dart';
import '../models/models.dart';

/// A player's look: part keys (null = the dashboard default).
@immutable
class BotLook {
  const BotLook({this.color, this.face, this.extra});

  factory BotLook.fromMap(Map<String, String>? m) =>
      BotLook(color: m?['color'], face: m?['face'], extra: m?['extra']);

  final String? color;
  final String? face;
  final String? extra;

  @override
  bool operator ==(Object other) =>
      other is BotLook &&
      other.color == color &&
      other.face == face &&
      other.extra == extra;

  @override
  int get hashCode => Object.hash(color, face, extra);
}

/// Draws the quiz bot (a rounded TV head with two antennae and a face on a
/// cream screen) from its three parts, all from the dashboard
/// (avatar_parts). The SVG is 120×120; [size] scales it.
class QuizBot extends StatelessWidget {
  const QuizBot({
    super.key,
    this.look = const BotLook(),
    this.size = 56,
    this.showFace = true,
    this.semanticLabel,
  });

  final BotLook look;
  final double size;

  /// false = the empty screen used by the round card (no eyes or mouth).
  final bool showFace;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final cfg = context.app.config;
    final svg = botSvg(
      parts: cfg?.botParts ?? const [],
      settings: cfg?.settings ?? const {},
      look: look,
      showFace: showFace,
    );
    return SizedBox.square(
      dimension: size,
      child: SvgPicture.string(
        svg,
        width: size,
        height: size,
        semanticsLabel: semanticLabel,
        excludeFromSemantics: semanticLabel == null,
      ),
    );
  }
}

/// Builds the bot's SVG text. Exposed for tests.
String botSvg({
  required List<BotPart> parts,
  required Map<String, Object?> settings,
  BotLook look = const BotLook(),
  bool showFace = true,
}) {
  BotPart? find(String kind, String? key) {
    final ofKind = parts.where((p) => p.kind == kind);
    final wanted = key ?? settings['character.default_$kind'] as String?;
    for (final p in ofKind) {
      if (p.key == wanted) return p;
    }
    // A removed part shows the default, then the first free one.
    final fallback = settings['character.default_$kind'] as String?;
    for (final p in ofKind) {
      if (p.key == fallback) return p;
    }
    for (final p in ofKind) {
      if (!p.gold) return p;
    }
    return null;
  }

  String s(Map<String, dynamic>? d, String k, String fallback) {
    final v = d?[k];
    return v is String && v.isNotEmpty ? v : fallback;
  }

  final c = find('color', look.color)?.data;
  final main = s(c, 'main', '#7c4dff');
  final light = s(c, 'light', '#b39dff');
  final dark = s(c, 'dark', '#4a24b8');
  final face = showFace ? s(find('face', look.face)?.data, 'svg', '') : '';
  final x = find('extra', look.extra)?.data;
  final noAntenna = x?['no_antenna'] == true;
  final antenna = noAntenna
      ? ''
      : '<path d="M42 34 L35 15 M78 34 L85 15" stroke="$dark" stroke-width="9" stroke-linecap="round"/>'
            '<path d="M42 34 L35 15 M78 34 L85 15" stroke="$main" stroke-width="4.5" stroke-linecap="round"/>'
            '<circle cx="35" cy="14" r="7" fill="$main" stroke="$dark" stroke-width="3"/>'
            '<circle cx="85" cy="14" r="7" fill="$main" stroke="$dark" stroke-width="3"/>'
            '<circle cx="33" cy="12" r="2.2" fill="#fff" opacity=".7"/>'
            '<circle cx="83" cy="12" r="2.2" fill="#fff" opacity=".7"/>';
  return '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 120 120">'
      '<defs><pattern id="shm" width="10" height="10" patternUnits="userSpaceOnUse" patternTransform="rotate(45)">'
      '<rect width="10" height="10" fill="#fff"/><rect width="4" height="4" fill="#d9213b"/></pattern></defs>'
      '${s(x, 'back', '')}$antenna'
      '<rect x="14" y="28" width="92" height="82" rx="30" fill="$main" stroke="$dark" stroke-width="3.5"/>'
      '<path d="M26 46 Q30 36 44 34" fill="none" stroke="$light" stroke-width="5" stroke-linecap="round" opacity=".8"/>'
      '<rect x="25" y="43" width="70" height="55" rx="19" fill="#fff8f2" stroke="$dark" stroke-opacity=".35" stroke-width="2"/>'
      '$face${s(x, 'svg', '')}'
      '</svg>';
}

/// The main colour of [look]'s head (or the default colour's).
Color? botMainColor(BuildContext context, BotLook look) {
  final cfg = context.app.config;
  final key = look.color ?? cfg?.setting<String>('character.default_color', '');
  for (final p in cfg?.botParts ?? const <BotPart>[]) {
    if (p.kind == 'color' && p.key == key) {
      return GamePalette.parseColor(p.data['main']);
    }
  }
  return null;
}
