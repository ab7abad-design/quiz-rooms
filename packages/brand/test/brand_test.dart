import 'package:brand/brand.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  for (final b in Brightness.values) {
    test('theme ($b) uses the brand font and carries brand extras', () {
      final t = buildBrandTheme(b);
      expect(t.textTheme.bodyMedium?.fontFamily, contains(BrandFont.family));
      expect(t.extension<BrandExtras>(), isNotNull);
      expect(t.colorScheme.brightness, b);
    });
  }

  test('dense theme is compact', () {
    expect(
      buildBrandTheme(Brightness.light, dense: true).visualDensity,
      VisualDensity.compact,
    );
  });
}
