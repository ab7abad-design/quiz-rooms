/// A match as one player sees it, read from the server's game_state.
/// The server decides everything; these classes only carry what to show.
library;

String _ar(Object? json) =>
    json is Map ? (json['ar'] as String? ?? '') : (json as String? ?? '');

DateTime? _time(Object? v) => v == null ? null : DateTime.parse(v as String);

List<Map<String, dynamic>> _list(Object? v) => [
  for (final x in (v as List? ?? const [])) (x as Map).cast<String, dynamic>(),
];

List<String> _strings(Object? v) => [
  for (final x in (v as List? ?? const [])) '$x',
];

enum GamePhase {
  intro,
  transition,
  board,
  rule,
  question,
  bluffPick,
  reveal,
  results,
  finished,
  unknown;

  static GamePhase parse(String? v) => switch (v) {
    'intro' => intro,
    'transition' => transition,
    'board' => board,
    'rule' => rule,
    'question' => question,
    'bluff_pick' => bluffPick,
    'reveal' => reveal,
    'results' => results,
    'finished' => finished,
    _ => unknown,
  };

  /// Screens that end early when everyone presses «جاهز».
  bool get hasReady =>
      this == intro ||
      this == transition ||
      this == rule ||
      this == reveal ||
      this == results;
}

class TransitionScreen {
  const TransitionScreen({
    required this.key,
    required this.textKey,
    required this.duration,
    required this.animation,
  });

  factory TransitionScreen.fromJson(Map<String, dynamic> j) => TransitionScreen(
    key: j['key'] as String,
    textKey: j['text_key'] as String? ?? '',
    duration: Duration(milliseconds: (j['duration_ms'] as num? ?? 0).toInt()),
    animation: j['animation'] as String? ?? 'fade',
  );

  final String key;
  final String textKey;
  final Duration duration;
  final String animation;
}

class GamePlayer {
  const GamePlayer({
    required this.userId,
    required this.name,
    this.avatarId,
    this.team,
    this.ready = false,
    this.votes = true,
    this.answered = false,
  });

  factory GamePlayer.fromJson(Map<String, dynamic> j) => GamePlayer(
    userId: j['user_id'] as String,
    name: j['name'] as String? ?? '',
    avatarId: j['avatar_id'] as String?,
    team: (j['team'] as num?)?.toInt(),
    ready: j['ready'] == true,
    votes: j['votes'] != false,
    answered: j['answered'] == true,
  );

  final String userId;
  final String name;
  final String? avatarId;
  final int? team;
  final bool ready;

  /// Whether this player's «جاهز» counts: everyone when solo, only the team
  /// leaders with teams.
  final bool votes;
  final bool answered;
}

class GameStanding {
  const GameStanding({
    required this.userId,
    required this.points,
    required this.place,
    this.team,
    this.correct = 0,
  });

  factory GameStanding.fromJson(Map<String, dynamic> j) => GameStanding(
    userId: j['user_id'] as String,
    team: (j['team'] as num?)?.toInt(),
    points: (j['points'] as num? ?? 0).toInt(),
    correct: (j['correct'] as num? ?? 0).toInt(),
    place: (j['place'] as num? ?? 0).toInt(),
  );

  final String userId;
  final int? team;
  final int points;
  final int correct;
  final int place;
}

class TeamStanding {
  const TeamStanding({
    required this.team,
    required this.points,
    required this.place,
  });

  factory TeamStanding.fromJson(Map<String, dynamic> j) => TeamStanding(
    team: (j['team'] as num).toInt(),
    points: (j['points'] as num? ?? 0).toInt(),
    place: (j['place'] as num? ?? 0).toInt(),
  );

  final int team;
  final int points;
  final int place;
}

/// The rule drawn for this question: format + scoring type + add-ons.
class GameRule {
  const GameRule({
    required this.formatKey,
    required this.formatName,
    required this.scoringKey,
    required this.scoringName,
    this.addons = const [],
    this.categoryName = '',
    this.formatParams = const {},
    this.teamAttempts,
  });

  /// Top ten by turns: the attempts a team shares.
  final int? teamAttempts;

  factory GameRule.fromJson(Map<String, dynamic> j) {
    final f = (j['format'] as Map? ?? const {}).cast<String, dynamic>();
    final s = (j['scoring'] as Map? ?? const {}).cast<String, dynamic>();
    return GameRule(
      teamAttempts: (j['team_attempts'] as num?)?.toInt(),
      formatKey: f['key'] as String? ?? '',
      formatName: _ar(f['name']),
      formatParams: (f['params'] as Map? ?? const {}).cast<String, dynamic>(),
      scoringKey: s['key'] as String? ?? '',
      scoringName: _ar(s['name']),
      addons: [
        for (final a in _list(j['addons']))
          (key: a['key'] as String, name: _ar(a['name'])),
      ],
      categoryName: _ar(j['category']),
    );
  }

  final String formatKey;
  final String formatName;
  final Map<String, dynamic> formatParams;
  final String scoringKey;
  final String scoringName;
  final List<({String key, String name})> addons;
  final String categoryName;

  bool has(String addon) => addons.any((a) => a.key == addon);

  int get topTenAttempts => (formatParams['attempts'] as num? ?? 3).toInt();

  /// Top ten: [topTenAttempts] counts only wrong guesses (dashboard switch
  /// «احسب الأخطاء فقط»); right ones cost nothing.
  bool get topTenWrongOnly => formatParams['count_wrong_only'] == true;

  /// Points of each top-ten rank in this mode (#1 first); team play may
  /// have its own list.
  List<int> rankPointsFor({bool teams = false}) => [
    for (final p
        in ((teams ? formatParams['team_rank_points'] : null) ??
                    formatParams['rank_points'])
                as List? ??
            const [])
      (p as num).toInt(),
  ];
}

class LifelineOption {
  const LifelineOption({
    required this.key,
    required this.name,
    required this.description,
    required this.usesLeft,
    this.needsTarget = false,
  });

  factory LifelineOption.fromJson(Map<String, dynamic> j) => LifelineOption(
    key: j['key'] as String,
    name: _ar(j['name']),
    description: _ar(j['description']),
    usesLeft: (j['uses_left'] as num? ?? 0).toInt(),
    needsTarget: j['needs_target'] == true,
  );

  final String key;
  final String name;
  final String description;
  final int usesLeft;
  final bool needsTarget;
}

class GameOption {
  const GameOption({
    required this.id,
    required this.text,
    this.removed = false,
  });

  final String id;
  final String text;

  /// Taken away by «حذف إجابتين»: shown struck through, cannot be picked.
  final bool removed;
}

class QuestionMedia {
  const QuestionMedia({required this.kind, this.path, this.emoji});

  final String kind; // image | video | emoji
  final String? path;
  final String? emoji;
}

/// Sliding-puzzle round payload from the server.
class PuzzleData {
  const PuzzleData({
    required this.imageId,
    required this.title,
    required this.path,
    required this.size,
    required this.initialBoard,
    this.previewMs = 3000,
  });

  factory PuzzleData.fromJson(Map<String, dynamic> j) => PuzzleData(
    imageId: j['image_id'] as String? ?? '',
    title: _ar(j['title']),
    path: j['path'] as String? ?? '',
    size: (j['size'] as num? ?? 3).toInt(),
    initialBoard: [
      for (final x in (j['initial_board'] as List? ?? const []))
        (x as num).toInt(),
    ],
    previewMs: (j['preview_ms'] as num? ?? 3000).toInt(),
  );

  final String imageId;
  final String title;
  final String path;
  final int size;
  final List<int> initialBoard;
  final int previewMs;
}

class GameQuestion {
  const GameQuestion({
    required this.prompt,
    this.media,
    this.puzzle,
    this.memory = false,
    this.opensAt,
    this.deadline,
    this.pickDeadline,
    this.options = const [],
    this.answerCount = 0,
  });

  factory GameQuestion.fromJson(Map<String, dynamic> j) {
    final m = j['media'] as Map?;
    final pz = j['puzzle'] as Map?;
    return GameQuestion(
      prompt: j['prompt'] as String? ?? '',
      media: m == null
          ? null
          : QuestionMedia(
              kind: m['kind'] as String? ?? 'image',
              path: m['path'] as String?,
              emoji: m['emoji'] as String?,
            ),
      puzzle: pz == null
          ? null
          : PuzzleData.fromJson(pz.cast<String, dynamic>()),
      memory: j['memory'] == true,
      opensAt: _time(j['opens_at']),
      deadline: _time(j['deadline']),
      pickDeadline: _time(j['pick_deadline']),
      options: [
        for (final o in _list(j['options']))
          GameOption(
            id: o['id'] as String,
            text: o['text'] as String? ?? '',
            removed: o['removed'] == true,
          ),
      ],
      answerCount: (j['answer_count'] as num? ?? 0).toInt(),
    );
  }

  final String prompt;
  final QuestionMedia? media;
  final PuzzleData? puzzle;
  final bool memory;
  final DateTime? opensAt;

  /// This player's own deadline (extra time included).
  final DateTime? deadline;
  final DateTime? pickDeadline;
  final List<GameOption> options;
  final int answerCount;
}

class FoundAnswer {
  const FoundAnswer({
    required this.position,
    this.text,
    this.name,
    this.team,
    this.userId,
  });

  /// Who found it first (their bot shows on the sign).
  final String? userId;

  final int position;

  /// Null while the live reveal is off: the slot only shows as taken.
  final String? text;

  /// Who locked it, and their team in team mode.
  final String? name;
  final int? team;
}

/// Top ten by teams: whose turn it is and the team's shared attempts.
class GameTurn {
  const GameTurn({
    required this.team,
    required this.index,
    required this.count,
    required this.attempts,
    required this.attemptsLeft,
  });

  factory GameTurn.fromJson(Map<String, dynamic> j) => GameTurn(
    team: (j['team'] as num).toInt(),
    index: (j['index'] as num? ?? 1).toInt(),
    count: (j['count'] as num? ?? 1).toInt(),
    attempts: (j['attempts'] as num? ?? 0).toInt(),
    attemptsLeft: (j['attempts_left'] as num? ?? 0).toInt(),
  );

  final int team;
  final int index;
  final int count;
  final int attempts;
  final int attemptsLeft;
}

/// What this player did in the current question.
class GameMe {
  const GameMe({
    this.finished = false,
    this.correct = false,
    this.attempts = 0,
    this.wrong = 0,
    this.retryAvailable = false,
    this.choice,
    this.lastInput,
    this.found = const [],
    this.order,
    this.inPlace = 0,
    this.fake,
    this.wroteCorrect = false,
    this.pick,
    this.lifeline,
    this.hint,
    this.extraMs = 0,
    this.frozenUntil,
    this.puzzleMoveCount,
    this.puzzleSolvedMs,
    this.points,
  });

  factory GameMe.fromJson(Map<String, dynamic> j) => GameMe(
    finished: j['finished'] == true,
    correct: j['correct'] == true,
    attempts: (j['attempts'] as num? ?? 0).toInt(),
    wrong: (j['wrong'] as num? ?? 0).toInt(),
    retryAvailable: j['retry_available'] == true,
    choice: j['choice'] as String?,
    lastInput: j['last_input'] as String?,
    found: [
      for (final f in _list(j['found']))
        FoundAnswer(
          position: (f['position'] as num).toInt(),
          text: f['text'] as String? ?? '',
        ),
    ],
    order: j['order'] == null ? null : _strings(j['order']),
    inPlace: (j['in_place'] as num? ?? 0).toInt(),
    fake: j['fake'] as String?,
    wroteCorrect: j['wrote_correct'] == true,
    pick: j['pick'] as String?,
    lifeline: j['lifeline'] as String?,
    hint: (j['hint'] as Map?)?.cast<String, dynamic>(),
    extraMs: (j['extra_ms'] as num? ?? 0).toInt(),
    frozenUntil: _time(j['frozen_until']),
    puzzleMoveCount: (j['puzzle_move_count'] as num?)?.toInt(),
    puzzleSolvedMs: (j['puzzle_solved_ms'] as num?)?.toInt(),
    points: (j['points'] as num?)?.toInt(),
  );

  final bool finished;
  final bool correct;
  final int attempts;
  final int wrong;
  final bool retryAvailable;
  final String? choice;
  final String? lastInput;
  final List<FoundAnswer> found;
  final List<String>? order;
  final int inPlace;
  final String? fake;
  final bool wroteCorrect;
  final String? pick;
  final String? lifeline;

  /// {kind: first_letter|item|answer, text, position?, id?}
  final Map<String, dynamic>? hint;
  final int extraMs;
  final DateTime? frozenUntil;
  final int? puzzleMoveCount;
  final int? puzzleSolvedMs;

  /// Set once the question is over.
  final int? points;
}

class PickOption {
  const PickOption({
    required this.key,
    required this.text,
    this.mine = false,
    this.removed = false,
  });

  final String key;
  final String text;

  /// The player's own fake: shown shaded, cannot be picked.
  final bool mine;

  /// Taken away by «حذف إجابتين»: shown struck through, cannot be picked.
  final bool removed;
}

class RevealAnswer {
  const RevealAnswer({
    required this.id,
    required this.position,
    required this.text,
    required this.correct,
  });

  final String id;
  final int position;
  final String text;
  final bool correct;
}

class RevealBluff {
  const RevealBluff({
    required this.text,
    required this.correct,
    this.authors = const [],
    this.pickers = const [],
    this.authorIds = const [],
    this.pickerIds = const [],
  });

  final List<String> authorIds;
  final List<String> pickerIds;

  final String text;
  final bool correct;
  final List<String> authors;
  final List<String> pickers;
}

class RevealPlayer {
  const RevealPlayer({
    required this.userId,
    required this.name,
    required this.points,
    required this.correct,
    this.choice,
    this.choiceText,
    this.text,
    this.found = const [],
    this.inPlace = 0,
    this.lifeline,
    this.lifelineName,
    this.swapped = false,
    this.puzzleMoveCount,
    this.puzzleSolvedMs,
  });

  final String userId;
  final String name;
  final int points;
  final bool correct;
  final String? choice;

  /// What the player chose, in words (choices).
  final String? choiceText;
  final String? text;
  final List<int> found;
  final int inPlace;
  final String? lifeline;
  final String? lifelineName;
  final bool swapped;
  final int? puzzleMoveCount;
  final int? puzzleSolvedMs;
}

class GameReveal {
  const GameReveal({
    this.answers = const [],
    this.bluff = const [],
    this.players = const [],
  });

  factory GameReveal.fromJson(Map<String, dynamic> j) => GameReveal(
    answers: [
      for (final a in _list(j['answers']))
        RevealAnswer(
          id: a['id'] as String,
          position: (a['position'] as num? ?? 0).toInt(),
          text: a['text'] as String? ?? '',
          correct: a['correct'] == true,
        ),
    ],
    bluff: [
      for (final b in _list(j['bluff']))
        RevealBluff(
          text: b['text'] as String? ?? '',
          correct: b['correct'] == true,
          authors: _strings(b['authors']),
          pickers: _strings(b['pickers']),
          authorIds: _strings(b['author_ids']),
          pickerIds: _strings(b['picker_ids']),
        ),
    ],
    players: [
      for (final p in _list(j['players']))
        RevealPlayer(
          userId: p['user_id'] as String,
          name: p['name'] as String? ?? '',
          points: (p['points'] as num? ?? 0).toInt(),
          correct: p['correct'] == true,
          choice: p['choice'] as String?,
          choiceText: p['choice_text'] as String?,
          text: p['text'] as String?,
          found: [
            for (final f in (p['found'] as List? ?? const []))
              (f as num).toInt(),
          ],
          inPlace: (p['in_place'] as num? ?? 0).toInt(),
          lifeline: p['lifeline'] as String?,
          lifelineName: p['lifeline_name'] == null
              ? null
              : _ar(p['lifeline_name']),
          swapped: p['swapped'] == true,
          puzzleMoveCount: (p['puzzle_move_count'] as num?)?.toInt(),
          puzzleSolvedMs: (p['puzzle_solved_ms'] as num?)?.toInt(),
        ),
    ],
  );

  final List<RevealAnswer> answers;
  final List<RevealBluff> bluff;
  final List<RevealPlayer> players;
}

class GameState {
  const GameState({
    required this.serverNow,
    required this.phase,
    this.round = 0,
    this.totalRounds = 0,
    this.phaseStartedAt,
    this.phaseDeadline,
    this.teams = false,
    this.iAmReady = false,
    this.transitions = const [],
    this.players = const [],
    this.standings = const [],
    this.teamStandings = const [],
    this.leaderIds = const [],
    this.rule,
    this.lifelines = const [],
    this.myLifeline,
    this.lifelinesOff = const [],
    this.boardLifelines = const [],
    this.lifelineUsesLeft,
    this.lifelineOpensAt,
    this.question,
    this.me,
    this.locked = const [],
    this.pickOptions = const [],
    this.reveal,
    this.winnerIds = const [],
    this.turn,
    this.board,
    this.side,
  });

  factory GameState.fromJson(Map<String, dynamic> j) => GameState(
    serverNow: DateTime.parse(j['server_now'] as String),
    phase: GamePhase.parse(j['phase'] as String?),
    round: (j['round'] as num? ?? 0).toInt(),
    totalRounds: (j['total_rounds'] as num? ?? 0).toInt(),
    phaseStartedAt: _time(j['phase_started_at']),
    phaseDeadline: _time(j['phase_deadline']),
    teams: j['teams'] == true,
    iAmReady: j['i_am_ready'] == true,
    transitions: [
      for (final t in _list(j['transitions'])) TransitionScreen.fromJson(t),
    ],
    players: [for (final p in _list(j['players'])) GamePlayer.fromJson(p)],
    standings: [
      for (final s in _list(j['standings'])) GameStanding.fromJson(s),
    ],
    teamStandings: [
      for (final s in _list(j['team_standings'])) TeamStanding.fromJson(s),
    ],
    leaderIds: _strings(j['leader_ids']),
    rule: j['rule'] is Map
        ? GameRule.fromJson((j['rule'] as Map).cast<String, dynamic>())
        : null,
    lifelines: [
      for (final l in _list(j['lifelines'])) LifelineOption.fromJson(l),
    ],
    myLifeline: j['my_lifeline'] as String?,
    lifelinesOff: [
      for (final l in _list(j['lifelines_off'])) LifelineOption.fromJson(l),
    ],
    lifelineUsesLeft: (j['lifeline_uses_left'] as num?)?.toInt(),
    boardLifelines: [
      for (final l in _list(j['board_lifelines'])) LifelineOption.fromJson(l),
    ],
    lifelineOpensAt: _time(j['lifeline_opens_at']),
    question: j['question'] is Map
        ? GameQuestion.fromJson((j['question'] as Map).cast<String, dynamic>())
        : null,
    me: j['me'] is Map
        ? GameMe.fromJson((j['me'] as Map).cast<String, dynamic>())
        : null,
    locked: [
      for (final l in _list(j['locked']))
        FoundAnswer(
          position: (l['position'] as num).toInt(),
          text: l['text'] as String?,
          name: l['name'] as String?,
          team: (l['team'] as num?)?.toInt(),
          userId: l['user_id'] as String?,
        ),
    ],
    pickOptions: [
      for (final o in _list(j['pick_options']))
        PickOption(
          key: o['key'] as String,
          text: o['text'] as String? ?? '',
          mine: o['mine'] == true,
          removed: o['removed'] == true,
        ),
    ],
    reveal: j['reveal'] is Map
        ? GameReveal.fromJson((j['reveal'] as Map).cast<String, dynamic>())
        : null,
    winnerIds: _strings(j['winner_ids']),
    turn: j['turn'] is Map
        ? GameTurn.fromJson((j['turn'] as Map).cast<String, dynamic>())
        : null,
    board: j['board'] is Map
        ? GameBoard.fromJson((j['board'] as Map).cast<String, dynamic>())
        : null,
    side: j['side'] is Map
        ? GameSide.fromJson((j['side'] as Map).cast<String, dynamic>())
        : null,
  );

  final DateTime serverNow;
  final GamePhase phase;
  final int round;
  final int totalRounds;
  final DateTime? phaseStartedAt;
  final DateTime? phaseDeadline;
  final bool teams;
  final bool iAmReady;
  final List<TransitionScreen> transitions;
  final List<GamePlayer> players;
  final List<GameStanding> standings;
  final List<TeamStanding> teamStandings;
  final List<String> leaderIds;
  final GameRule? rule;
  final List<LifelineOption> lifelines;
  final String? myLifeline;

  /// The room's lifelines that do not suit this round (shown dimmed).
  final List<LifelineOption> lifelinesOff;

  /// Board phase: the lifelines this player has left in the match.
  final List<LifelineOption> boardLifelines;

  /// Lifelines this player may still use in the match (null = no limit).
  final int? lifelineUsesLeft;
  final DateTime? lifelineOpensAt;
  final GameQuestion? question;
  final GameMe? me;
  final List<FoundAnswer> locked;
  final List<PickOption> pickOptions;
  final GameReveal? reveal;
  final List<String> winnerIds;

  /// Set while teams take turns on a top-ten question.
  final GameTurn? turn;

  /// Category board: the board, and the side on turn (picks, then answers).
  final GameBoard? board;
  final GameSide? side;

  /// Whether this player may answer now (the board lets only the side on
  /// turn answer; top ten teams are checked by their own turn).
  bool canAnswer(String userId) {
    final s = side;
    if (s == null) return true;
    if (s.team != null) {
      return s.leaderId != null
          ? s.leaderId == userId
          : player(userId)?.team == s.team;
    }
    return s.userId == userId;
  }

  /// Identifies the screen; changes whenever the phase or round does.
  String get phaseKey => '$round:${phase.name}';

  GamePlayer? player(String userId) =>
      players.where((p) => p.userId == userId).firstOrNull;

  String nameOf(String userId) => player(userId)?.name ?? '';
}

/// What a player sends as an answer.
sealed class GameAnswer {
  const GameAnswer();

  Map<String, Object?> toJson();
}

class ChoiceAnswer extends GameAnswer {
  const ChoiceAnswer(this.id);

  final String id;

  @override
  Map<String, Object?> toJson() => {'choice': id};
}

class TextAnswer extends GameAnswer {
  const TextAnswer(this.text);

  final String text;

  @override
  Map<String, Object?> toJson() => {'text': text};
}

class OrderAnswer extends GameAnswer {
  const OrderAnswer(this.ids);

  final List<String> ids;

  @override
  Map<String, Object?> toJson() => {'order': ids};
}

class PickAnswer extends GameAnswer {
  const PickAnswer(this.key);

  final String key;

  @override
  Map<String, Object?> toJson() => {'pick': key};
}

class PuzzleAnswer extends GameAnswer {
  const PuzzleAnswer(this.moves);

  /// Indices (`0 .. size*size - 1`) of tiles slid into the empty slot, in order.
  final List<int> moves;

  @override
  Map<String, Object?> toJson() => {'moves': moves};
}

/// The server's verdict on one answer.
class AnswerOutcome {
  const AnswerOutcome({
    required this.result,
    this.position,
    this.answer,
    this.moves,
    this.solvedMs,
  });

  factory AnswerOutcome.fromJson(Map<String, dynamic> j) => AnswerOutcome(
    result: j['result'] as String? ?? '',
    position: (j['position'] as num?)?.toInt(),
    answer: j['answer'] as String?,
    moves: (j['moves'] as num?)?.toInt(),
    solvedMs: (j['solved_ms'] as num?)?.toInt(),
  );

  /// correct | wrong | retry | repeat | locked | saved | write_fake
  final String result;
  final int? position;
  final String? answer;
  final int? moves;
  final int? solvedMs;
}

class BoardCell {
  const BoardCell({
    required this.categoryId,
    required this.level,
    required this.points,
    required this.state,
    this.slot = 1,
    this.winner,
    this.current = false,
  });

  /// Which of the level's questions this tile is (1 or 2).
  final int slot;

  /// Who won it: a team number, or a player id in solo play; null on a
  /// used tile = burned.
  final String? winner;

  /// The tile of the round being played (or just played).
  final bool current;

  final String categoryId;
  final int level;
  final int points;

  /// open | used | empty (no question at this level)
  final String state;
}

class GameBoard {
  const GameBoard({
    this.categories = const [],
    this.levels = const [],
    this.cells = const [],
    this.perLevel = 1,
  });

  /// Questions (tiles) per level: 1 or 2.
  final int perLevel;

  factory GameBoard.fromJson(Map<String, dynamic> j) => GameBoard(
    perLevel: (j['per_level'] as num? ?? 1).toInt(),
    categories: [
      for (final c in _list(j['categories']))
        (id: c['id'] as String, name: _ar(c['name'])),
    ],
    levels: [
      for (final l in _list(j['levels']))
        (
          level: (l['level'] as num).toInt(),
          points: (l['points'] as num).toInt(),
        ),
    ],
    cells: [
      for (final c in _list(j['cells']))
        BoardCell(
          categoryId: c['category_id'] as String,
          level: (c['level'] as num).toInt(),
          points: (c['points'] as num? ?? 0).toInt(),
          state: c['state'] as String? ?? 'empty',
          slot: (c['slot'] as num? ?? 1).toInt(),
          winner: c['winner'] as String?,
          current: c['current'] == true,
        ),
    ],
  );

  final List<({String id, String name})> categories;
  final List<({int level, int points})> levels;
  final List<BoardCell> cells;

  BoardCell? cell(String categoryId, int level, [int slot = 1]) => cells
      .where(
        (c) => c.categoryId == categoryId && c.level == level && c.slot == slot,
      )
      .firstOrNull;

  BoardCell? get playing => cells.where((c) => c.current).firstOrNull;
}

/// The side on turn on the board: a player, or a team.
class GameSide {
  const GameSide({
    this.userId,
    this.team,
    this.name,
    this.transfer = false,
    this.points,
    this.leaderId,
    this.leaderName,
  });

  factory GameSide.fromJson(Map<String, dynamic> j) => GameSide(
    userId: j['user_id'] as String?,
    team: (j['team'] as num?)?.toInt(),
    name: j['name'] as String?,
    transfer: j['transfer'] == true,
    points: (j['points'] as num?)?.toInt(),
    leaderId: j['leader_id'] as String?,
    leaderName: j['leader_name'] as String?,
  );

  final String? userId;
  final int? team;
  final String? name;

  /// The question was passed on to this side.
  final bool transfer;

  /// The picked cell's value.
  final int? points;

  /// Team play: the leader picks and answers for the team.
  final String? leaderId;
  final String? leaderName;
}
