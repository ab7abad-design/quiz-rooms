import 'package:brand/brand.dart';
import 'package:material_ui/material_ui.dart';

import '../core/texts.dart';

/// Every text the app draws. Same as [Text], and it applies the colour the
/// dashboard gave a text (see [AppTexts.tinted]), also when that text came
/// through a variable or is only part of a longer line.
///
/// Use it instead of [Text] everywhere in the app; a test enforces it.
class TintText extends StatelessWidget {
  const TintText(
    this.data, {
    super.key,
    this.style,
    this.textAlign,
    this.textDirection,
    this.maxLines,
    this.overflow,
    this.semanticsLabel,
  });

  final String data;
  final TextStyle? style;
  final TextAlign? textAlign;
  final TextDirection? textDirection;
  final int? maxLines;
  final TextOverflow? overflow;
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) {
    final runs = AppTexts.runs(data);
    if (runs.length <= 1) {
      final hex = runs.isEmpty ? null : runs.single.$2;
      final color = GamePalette.parseColor(hex);
      return Text(
        runs.isEmpty ? '' : runs.single.$1,
        style: color == null
            ? style
            : (style ?? const TextStyle()).copyWith(color: color),
        textAlign: textAlign,
        textDirection: textDirection,
        maxLines: maxLines,
        overflow: overflow,
        semanticsLabel: semanticsLabel,
      );
    }
    return Text.rich(
      TextSpan(children: tintSpans(data)),
      style: style,
      textAlign: textAlign,
      textDirection: textDirection,
      maxLines: maxLines,
      overflow: overflow,
      semanticsLabel: semanticsLabel,
    );
  }
}

/// [data] as spans in their dashboard colours (for lines built from spans).
List<InlineSpan> tintSpans(String data) => [
  for (final (text, hex) in AppTexts.runs(data))
    TextSpan(
      text: text,
      style: GamePalette.parseColor(hex) == null
          ? null
          : TextStyle(color: GamePalette.parseColor(hex)),
    ),
];
