import 'dart:math' as math;

import 'package:brand/brand.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/app_state.dart';
import '../../ui/look.dart';
import '../../ui/motion.dart';
import '../../ui/speech_bubble.dart';
import '../../ui/tint_text.dart';

/// Icons for the lifelines by key; unknown keys get a life ring.
IconData lifelineIcon(String key) => switch (key) {
  'double' => Icons.looks_two_rounded,
  'extra_time' => Icons.more_time_rounded,
  'freeze' => Icons.ac_unit_rounded,
  'hint' => Icons.lightbulb_rounded,
  'remove_two' => Icons.content_cut_rounded,
  'second_chance' => Icons.replay_rounded,
  'swap_question' => Icons.swap_horiz_rounded,
  _ => Icons.support_rounded,
};

/// The round card shaped like the quiz bot with an empty screen: a rounded
/// head in [color] with two antennae (they bob), and [child] on the cream
/// screen.
class BotFrame extends StatefulWidget {
  const BotFrame({super.key, required this.color, required this.child});

  final Color color;
  final Widget child;

  @override
  State<BotFrame> createState() => _BotFrameState();
}

class _BotFrameState extends State<BotFrame>
    with SingleTickerProviderStateMixin {
  late final AnimationController _bob = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (Motion.reduced(context)) {
      _bob.stop();
    } else if (!_bob.isAnimating) {
      _bob.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _bob.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = Color.lerp(widget.color, Colors.black, .35)!;
    return Column(
      children: [
        SizedBox(
          height: 40,
          child: AnimatedBuilder(
            animation: _bob,
            builder: (_, _) => CustomPaint(
              size: const Size(double.infinity, 40),
              painter: _Antennae(
                color: widget.color,
                dark: dark,
                tilt: (Curves.easeInOut.transform(_bob.value) - .5) * .16,
              ),
            ),
          ),
        ),
        Container(
          padding: const EdgeInsets.all(AppSpacing.md + 2),
          decoration: BoxDecoration(
            color: widget.color,
            borderRadius: BorderRadius.circular(40),
            border: Border.all(color: dark, width: 4),
            boxShadow: [
              BoxShadow(
                color: widget.color.withValues(alpha: .45),
                blurRadius: 30,
                spreadRadius: -12,
                offset: const Offset(0, 16),
              ),
            ],
          ),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(AppSpacing.lg),
            decoration: BoxDecoration(
              color: const Color(0xFFFFF8F2),
              borderRadius: BorderRadius.circular(28),
              border: Border.all(color: dark.withValues(alpha: .35), width: 2),
            ),
            child: DefaultTextStyle.merge(
              style: TextStyle(color: context.palette.ink),
              child: IconTheme.merge(
                data: IconThemeData(color: dark),
                child: widget.child,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _Antennae extends CustomPainter {
  _Antennae({required this.color, required this.dark, required this.tilt});

  final Color color;
  final Color dark;
  final double tilt;

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    for (final side in [-1, 1]) {
      final base = Offset(cx + side * 46, size.height + 4);
      final angle = side * .38 + tilt;
      final tip = base + Offset(math.sin(angle) * 34, -math.cos(angle) * 34);
      canvas.drawLine(
        base,
        tip,
        Paint()
          ..color = dark
          ..strokeWidth = 10
          ..strokeCap = StrokeCap.round,
      );
      canvas.drawLine(
        base,
        tip,
        Paint()
          ..color = color
          ..strokeWidth = 5
          ..strokeCap = StrokeCap.round,
      );
      canvas.drawCircle(tip, 8, Paint()..color = dark);
      canvas.drawCircle(tip, 5.5, Paint()..color = color);
      canvas.drawCircle(
        tip + const Offset(-2, -2),
        2,
        Paint()..color = Colors.white.withValues(alpha: .7),
      );
    }
  }

  @override
  bool shouldRepaint(_Antennae old) => old.tilt != tilt || old.color != color;
}

/// Icon of a question format (rule card, question chips).
IconData formatIcon(String key) => switch (key) {
  'mcq' => Icons.format_list_bulleted_rounded,
  'order' => Icons.sort_rounded,
  'bluff' => Icons.theater_comedy_rounded,
  'top_ten' => Icons.emoji_events_rounded,
  'sliding_puzzle' => Icons.extension_rounded,
  _ => Icons.edit_rounded,
};

/// Slides and fades its child in once, [index] steps after the first.
class Enter extends StatelessWidget {
  const Enter({
    super.key,
    required this.index,
    required this.child,
    this.offset = const Offset(0, 12),
  });

  final int index;
  final Offset offset;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    // The same tree in both cases, so state below (text fields) survives.
    final reduced = Motion.reduced(context);
    final delay = Motion.stagger.inMilliseconds * index.clamp(0, 7);
    final length = Motion.medium.inMilliseconds;
    final total = delay + length;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: reduced ? 1 : 0, end: 1),
      duration: Duration(milliseconds: total),
      builder: (_, v, child) {
        final t = Motion.smoothOut.transform(
          ((v * total - delay) / length).clamp(0, 1),
        );
        return Opacity(
          opacity: t,
          child: Transform.translate(offset: offset * (1 - t), child: child),
        );
      },
      child: child,
    );
  }
}

/// A player's row (reveal, points): tappable for the player menu, with
/// their chat bubble floating over its top edge.
class PlayerRowShell extends StatelessWidget {
  const PlayerRowShell({
    super.key,
    required this.child,
    this.bubble,
    this.onTap,
  });

  final Widget child;
  final String? bubble;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTap: onTap,
    child: Stack(
      clipBehavior: Clip.none,
      children: [
        child,
        if (bubble != null)
          PositionedDirectional(
            start: 40,
            top: -20,
            child: IgnorePointer(
              child: SpeechBubble(
                key: ValueKey(bubble),
                text: bubble!,
                maxWidth: 170,
              ),
            ),
          ),
      ],
    ),
  );
}

/// The coloured top panel with a rounded bottom: the HUD, chips, the big
/// question, the lifeline in use, and on its lower edge [edge] (the timer
/// ring, or the right answer on the reveal).
class QuestionPanel extends StatelessWidget {
  const QuestionPanel({
    super.key,
    required this.color,
    required this.prompt,
    required this.edge,
    this.edgeHeight = TimerRing.size,
    this.hudStart,
    this.hudEnd,
    this.chips = const [],
    this.note,
    this.child,
    this.compact = false,
    this.badge,
    this.sub,
    this.corner,
  });

  /// Top ten: a smaller question, leaving room for the signs.
  final bool compact;

  /// The yellow chip (a board tile's value).
  final String? badge;

  /// Under the chips (the board: who answers).
  final Widget? sub;

  /// The bottom start corner (top ten: the seconds left).
  final Widget? corner;

  final Color color;
  final String prompt;
  final Widget edge;
  final double edgeHeight;
  final Widget? hudStart;
  final Widget? hudEnd;
  final List<(IconData, String)> chips;

  /// The lifeline in use (icon, words).
  final (IconData, String)? note;

  /// Shown under the question inside the panel (picture, emoji).
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final small = theme.textTheme.labelMedium?.copyWith(color: Colors.white);

    Widget chip(IconData icon, String text, Color bg, [Color? fg]) => Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm + 2,
        vertical: AppSpacing.xs,
      ),
      decoration: ShapeDecoration(shape: const StadiumBorder(), color: bg),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: fg ?? Colors.white),
          const SizedBox(width: AppSpacing.xs),
          Flexible(
            child: TintText(text, style: small?.copyWith(color: fg)),
          ),
        ],
      ),
    );

    return Stack(
      alignment: Alignment.bottomCenter,
      children: [
        Container(
          width: double.infinity,
          margin: EdgeInsets.only(bottom: edgeHeight / 2),
          padding: EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.md,
            AppSpacing.lg,
            edgeHeight / 2 + AppSpacing.md,
          ),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color.lerp(color, Colors.white, .16)!, color],
            ),
            borderRadius: const BorderRadius.vertical(
              top: Radius.circular(AppRadius.card),
              bottom: Radius.circular(40),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (hudStart != null || hudEnd != null)
                Row(
                  children: [
                    Expanded(child: hudStart ?? const SizedBox.shrink()),
                    if (hudEnd != null)
                      Expanded(
                        child: Align(
                          alignment: AlignmentDirectional.centerEnd,
                          child: hudEnd!,
                        ),
                      ),
                  ],
                ),
              if (badge != null || chips.any((c) => c.$2.isNotEmpty)) ...[
                if (hudStart != null || hudEnd != null)
                  const SizedBox(height: AppSpacing.md),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: AppSpacing.xs,
                  runSpacing: AppSpacing.xs,
                  children: [
                    for (final (icon, text) in chips)
                      if (text.isNotEmpty)
                        chip(icon, text, Colors.white.withValues(alpha: .2)),
                    if (badge != null)
                      chip(
                        Icons.star_rounded,
                        badge!,
                        context.palette.title,
                        context.palette.ink,
                      ),
                  ],
                ),
              ],
              if (sub != null) ...[const SizedBox(height: AppSpacing.sm), sub!],
              SizedBox(height: compact ? AppSpacing.sm : AppSpacing.md),
              TintText(
                prompt,
                textAlign: TextAlign.center,
                style:
                    (compact
                            ? theme.textTheme.titleLarge
                            : theme.textTheme.headlineSmall)
                        ?.copyWith(color: Colors.white, height: 1.45),
              ),
              if (child != null) ...[
                const SizedBox(height: AppSpacing.md),
                child!,
              ],
              if (note != null) ...[
                const SizedBox(height: AppSpacing.md),
                Center(
                  child: chip(
                    note!.$1,
                    note!.$2,
                    Colors.black.withValues(alpha: .22),
                    context.palette.title,
                  ),
                ),
              ],
            ],
          ),
        ),
        if (corner != null)
          PositionedDirectional(
            start: AppSpacing.lg + AppSpacing.xs,
            bottom: edgeHeight / 2 + AppSpacing.sm,
            child: corner!,
          ),
        SizedBox(
          height: edgeHeight,
          child: Center(child: edge),
        ),
      ],
    );
  }
}

/// The round badge on the question panel's edge: the question number, and
/// under it the seconds left, inside a shrinking ring (red at the end).
class TimerRing extends StatelessWidget {
  const TimerRing({
    super.key,
    required this.number,
    required this.start,
    required this.end,
    required this.now,
    this.caption,
    this.secondsOnly = false,
    this.warnSeconds = 5,
  });

  static const size = 88.0;

  /// A long question (top ten) warns earlier.
  static const longWarnSeconds = 10;

  /// Replaces the seconds under the number («من 10»).
  final String? caption;

  /// The board's sheet: the seconds are the number.
  final bool secondsOnly;
  final int warnSeconds;

  final int number;
  final DateTime? start;
  final DateTime? end;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = context.palette;
    final s = start;
    final e = end;
    var fraction = 1.0;
    int? seconds;
    if (s != null && e != null) {
      final total = math.max(0, e.difference(s).inMilliseconds);
      final left = e.difference(now).inMilliseconds.clamp(0, total);
      fraction = total == 0 ? 0 : left / total;
      seconds = (left / 1000).ceil();
    }
    final ring = seconds != null && seconds <= warnSeconds
        ? theme.colorScheme.error
        : p.title;
    return Semantics(
      label: seconds == null
          ? null
          : context.t('game.seconds_left', {'n': seconds}),
      child: Container(
        width: size,
        height: size,
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(color: p.bg2, shape: BoxShape.circle),
        child: Stack(
          fit: StackFit.expand,
          children: [
            CircularProgressIndicator(
              value: fraction,
              strokeWidth: 6,
              color: ring,
              backgroundColor: Colors.white.withValues(alpha: .12),
            ),
            // A fixed badge: scales down instead of overflowing on big fonts.
            Padding(
              padding: const EdgeInsets.all(AppSpacing.md + 2),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TintText(
                      secondsOnly && seconds != null ? '$seconds' : '$number',
                      style: theme.textTheme.headlineMedium?.copyWith(
                        color: Colors.white,
                        height: 1,
                      ),
                    ),
                    if (caption != null)
                      TintText(
                        caption!,
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: p.sub,
                        ),
                      )
                    else if (seconds != null && !secondsOnly)
                      TintText(
                        context.tc('game.question.seconds_short', {
                          'n': seconds,
                        }),
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: ring,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Breathes slowly (waiting, whose turn it is); still with reduced motion.
class Pulse extends StatefulWidget {
  const Pulse({super.key, required this.child});

  final Widget child;

  @override
  State<Pulse> createState() => _PulseState();
}

class _PulseState extends State<Pulse> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: Motion.verySlow,
  );
  late final Animation<double> _opacity = _c.drive(
    Tween<double>(begin: 1, end: .45),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (Motion.reduced(context)) {
      _c
        ..stop()
        ..value = 0;
    } else if (!_c.isAnimating) {
      _c.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      FadeTransition(opacity: _opacity, child: widget.child);
}
