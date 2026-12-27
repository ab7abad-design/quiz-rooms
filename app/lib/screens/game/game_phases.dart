import 'package:brand/brand.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/app_state.dart';
import '../../core/texts.dart';
import '../../models/game.dart';
import '../../models/models.dart';
import '../../ui/look.dart';
import '../../ui/motion.dart';
import '../../ui/pill_button.dart';
import '../../ui/quiz_bot.dart';
import '../../ui/soft_card.dart';
import '../../ui/tint_text.dart';
import 'board_phase.dart';
import 'game_inputs.dart';
import 'game_look.dart';
import 'game_widgets.dart';
import 'sliding_puzzle.dart';
import 'top_ten.dart';
import 'winner.dart';

Widget phaseBody(PhaseContext ctx) => switch (ctx.state.phase) {
  GamePhase.intro => IntroPhase(ctx: ctx),
  GamePhase.transition => TransitionPhase(ctx: ctx),
  GamePhase.rule => RulePhase(ctx: ctx),
  GamePhase.question => QuestionPhase(ctx: ctx),
  GamePhase.bluffPick => BluffPickPhase(ctx: ctx),
  GamePhase.reveal => RevealPhase(ctx: ctx),
  GamePhase.results => ResultsPhase(ctx: ctx),
  GamePhase.finished => WinnerPhase(ctx: ctx),
  GamePhase.board => BoardPhase(ctx: ctx),
  GamePhase.unknown => const Center(child: CircularProgressIndicator()),
};

const _pad = EdgeInsets.all(AppSpacing.lg);
const _gap = SizedBox(height: AppSpacing.lg);

Duration _anim(BuildContext context, int ms) =>
    MediaQuery.disableAnimationsOf(context)
    // Not zero: AnimatedSize breaks on a zero duration.
    ? const Duration(milliseconds: 1)
    : Duration(milliseconds: ms);

/// A phase's scrolling part with the players row pinned under it.
class _WithPlayers extends StatelessWidget {
  const _WithPlayers({required this.players, required this.child});

  /// Less room than this means the keyboard is up.
  static const _minHeight = 300.0;

  final Widget players;
  final Widget child;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) => Column(
      children: [
        // Always the first child, so a text field keeps what was typed.
        Expanded(child: child),
        if (box.maxHeight >= _minHeight) players,
      ],
    ),
  );
}

// --- Before the first question ------------------------------------------------

class IntroPhase extends StatelessWidget {
  const IntroPhase({super.key, required this.ctx});

  final PhaseContext ctx;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return _WithPlayers(
      players: PlayersStrip(
        ctx: ctx,
        showReady: true,
        showPoints: false,
        compact: true,
      ),
      child: ListView(
        padding: _pad,
        children: [
          BotFrame(
            color: ctx.colors(context).$1,
            child: Column(
              children: [
                Icon(Icons.lightbulb_rounded, size: 44),
                const SizedBox(height: AppSpacing.sm),
                TintText(
                  context.tc('game.intro.title'),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.headlineSmall?.copyWith(
                    color: context.palette.ink,
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                TintText(
                  context.tc(
                    ctx.state.board != null
                        ? (_passes(ctx.state)
                              ? 'game.intro.body_board_pass'
                              : 'game.intro.body_board')
                        : ctx.modeKey == 'picture_puzzle'
                        ? 'game.intro.body_puzzle'
                        : ctx.formatKey == 'top_ten'
                        ? 'game.intro.body_top_ten'
                        : ctx.formatKey != null
                        ? 'game.intro.body_format'
                        : 'game.intro.body',
                  ),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    color: context.palette.ink,
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                TintText(
                  context.tc(
                    ctx.state.board != null
                        ? 'game.intro.cells'
                        : 'game.intro.rounds',
                    {'n': ctx.state.totalRounds},
                  ),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: context.palette.ink,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// A question passes between exactly two teams.
  static bool _passes(GameState s) =>
      s.teams && {for (final p in s.players) ?p.team}.length == 2;
}

/// «استعد» 3-2-1, «الجولة x من y», «الجولة الأخيرة»: shown one after the
/// other, timed from the phase start (server time).
class TransitionPhase extends StatelessWidget {
  const TransitionPhase({super.key, required this.ctx});

  final PhaseContext ctx;

  @override
  Widget build(BuildContext context) {
    final s = ctx.state;
    final theme = Theme.of(context);
    final started = s.phaseStartedAt ?? ctx.now();
    var elapsed = ctx.now().difference(started);
    TransitionScreen? current;
    var remaining = Duration.zero;
    for (final t in s.transitions) {
      if (elapsed < t.duration) {
        current = t;
        remaining = t.duration - elapsed;
        break;
      }
      elapsed -= t.duration;
    }
    current ??= s.transitions.isEmpty ? null : s.transitions.last;
    final params = {'current': s.round, 'total': s.totalRounds};
    final text = current == null
        ? context.tc('game.round', params)
        : context.tc(current.textKey, params);
    final count = current?.animation == 'countdown'
        ? (remaining.inMilliseconds / 1000).ceil().clamp(1, 9)
        : null;

    return Center(
      child: AnimatedSwitcher(
        duration: _anim(context, 250),
        transitionBuilder: (child, a) => ScaleTransition(
          scale: CurvedAnimation(parent: a, curve: Motion.bounce),
          child: FadeTransition(opacity: a, child: child),
        ),
        child: Column(
          key: ValueKey('${current?.key}$count'),
          mainAxisSize: MainAxisSize.min,
          children: [
            if (count != null)
              Container(
                width: 120,
                height: 120,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: ctx.colors(context).$1,
                ),
                child: Directionality(
                  textDirection: TextDirection.ltr,
                  child: TintText(
                    '$count',
                    style: theme.textTheme.displayLarge?.copyWith(
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            Padding(
              padding: _pad,
              child: TintText(
                text,
                textAlign: TextAlign.center,
                style: theme.textTheme.headlineMedium,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// --- Rule card and lifelines ---------------------------------------------------

/// The round card shaped like the bot without a face: category, format,
/// how to play and how points are won; under it, this round's lifelines
/// (locked once the player is ready).
class RulePhase extends StatelessWidget {
  const RulePhase({super.key, required this.ctx});

  final PhaseContext ctx;

  @override
  Widget build(BuildContext context) {
    final s = ctx.state;
    final rule = s.rule;
    final theme = Theme.of(context);
    final ink = context.palette.ink;
    if (rule == null) return const Center(child: CircularProgressIndicator());
    final opens = s.lifelineOpensAt;
    final lifelinesOpen = opens == null || !ctx.now().isBefore(opens);
    final (main, _) = ctx.colors(context);

    Widget chip(IconData icon, String text) => Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm + 2,
        vertical: 4,
      ),
      decoration: ShapeDecoration(
        shape: const StadiumBorder(),
        color: main.withValues(alpha: .14),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: main),
          const SizedBox(width: 4),
          Flexible(
            child: TintText(
              text,
              style: theme.textTheme.labelMedium?.copyWith(color: ink),
            ),
          ),
        ],
      ),
    );

    return _WithPlayers(
      players: PlayersStrip(
        ctx: ctx,
        showReady: true,
        showPoints: false,
        compact: true,
      ),
      child: ListView(
        padding: _pad,
        children: [
          if (s.side != null) ...[
            SideLine(ctx: ctx),
            const SizedBox(height: AppSpacing.xs),
          ],
          TweenAnimationBuilder<double>(
            tween: Tween(begin: Motion.reduced(context) ? 1 : 0.85, end: 1),
            duration: _anim(context, 400),
            curve: Motion.bounce,
            builder: (context, v, child) =>
                Transform.scale(scale: v, child: child),
            child: BotFrame(
              color: main,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: AppSpacing.xs,
                    runSpacing: AppSpacing.xs,
                    children: [
                      if (rule.categoryName.isNotEmpty)
                        chip(Icons.category_rounded, rule.categoryName),
                      if (ctx.questionTimeMs != null)
                        chip(
                          Icons.timer_rounded,
                          context.tc('game.rule.seconds', {
                            'n': ctx.questionTimeMs! ~/ 1000,
                          }),
                        ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Center(
                    child: IconTile(
                      icon: formatIcon(rule.formatKey),
                      color: main,
                      size: 42,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  TintText(
                    rule.formatName,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleLarge?.copyWith(color: ink),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  TintText(
                    context.tc(
                      rule.formatKey == 'top_ten' &&
                              rule.teamAttempts != null &&
                              rule.topTenWrongOnly
                          ? 'game.format.top_ten.how_teams_mistakes'
                          : rule.formatKey == 'top_ten' &&
                                rule.teamAttempts != null
                          ? 'game.format.top_ten.how_teams'
                          : rule.formatKey == 'top_ten' &&
                                rule.topTenWrongOnly
                          ? 'game.format.top_ten.how_mistakes'
                          : rule.formatKey == 'top_ten' &&
                                rule.topTenAttempts == 1
                          ? 'game.format.top_ten.how_one'
                          : 'game.format.${rule.formatKey}.how',
                      {'attempts': rule.teamAttempts ?? rule.topTenAttempts},
                    ),
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyLarge?.copyWith(color: ink),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  _RuleLine(
                    icon: rule.scoringKey == 'speed'
                        ? Icons.bolt_rounded
                        : Icons.check_circle_rounded,
                    name: rule.scoringName,
                    how: context.tc('game.scoring.${rule.scoringKey}.how'),
                  ),
                  for (final a in rule.addons)
                    _RuleLine(
                      icon: a.key == 'memory'
                          ? Icons.visibility_rounded
                          : Icons.flag_rounded,
                      name: a.name,
                      how: context.tc(
                        a.key == 'first_correct' && rule.formatKey == 'top_ten'
                            ? 'game.addon.first_correct.top_ten'
                            : 'game.addon.${a.key}.how',
                      ),
                    ),
                ],
              ),
            ),
          ),
          if ((s.side == null || ctx.canAnswer) &&
              lifelinesOpen &&
              (s.myLifeline != null ||
                  s.lifelines.isNotEmpty ||
                  (s.lifelinesOff.isNotEmpty && s.lifelineUsesLeft != 0))) ...[
            const SizedBox(height: AppSpacing.md),
            _LifelineBox(ctx: ctx, onPick: (l) => _pick(context, l)),
          ],
        ],
      ),
    );
  }

  Future<void> _pick(BuildContext context, LifelineOption l) async {
    String? target;
    if (l.needsTarget) {
      final me = ctx.state.player(ctx.myId);
      final others = [
        for (final p in ctx.state.players)
          if (p.userId != ctx.myId && (!ctx.state.teams || p.team != me?.team))
            p,
      ];
      target = await showModalBottomSheet<String>(
        context: context,
        builder: (sheet) => SafeArea(
          child: ListView(
            shrinkWrap: true,
            children: [
              ListTile(
                title: TintText(context.tc('game.lifeline.pick_target')),
              ),
              for (final p in others)
                ListTile(
                  leading: SizedBox.square(
                    dimension: 36,
                    child: QuizBot(look: ctx.botOf(p.userId)),
                  ),
                  title: TintText(p.name),
                  onTap: () => Navigator.pop(sheet, p.userId),
                ),
            ],
          ),
        ),
      );
      if (target == null) return;
    }
    await ctx.onLifeline(l.key, target);
  }
}

/// This round's lifelines: «اختياري · باقي N». Unsuitable ones are dimmed;
/// all lock once the player is ready (the server refuses them too).
class _LifelineBox extends StatelessWidget {
  const _LifelineBox({required this.ctx, required this.onPick});

  final PhaseContext ctx;
  final void Function(LifelineOption) onPick;

  @override
  Widget build(BuildContext context) {
    final s = ctx.state;
    final theme = Theme.of(context);
    final p = context.palette;
    final chosen = s.myLifeline;
    final all = [...s.lifelines, ...s.lifelinesOff];
    if (chosen != null) {
      // The chosen one comes first (the server lists it as used by now).
      final at = all.indexWhere((l) => l.key == chosen);
      if (at > 0) all.insert(0, all.removeAt(at));
    }
    final left = s.lifelineUsesLeft;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: p.bg1.withValues(alpha: .85),
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: Colors.white.withValues(alpha: .1)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              TintText(
                context.tc(
                  chosen != null ? 'game.lifeline.chosen' : 'game.lifeline.box',
                ),
                style: theme.textTheme.titleSmall,
              ),
              TintText(
                left == null
                    ? context.tc('game.lifeline.box_optional')
                    : context.tc('game.lifeline.box_left', {'n': left}),
                style: theme.textTheme.labelSmall?.copyWith(color: p.sub),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final l in all)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(
                      end: AppSpacing.sm,
                    ),
                    child: _LifelineTile(
                      option: l,
                      chosen: chosen == l.key,
                      color: ctx.colors(context).$1,
                      open:
                          chosen == null &&
                          !s.iAmReady &&
                          s.lifelines.contains(l) &&
                          l.usesLeft > 0,
                      onTap: () {
                        if (chosen != null) return;
                        if (s.iAmReady) {
                          gameNote(context, context.tc('game.lifeline.locked'));
                        } else if (!s.lifelines.contains(l) ||
                            l.usesLeft <= 0) {
                          gameNote(
                            context,
                            context.tc('game.lifeline.unfit', {'name': l.name}),
                          );
                        } else {
                          onPick(l);
                        }
                      },
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// One lifeline: its icon and name. The chosen one is white; those that
/// cannot be picked now are dimmed.
class _LifelineTile extends StatelessWidget {
  const _LifelineTile({
    required this.option,
    required this.chosen,
    required this.color,
    required this.open,
    required this.onTap,
  });

  final LifelineOption option;
  final bool chosen;
  final Color color;
  final bool open;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ink = context.palette.ink;
    return Tooltip(
      message: option.description,
      child: Semantics(
        button: true,
        enabled: open,
        selected: chosen,
        child: Pressable(
          onTap: onTap,
          child: AnimatedOpacity(
            duration: Motion.of(context, Motion.fast),
            opacity: open || chosen ? 1 : .4,
            child: AnimatedContainer(
              duration: Motion.of(context, Motion.fast),
              width: 88,
              constraints: const BoxConstraints(minHeight: 64),
              padding: const EdgeInsets.all(AppSpacing.sm),
              decoration: BoxDecoration(
                color: chosen
                    ? Colors.white
                    : Colors.white.withValues(alpha: .08),
                borderRadius: BorderRadius.circular(AppRadius.lg),
                border: Border.all(
                  color: chosen ? color : Colors.white.withValues(alpha: .12),
                  width: 2,
                ),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    lifelineIcon(option.key),
                    color: chosen ? color : Colors.white,
                    size: 22,
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  TintText(
                    option.name,
                    maxLines: 2,
                    textAlign: TextAlign.center,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: chosen ? ink : Colors.white,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RuleLine extends StatelessWidget {
  const _RuleLine({required this.icon, required this.name, required this.how});

  final IconData icon;
  final String name;
  final String how;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ink = context.palette.ink;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: name,
                    style: theme.textTheme.titleSmall?.copyWith(color: ink),
                  ),
                  ...tintSpans(' — $how'),
                ],
              ),
              style: theme.textTheme.bodyMedium?.copyWith(color: ink),
            ),
          ),
        ],
      ),
    );
  }
}

// --- The question ---------------------------------------------------------------

class QuestionPhase extends StatelessWidget {
  const QuestionPhase({super.key, required this.ctx});

  final PhaseContext ctx;

  @override
  Widget build(BuildContext context) {
    final s = ctx.state;
    final q = s.question;
    final me = s.me ?? const GameMe();
    final rule = s.rule;
    final theme = Theme.of(context);
    if (q == null || rule == null) {
      return const Center(child: CircularProgressIndicator());
    }
    final now = ctx.now();
    final (main, _) = ctx.colors(context);

    // «الذاكرة»: the content shows first, then disappears.
    if (q.memory && q.opensAt != null && now.isBefore(q.opensAt!)) {
      return ListView(
        padding: _pad,
        children: [
          TintText(
            context.tc('game.question.memorize'),
            textAlign: TextAlign.center,
            style: theme.textTheme.headlineSmall,
          ),
          _gap,
          if (q.media != null)
            QuestionMediaView(media: q.media!, url: ctx.mediaUrl),
        ],
      );
    }

    // Sliding puzzle preview before scrambling starts.
    if (rule.formatKey == 'sliding_puzzle' &&
        q.puzzle != null &&
        q.opensAt != null &&
        now.isBefore(q.opensAt!)) {
      final pz = q.puzzle!;
      final (mMain, mLight) = ctx.colors(context);
      final url = ctx.puzzleImageUrl?.call(pz.path) ?? '';
      return ListView(
        padding: _pad,
        children: [
          TintText(
            context.tc('game.puzzle.preview_title'),
            textAlign: TextAlign.center,
            style: theme.textTheme.headlineSmall,
          ),
          if (pz.title.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.xs),
            TintText(
              pz.title,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium?.copyWith(
                color: context.palette.title,
              ),
            ),
          ],
          _gap,
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 360),
              child: AspectRatio(
                aspectRatio: 1,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(AppRadius.card),
                  child: PuzzleFullImage(
                    url: url,
                    title: pz.title,
                    accent: mMain,
                    light: mLight,
                  ),
                ),
              ),
            ),
          ),
        ],
      );
    }

    final frozen = me.frozenUntil != null && now.isBefore(me.frozenUntil!);
    final answered = s.players.where((p) => p.answered).length;
    final verdictHidden =
        !ctx.showsVerdict &&
        const ['mcq', 'typed'].contains(rule.formatKey) &&
        const ['correct', 'wrong'].contains(ctx.outcome?.result);
    final line = verdictHidden ? null : outcomeLine(context, ctx.outcome);
    final reading = q.opensAt != null && now.isBefore(q.opensAt!);

    final topTen = rule.formatKey == 'top_ten';
    final isPuzzle = rule.formatKey == 'sliding_puzzle';
    final board = s.board;
    final answerArea = Column(
      key: const ValueKey('answer'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (rule.formatKey == 'bluff' && !me.finished) ...[
          TintText(
            context.tc(
              me.wroteCorrect ? 'game.bluff.write_fake' : 'game.bluff.write',
            ),
            textAlign: TextAlign.center,
            style: theme.textTheme.titleMedium?.copyWith(
              color: context.palette.title,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
        ],
        // Top ten and sliding puzzle speak through their own widgets.
        if (line != null && !topTen && !isPuzzle) ...[
          line,
          const SizedBox(height: AppSpacing.md),
        ],
        if (frozen)
          FeedbackLine(
            kind: 'bad',
            text: context.tc('game.question.frozen', {
              's': ctx.left(me.frozenUntil).inSeconds + 1,
            }),
          )
        else
          switch (rule.formatKey) {
            'mcq' => ChoiceInput(ctx: ctx),
            'top_ten' => TopTenInput(ctx: ctx),
            'order' => OrderInput(ctx: ctx),
            'bluff' => BluffWriteInput(ctx: ctx),
            'sliding_puzzle' => SlidingPuzzleInput(ctx: ctx),
            _ => TypedInput(ctx: ctx),
          },
        // By turns there is no «2 من 4 أجابوا».
        if (board == null && s.turn == null) ...[
          SizedBox(height: topTen ? AppSpacing.xs : AppSpacing.md),
          WaitingLine(
            done: me.finished,
            answered: answered,
            total: s.players.length,
          ),
        ],
      ],
    );

    final start = reading ? null : (q.opensAt ?? s.phaseStartedAt);
    final end = reading ? null : q.deadline;
    final list = ListView(
      shrinkWrap: board != null,
      padding: board != null
          ? EdgeInsets.zero
          : topTen
          ? const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.xs,
              AppSpacing.lg,
              AppSpacing.sm,
            )
          : _pad,
      children: [
        _questionPanel(
          context,
          ctx,
          color: main,
          start: start,
          end: end,
          child: q.media != null && !q.memory
              ? QuestionMediaView(media: q.media!, url: ctx.mediaUrl)
              : null,
        ),
        SizedBox(height: topTen ? AppSpacing.sm : AppSpacing.md),
        Padding(
          padding: board != null
              ? const EdgeInsets.fromLTRB(
                  AppSpacing.md,
                  0,
                  AppSpacing.md,
                  AppSpacing.md,
                )
              : EdgeInsets.zero,
          child: AnimatedSize(
            duration: _anim(context, 350),
            curve: Motion.smoothOut,
            alignment: AlignmentDirectional.topCenter,
            child: AnimatedSwitcher(
              duration: _anim(context, 350),
              child: reading
                  ? const SizedBox(
                      key: ValueKey('reading'),
                      width: double.infinity,
                    )
                  : answerArea,
            ),
          ),
        ),
      ],
    );
    return _WithPlayers(
      players: PlayersStrip(ctx: ctx, compact: topTen || board != null),
      child: board == null ? list : _BoardSheet(ctx: ctx, child: list),
    );
  }
}

/// The board's question: a sheet that pops up over the dimmed board.
class _BoardSheet extends StatelessWidget {
  const _BoardSheet({required this.ctx, required this.child});

  final PhaseContext ctx;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Stack(
      children: [
        Positioned.fill(
          child: ExcludeSemantics(
            child: IgnorePointer(
              child: SingleChildScrollView(
                primary: false,
                physics: const NeverScrollableScrollPhysics(),
                padding: const EdgeInsets.all(AppSpacing.md),
                child: BoardGrid(ctx: ctx, still: true),
              ),
            ),
          ),
        ),
        Positioned.fill(child: ColoredBox(color: p.bg2.withValues(alpha: .72))),
        Positioned.fill(
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: Motion.reduced(context) ? 1 : 0, end: 1),
            duration: _anim(context, 450),
            builder: (_, v, child) => Transform.translate(
              offset: Offset(0, 48 * (1 - Motion.smoothOut.transform(v))),
              child: Transform.scale(
                scale: .6 + .4 * Motion.bounce.transform(v),
                child: Opacity(opacity: v, child: child),
              ),
            ),
            child: Center(
              child: Container(
                margin: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                  vertical: AppSpacing.sm,
                ),
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  color: p.bg2,
                  borderRadius: BorderRadius.circular(AppRadius.sheet),
                ),
                child: child,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// The question panel of both question stages: round and my points, the
/// chips, the lifeline in use, and the ring.
Widget _questionPanel(
  BuildContext context,
  PhaseContext ctx, {
  required Color color,
  required DateTime? start,
  required DateTime? end,
  Widget? child,
}) {
  final s = ctx.state;
  final theme = Theme.of(context);
  final hud = theme.textTheme.labelLarge?.copyWith(color: Colors.white);
  final points = s.standings
      .where((x) => x.userId == ctx.myId)
      .firstOrNull
      ?.points;
  final used = s.me?.lifeline;
  final usedName = [
    for (final m in context.app.config?.modes ?? const <GameModeInfo>[])
      for (final l in m.lifelines)
        if (l.key == used) l.name,
  ].firstOrNull;
  final topTen = s.rule?.formatKey == 'top_ten';
  final board = s.board != null;
  final secondsLeft = start == null || end == null
      ? null
      : (ctx.left(end).inMilliseconds / 1000).ceil();
  return Enter(
    index: 0,
    offset: const Offset(0, -24),
    child: QuestionPanel(
      color: color,
      compact: topTen,
      prompt: s.question?.prompt ?? '',
      badge: board && s.side?.points != null
          ? context.tc('game.board.value', {'n': s.side!.points})
          : null,
      sub: board
          ? SideLine(
              ctx: ctx,
              style: theme.textTheme.labelLarge?.copyWith(color: Colors.white),
            )
          : null,
      corner: topTen && secondsLeft != null
          ? TintText(
              context.tc('game.question.seconds_short', {'n': secondsLeft}),
              style: theme.textTheme.labelLarge?.copyWith(
                color: secondsLeft <= TimerRing.longWarnSeconds
                    ? theme.colorScheme.error
                    : context.palette.title,
              ),
            )
          : null,
      hudStart: board
          ? null
          : topTen
          ? TintText(
              context.tc('game.top_ten.hud', {
                'category': s.rule?.categoryName ?? '',
                'current': s.round,
                'total': s.totalRounds,
              }),
              style: theme.textTheme.labelMedium?.copyWith(color: Colors.white),
            )
          : TintText(
              context.tc('game.round', {
                'current': s.round,
                'total': s.totalRounds,
              }),
              style: hud,
            ),
      hudEnd: board || points == null
          ? null
          : TintText(context.tc('game.hud.points', {'n': points}), style: hud),
      chips: [
        if (board || !topTen)
          (Icons.category_rounded, s.rule?.categoryName ?? ''),
        if (!board && !topTen)
          (formatIcon(s.rule?.formatKey ?? ''), s.rule?.formatName ?? ''),
      ],
      note: s.me?.hint != null
          ? (lifelineIcon('hint'), hintText(context, s.me!.hint!))
          : used == null || usedName == null
          ? null
          : (
              lifelineIcon(used),
              context.tc('game.lifeline.used', {'name': usedName}),
            ),
      edge: topTen
          ? FoundRing(state: s, start: start, end: end, now: ctx.now())
          : TimerRing(
              number: s.round,
              secondsOnly: board,
              start: start,
              end: end,
              now: ctx.now(),
            ),
      child: child,
    ),
  );
}

/// «2 من 4 أجابوا», then (pulsing) «بانتظار باقي اللاعبين».
class WaitingLine extends StatelessWidget {
  const WaitingLine({
    super.key,
    required this.done,
    required this.answered,
    required this.total,
  });

  final bool done;
  final int answered;
  final int total;

  @override
  Widget build(BuildContext context) {
    final text = TintText(
      context.tc(
        done ? 'game.question.waiting_rest' : 'game.question.answered_count',
        {'n': answered, 'm': total},
      ),
      textAlign: TextAlign.center,
      style: Theme.of(context).textTheme.bodyMedium
          ?.copyWith(color: context.palette.sub, fontWeight: FontWeight.w600),
    );
    return done && !Motion.reduced(context) ? Pulse(child: text) : text;
  }
}

String hintText(BuildContext context, Map<String, dynamic> hint) =>
    switch (hint['kind']) {
      'first_letter' => context.tc('game.hint.first_letter', {
        'text': hint['text'],
      }),
      'item' => context.tc('game.hint.item', {
        'text': hint['text'],
        'position': hint['position'],
      }),
      'answer' => context.tc('game.hint.answer', {
        'text': hint['text'],
        'position': hint['position'],
      }),
      _ => '${hint['text'] ?? ''}',
    };

/// Bluff, stage 2: «أي جواب هو الصحيح؟», the answers in two columns. My
/// own fake («خدعتك») and the removed ones show, and cannot be picked.
class BluffPickPhase extends StatelessWidget {
  const BluffPickPhase({super.key, required this.ctx});

  final PhaseContext ctx;

  @override
  Widget build(BuildContext context) {
    final s = ctx.state;
    final me = s.me ?? const GameMe();
    final (main, _) = ctx.colors(context);
    final answered = s.players.where((x) => x.answered).length;

    Widget tile(int i, PickOption o) => AnswerOption(
      index: i,
      text: o.text,
      picked: me.pick == o.key,
      removed: o.removed,
      tag: o.mine ? context.tc('game.bluff.yours') : null,
      dimmed: o.mine || (me.pick != null && me.pick != o.key),
      onTap: me.pick != null
          ? null
          : o.mine
          ? () => gameNote(context, context.tc('game.bluff.own_tap'))
          : o.removed
          ? () => gameNote(context, context.tc('game.question.removed_tap'))
          : () => ctx.onAnswer(PickAnswer(o.key)),
    );

    return _WithPlayers(
      players: PlayersStrip(ctx: ctx),
      child: ListView(
        padding: _pad,
        children: [
          _questionPanel(
            context,
            ctx,
            color: main,
            start: s.phaseStartedAt,
            end: s.question?.pickDeadline,
          ),
          const SizedBox(height: AppSpacing.md),
          TintText(
            context.tc('game.bluff.pick'),
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleMedium
                ?.copyWith(color: context.palette.title),
          ),
          const SizedBox(height: AppSpacing.md),
          if (me.wroteCorrect)
            FeedbackLine(kind: 'good', text: context.tc('game.bluff.no_pick'))
          else
            for (var i = 0; i < s.pickOptions.length; i += 2)
              Enter(
                index: i ~/ 2,
                child: Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: tile(i, s.pickOptions[i])),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: i + 1 < s.pickOptions.length
                            ? tile(i + 1, s.pickOptions[i + 1])
                            : const SizedBox.shrink(),
                      ),
                    ],
                  ),
                ),
              ),
          const SizedBox(height: AppSpacing.sm),
          WaitingLine(
            done: me.pick != null || me.wroteCorrect,
            answered: answered,
            total: s.players.length,
          ),
        ],
      ),
    );
  }
}

// --- After the question ---------------------------------------------------------

/// The question's panel with the right answer on its edge, my points, then
/// each player's bot (happy or surprised), answer and points.
class RevealPhase extends StatelessWidget {
  const RevealPhase({super.key, required this.ctx});

  final PhaseContext ctx;

  @override
  Widget build(BuildContext context) {
    final s = ctx.state;
    final r = s.reveal;
    final theme = Theme.of(context);
    final p = context.palette;
    final good = theme.extension<BrandExtras>()?.success ?? BrandColors.success;
    final format = s.rule?.formatKey ?? '';
    if (r == null) return const Center(child: CircularProgressIndicator());
    final mine = s.me?.points ?? 0;
    final myOrder = s.me?.order ?? const <String>[];

    final correct = switch (format) {
      'order' => context.tc('game.reveal.correct_order'),
      'bluff' => r.bluff.where((b) => b.correct).firstOrNull?.text,
      'top_ten' => null,
      'sliding_puzzle' => context.tc('game.reveal.puzzle_done'),
      _ => r.answers.where((a) => a.correct).firstOrNull?.text,
    };

    final heading = TintText(
      context.tc('game.reveal.heading', {'n': s.round}),
      style: theme.textTheme.labelLarge,
    );
    // Top ten ends on its board: the unfound signs turn over.
    if (format == 'top_ten') {
      return _WithPlayers(
        players: PlayersStrip(
          ctx: ctx,
          compact: true,
          showReady: true,
          happy: {
            for (final x in r.players)
              if (x.found.isNotEmpty) x.userId,
          },
        ),
        child: ListView(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.lg,
            vertical: AppSpacing.xs,
          ),
          children: [
            QuestionPanel(
              color: ctx.colors(context).$1,
              compact: true,
              prompt: s.question?.prompt ?? '',
              hudStart: heading,
              hudEnd: TintText(
                context.tc('game.reveal.your_points', {'n': mine}),
                style: theme.textTheme.titleMedium?.copyWith(color: p.title),
              ),
              edge: FoundRing(state: s, now: ctx.now()),
            ),
            BoardResult(ctx: ctx),
            const SizedBox(height: AppSpacing.sm),
            SignBoard(ctx: ctx),
          ],
        ),
      );
    }
    // On the board only who had a go has a row.
    final shown = [
      for (final x in r.players)
        if (s.board == null ||
            x.points > 0 ||
            x.correct ||
            x.choice != null ||
            x.inPlace > 0 ||
            (x.text ?? '').isNotEmpty)
          x,
    ];

    return ListView(
      padding: _pad,
      children: [
        QuestionPanel(
          color: ctx.colors(context).$1,
          prompt: s.question?.prompt ?? '',
          hudStart: heading,
          edgeHeight: correct == null ? 0 : 64,
          edge: correct == null
              ? const SizedBox.shrink()
              : _CorrectPill(text: correct),
        ),
        BoardResult(ctx: ctx),
        const SizedBox(height: AppSpacing.sm),
        TintText(
          context.tc('game.reveal.my_points'),
          textAlign: TextAlign.center,
          style: theme.textTheme.labelMedium?.copyWith(color: p.sub),
        ),
        Directionality(
          textDirection: TextDirection.ltr,
          child: TintText(
            context.tc('game.reveal.your_points', {'n': mine}),
            textAlign: TextAlign.center,
            style: theme.textTheme.displaySmall?.copyWith(
              color: mine > 0 ? good : p.sub,
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        ...switch (format) {
          'sliding_puzzle' => [
            if (s.question?.puzzle != null) ...[
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 260),
                  child: AspectRatio(
                    aspectRatio: 1,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(AppRadius.card),
                      child: PuzzleFullImage(
                        url:
                            ctx.puzzleImageUrl?.call(s.question!.puzzle!.path) ??
                            '',
                        title: s.question!.puzzle!.title,
                        accent: ctx.colors(context).$1,
                        light: ctx.colors(context).$2,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
            ],
          ],
          'bluff' => [
            for (final (i, b) in r.bluff.indexed)
              Enter(
                index: i,
                child: _BluffCard(ctx: ctx, answer: b),
              ),
          ],
          'order' => [
            if (myOrder.isNotEmpty) ...[
              FeedbackLine(
                kind: (s.me?.inPlace ?? 0) > 0 ? 'good' : 'bad',
                text: context.tc('game.reveal.order_summary', {
                  'n': s.me?.inPlace ?? 0,
                  'm': r.answers.length,
                  'points': mine,
                }),
              ),
              const SizedBox(height: AppSpacing.sm),
            ],
            for (final (i, a) in r.answers.indexed)
              Enter(
                index: i,
                child: Builder(
                  builder: (context) {
                    final at = myOrder.indexOf(a.id) + 1;
                    final ok = at == a.position;
                    return _RevealTile(
                      good: ok,
                      bad: at > 0 && !ok,
                      leading: '${a.position}',
                      title: a.text,
                      tag: at == 0
                          ? null
                          : ok
                          ? context.tc('game.reveal.in_place_tag')
                          : context.tc('game.reveal.you_put', {'n': at}),
                    );
                  },
                ),
              ),
          ],
          _ => const <Widget>[],
        },
        const SizedBox(height: AppSpacing.md),
        for (final (i, x) in shown.indexed)
          Enter(
            index: i + 1,
            offset: const Offset(24, 0),
            child: _AnswerRow(
              ctx: ctx,
              player: x,
              format: format,
              items: r.answers.length,
            ),
          ),
      ],
    );
  }
}

/// The right answer on the reveal panel's edge.
class _CorrectPill extends StatelessWidget {
  const _CorrectPill({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = context.palette;
    final good = theme.extension<BrandExtras>()?.success ?? BrandColors.success;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: Motion.reduced(context) ? 1 : .6, end: 1),
      duration: _anim(context, 500),
      curve: Motion.bounce,
      builder: (_, v, child) => Transform.scale(scale: v, child: child),
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.xl,
          vertical: AppSpacing.sm,
        ),
        decoration: ShapeDecoration(
          color: good,
          shape: StadiumBorder(side: BorderSide(color: p.bg2, width: 5)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.check_circle_rounded, color: p.ink),
            const SizedBox(width: AppSpacing.sm),
            Flexible(
              child: TintText(
                text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleMedium?.copyWith(color: p.ink),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One player on the reveal: what they answered, right or wrong, points.
class _AnswerRow extends StatelessWidget {
  const _AnswerRow({
    required this.ctx,
    required this.player,
    required this.format,
    required this.items,
  });

  final PhaseContext ctx;
  final RevealPlayer player;
  final String format;
  final int items;

  @override
  Widget build(BuildContext context) {
    final x = player;
    final theme = Theme.of(context);
    final p = context.palette;
    final good = theme.extension<BrandExtras>()?.success ?? BrandColors.success;
    final me = x.userId == ctx.myId;
    final answer = switch (format) {
      'mcq' => x.choiceText,
      'order' => context.tc('game.reveal.in_place_count', {
        'n': x.inPlace,
        'm': items,
      }),
      'sliding_puzzle' =>
        x.correct && x.puzzleMoveCount != null && x.puzzleSolvedMs != null
            ? context.tc('game.puzzle.reveal_stats', {
                'moves': x.puzzleMoveCount,
                'time': formatPuzzleTime(context, x.puzzleSolvedMs!),
              })
            : context.tc('game.puzzle.unsolved'),
      'top_ten' => null,
      _ => x.text,
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: PlayerRowShell(
        bubble: ctx.bubble(x.userId),
        onTap: ctx.menuFor(x.userId),
        child: SoftCard(
          color: me ? Colors.white.withValues(alpha: .14) : null,
          radius: AppRadius.lg + 4,
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.sm,
          ),
          child: Row(
            children: [
              QuizBot(size: 46, look: _mood(ctx.botOf(x.userId), x.correct)),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TintText(
                      me ? context.tc('game.you') : x.name,
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: p.sub,
                      ),
                    ),
                    if (format != 'top_ten')
                      TintText(
                        answer == null || answer.isEmpty ? '—' : answer,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall,
                      ),
                    if (x.lifelineName != null)
                      TintText(
                        context.tc('game.reveal.used_lifeline', {
                          'name': x.lifelineName,
                        }),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: p.sub,
                        ),
                      ),
                  ],
                ),
              ),
              Icon(
                x.correct ? Icons.check_circle_rounded : Icons.cancel_rounded,
                color: x.correct ? good : theme.colorScheme.error,
              ),
              const SizedBox(width: AppSpacing.sm),
              Directionality(
                textDirection: TextDirection.ltr,
                child: TintText(
                  x.points > 0 ? '+${x.points}' : '${x.points}',
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: x.points > 0 ? good : p.sub,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The player's bot with a happy face when right, surprised when not (faces
/// from the dashboard; a missing one falls back to the default).
BotLook _mood(BotLook look, bool happy) => BotLook(
  color: look.color,
  face: happy ? 'happy' : 'surprised',
  extra: look.extra,
);

/// A bluff answer: who wrote it, the bots of who picked it (or fell for
/// it), and what that earned.
class _BluffCard extends StatelessWidget {
  const _BluffCard({required this.ctx, required this.answer});

  final PhaseContext ctx;
  final RevealBluff answer;

  @override
  Widget build(BuildContext context) {
    final b = answer;
    final theme = Theme.of(context);
    final p = context.palette;
    final good = theme.extension<BrandExtras>()?.success ?? BrandColors.success;
    final mine = b.authorIds.contains(ctx.myId);
    final params = ctx.state.rule?.formatParams ?? const {};
    final points =
        (params[b.correct ? 'pick_correct_points' : 'fooled_points_each']
                    as num? ??
                0)
            .toInt();
    final authors = [
      for (final (i, name) in b.authors.indexed)
        i < b.authorIds.length && b.authorIds[i] == ctx.myId
            ? context.tc('game.you')
            : name,
    ].join('، ');
    final tag = b.correct
        ? context.tc('game.reveal.the_answer_tag')
        : authors.isEmpty
        ? null
        : context.tc('game.reveal.bluff_of', {'names': authors});
    final color = b.correct ? good : (mine ? p.title : Colors.white);
    final none = b.pickers.isEmpty;
    return Container(
      margin: const EdgeInsets.only(bottom: AppSpacing.sm),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm + 2,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .12),
        borderRadius: BorderRadius.circular(AppRadius.lg + 2),
        border: Border.all(color: color.withValues(alpha: .45)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TintText(b.text, style: theme.textTheme.titleSmall),
          if (tag != null)
            Row(
              children: [
                if (!b.correct && b.authorIds.isNotEmpty) ...[
                  QuizBot(look: ctx.botOf(b.authorIds.first), size: 22),
                  const SizedBox(width: AppSpacing.xs),
                ],
                Flexible(
                  child: TintText(
                    tag,
                    style: theme.textTheme.labelMedium?.copyWith(color: color),
                  ),
                ),
              ],
            ),
          const SizedBox(height: AppSpacing.xs),
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              TintText(
                context.tc(
                  b.correct
                      ? (none
                            ? 'game.reveal.none_picked'
                            : 'game.reveal.picked_by')
                      : (none
                            ? 'game.reveal.none_fooled'
                            : 'game.reveal.fooled_by'),
                ),
                style: theme.textTheme.labelSmall?.copyWith(color: p.sub),
              ),
              for (final id in b.pickerIds)
                Tooltip(
                  message: id == ctx.myId
                      ? context.t('game.you')
                      : ctx.state.nameOf(id),
                  child: QuizBot(
                    look: _mood(ctx.botOf(id), b.correct),
                    size: 26,
                  ),
                ),
              if (!none && points > 0)
                TintText(
                  b.correct
                      ? context.tc('game.reveal.picker_gain', {'n': points})
                      : context.tc('game.reveal.fooled_gain', {
                          'n': points,
                          'count': b.pickers.length,
                        }),
                  style: theme.textTheme.labelMedium?.copyWith(color: good),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _RevealTile extends StatelessWidget {
  const _RevealTile({
    required this.good,
    required this.title,
    this.bad = false,
    this.leading,
    this.tag,
  });

  final bool good;
  final bool bad;
  final String title;
  final String? leading;
  final String? tag;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final extras = theme.extension<BrandExtras>();
    final color = good
        ? (extras?.success ?? BrandColors.success)
        : bad
        ? theme.colorScheme.error
        : Colors.white24;
    return Container(
      margin: const EdgeInsets.only(bottom: AppSpacing.sm),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm + 2,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .16),
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: color.withValues(alpha: .6)),
      ),
      child: Row(
        children: [
          if (leading != null)
            CircleAvatar(
              radius: 15,
              backgroundColor: color,
              child: TintText(
                leading!,
                style: theme.textTheme.labelLarge?.copyWith(
                  color: Colors.white,
                ),
              ),
            )
          else
            Icon(
              good
                  ? Icons.check_circle_rounded
                  : bad
                  ? Icons.cancel_rounded
                  : Icons.circle_outlined,
              color: color,
            ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TintText(title, style: theme.textTheme.titleSmall),
                if (tag != null)
                  TintText(
                    tag!,
                    style: theme.textTheme.labelSmall?.copyWith(color: color),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Points after a round: rows slide from their old place to the new one;
/// 1st is gold, 2nd and 3rd silver (dashboard colours); a bouncing badge
/// announces the next round.
class ResultsPhase extends StatelessWidget {
  const ResultsPhase({super.key, required this.ctx});

  final PhaseContext ctx;

  @override
  Widget build(BuildContext context) {
    final s = ctx.state;
    final theme = Theme.of(context);
    final changed =
        s.leaderIds.isNotEmpty && !listEquals(s.leaderIds, ctx.leadersBefore);
    final next = s.round < s.totalRounds;
    return ListView(
      padding: _pad,
      children: [
        if (next)
          Center(
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: Motion.reduced(context) ? 1 : .4, end: 1),
              duration: _anim(context, 600),
              curve: Curves.elasticOut,
              builder: (_, v, child) => Transform.scale(scale: v, child: child),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.lg,
                  vertical: AppSpacing.sm,
                ),
                decoration: ShapeDecoration(
                  shape: const StadiumBorder(),
                  color: ctx.colors(context).$1,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      ctx.formatKey != null
                          ? formatIcon(ctx.formatKey!)
                          : Icons.bolt_rounded,
                      size: 20,
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    Flexible(
                      child: TintText(
                        context.tc('game.round', {
                          'current': s.round + 1,
                          'total': s.totalRounds,
                        }),
                        style: theme.textTheme.titleMedium,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        if (changed) ...[
          _gap,
          FeedbackLine(
            kind: 'good',
            text: context.tc('transition.leader_change', {
              'name': s.leaderIds.map(s.nameOf).join('، '),
            }),
          ),
        ],
        _gap,
        TintText(
          context.tc('game.results.title'),
          style: theme.textTheme.titleLarge,
        ),
        const SizedBox(height: AppSpacing.sm),
        StandingsList(ctx: ctx, animate: true),
      ],
    );
  }
}

/// Teams (in team mode) then players, by place. With [animate], rows move
/// from their place on the previous points screen to the new one.
class StandingsList extends StatelessWidget {
  const StandingsList({super.key, required this.ctx, this.animate = false});

  final PhaseContext ctx;
  final bool animate;

  static const _rowHeight = 76.0;

  @override
  Widget build(BuildContext context) {
    final s = ctx.state;
    final theme = Theme.of(context);
    final p = context.palette;
    final rows = s.standings;
    final gains = {
      for (final x in s.reveal?.players ?? const <RevealPlayer>[])
        x.userId: x.points,
    };
    final top = rows.fold<int>(1, (m, x) => x.points > m ? x.points : m);
    final good = theme.extension<BrandExtras>()?.success ?? BrandColors.success;
    // Fixed slots for the re-order motion; they grow with the font size.
    final slot = MediaQuery.textScalerOf(context).scale(_rowHeight);

    Color? placeColor(int place) => place == 1
        ? p.podiumFirst
        : place <= 3
        ? p.podiumOthers
        : null;

    Widget row(GameStanding st) {
      final medal = placeColor(st.place);
      final me = st.userId == ctx.myId;
      final body = Container(
        height: slot - AppSpacing.sm,
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
        decoration: BoxDecoration(
          color:
              medal?.withValues(alpha: .18) ??
              Colors.white.withValues(alpha: .07),
          borderRadius: BorderRadius.circular(AppRadius.lg),
          border: Border.all(
            color: me
                ? Colors.white
                : (medal ?? Colors.white).withValues(alpha: .25),
            width: me ? 2 : 1,
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 30,
              height: 30,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: medal ?? Colors.white.withValues(alpha: .12),
              ),
              child: TintText(
                '${st.place}',
                style: theme.textTheme.labelLarge?.copyWith(
                  color: medal == null ? Colors.white : p.ink,
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            QuizBot(look: ctx.botOf(st.userId), size: 38),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      if (s.teams && st.team != null) ...[
                        Semantics(
                          label: AppTexts.plain(ctx.team(context, st.team!).$1),
                          child: Container(
                            width: 10,
                            height: 10,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: ctx.team(context, st.team!).$2,
                            ),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.xs),
                      ],
                      Flexible(
                        child: TintText(
                          me ? context.tc('game.you') : s.nameOf(st.userId),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall,
                        ),
                      ),
                      if (animate && (gains[st.userId] ?? 0) > 0) ...[
                        const SizedBox(width: AppSpacing.xs + 2),
                        Directionality(
                          textDirection: TextDirection.ltr,
                          child: TintText(
                            '+${gains[st.userId]}',
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: good,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  if (animate)
                    Padding(
                      padding: const EdgeInsets.only(top: AppSpacing.xs),
                      child: TweenAnimationBuilder<double>(
                        tween: Tween(
                          begin: 0,
                          end: (st.points / top).clamp(0, 1).toDouble(),
                        ),
                        duration: _anim(context, 600),
                        curve: Motion.smoothOut,
                        builder: (_, v, _) => LinearProgressIndicator(
                          value: v,
                          minHeight: 6,
                          borderRadius: BorderRadius.circular(AppRadius.sm),
                          color: medal ?? ctx.colors(context).$2,
                          backgroundColor: Colors.white.withValues(alpha: .1),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            TintText(
              context.tc('game.results.points', {'n': st.points}),
              style: theme.textTheme.titleMedium?.copyWith(color: p.title),
            ),
          ],
        ),
      );
      return Padding(
        padding: const EdgeInsets.only(bottom: AppSpacing.sm),
        child: PlayerRowShell(
          bubble: ctx.bubble(st.userId),
          onTap: ctx.menuFor(st.userId),
          child: body,
        ),
      );
    }

    final before = ctx.orderBefore;
    final moving = animate && !Motion.reduced(context) && before.isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (s.teams)
          for (final t in s.teamStandings)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.xs),
              child: SoftCard(
                color: (placeColor(t.place) ?? Colors.white).withValues(
                  alpha: .14,
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                  vertical: AppSpacing.sm,
                ),
                child: Row(
                  children: [
                    TintText('${t.place}', style: theme.textTheme.titleMedium),
                    const SizedBox(width: AppSpacing.md),
                    Container(
                      width: 12,
                      height: 12,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: ctx.team(context, t.team).$2,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: TintText(
                        ctx.team(context, t.team).$1,
                        style: theme.textTheme.titleMedium,
                      ),
                    ),
                    TintText(
                      context.tc('game.results.points', {'n': t.points}),
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: p.title,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        if (!moving)
          for (final st in rows) row(st)
        else
          SizedBox(
            height: rows.length * slot,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                for (final (i, st) in rows.indexed)
                  TweenAnimationBuilder<double>(
                    key: ValueKey(st.userId),
                    tween: Tween(
                      begin:
                          (before.contains(st.userId)
                                  ? before.indexOf(st.userId)
                                  : i)
                              .toDouble(),
                      end: i.toDouble(),
                    ),
                    duration: const Duration(milliseconds: 700),
                    curve: Motion.smoothOut,
                    builder: (_, v, child) => Positioned(
                      top: v * slot,
                      left: 0,
                      right: 0,
                      child: child!,
                    ),
                    child: row(st),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}
