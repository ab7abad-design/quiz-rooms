import 'fake_game.dart';

/// A board of [cats] categories, [perLevel] tiles on each of [levels].
Map<String, dynamic> boardJson({
  int cats = 2,
  int levels = 3,
  int perLevel = 1,
  bool teams = false,
  bool playing = false,
}) => {
  'per_level': perLevel,
  'categories': [
    for (var c = 1; c <= cats; c++)
      {
        'id': 'c$c',
        'name': {
          'ar': const [
            'عواصم',
            'أعلام الدول',
            'التاريخ الإسلامي',
            'الرياضة',
            'علوم',
            'أمثال شعبية',
          ][c - 1],
        },
      },
  ],
  'levels': [
    for (var l = 1; l <= levels; l++) {'level': l, 'points': l * 300},
  ],
  'cells': [
    for (var c = 1; c <= cats; c++)
      for (var l = 1; l <= levels; l++)
        for (var n = 1; n <= perLevel; n++)
          {
            'category_id': 'c$c',
            'level': l,
            'slot': n,
            'points': l * 300,
            if (c == 1 && l == 1 && n == 1) ...{
              'state': 'used',
              'winner': teams ? '1' : 'g1',
            } else if (c == 2 && l == 1 && n == 1)
              'state': 'used'
            else if (playing && c == 1 && l == 2 && n == 1) ...{
              'state': 'used',
              'current': true,
            } else
              'state': 'open',
          },
  ],
};

const boardLifelines = [
  {
    'key': 'double',
    'name': {'ar': 'مضاعفة النقاط'},
    'description': {'ar': 'نقاط السؤال مضاعفة'},
    'uses_left': 1,
  },
  {
    'key': 'freeze',
    'name': {'ar': 'تجميد منافس'},
    'description': {'ar': 'لا يجيب أول الثواني'},
    'needs_target': true,
    'uses_left': 1,
  },
];

const _mine = {'user_id': 'g1', 'name': 'سعد'};

Map<String, dynamic> _teamPlay(int teams) => {
  'teams': true,
  'players': [
    {'user_id': 'g1', 'name': 'سعد', 'team': 1},
    {'user_id': 'p2', 'name': 'نورة', 'team': 2},
    for (var t = 3; t <= teams; t++)
      {'user_id': 'p$t', 'name': 'لاعب باسم طويل $t', 'team': t},
  ],
  'team_standings': [
    for (var t = 1; t <= teams; t++)
      {'team': t, 'points': 2400 - t * 300, 'place': t},
  ],
};

const teamSide = {
  'team': 1,
  'leader_id': 'g1',
  'leader_name': 'سعد',
  'points': 600,
};

const fruits = [
  'تفاح',
  'موز',
  'برتقال',
  'عنب',
  'مانجو',
  'بطيخ',
  'فراولة',
  'رمان',
  'تين',
  'كيوي',
];

/// Every screen of top ten and of the category board.
Map<String, Map<String, dynamic>> a5Rounds() {
  final ranked = rule('top_ten', addons: ['first_correct']);
  (ranked['format'] as Map)['params'] = {
    'attempts': 3,
    'rank_points': [for (var i = 1; i <= 10; i++) i * 10],
  };
  final ten = question('اذكر أشهر الفواكه في العالم', answerCount: 10);
  final choices = question(
    'ما عاصمة المملكة العربية السعودية؟',
    options: [
      ('a1', 'الرياض'),
      ('a2', 'جدة'),
      ('a3', 'الدمام'),
      ('a4', 'أبها'),
    ],
  );
  return {
    'top ten rule': gameJson('rule', {
      'rule': {...ranked, 'team_attempts': 5},
      ..._teamPlay(2),
    }),
    'top ten': gameJson('question', {
      'rule': ranked,
      'question': ten,
      'me': {
        'attempts': 1,
        'found': [
          {'position': 10, 'text': 'كيوي'},
        ],
      },
      'locked': [
        {'position': 9, 'text': 'تين', 'user_id': 'p2', 'name': 'نورة'},
      ],
    }),
    'top ten turns': gameJson('question', {
      ..._teamPlay(2),
      'rule': ranked,
      'question': ten,
      'me': {'attempts': 0},
      'turn': {
        'team': 2,
        'index': 1,
        'count': 2,
        'attempts': 5,
        'attempts_left': 3,
      },
    }),
    'top ten reveal': gameJson('reveal', {
      'rule': ranked,
      'question': ten,
      'me': {'points': 100},
      'reveal': {
        'answers': [
          for (final (i, text) in fruits.indexed)
            {'id': 'f$i', 'position': i + 1, 'text': text, 'correct': true},
        ],
        'players': [
          {
            'user_id': 'g1',
            'name': 'سعد',
            'points': 100,
            'correct': true,
            'found': [10],
          },
          {
            'user_id': 'p2',
            'name': 'نورة',
            'points': 90,
            'correct': true,
            'found': [9],
          },
        ],
      },
    }),
    'board intro': gameJson('intro', {
      ..._teamPlay(2),
      'board': boardJson(),
      'total_rounds': 6,
    }),
    'board': gameJson('board', {
      'board': boardJson(),
      'side': _mine,
      'board_lifelines': boardLifelines,
    }),
    'board full': gameJson('board', {
      ..._teamPlay(4),
      'board': boardJson(cats: 6, levels: 5, perLevel: 2, teams: true),
      'side': teamSide,
      'board_lifelines': boardLifelines,
    }),
    'board two per level': gameJson('board', {
      ..._teamPlay(2),
      'board': boardJson(cats: 4, perLevel: 2, teams: true),
      'side': teamSide,
      'board_lifelines': boardLifelines,
    }),
    'board rule': gameJson('rule', {
      'board': boardJson(playing: true),
      'rule': rule('mcq'),
      'side': {..._mine, 'points': 600},
      'lifelines': [boardLifelines.first],
    }),
    'board question': gameJson('question', {
      'board': boardJson(cats: 4, playing: true),
      'rule': rule('mcq'),
      'side': {..._mine, 'points': 600},
      'question': choices,
      'me': {'finished': false},
    }),
    'board top ten': gameJson('question', {
      ..._teamPlay(2),
      'board': boardJson(teams: true, playing: true),
      'rule': ranked,
      'side': teamSide,
      'question': ten,
      'me': {'attempts': 0},
    }),
    'board reveal': gameJson('reveal', {
      'board': boardJson(playing: true),
      'rule': rule('mcq'),
      'side': {..._mine, 'points': 600},
      'question': choices,
      'me': {'points': 0},
      'reveal': {
        'answers': [
          {'id': 'a1', 'position': 1, 'text': 'الرياض', 'correct': true},
        ],
        'players': [
          {
            'user_id': 'g1',
            'name': 'سعد',
            'points': 0,
            'correct': false,
            'choice': 'a2',
            'choice_text': 'جدة',
          },
          {'user_id': 'p2', 'name': 'نورة', 'points': 0, 'correct': false},
        ],
      },
    }),
    'team standings': gameJson('results', {
      ..._teamPlay(2),
      'rule': ranked,
      'standings': [
        {'user_id': 'g1', 'points': 40, 'place': 1, 'team': 1},
        {'user_id': 'p2', 'points': 10, 'place': 2, 'team': 2},
      ],
    }),
  };
}
