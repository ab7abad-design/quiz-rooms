import 'package:brand/brand.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quiz_rooms/core/texts.dart';
import 'package:quiz_rooms/models/models.dart';
import 'package:quiz_rooms/ui/look.dart';
import 'package:quiz_rooms/ui/quiz_bot.dart';

import 'support.dart';

const _parts = [
  BotPart(
    kind: 'color',
    key: 'pink',
    name: 'وردي',
    data: {'main': '#e0287f', 'light': '#ff79b4', 'dark': '#9a1253'},
  ),
  BotPart(
    kind: 'color',
    key: 'gold',
    name: 'ذهبي',
    data: {'main': '#f2b705', 'light': '#fff0a0', 'dark': '#9a6b00'},
    gold: true,
  ),
  BotPart(
    kind: 'face',
    key: 'happy',
    name: 'سعيد',
    data: {'svg': '<g id="happy"/>'},
  ),
  BotPart(kind: 'extra', key: 'none', name: 'بدون', data: {'svg': ''}),
  BotPart(
    kind: 'extra',
    key: 'cap',
    name: 'قبعة',
    data: {'svg': '<g id="cap"/>', 'no_antenna': true},
  ),
];

void main() {
  test('a palette fills missing or broken colours from the violet one', () {
    final p = GamePalette.fromJson({
      'accent': '#123456',
      'bg1': 'not a colour',
      'modes': {
        'quick': ['#111111', '#222222'],
        'board': ['bad'],
      },
    });
    expect(p.accent, const Color(0xFF123456));
    expect(p.bg1, GamePalette.violet.bg1);
    expect(p.mode('quick').$1, const Color(0xFF111111));
    expect(p.mode('board'), GamePalette.violet.modes['board']);
    expect(p.tiles, GamePalette.violet.tiles);
  });

  test('a palette saved before «حسب النمط» gives its colours to by_format', () {
    final p = GamePalette.fromJson({
      'modes': {
        'top_ten': ['#333333', '#444444'],
      },
    });
    expect(p.mode('by_format').$1, const Color(0xFF333333));
  });

  test('the theme follows the palette named in the dashboard', () {
    const cfg = AppConfig(
      version: 1,
      settings: {'theme.palette': 'night', 'theme.podium_first': '#abcdef'},
      texts: {},
      modes: [],
      palettes: {
        'night': {'accent': '#f5a400'},
      },
    );
    final p = gameThemeFrom(cfg).extension<GamePalette>()!;
    expect(p.accent, const Color(0xFFF5A400));
    expect(p.podiumFirst, const Color(0xFFABCDEF));
    // Unknown palette key: violet.
    final fallback = gameThemeFrom(
      const AppConfig(
        version: 1,
        settings: {'theme.palette': 'gone'},
        texts: {},
        modes: [],
      ),
    ).extension<GamePalette>()!;
    expect(fallback.accent, GamePalette.violet.accent);
  });

  test('the bot is drawn from its parts, with the dashboard defaults', () {
    const settings = {
      'character.default_color': 'pink',
      'character.default_face': 'happy',
      'character.default_extra': 'none',
    };
    final plain = botSvg(parts: _parts, settings: settings);
    expect(plain, contains('#e0287f'));
    expect(plain, contains('id="happy"'));
    expect(plain, contains('M42 34 L35 15'), reason: 'antennae');

    final capped = botSvg(
      parts: _parts,
      settings: settings,
      look: const BotLook(color: 'gold', extra: 'cap'),
    );
    expect(capped, contains('#f2b705'));
    expect(capped, contains('id="cap"'));
    expect(
      capped,
      isNot(contains('M42 34 L35 15')),
      reason: 'the cap hides them',
    );

    // A part removed from the dashboard falls back to the default.
    expect(
      botSvg(
        parts: _parts,
        settings: settings,
        look: const BotLook(color: 'x'),
      ),
      contains('#e0287f'),
    );
    // The round card's bot has an empty screen.
    expect(
      botSvg(parts: _parts, settings: settings, showFace: false),
      isNot(contains('id="happy"')),
    );
  });

  test('a hidden text is empty; a coloured one keeps its colour', () {
    final t = AppTexts(
      {'a': 'أ', 'b': 'ب'},
      const {},
      const {'b': '#ff0000'},
      const {'a'},
    );
    expect(t.t('a'), '');
    expect(t.t('b'), 'ب');
    expect(t.colors['b'], '#ff0000');
  });

  testWidgets('a text hidden in the dashboard disappears from the app', (
    tester,
  ) async {
    final backend = FakeBackend()..hiddenTexts = {'modes.subtitle'};
    await pumpApp(tester, backend);
    expect(find.text('اختر لعبتك'), findsNothing);
    expect(find.text('سؤال سريع'), findsOneWidget);
  });
}
