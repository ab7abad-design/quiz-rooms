import 'dart:math' as math;

import 'package:brand/brand.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/app_state.dart';
import '../../models/game.dart';
import '../../ui/look.dart';
import '../../ui/motion.dart';
import '../../ui/quiz_bot.dart';
import '../../ui/tint_text.dart';
import 'game_inputs.dart';
import 'game_look.dart';
import 'game_widgets.dart';

/// Top ten while the question is open: the answer field, the tries, and the
/// ten signs in the middle, each flipping over when someone finds it.
class TopTenInput extends StatefulWidget {
  const TopTenInput({super.key, required this.ctx});

  final PhaseContext ctx;

  @override
  State<TopTenInput> createState() => _TopTenInputState();
}

class _TopTenInputState extends State<TopTenInput>
    with SingleTickerProviderStateMixin {
  /// The field shakes on a miss.
  late final AnimationController _shake = AnimationController(
    vsync: this,
    duration: Motion.slow,
    value: 1,
  );

  @override
  void dispose() {
    _shake.dispose();
    super.dispose();
  }

  int _triesLeft(GameState s) {
    if (s.turn != null) return math.max(0, s.turn!.attemptsLeft);
    return math.max(0, 10 - (s.me?.attempts ?? 0));
  }

  Future<void> _send(String text) async {
    final before = widget.ctx.state.turn != null
        ? _triesLeft(widget.ctx.state)
        : math.max(0, 3 - (widget.ctx.state.me?.wrong ?? 0));
    final out = await widget.ctx.onAnswer(TextAnswer(text));
    if (out == null || !mounted) return;
    final s = widget.ctx.state;
    final at = out.position;
    switch (out.result) {
      case 'correct':
        final points = s.rule?.rankPointsFor(teams: s.teams) ?? const <int>[];
        final ranked =
            s.side == null && at != null && at >= 1 && at <= points.length;
        gameNote(
          context,
          ranked
              ? context.tc('game.top_ten.well_done', {
                  'n': at,
                  'points': points[at - 1],
                })
              : context.tc('game.top_ten.well_done_plain'),
        );
      case 'locked':
        final who = s.locked.where((f) => f.position == at).firstOrNull?.name;
        gameNote(
          context,
          who == null
              ? context.tc('game.question.locked')
              : context.tc('game.top_ten.found_before', {'name': who}),
        );
      case 'repeat':
        gameNote(context, context.tc('game.question.repeat'));
      case 'wrong':
        if (!Motion.reduced(context)) _shake.forward(from: 0).ignore();
        gameNote(
          context,
          context.tc(
            (s.turn == null || (s.rule?.topTenWrongOnly ?? false))
                ? 'game.top_ten.not_in_mistakes'
                : 'game.top_ten.not_in',
            {'n': math.max(0, before - 1)},
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final ctx = widget.ctx;
    final s = ctx.state;
    final me = s.me ?? const GameMe();
    final turn = s.turn;
    final myTurn = turn == null || turn.team == s.player(ctx.myId)?.team;
    final left = _triesLeft(s);
    final total = turn?.attempts ?? 10;
    final labelKey = !myTurn
        ? 'game.top_ten.not_your_turn'
        : (turn == null && me.wrong >= 3)
        ? 'game.top_ten.no_mistakes'
        : left == 0
        ? 'game.top_ten.no_tries'
        : 'game.top_ten.hint_field';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (turn != null)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.xs),
            child: _TurnLine(ctx: ctx, team: turn.team, mine: myTurn),
          ),
        AnimatedBuilder(
          animation: _shake,
          builder: (_, child) => Transform.translate(
            offset: Offset(
              math.sin(_shake.value * math.pi * 5) * 8 * (1 - _shake.value),
              0,
            ),
            child: child,
          ),
          child: AnswerField(
            sendIcon: Icons.send_rounded,
            enabled: !me.finished && myTurn && left > 0 && ctx.canAnswer,
            label: context.t(labelKey),
            labelKey: labelKey,
            onSend: _send,
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        if (turn != null)
          _Tries(
            left: left,
            total: total,
            team: true,
            mistakes: s.rule?.topTenWrongOnly ?? false,
          )
        else
          Wrap(
            alignment: WrapAlignment.center,
            spacing: AppSpacing.md,
            runSpacing: AppSpacing.xs,
            children: [
              _Tries(left: left, total: 10, team: false),
              _Tries(
                left: math.max(0, 3 - me.wrong),
                total: 3,
                team: false,
                mistakes: true,
              ),
            ],
          ),
        const SizedBox(height: AppSpacing.sm),
        SignBoard(ctx: ctx),
      ],
    );
  }
}

/// «دور الصقور» with the team's colour (teams take turns).
class _TurnLine extends StatelessWidget {
  const _TurnLine({required this.ctx, required this.team, required this.mine});

  final PhaseContext ctx;
  final int team;
  final bool mine;

  @override
  Widget build(BuildContext context) {
    final (name, color) = ctx.team(context, team);
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: AppSpacing.xs + 2),
        Flexible(
          child: TintText(
            mine
                ? context.tc('game.turn.yours')
                : context.tc('game.top_ten.turn_other', {'team': name}),
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.labelLarge
                ?.copyWith(color: context.palette.title),
          ),
        ),
      ],
    );
  }
}

/// «محاولاتك» and a dot for each try; a used one fades.
class _Tries extends StatelessWidget {
  const _Tries({
    required this.left,
    required this.total,
    required this.team,
    this.mistakes = false,
  });

  /// The dots are mistakes left, not tries.
  final bool mistakes;

  /// More tries than this are shown as a number.
  static const _maxDots = 12;

  final int left;
  final int total;
  final bool team;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final style = Theme.of(context).textTheme.labelMedium
        ?.copyWith(color: p.sub);
    return Semantics(
      label: context.t('game.top_ten.tries_semantics', {
        'left': left,
        'total': total,
      }),
      child: Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: AppSpacing.xs + 2,
        children: [
          TintText(
            context.tc(
              mistakes
                  ? (team
                        ? 'game.top_ten.team_mistakes'
                        : 'game.top_ten.mistakes')
                  : (team ? 'game.top_ten.team_tries' : 'game.top_ten.tries'),
            ),
            style: style,
          ),
          if (total > _maxDots)
            TintText('$left', style: style)
          else
            for (var i = 0; i < total; i++)
              AnimatedContainer(
                key: ValueKey('try$i'),
                duration: Motion.of(context, Motion.fast),
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: i < left
                      ? p.title
                      : Colors.white.withValues(alpha: .18),
                ),
              ),
        ],
      ),
    );
  }
}

/// How many answers are out: distinct places found by anyone I can see.
int topTenFound(GameState s) => {
  for (final f in s.locked) f.position,
  for (final f in s.me?.found ?? const <FoundAnswer>[]) f.position,
  for (final p in s.reveal?.players ?? const <RevealPlayer>[]) ...p.found,
}.length;

int topTenCount(GameState s) {
  final answers = s.reveal?.answers.length ?? 0;
  if (answers > 0) return answers;
  final n = s.question?.answerCount ?? 0;
  return n > 0 ? n : 10;
}

/// «3 من 10» inside the timer's ring.
class FoundRing extends StatelessWidget {
  const FoundRing({
    super.key,
    required this.state,
    required this.now,
    this.start,
    this.end,
  });

  final GameState state;
  final DateTime now;
  final DateTime? start;
  final DateTime? end;

  @override
  Widget build(BuildContext context) => TimerRing(
    number: topTenFound(state),
    caption: context.tc('game.top_ten.of', {'n': topTenCount(state)}),
    warnSeconds: TimerRing.longWarnSeconds,
    start: start,
    end: end,
    now: now,
  );
}

/// What one sign shows once it is open.
class _SignData {
  const _SignData({
    required this.text,
    this.mine = false,
    this.who,
    this.whoId,
  });

  final String text;
  final bool mine;
  final String? who;
  final String? whoId;

  bool get found => mine || who != null;
}

/// The ten signs in two columns (1–5 on the start side, 6–10 after). A sign
/// flips over like a street sign when it is found: mine gold, others in the
/// mode's colour. On the reveal the unfound ones flip muted.
class SignBoard extends StatelessWidget {
  const SignBoard({super.key, required this.ctx});

  final PhaseContext ctx;

  _SignData? _data(BuildContext context, int at) {
    final s = ctx.state;
    final mine = s.me?.found.where((f) => f.position == at).firstOrNull;
    final lock = s.locked.where((f) => f.position == at).firstOrNull;
    final reveal = s.reveal;
    final isMine =
        mine != null && (lock?.userId == null || lock?.userId == ctx.myId);
    final text =
        mine?.text ??
        lock?.text ??
        reveal?.answers.where((a) => a.position == at).firstOrNull?.text;

    if (reveal != null) {
      final finders = [
        for (final p in reveal.players)
          if (p.found.contains(at)) p,
      ];
      final iFound = isMine || finders.any((p) => p.userId == ctx.myId);
      final others = finders.where((p) => p.userId != ctx.myId).toList();
      final who = [
        if (iFound) context.tc('game.you'),
        for (final p in others) p.name,
      ];
      return _SignData(
        text: text ?? '',
        mine: iFound,
        who: who.isEmpty ? lock?.name : who.join('، '),
        whoId: iFound ? ctx.myId : others.firstOrNull?.userId ?? lock?.userId,
      );
    }
    if (isMine) {
      return _SignData(
        text: text ?? '',
        mine: true,
        who: context.tc('game.you'),
        whoId: ctx.myId,
      );
    }
    if (lock != null) {
      return _SignData(
        // The live reveal is off: only «taken».
        text: text ?? context.tc('game.top_ten.taken'),
        who: lock.name ?? '',
        whoId: lock.userId,
      );
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final s = ctx.state;
    final count = topTenCount(s);
    // On the board the tile's value counts, not the place.
    final points = s.side == null && s.board == null
        ? s.rule?.rankPointsFor(teams: s.teams) ?? const <int>[]
        : const <int>[];
    final half = (count / 2).ceil();

    Widget column(int from, int to) => Column(
      children: [
        for (var at = from; at <= to; at++)
          Enter(
            index: at - 1,
            child: Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.xs + 2),
              child: _Sign(
                key: ValueKey('sign$at'),
                ctx: ctx,
                number: at,
                points: at <= points.length ? points[at - 1] : null,
                data: _data(context, at),
                atEnd: s.reveal != null,
              ),
            ),
          ),
      ],
    );

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: column(1, half)),
        const SizedBox(width: AppSpacing.sm),
        Expanded(child: column(half + 1, count)),
      ],
    );
  }
}

class _Sign extends StatefulWidget {
  const _Sign({
    super.key,
    required this.ctx,
    required this.number,
    required this.points,
    required this.data,
    required this.atEnd,
  });

  static const height = 54.0;

  final PhaseContext ctx;
  final int number;
  final int? points;

  /// null = still closed.
  final _SignData? data;

  /// The reveal: what nobody found turns over now, one after another.
  final bool atEnd;

  @override
  State<_Sign> createState() => _SignState();
}

class _SignState extends State<_Sign> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this);
  bool _ready = false;
  double _wait = 0;

  void _flip({int step = 0}) {
    final wait = Motion.stagger.inMilliseconds * step;
    final flip = Motion.verySlow.inMilliseconds + 200;
    _wait = wait / (wait + flip);
    _c.duration = Duration(milliseconds: wait + flip);
    _c.forward(from: 0).ignore();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_ready) return;
    _ready = true;
    final d = widget.data;
    if (d == null) return;
    if (widget.atEnd && !d.found && !Motion.reduced(context)) {
      _flip(step: math.min(widget.number, 7));
    } else {
      // Already open when the screen appeared.
      _c.value = 1;
    }
  }

  @override
  void didUpdateWidget(_Sign old) {
    super.didUpdateWidget(old);
    final was = old.data != null;
    final open = widget.data != null;
    if (was == open) return;
    if (!open) {
      _c.value = 0;
    } else if (Motion.reduced(context)) {
      _c.value = 1;
    } else {
      _flip();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final data = widget.data;
    final height = MediaQuery.textScalerOf(context).scale(_Sign.height);
    return SizedBox(
      height: height,
      width: double.infinity,
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          final t = ((_c.value - _wait) / (1 - _wait)).clamp(0.0, 1.0);
          final angle = Curves.easeOutBack.transform(t) * math.pi;
          final open = data != null && angle >= math.pi / 2;
          return Transform(
            alignment: Alignment.center,
            transform: Matrix4.identity()
              ..setEntry(3, 2, .0016)
              ..rotateX(open ? angle - math.pi : angle),
            child: open ? _front(context, data) : _closed(context),
          );
        },
      ),
    );
  }

  Widget _number(BuildContext context, Color bg, Color fg) => Container(
    width: 28,
    height: 28,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: bg,
      borderRadius: BorderRadius.circular(AppRadius.sm + 1),
    ),
    child: FittedBox(
      fit: BoxFit.scaleDown,
      child: TintText(
        '${widget.number}',
        style: Theme.of(context).textTheme.titleSmall?.copyWith(color: fg),
      ),
    ),
  );

  Widget _closed(BuildContext context) {
    final theme = Theme.of(context);
    final faint = Colors.white.withValues(alpha: .55);
    return Semantics(
      label: context.t('game.top_ten.hidden', {'n': widget.number}),
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: .07),
          borderRadius: BorderRadius.circular(AppRadius.lg),
          border: Border.all(color: Colors.white.withValues(alpha: .2)),
        ),
        child: Row(
          children: [
            _number(context, Colors.white.withValues(alpha: .1), Colors.white),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: TintText(
                '؟',
                style: theme.textTheme.titleMedium?.copyWith(color: faint),
              ),
            ),
            if (widget.points != null)
              TintText(
                '${widget.points}',
                style: theme.textTheme.labelMedium?.copyWith(color: faint),
              ),
          ],
        ),
      ),
    );
  }

  Widget _front(BuildContext context, _SignData d) {
    final theme = Theme.of(context);
    final p = context.palette;
    final (main, light) = widget.ctx.colors(context);
    final fill = !d.found
        ? Colors.white.withValues(alpha: .05)
        : d.mine
        ? p.gold
        : main;
    final fg = !d.found
        ? Colors.white.withValues(alpha: .7)
        : d.mine
        ? p.ink
        : Colors.white;
    final top = !d.found
        ? fill
        : Color.lerp(fill, Colors.white, d.mine ? .4 : .18)!;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: [top, fill]),
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(
          color: !d.found
              ? Colors.white.withValues(alpha: .15)
              : d.mine
              ? p.gold
              : light,
        ),
      ),
      child: Row(
        children: [
          _number(
            context,
            !d.found ? Colors.white.withValues(alpha: .1) : fg,
            !d.found ? Colors.white : fill,
          ),
          const SizedBox(width: AppSpacing.xs + 2),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TintText(
                  d.text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: fg,
                    height: 1.3,
                  ),
                ),
                Row(
                  children: [
                    if (d.found && d.whoId != null) ...[
                      QuizBot(look: widget.ctx.botOf(d.whoId!), size: 16),
                      const SizedBox(width: 3),
                    ],
                    Flexible(
                      child: TintText(
                        d.found
                            ? d.who ?? ''
                            : context.tc('game.top_ten.nobody'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: fg,
                          height: 1.2,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (widget.points != null)
            Directionality(
              textDirection: TextDirection.ltr,
              child: TintText(
                d.found ? '+${widget.points}' : '${widget.points}',
                style: theme.textTheme.labelMedium?.copyWith(color: fg),
              ),
            ),
        ],
      ),
    );
  }
}
