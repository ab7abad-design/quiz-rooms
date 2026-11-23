import 'fake_game.dart';

/// Five players, I won.
Map<String, dynamic> winnerFive() => gameJson('finished', {
  'winner_ids': ['g1'],
  'players': [
    for (final (id, name) in const [
      ('g1', 'سعد'),
      ('p2', 'نورة'),
      ('p3', 'لاعب باسم طويل جداً'),
      ('p4', 'فهد'),
      ('p5', 'ماجد'),
    ])
      {'user_id': id, 'name': name},
  ],
  'standings': [
    for (final (i, id) in const ['g1', 'p2', 'p3', 'p4', 'p5'].indexed)
      {'user_id': id, 'points': 800 - i * 100, 'place': i + 1},
  ],
});

/// Two teams, mine won.
Map<String, dynamic> winnerTeams() => gameJson('finished', {
  'teams': true,
  'winner_ids': ['g1'],
  'players': [
    {'user_id': 'g1', 'name': 'سعد', 'team': 1},
    {'user_id': 'p2', 'name': 'نورة', 'team': 2},
  ],
  'team_standings': [
    {'team': 1, 'points': 900, 'place': 1},
    {'team': 2, 'points': 400, 'place': 2},
  ],
});
