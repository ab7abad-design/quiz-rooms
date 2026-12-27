import 'dart:async';

import 'package:game_core/game_core.dart';
import 'package:material_ui/material_ui.dart';

import '../../backend/backend.dart';
import '../../core/app_state.dart';
import '../../ui/tint_text.dart';
import '../rooms/room_ui.dart';
import 'game_inputs.dart';
import 'game_phases.dart';
import 'game_widgets.dart';
import '../../ui/haptics.dart';

/// The match inside a room. Everything shown comes from the server's
/// game_state, re-read on every room change. When this phone's timer hits
/// zero it asks the server to move on; the server checks its own clock.
class GameView extends StatefulWidget {
  const GameView({
    super.key,
    required this.roomId,
    this.avatarUrls = const {},
    this.bubbleFor,
    this.bots = const {},
    this.modeColor,
    this.onPlayer,
    this.questionTimeMs,
    this.modeKey = '',
    this.formatKey,
    this.teamLooks = const {},
    this.categoryImages = const {},
    this.finish,
  });

  /// The winner page's actions.
  final FinishActions? finish;

  final String modeKey;

  /// The room's one question format («حسب النمط»); null = the mode draws.
  final String? formatKey;

  /// Team number -> its name and colour.
  final Map<int, (String, Color)> teamLooks;

  /// Category id -> its picture (the board).
  final Map<String, String> categoryImages;

  /// The room's time per question.
  final int? questionTimeMs;

  final String roomId;
  final Map<String, String> avatarUrls;

  /// user id -> quiz-bot part keys (from the room).
  final Map<String, Map<String, String>?> bots;

  /// The mode's (main, light) colours.
  final (Color, Color)? modeColor;

  /// Tapping another player (mute, vote to kick).
  final void Function(String userId)? onPlayer;

  /// Room chat bubble currently shown over a player, if any.
  final String? Function(String userId)? bubbleFor;

  @override
  State<GameView> createState() => _GameViewState();
}

class _GameViewState extends State<GameView> {
  GameState? _state;
  ServerClock? _clock;
  Object? _error;
  StreamSubscription<void>? _changes;
  Timer? _tick;
  bool _loading = false;
  bool _again = false;
  String? _advancedFor;
  DateTime? _advancedAt;

  /// A nudge is on its way: no second one until it returns.
  bool _advancing = false;
  bool _busy = false;

  /// The board screen (its phase key) on which this player already chose a
  /// tile: the board stays locked until the next screen arrives, even when
  /// the server is slow to show it.
  String? _pickedFor;

  /// Board: the lifeline chosen before the tile.
  String? _planned;

  /// The last answer's verdict, shown until the screen changes.
  AnswerOutcome? _outcome;

  /// Leaders when the previous results screen was shown.
  List<String> _shownLeaders = const [];
  List<String> _leadersBefore = const [];

  /// Player order on the last points screen, and before it (re-order motion).
  List<String> _shownOrder = const [];
  List<String> _orderBefore = const [];

  Backend? _backend;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _backend = context.app.backend;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _start());
  }

  void _start() {
    if (!mounted) return;
    _changes = _backend!.roomChanges(widget.roomId).listen((_) => _refresh());
    _tick = Timer.periodic(const Duration(milliseconds: 250), (_) => _onTick());
    _refresh();
  }

  @override
  void dispose() {
    _changes?.cancel();
    _tick?.cancel();
    super.dispose();
  }

  DateTime get _now => _clock?.now(DateTime.now()) ?? DateTime.now();

  Future<void> _refresh() async {
    if (_loading) {
      _again = true;
      return;
    }
    _loading = true;
    try {
      final s = await _backend!.gameState(widget.roomId);
      if (!mounted) return;
      setState(() {
        final old = _state;
        if (old == null || old.phaseKey != s.phaseKey) {
          _outcome = null;
          if (old?.phase == GamePhase.results) {
            _shownLeaders = old!.leaderIds;
            _shownOrder = [for (final st in old.standings) st.userId];
          }
          if (s.phase == GamePhase.results) {
            _leadersBefore = _shownLeaders;
            _orderBefore = _shownOrder;
          }
        }
        _state = s;
        _error = null;
        if (s.phase != GamePhase.board && s.phase != GamePhase.rule) {
          _planned = null;
        }
        _clock = ServerClock(serverNow: s.serverNow, localNow: DateTime.now());
      });
    } catch (e) {
      if (mounted && _state == null) setState(() => _error = e);
    } finally {
      _loading = false;
      _usePlanned();
      if (_again) {
        _again = false;
        _refresh();
      }
    }
  }

  /// The lifeline chosen before the tile is used on the tile's rule card,
  /// if it suits the question (otherwise it is not spent).
  void _usePlanned() {
    final key = _planned;
    final s = _state;
    if (!mounted || key == null || s == null || _busy) return;
    if (s.phase != GamePhase.rule) return;
    setState(() => _planned = null);
    final me = _backend!.session?.userId ?? '';
    if (!s.canAnswer(me) || s.myLifeline != null) return;
    if (s.lifelines.any((l) => l.key == key)) {
      _lifeline(key, null);
      return;
    }
    final name = s.lifelinesOff.where((l) => l.key == key).firstOrNull?.name;
    gameNote(
      context,
      context.tc('game.board.lifeline_not_fit', {'name': name ?? ''}),
    );
  }

  void _onTick() {
    final s = _state;
    if (!mounted || s == null) return;
    setState(() {}); // redraw timers
    final deadline = s.phaseDeadline;
    if (deadline == null || s.phase == GamePhase.finished) return;
    if (_now.isBefore(deadline)) return;
    // Due: ask once, then again every few seconds until the screen changes,
    // never while the last ask has not come back (a slow server would
    // otherwise collect a queue of them).
    if (_advancing) return;
    final last = _advancedAt;
    if (_advancedFor == s.phaseKey &&
        last != null &&
        DateTime.now().difference(last) < const Duration(seconds: 3)) {
      return;
    }
    _advancedFor = s.phaseKey;
    _advancedAt = DateTime.now();
    _advancing = true;
    _backend!
        .gameAdvance(widget.roomId)
        .then((_) => _refresh())
        .whenComplete(() => _advancing = false)
        .ignore();
  }

  Future<void> _ready() async {
    if (_busy) return;
    _busy = true;
    try {
      await _backend!.gameReady(widget.roomId);
      await _refresh();
    } catch (e) {
      if (mounted) showRoomError(context, e);
    } finally {
      _busy = false;
    }
  }

  Future<AnswerOutcome?> _answer(GameAnswer answer) async {
    if (_busy) return null;
    _busy = true;
    try {
      final out = await _backend!.gameAnswer(widget.roomId, answer);
      if (!mounted) return out;
      // Choices and typed answers keep the verdict for the reveal, also
      // under the finger.
      final s = _state;
      final hidden =
          s != null &&
          s.board == null &&
          const ['mcq', 'typed'].contains(s.rule?.formatKey) &&
          out.result != 'retry';
      switch (hidden ? 'saved' : out.result) {
        case 'correct':
          Haptics.medium();
        case 'wrong' || 'retry':
          Haptics.heavy();
        default:
          Haptics.selection();
      }
      setState(() => _outcome = out);
      await _refresh();
      return out;
    } catch (e) {
      if (mounted) showRoomError(context, e);
      return null;
    } finally {
      _busy = false;
    }
  }

  Future<void> _pick(String categoryId, int level, int slot) async {
    final key = _state?.phaseKey;
    if (_busy || (key != null && key == _pickedFor)) return;
    _busy = true;
    setState(() => _pickedFor = key);
    try {
      await _backend!.boardPick(widget.roomId, categoryId, level, slot: slot);
      Haptics.selection();
      await _refresh();
    } catch (e) {
      final reason = e is BackendFailure ? e.reason : null;
      if (reason == 'wrong_phase') {
        // The game already moved on (a pick arrived or the time ran out):
        // nothing to tell, just show where it is now.
        await _refresh();
      } else {
        if (mounted) setState(() => _pickedFor = null);
        if (mounted) showRoomError(context, e);
      }
    } finally {
      _busy = false;
      _usePlanned();
    }
  }

  Future<void> _lifeline(String key, String? target) async {
    if (_busy) return;
    _busy = true;
    try {
      await _backend!.useLifeline(widget.roomId, key, targetId: target);
      Haptics.selection();
      await _refresh();
    } catch (e) {
      if (mounted) showRoomError(context, e);
    } finally {
      _busy = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = _state;
    if (s == null) {
      if (_error != null) {
        return GameMessage(
          icon: Icons.wifi_off,
          text: context.tc('game.loading_error'),
          action: FilledButton(
            onPressed: () {
              setState(() => _error = null);
              _refresh();
            },
            child: TintText(context.tc('game.retry')),
          ),
        );
      }
      return const Center(child: CircularProgressIndicator());
    }

    final ctx = PhaseContext(
      state: s,
      myId: context.app.backend.session?.userId ?? '',
      now: () => _now,
      avatarUrls: widget.avatarUrls,
      bubbleFor: widget.bubbleFor,
      outcome: _outcome,
      leadersBefore: _leadersBefore,
      orderBefore: _orderBefore,
      bots: widget.bots,
      modeColor: widget.modeColor,
      onPlayer: widget.onPlayer,
      questionTimeMs: widget.questionTimeMs,
      modeKey: widget.modeKey,
      formatKey: widget.formatKey,
      teamLooks: widget.teamLooks,
      categoryImages: widget.categoryImages,
      planned: _planned,
      finish: widget.finish,
      onPlan: (key) => setState(() => _planned = key),
      mediaUrl: _backend!.mediaUrl,
      puzzleImageUrl: _backend!.puzzleImageUrl,
      onAnswer: _answer,
      onLifeline: _lifeline,
      onPick: _state?.phaseKey != null && _state?.phaseKey == _pickedFor
          ? null
          : _pick,
    );
    final reduceMotion = MediaQuery.disableAnimationsOf(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GameHeader(ctx: ctx),
        Expanded(
          child: AnimatedSwitcher(
            duration: reduceMotion
                ? Duration.zero
                : const Duration(milliseconds: 300),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeInCubic,
            child: KeyedSubtree(
              key: ValueKey(s.phaseKey),
              child: phaseBody(ctx),
            ),
          ),
        ),
        if (s.phase.hasReady) ReadyBar(ctx: ctx, onReady: _ready),
      ],
    );
  }
}
