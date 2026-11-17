import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:quiz_rooms_admin/features/bank/question_editor.dart';

void main() {
  test('upload names are time + random hex + extension', () {
    final name = mediaFileName(
      'png',
      now: DateTime.utc(2026, 11, 18),
      random: Random(1),
    );
    expect(name, matches(RegExp(r'^\d+-[0-9a-f]+\.png$')));
  });

  test('two uploads in the same millisecond get different names', () {
    final now = DateTime.utc(2026, 11, 18);
    final rnd = Random(7);
    expect(
      mediaFileName('jpg', now: now, random: rnd),
      isNot(mediaFileName('jpg', now: now, random: rnd)),
    );
  });

  test('a file without extension still gets a valid name', () {
    expect(mediaFileName('', random: Random(1)), isNot(contains('.')));
  });
}
