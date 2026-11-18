import 'package:brand/brand.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/app_state.dart';
import '../../models/game.dart';

/// Everything a phase screen needs, passed down from GameView.
class PhaseContext {
  const PhaseContext({
    required this.state,
    required this.myId,
    required this.now,
    required this.onAnswer,
    required this.onLifeline,
    required this.mediaUrl,
    this.avatarUrls = const {},
    this.bubbleFor,
    this.outcome,
    this.leadersBefore = const [],
    this.onPick,
  });

  final GameState state;
  final String myId;

  /// Server time as seen from this phone.
  final DateTime Function() now;
  final Future<AnswerOutcome?> Function(GameAnswer answer) onAnswer;
  final Future<void> Function(String key, String? target) onLifeline;
  final String Function(String path) mediaUrl;
  final Map<String, String> avatarUrls;
  final String? Function(String userId)? bubbleFor;
  final AnswerOutcome? outcome;
  final List<String> leadersBefore;
  final Future<void> Function(String categoryId, int level)? onPick;

  /// This player may answer now (board: only the side on turn).
  bool get canAnswer => state.canAnswer(myId);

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
            Icon(icon, size: 56, color: theme.colorScheme.primary),
            const SizedBox(height: AppSpacing.lg),
            Text(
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

/// «الجولة 3 من 10» and the phase timer.
class GameHeader extends StatelessWidget {
  const GameHeader({super.key, required this.ctx});

  final PhaseContext ctx;

  @override
  Widget build(BuildContext context) {
    final s = ctx.state;
    final theme = Theme.of(context);
    final showRound = s.round > 0 && s.phase != GamePhase.finished;
    // The question shows this player's own deadline (extra time included).
    final (start, end) = switch (s.phase) {
      GamePhase.question
          when s.question?.opensAt != null &&
              ctx.now().isBefore(s.question!.opensAt!) =>
        (null, null),
      GamePhase.question => (s.question?.opensAt, s.question?.deadline),
      GamePhase.bluffPick => (s.phaseStartedAt, s.question?.pickDeadline),
      GamePhase.finished => (null, null),
      _ => (s.phaseStartedAt, s.phaseDeadline),
    };
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(
        AppSpacing.lg,
        AppSpacing.sm,
        AppSpacing.lg,
        AppSpacing.xs,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (showRound)
            Text(
              context.t('game.round', {
                'current': s.round,
                'total': s.totalRounds,
              }),
              style: theme.textTheme.labelLarge,
            ),
          if (start != null && end != null) ...[
            const SizedBox(height: AppSpacing.xs),
            TimerBar(start: start, end: end, now: ctx.now()),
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
  });

  final DateTime start;
  final DateTime end;
  final DateTime now;
  final int warnSeconds;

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
    final color = warn ? scheme.error : scheme.primary;
    return Row(
      children: [
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(AppRadius.sm),
            child: LinearProgressIndicator(
              value: fraction,
              minHeight: AppSpacing.sm,
              color: color,
              backgroundColor: scheme.surfaceContainerHighest,
            ),
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        Semantics(
          label: context.t('game.seconds_left', {'n': seconds}),
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: Text(
              '$seconds',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                color: color,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// «جاهز» at the bottom of screens that end when everyone is ready.
class ReadyBar extends StatelessWidget {
  const ReadyBar({super.key, required this.ctx, required this.onReady});

  final PhaseContext ctx;
  final VoidCallback onReady;

  @override
  Widget build(BuildContext context) {
    final s = ctx.state;
    final ready = s.players.where((p) => p.ready).length;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: s.iAmReady
            ? OutlinedButton.icon(
                onPressed: null,
                icon: const Icon(Icons.hourglass_top),
                label: Text(
                  context.t('game.waiting_others', {
                    'n': ready,
                    'm': s.players.length,
                  }),
                ),
              )
            : FilledButton.icon(
                onPressed: onReady,
                icon: const Icon(Icons.check),
                label: Text(context.t('game.ready')),
              ),
      ),
    );
  }
}

/// Small avatars of everyone, with a tick once they answered or are ready.
class PlayersStrip extends StatelessWidget {
  const PlayersStrip({super.key, required this.ctx, this.showReady = false});

  final PhaseContext ctx;
  final bool showReady;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox(
      height: 72,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
        children: [
          for (final p in ctx.state.players)
            Padding(
              padding: const EdgeInsetsDirectional.only(end: AppSpacing.md),
              child: Column(
                children: [
                  Badge(
                    isLabelVisible: showReady ? p.ready : p.answered,
                    backgroundColor: BrandColors.success,
                    label: const Icon(Icons.check, size: 10),
                    child: Tooltip(
                      message: ctx.bubbleFor?.call(p.userId) ?? p.name,
                      triggerMode: TooltipTriggerMode.tap,
                      child: CircleAvatar(
                        radius: 20,
                        backgroundImage: ctx.avatarUrls[p.avatarId] == null
                            ? null
                            : NetworkImage(ctx.avatarUrls[p.avatarId]!),
                        child: ctx.avatarUrls[p.avatarId] == null
                            ? Text(
                                p.name.isEmpty ? '?' : p.name.characters.first,
                              )
                            : null,
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  SizedBox(
                    width: 56,
                    child: Text(
                      ctx.bubbleFor?.call(p.userId) ??
                          (p.userId == ctx.myId
                              ? context.t('game.you')
                              : p.name),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.labelSmall,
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

/// Correct / wrong / info line: colour + icon + words, never colour alone.
class FeedbackLine extends StatelessWidget {
  const FeedbackLine({super.key, required this.kind, required this.text});

  /// good | bad | info
  final String kind;
  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final (icon, color) = switch (kind) {
      'good' => (Icons.check_circle, BrandColors.success),
      'bad' => (Icons.cancel, scheme.error),
      _ => (Icons.info, scheme.primary),
    };
    return AnimatedSwitcher(
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 200),
      child: Container(
        key: ValueKey('$kind$text'),
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.sm,
        ),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(AppRadius.md),
        ),
        child: Row(
          children: [
            Icon(icon, color: color),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Text(text, style: Theme.of(context).textTheme.bodyLarge),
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
          ? context.t('game.question.correct')
          : context.t('game.question.correct_answer', {'answer': o.answer}),
    ),
    'wrong' => FeedbackLine(
      kind: 'bad',
      text: context.t('game.question.wrong'),
    ),
    'retry' => FeedbackLine(
      kind: 'bad',
      text: context.t('game.question.retry'),
    ),
    'repeat' => FeedbackLine(
      kind: 'info',
      text: context.t('game.question.repeat'),
    ),
    'locked' => FeedbackLine(
      kind: 'info',
      text: context.t('game.question.locked'),
    ),
    'write_fake' => FeedbackLine(
      kind: 'good',
      text: context.t('game.bluff.write_fake'),
    ),
    'saved' => FeedbackLine(
      kind: 'info',
      text: context.t('game.question.saved'),
    ),
    _ => null,
  };
}
