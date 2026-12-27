import 'package:brand/brand.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/app_state.dart';
import '../../models/game.dart';
import '../../models/models.dart';
import '../../ui/look.dart';
import '../../ui/motion.dart';
import '../../ui/pill_button.dart';
import '../../ui/quiz_bot.dart';
import '../../ui/speech_bubble.dart';
import '../../ui/tint_text.dart';

/// Everything a phase screen needs, passed down from GameView.
class PhaseContext {
  const PhaseContext({
    required this.state,
    required this.myId,
    required this.now,
    required this.onAnswer,
    required this.onLifeline,
    required this.mediaUrl,
    this.puzzleImageUrl,
    this.avatarUrls = const {},
    this.bubbleFor,
    this.outcome,
    this.leadersBefore = const [],
    this.orderBefore = const [],
    this.onPick,
    this.bots = const {},
    this.modeColor,
    this.onPlayer,
    this.questionTimeMs,
    this.modeKey = '',
    this.formatKey,
    this.teamLooks = const {},
    this.categoryImages = const {},
    this.planned,
    this.onPlan,
    this.finish,
  });

  /// The winner page's actions (play again, awards, rating, rooms).
  final FinishActions? finish;

  final String modeKey;

  /// The room's one question format («حسب النمط»); null = the mode draws.
  final String? formatKey;

  /// Team number -> its name and colour.
  final Map<int, (String, Color)> teamLooks;

  /// Category id -> its picture.
  final Map<String, String> categoryImages;

  /// Board: the lifeline chosen before the tile (null = none).
  final String? planned;
  final ValueChanged<String?>? onPlan;

  (String, Color) team(BuildContext context, int team) {
    final tiles = context.palette.tiles;
    return teamLooks[team] ??
        (
          context.tc('game.results.team', {'n': team}),
          tiles[(team - 1) % tiles.length],
        );
  }

  /// Who won a tile: a team, or a player in their bot's colour.
  (String, Color) winnerLook(BuildContext context, String winner) {
    if (state.teams) {
      final n = int.tryParse(winner);
      if (n != null) return team(context, n);
    }
    final config = context.app.config;
    final key =
        bots[winner]?['color'] ?? config?.settings['character.default_color'];
    Color? color;
    for (final part in config?.botParts ?? const <BotPart>[]) {
      if (part.kind == 'color' && part.key == key) {
        color = GamePalette.parseColor(part.data['main']);
      }
    }
    return (
      winner == myId ? context.tc('game.you') : state.nameOf(winner),
      color ?? colors(context).$1,
    );
  }

  final GameState state;
  final String myId;

  /// Server time as seen from this phone.
  final DateTime Function() now;
  final Future<AnswerOutcome?> Function(GameAnswer answer) onAnswer;
  final Future<void> Function(String key, String? target) onLifeline;
  final String Function(String path) mediaUrl;
  final String Function(String path)? puzzleImageUrl;
  final Map<String, String> avatarUrls;
  final String? Function(String userId)? bubbleFor;
  final AnswerOutcome? outcome;
  final List<String> leadersBefore;

  /// Player order on the previous points screen (for the re-order motion).
  final List<String> orderBefore;
  final Future<void> Function(String categoryId, int level, int slot)? onPick;

  /// user id -> quiz-bot part keys (from the room).
  final Map<String, Map<String, String>?> bots;

  /// The mode's (main, light) colours; null = the palette's action colour.
  final (Color, Color)? modeColor;

  /// Tapping another player (mute, vote to kick).
  final void Function(String userId)? onPlayer;

  /// The room's time per question (the rule card's chip).
  final int? questionTimeMs;

  /// Choices and typed answers show right / wrong on the reveal; only the
  /// board tells at once (the turn passes on a wrong answer).
  bool get showsVerdict => state.board != null;

  String? bubble(String userId) => bubbleFor?.call(userId);

  /// Opens [userId]'s menu; null for the player themself.
  VoidCallback? menuFor(String userId) =>
      userId == myId || onPlayer == null ? null : () => onPlayer!(userId);

  /// This player may answer now (board: only the side on turn).
  bool get canAnswer => state.canAnswer(myId);

  BotLook botOf(String userId) => BotLook.fromMap(bots[userId]);

  (Color, Color) colors(BuildContext context) =>
      modeColor ?? (context.palette.accent, context.palette.accent);

  Duration left(DateTime? deadline) {
    if (deadline == null) return Duration.zero;
    final d = deadline.difference(now());
    return d.isNegative ? Duration.zero : d;
  }
}

/// Centered icon + text (+ optional action) for empty / error / waiting.
class GameMessage extends StatelessWidget {
  const GameMessage({
    super.key,
    required this.icon,
    required this.text,
    this.action,
  });

  final IconData icon;
  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 56, color: context.palette.title),
            const SizedBox(height: AppSpacing.lg),
            TintText(
              text,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium,
            ),
            if (action != null) ...[
              const SizedBox(height: AppSpacing.lg),
              action!,
            ],
          ],
        ),
      ),
    );
  }
}

/// «الجولة 3 من 10» and the phase timer (the question shows its own ring).
class GameHeader extends StatelessWidget {
  const GameHeader({super.key, required this.ctx});

  final PhaseContext ctx;

  @override
  Widget build(BuildContext context) {
    final s = ctx.state;
    final theme = Theme.of(context);
    // The question panel carries the round and its own timer ring.
    if (s.phase == GamePhase.question || s.phase == GamePhase.bluffPick) {
      return const SizedBox.shrink();
    }
    final showRound = s.round > 0 && s.phase != GamePhase.finished;
    final (start, end) = switch (s.phase) {
      GamePhase.finished => (null, null),
      _ => (s.phaseStartedAt, s.phaseDeadline),
    };
    if (!showRound && (start == null || end == null)) {
      return const SizedBox(height: AppSpacing.sm);
    }
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(
        AppSpacing.lg,
        AppSpacing.xs,
        AppSpacing.lg,
        AppSpacing.xs,
      ),
      child: Row(
        children: [
          if (showRound)
            Flexible(
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                  vertical: 4,
                ),
                decoration: ShapeDecoration(
                  shape: const StadiumBorder(),
                  color: Colors.white.withValues(alpha: .10),
                ),
                child: TintText(
                  context.tc('game.round', {
                    'current': s.round,
                    'total': s.totalRounds,
                  }),
                  style: theme.textTheme.labelLarge,
                ),
              ),
            ),
          if (start != null && end != null) ...[
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: TimerBar(
                start: start,
                end: end,
                now: ctx.now(),
                color: ctx.colors(context).$2,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// A shrinking bar with the seconds left; turns red in the last seconds.
class TimerBar extends StatelessWidget {
  const TimerBar({
    super.key,
    required this.start,
    required this.end,
    required this.now,
    this.warnSeconds = 5,
    this.color,
  });

  final DateTime start;
  final DateTime end;
  final DateTime now;
  final int warnSeconds;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final total = end.difference(start).inMilliseconds;
    final left = end
        .difference(now)
        .inMilliseconds
        .clamp(0, total < 0 ? 0 : total);
    final fraction = total <= 0 ? 0.0 : left / total;
    final seconds = (left / 1000).ceil();
    final warn = seconds <= warnSeconds;
    final c = warn ? scheme.error : (color ?? context.palette.title);
    return Row(
      children: [
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(AppRadius.sm),
            child: LinearProgressIndicator(
              value: fraction,
              minHeight: AppSpacing.sm,
              color: c,
              backgroundColor: Colors.white.withValues(alpha: .12),
            ),
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        Semantics(
          label: context.t('game.seconds_left', {'n': seconds}),
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: TintText(
              '$seconds',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                color: c,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// «جاهز (2/5)» at the bottom of screens that end when everyone is ready;
/// the button fills as players get ready.
class ReadyBar extends StatelessWidget {
  const ReadyBar({super.key, required this.ctx, required this.onReady});

  final PhaseContext ctx;
  final VoidCallback onReady;

  @override
  Widget build(BuildContext context) {
    final s = ctx.state;
    // With teams only the team leaders' «جاهز» counts; the others wait.
    final voters = s.players.where((p) => p.votes);
    final ready = voters.where((p) => p.ready).length;
    final n = voters.length;
    final iVote = s.player(ctx.myId)?.votes ?? true;
    if (!iVote) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.sm,
          AppSpacing.lg,
          AppSpacing.xs,
        ),
        child: PillButton(
          label: context.tc('game.waiting_leaders', {'n': ready, 'm': n}),
          icon: Icons.hourglass_top_rounded,
          color: Colors.white.withValues(alpha: .18),
          progress: n == 0 ? 0 : ready / n,
          onPressed: null,
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.sm,
        AppSpacing.lg,
        AppSpacing.xs,
      ),
      child: PillButton(
        label: s.iAmReady
            ? context.tc('game.waiting_others', {'n': ready, 'm': n})
            : context.tc('game.ready_n', {'n': ready, 'm': n}),
        icon: s.iAmReady ? Icons.hourglass_top_rounded : Icons.check_rounded,
        color: s.iAmReady
            ? Colors.white.withValues(alpha: .18)
            : ctx.colors(context).$1,
        progress: n == 0 ? 0 : ready / n,
        onPressed: s.iAmReady ? null : onReady,
      ),
    );
  }
}

/// Everyone as their bot, with a tick once they answered (or are ready),
/// their points, and their latest chat bubble above them.
class PlayersStrip extends StatelessWidget {
  const PlayersStrip({
    super.key,
    required this.ctx,
    this.showReady = false,
    this.showPoints = true,
    this.compact = false,
    this.happy = const {},
  });

  /// Players whose bot smiles (they scored).
  final Set<String> happy;

  final PhaseContext ctx;
  final bool showReady;
  final bool showPoints;

  /// The small row on the rule card.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = context.palette;
    final points = {for (final st in ctx.state.standings) st.userId: st.points};
    final avatar = compact ? 36.0 : 44.0;
    final line = MediaQuery.textScalerOf(context).scale(19);
    // Room for a bubble; on the compact row it floats over what is above.
    final bubbleSlot = compact ? 12.0 : 44.0;
    return SizedBox(
      height:
          bubbleSlot + 2 + avatar + line * (showPoints ? 2 : 1) + AppSpacing.xs,
      child: ListView(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
        children: [
          for (final pl in ctx.state.players)
            Builder(
              builder: (context) {
                final done = showReady ? pl.ready : pl.answered;
                final bubble = ctx.bubbleFor?.call(pl.userId);
                final me = pl.userId == ctx.myId;
                return Semantics(
                  button: !me && ctx.onPlayer != null,
                  label: [
                    me ? context.t('game.you') : pl.name,
                    if (done)
                      context.t(showReady ? 'waiting.ready' : 'game.answered'),
                  ].join('، '),
                  child: GestureDetector(
                    onTap: me || ctx.onPlayer == null
                        ? null
                        : () => ctx.onPlayer!(pl.userId),
                    child: SizedBox(
                      width: 72,
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          SizedBox(
                            height: bubbleSlot,
                            child: OverflowBox(
                              maxHeight: 120,
                              alignment: Alignment.bottomCenter,
                              child: bubble == null
                                  ? const SizedBox.shrink()
                                  : SpeechBubble(
                                      key: ValueKey(bubble),
                                      text: bubble,
                                      maxWidth: 110,
                                    ),
                            ),
                          ),
                          Stack(
                            clipBehavior: Clip.none,
                            children: [
                              Container(
                                width: avatar,
                                height: avatar,
                                padding: const EdgeInsets.all(2),
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: Colors.white.withValues(alpha: .08),
                                  border: Border.all(
                                    color: me
                                        ? Colors.white
                                        : Colors.white.withValues(alpha: .1),
                                    width: me ? 2 : 1,
                                  ),
                                ),
                                child: QuizBot(
                                  look: happy.contains(pl.userId)
                                      ? BotLook(
                                          color: ctx.botOf(pl.userId).color,
                                          face: 'happy',
                                          extra: ctx.botOf(pl.userId).extra,
                                        )
                                      : ctx.botOf(pl.userId),
                                ),
                              ),
                              if (done)
                                PositionedDirectional(
                                  bottom: -2,
                                  end: -2,
                                  child: Container(
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF2FD279),
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                        color: p.bg2,
                                        width: 2,
                                      ),
                                    ),
                                    child: Icon(
                                      Icons.check_rounded,
                                      size: 14,
                                      color: p.ink,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 2),
                          TintText(
                            me ? context.tc('game.you') : pl.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: me ? Colors.white : p.sub,
                            ),
                          ),
                          if (showPoints && points[pl.userId] != null)
                            Directionality(
                              textDirection: TextDirection.ltr,
                              child: TintText(
                                '${points[pl.userId]}',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: p.title,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
        ],
      ),
    );
  }
}

/// Correct / wrong / info line: colour + icon + words, never colour alone.
class FeedbackLine extends StatelessWidget {
  const FeedbackLine({super.key, required this.kind, required this.text});

  /// good | bad | info
  final String kind;
  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final extras = Theme.of(context).extension<BrandExtras>();
    final (icon, color) = switch (kind) {
      'good' => (
        Icons.check_circle_rounded,
        extras?.success ?? BrandColors.success,
      ),
      'bad' => (Icons.cancel_rounded, scheme.error),
      _ => (Icons.info_rounded, context.palette.title),
    };
    return AnimatedSwitcher(
      duration: Motion.of(context, const Duration(milliseconds: 200)),
      child: Container(
        key: ValueKey('$kind$text'),
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.sm + 2,
        ),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.16),
          borderRadius: BorderRadius.circular(AppRadius.lg),
          border: Border.all(color: color.withValues(alpha: .35)),
        ),
        child: Row(
          children: [
            Icon(icon, color: color),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: TintText(
                text,
                style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The verdict of the last answer as a feedback line (null when none).
Widget? outcomeLine(BuildContext context, AnswerOutcome? o) {
  if (o == null) return null;
  return switch (o.result) {
    'correct' => FeedbackLine(
      kind: 'good',
      text: o.answer == null
          ? context.tc('game.question.correct')
          : context.tc('game.question.correct_answer', {'answer': o.answer}),
    ),
    'wrong' => FeedbackLine(
      kind: 'bad',
      text: context.tc('game.question.wrong'),
    ),
    'retry' => FeedbackLine(
      kind: 'bad',
      text: context.tc('game.question.retry'),
    ),
    'repeat' => FeedbackLine(
      kind: 'info',
      text: context.tc('game.question.repeat'),
    ),
    'locked' => FeedbackLine(
      kind: 'info',
      text: context.tc('game.question.locked'),
    ),
    'write_fake' => FeedbackLine(
      kind: 'good',
      text: context.tc('game.bluff.write_fake'),
    ),
    // A saved answer needs no line: the locked field already says «أُرسلت».
    _ => null,
  };
}

/// What the winner page can do, given by the room around the game.
class FinishActions {
  const FinishActions({
    required this.wantsAgain,
    required this.players,
    required this.playAgain,
    required this.toRooms,
    required this.awards,
    required this.rate,
    this.modeName = '',
  });

  /// Players who pressed «العب مرة أخرى».
  final Set<String> wantsAgain;
  final int players;
  final Future<void> Function(bool wants) playAgain;
  final VoidCallback toRooms;
  final Future<List<MatchAward>> Function() awards;
  final Future<void> Function(int value) rate;
  final String modeName;
}
