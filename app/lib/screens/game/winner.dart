import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:brand/brand.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/app_state.dart';
import '../../core/texts.dart';
import '../../models/models.dart';
import '../../ui/look.dart';
import '../../ui/motion.dart';
import '../../ui/pill_button.dart';
import '../../ui/quiz_bot.dart';
import '../../ui/speech_bubble.dart';
import '../../ui/tint_text.dart';
import 'game_inputs.dart';
import 'game_widgets.dart';

/// One place on the podium: a player, or a team with its members.
class _Spot {
  const _Spot({
    required this.place,
    required this.name,
    required this.points,
    required this.ids,
  });

  final int place;
  final String name;
  final int points;
  final List<String> ids;
}

/// The end of the match: a podium that rises (3rd, 2nd, 1st), the bots drop
/// on, a crown and confetti for the winner; awards, the others, a rating
/// of the questions, and «العب مرة أخرى» for the same room and players.
class WinnerPhase extends StatefulWidget {
  const WinnerPhase({super.key, required this.ctx});

  final PhaseContext ctx;

  @override
  State<WinnerPhase> createState() => _WinnerPhaseState();
}

class _WinnerPhaseState extends State<WinnerPhase>
    with TickerProviderStateMixin {
  /// The celebration, once (3.4 s).
  late final AnimationController _show = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 3400),
  );

  /// Rays turning and the winner bouncing, for as long as the page shows.
  late final AnimationController _idle = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 40),
  );
  final _podiumKey = GlobalKey();
  late final Future<List<MatchAward>>? _awards = widget.ctx.finish?.awards();
  int _rating = 0;
  bool _busy = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (Motion.reduced(context)) {
      _show.value = 1;
      _idle.stop();
    } else if (!_show.isAnimating && _show.value == 0) {
      _show.forward().ignore();
      _idle.repeat();
    }
  }

  @override
  void dispose() {
    _show.dispose();
    _idle.dispose();
    super.dispose();
  }

  /// [from]..[to] of the celebration as 0..1.
  double _at(double from, double to, [Curve curve = Curves.linear]) =>
      curve.transform(((_show.value - from) / (to - from)).clamp(0.0, 1.0));

  List<_Spot> _spots(BuildContext context) {
    final s = widget.ctx.state;
    if (s.teams && s.teamStandings.isNotEmpty) {
      return [
        for (final t in s.teamStandings)
          _Spot(
            place: t.place,
            name: widget.ctx.team(context, t.team).$1,
            points: t.points,
            ids: [
              for (final p in s.players)
                if (p.team == t.team) p.userId,
            ],
          ),
      ];
    }
    return [
      for (final st in s.standings)
        _Spot(
          place: st.place,
          name: st.userId == widget.ctx.myId
              ? context.tc('game.you')
              : s.nameOf(st.userId),
          points: st.points,
          ids: [st.userId],
        ),
    ];
  }

  (String, String?) _titles(BuildContext context, List<_Spot> spots) {
    final s = widget.ctx.state;
    final winners = spots.where((x) => x.place == 1).toList();
    if (winners.isEmpty || s.winnerIds.isEmpty || winners.first.points == 0) {
      return (context.tc('game.finished.no_winner'), null);
    }
    final String title;
    if (winners.length > 1) {
      title = context.tc('winner.tie', {
        'names': winners.map((w) => w.name).join('، '),
      });
    } else if (s.teams && s.teamStandings.isNotEmpty) {
      title = context.tc('winner.team', {'team': winners.first.name});
    } else if (winners.first.ids.first == widget.ctx.myId) {
      title = context.tc('winner.you');
    } else {
      title = context.tc('winner.player', {'name': winners.first.name});
    }
    final second = spots.where((x) => x.place > 1).firstOrNull;
    String? sub;
    if (winners.length == 1 && second != null) {
      sub = context.tc('winner.margin', {
        'n': winners.first.points - second.points,
        'name': second.name,
      });
    }
    if (s.teams && winners.length == 1) {
      final names = [
        for (final id in winners.first.ids)
          id == widget.ctx.myId ? context.tc('game.you') : s.nameOf(id),
      ].join('، ');
      sub = sub == null ? names : '$names · $sub';
    }
    return (title, sub);
  }

  Future<void> _again(bool wants) async {
    final f = widget.ctx.finish;
    if (f == null || _busy) return;
    setState(() => _busy = true);
    try {
      await f.playAgain(wants);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _rate(int v) async {
    final f = widget.ctx.finish;
    if (f == null || _rating == v) return;
    setState(() => _rating = v);
    try {
      await f.rate(v);
      if (mounted) gameNote(context, context.tc('winner.rated'));
    } catch (_) {
      if (mounted) setState(() => _rating = 0);
    }
  }

  /// The podium as a picture, with a line of text (and the dashboard's
  /// link); only the text where files cannot be shared.
  Future<void> _share(String title) async {
    final app = context.app;
    final link = app.config?.setting<String>('share.result_link', '') ?? '';
    final text = AppTexts.plain(
      context.t('winner.share_text', {
        'title': title,
        'mode': widget.ctx.finish?.modeName ?? '',
      }),
    );
    final full = link.isEmpty ? text : '$text\n$link';
    final copied = context.tc('waiting.invite_copied');
    final messenger = ScaffoldMessenger.of(context);
    try {
      final boundary =
          _podiumKey.currentContext?.findRenderObject()
              as RenderRepaintBoundary?;
      final image = await boundary?.toImage(pixelRatio: 2);
      final bytes = await image?.toByteData(format: ui.ImageByteFormat.png);
      await SharePlus.instance.share(
        ShareParams(
          text: full,
          files: bytes == null
              ? null
              : [
                  XFile.fromData(
                    bytes.buffer.asUint8List(),
                    mimeType: 'image/png',
                    name: 'result.png',
                  ),
                ],
        ),
      );
    } catch (_) {
      try {
        await SharePlus.instance.share(ShareParams(text: full));
      } catch (_) {
        await Clipboard.setData(ClipboardData(text: full));
        messenger.showSnackBar(SnackBar(content: TintText(copied)));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final ctx = widget.ctx;
    final theme = Theme.of(context);
    final p = context.palette;
    final spots = _spots(context);
    final (title, sub) = _titles(context, spots);
    final top = spots.take(3).toList();
    final rest = spots.skip(3).toList();
    final f = ctx.finish;
    final mine = f?.wantsAgain.contains(ctx.myId) ?? false;
    final agreed = f?.wantsAgain.length ?? 0;
    final total = f?.players ?? ctx.state.players.length;

    return Stack(
      children: [
        Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  AppSpacing.sm,
                  AppSpacing.lg,
                  AppSpacing.md,
                ),
                children: [
                  AnimatedBuilder(
                    animation: _show,
                    builder: (_, child) => Transform.scale(
                      scale: .6 + .4 * _at(.38, .55, Motion.bounce),
                      child: Opacity(opacity: _at(.38, .5), child: child),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.emoji_events_rounded,
                          color: p.title,
                          size: 30,
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Flexible(
                          child: TintText(
                            title,
                            textAlign: TextAlign.center,
                            style: theme.textTheme.headlineSmall?.copyWith(
                              color: p.title,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (sub != null)
                    AnimatedBuilder(
                      animation: _show,
                      builder: (_, child) =>
                          Opacity(opacity: _at(.44, .56), child: child),
                      child: TintText(
                        sub,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: p.sub,
                        ),
                      ),
                    ),
                  const SizedBox(height: AppSpacing.md),
                  RepaintBoundary(
                    key: _podiumKey,
                    child: _Podium(
                      ctx: ctx,
                      spots: top,
                      show: _show,
                      idle: _idle,
                      at: _at,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  if (_awards != null)
                    _Awards(ctx: ctx, awards: _awards, show: _show, at: _at),
                  if (rest.isNotEmpty) ...[
                    const SizedBox(height: AppSpacing.sm),
                    _Rest(ctx: ctx, spots: rest),
                  ],
                  const SizedBox(height: AppSpacing.sm),
                  _Rating(value: _rating, onRate: _rate),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                0,
                AppSpacing.lg,
                AppSpacing.sm,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (f != null)
                    PillButton(
                      icon: mine ? null : Icons.replay_rounded,
                      color: mine ? Colors.white.withValues(alpha: .12) : null,
                      progress: total == 0 ? 0 : agreed / total,
                      label: context.tc(
                        mine ? 'winner.waiting_again' : 'winner.again',
                        {'n': agreed, 'm': total},
                      ),
                      onPressed: _busy ? null : () => _again(!mine),
                    ),
                  const SizedBox(height: AppSpacing.sm),
                  Row(
                    children: [
                      Expanded(
                        child: PillButton(
                          height: 46,
                          color: Colors.white.withValues(alpha: .12),
                          icon: Icons.share_rounded,
                          label: context.tc('winner.share'),
                          onPressed: () => _share(AppTexts.plain(title)),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: PillButton(
                          height: 46,
                          color: Colors.white.withValues(alpha: .12),
                          icon: Icons.grid_view_rounded,
                          label: context.tc('winner.rooms'),
                          onPressed: f?.toRooms,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
        // The confetti falls over everything once.
        Positioned.fill(
          child: IgnorePointer(
            child: AnimatedBuilder(
              animation: _show,
              builder: (_, _) => _show.value <= .4 || _show.value >= 1
                  ? const SizedBox.shrink()
                  : CustomPaint(
                      painter: _Confetti(
                        t: (_show.value - .4) / .6,
                        colors: [
                          p.gold,
                          p.accent,
                          ...p.tiles.take(3),
                          Colors.white,
                        ],
                      ),
                    ),
            ),
          ),
        ),
      ],
    );
  }
}

class _Podium extends StatelessWidget {
  const _Podium({
    required this.ctx,
    required this.spots,
    required this.show,
    required this.idle,
    required this.at,
  });

  final PhaseContext ctx;
  final List<_Spot> spots;
  final Animation<double> show;
  final Animation<double> idle;
  final double Function(double, double, [Curve]) at;

  static const _heights = [128.0, 94.0, 70.0];

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    if (spots.isEmpty) return const SizedBox.shrink();
    // Reading order: 2nd at the start, 1st in the middle, 3rd at the end.
    final order = [if (spots.length > 1) 1, 0, if (spots.length > 2) 2];
    return SizedBox(
      height: 300,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: AnimatedBuilder(
              animation: Listenable.merge([show, idle]),
              builder: (_, _) => Opacity(
                opacity: at(0, .25),
                child: CustomPaint(
                  painter: _Rays(color: p.title, turn: idle.value),
                ),
              ),
            ),
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (final i in order)
                Expanded(
                  flex: i == 0 ? 12 : 10,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: _Column(
                      ctx: ctx,
                      spot: spots[i],
                      rank: i,
                      height: _heights[i],
                      // The blocks rise 3rd, 2nd, 1st.
                      rise: at(.03 + (2 - i) * .07, .2 + (2 - i) * .07),
                      drop: at(.15 + (2 - i) * .06, .33 + (2 - i) * .06),
                      crown: i == 0 ? at(.4, .55) : 0,
                      bob: i == 0 && show.value >= 1
                          ? math.sin(idle.value * math.pi * 2 * 40)
                          : 0,
                      animation: Listenable.merge([show, idle]),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Column extends StatelessWidget {
  const _Column({
    required this.ctx,
    required this.spot,
    required this.rank,
    required this.height,
    required this.rise,
    required this.drop,
    required this.crown,
    required this.bob,
    required this.animation,
  });

  final PhaseContext ctx;
  final _Spot spot;
  final int rank;
  final double height;
  final double rise;
  final double drop;
  final double crown;
  final double bob;
  final Listenable animation;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = context.palette;
    final first = rank == 0;
    final medal = first ? p.podiumFirst : p.podiumOthers;
    final fg = ThemeData.estimateBrightnessForColor(medal) == Brightness.light
        ? p.ink
        : Colors.white;
    final team = spot.ids.length > 1;
    final size = team ? 44.0 : (first ? 84.0 : 66.0);
    final bubble = [for (final id in spot.ids) ?ctx.bubble(id)].firstOrNull;
    BotLook look(String id) {
      final b = ctx.botOf(id);
      return BotLook(
        color: b.color,
        face: first ? 'stars' : 'happy',
        extra: b.extra,
      );
    }

    final bots = Wrap(
      alignment: WrapAlignment.center,
      spacing: -10,
      runSpacing: -14,
      children: [
        for (final id in spot.ids.take(team ? 6 : 1))
          QuizBot(look: look(id), size: size),
      ],
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.bottomCenter,
          children: [
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (first)
                  Transform.translate(
                    offset: Offset(0, -40 * (1 - crown)),
                    child: Transform.scale(
                      scale: crown,
                      child: Icon(
                        Icons.workspace_premium_rounded,
                        color: p.podiumFirst,
                        size: 40,
                      ),
                    ),
                  ),
                Transform.translate(
                  offset: Offset(
                    0,
                    -140 * (1 - Curves.bounceOut.transform(drop)) - 8 * bob,
                  ),
                  child: Opacity(opacity: drop, child: bots),
                ),
              ],
            ),
            if (bubble != null)
              Positioned(
                bottom: size + (first ? 30 : 4),
                child: SpeechBubble(key: ValueKey(bubble), text: bubble),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        TintText(
          spot.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style:
              (first ? theme.textTheme.titleMedium : theme.textTheme.titleSmall)
                  ?.copyWith(color: Colors.white),
        ),
        const SizedBox(height: AppSpacing.xs),
        SizedBox(
          height: height,
          width: double.infinity,
          child: Align(
            alignment: Alignment.bottomCenter,
            child: Transform(
              alignment: Alignment.bottomCenter,
              transform: Matrix4.diagonal3Values(
                1,
                Motion.bounce.transform(rise),
                1,
              ),
              child: Container(
                width: double.infinity,
                height: height,
                padding: const EdgeInsets.only(top: AppSpacing.md),
                decoration: BoxDecoration(
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(22),
                    bottom: Radius.circular(8),
                  ),
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Color.lerp(medal, Colors.white, .45)!,
                      medal,
                      Color.lerp(medal, Colors.black, .18)!,
                    ],
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: medal.withValues(alpha: .5),
                      blurRadius: 30,
                      spreadRadius: -14,
                      offset: const Offset(0, 18),
                    ),
                  ],
                ),
                // The 3rd block is short: the number and points shrink to fit.
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.topCenter,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TintText(
                        '${spot.place}',
                        style: theme.textTheme.displaySmall?.copyWith(
                          color: fg,
                          fontWeight: FontWeight.w800,
                          height: 1,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      TintText(
                        context.tc('game.points', {'n': spot.points}),
                        style: theme.textTheme.labelLarge?.copyWith(color: fg),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// «الأسرع / الأدق / أكبر قفزة», as the dashboard chose.
class _Awards extends StatelessWidget {
  const _Awards({
    required this.ctx,
    required this.awards,
    required this.show,
    required this.at,
  });

  final PhaseContext ctx;
  final Future<List<MatchAward>> awards;
  final Animation<double> show;
  final double Function(double, double, [Curve]) at;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = context.palette;
    return FutureBuilder<List<MatchAward>>(
      future: awards,
      builder: (context, snap) {
        final list = [
          for (final a in snap.data ?? const <MatchAward>[])
            if (const {'fastest', 'accurate', 'climber'}.contains(a.key)) a,
        ];
        if (list.isEmpty) return const SizedBox.shrink();
        String value(MatchAward a) => switch (a.key) {
          'fastest' => context.tc('winner.award.fastest_value', {
            's': ((a.data['avg_ms'] as num? ?? 0) / 1000).toStringAsFixed(1),
          }),
          'accurate' => context.tc('winner.award.accurate_value', {
            'n': a.data['correct'],
            'of': a.data['of'],
          }),
          _ => context.tc('winner.award.climber_value', {
            'from': a.data['from'],
            'to': a.data['to'],
          }),
        };
        final looks = {
          'fastest': (Icons.bolt_rounded, p.accent),
          'accurate': (Icons.track_changes_rounded, BrandColors.success),
          'climber': (Icons.rocket_launch_rounded, p.mode('board').$1),
        };
        return AnimatedBuilder(
          animation: show,
          builder: (_, child) => Opacity(
            opacity: at(.48, .62),
            child: Transform.translate(
              offset: Offset(0, 12 * (1 - at(.48, .62))),
              child: child,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final (i, a) in list.indexed) ...[
                if (i > 0) const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.xs,
                      vertical: AppSpacing.sm,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: .07),
                      borderRadius: BorderRadius.circular(AppRadius.lg + 2),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: .1),
                      ),
                    ),
                    child: Column(
                      children: [
                        Container(
                          width: 30,
                          height: 30,
                          decoration: BoxDecoration(
                            color: looks[a.key]!.$2,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(
                            looks[a.key]!.$1,
                            size: 18,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        TintText(
                          context.tc('winner.award.${a.key}'),
                          textAlign: TextAlign.center,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: p.sub,
                          ),
                        ),
                        TintText(
                          a.userId == ctx.myId
                              ? context.tc('game.you')
                              : ctx.state.nameOf(a.userId),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: theme.textTheme.titleSmall,
                        ),
                        TintText(
                          value(a),
                          textAlign: TextAlign.center,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: p.title,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

/// 4th place and after, two to a row.
class _Rest extends StatelessWidget {
  const _Rest({required this.ctx, required this.spots});

  final PhaseContext ctx;
  final List<_Spot> spots;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = context.palette;
    Widget chip(_Spot x) => GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: ctx.menuFor(x.ids.first),
      child: Container(
        constraints: const BoxConstraints(minHeight: 44),
        padding: const EdgeInsetsDirectional.fromSTEB(
          AppSpacing.sm,
          AppSpacing.xs,
          AppSpacing.md,
          AppSpacing.xs,
        ),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: .07),
          borderRadius: BorderRadius.circular(AppRadius.lg),
          border: Border.all(color: Colors.white.withValues(alpha: .1)),
        ),
        child: Row(
          children: [
            SizedBox(
              width: 24,
              child: TintText(
                '${x.place}',
                textAlign: TextAlign.center,
                style: theme.textTheme.titleSmall?.copyWith(color: p.sub),
              ),
            ),
            const SizedBox(width: AppSpacing.xs),
            QuizBot(look: ctx.botOf(x.ids.first), size: 28),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: TintText(
                x.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelLarge,
              ),
            ),
            TintText('${x.points}', style: theme.textTheme.titleSmall),
          ],
        ),
      ),
    );
    return Column(
      children: [
        for (var i = 0; i < spots.length; i += 2)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: Row(
              children: [
                Expanded(child: chip(spots[i])),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: i + 1 < spots.length
                      ? chip(spots[i + 1])
                      : const SizedBox.shrink(),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// «كيف كانت الأسئلة؟» 👍 👎 (feeds the dashboard's weak-question list).
class _Rating extends StatelessWidget {
  const _Rating({required this.value, required this.onRate});

  final int value;
  final ValueChanged<int> onRate;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = context.palette;
    Widget button(int v, IconData icon, String tip, Color on) => Tooltip(
      message: context.t(tip),
      child: Semantics(
        button: true,
        selected: value == v,
        child: Pressable(
          onTap: () => onRate(v),
          child: AnimatedContainer(
            duration: Motion.of(context, Motion.fast),
            width: 48,
            height: 40,
            decoration: ShapeDecoration(
              shape: StadiumBorder(
                side: BorderSide(color: Colors.white.withValues(alpha: .2)),
              ),
              color: value == v ? on : Colors.transparent,
            ),
            child: Icon(icon, size: 18, color: Colors.white),
          ),
        ),
      ),
    );
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Flexible(
          child: TintText(
            context.tc('winner.rate'),
            style: theme.textTheme.labelMedium?.copyWith(color: p.sub),
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        button(
          1,
          Icons.thumb_up_rounded,
          'winner.rate_up',
          BrandColors.success,
        ),
        const SizedBox(width: AppSpacing.xs),
        button(
          -1,
          Icons.thumb_down_rounded,
          'winner.rate_down',
          theme.colorScheme.error,
        ),
      ],
    );
  }
}

/// Soft rays behind the podium, turning slowly.
class _Rays extends CustomPainter {
  _Rays({required this.color, required this.turn});

  final Color color;
  final double turn;

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height * .45);
    final r = size.width * .8;
    final paint = Paint()
      ..shader = ui.Gradient.radial(c, r, [
        color.withValues(alpha: .14),
        color.withValues(alpha: 0),
      ]);
    const n = 18;
    for (var i = 0; i < n; i++) {
      final a = turn * math.pi * 2 + i * math.pi * 2 / n;
      final path = Path()
        ..moveTo(c.dx, c.dy)
        ..lineTo(c.dx + r * math.cos(a), c.dy + r * math.sin(a))
        ..lineTo(
          c.dx + r * math.cos(a + math.pi / n),
          c.dy + r * math.sin(a + math.pi / n),
        )
        ..close();
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(_Rays old) => old.turn != turn || old.color != color;
}

/// Sixty pieces falling and spinning; the same fall every time.
class _Confetti extends CustomPainter {
  _Confetti({required this.t, required this.colors});

  final double t;
  final List<Color> colors;

  @override
  void paint(Canvas canvas, Size size) {
    final r = math.Random(7);
    for (var i = 0; i < 60; i++) {
      final x0 = r.nextDouble() * size.width;
      final drift = (r.nextDouble() - .5) * 160;
      final speed = .7 + r.nextDouble() * .5;
      final spin = (r.nextDouble() - .5) * 12;
      final wait = r.nextDouble() * .25;
      final k = ((t - wait) / (1 - wait) * speed).clamp(0.0, 1.0);
      if (k <= 0 || k >= 1) continue;
      final y = -20 + (size.height + 60) * Curves.easeIn.transform(k);
      final paint = Paint()
        ..color = colors[i % colors.length].withValues(alpha: 1 - k * .6);
      canvas.save();
      canvas.translate(x0 + drift * k, y);
      canvas.rotate(spin * k);
      if (i % 3 == 0) {
        canvas.drawCircle(Offset.zero, 4, paint);
      } else {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(-3, -6, 6, 12),
            const Radius.circular(2),
          ),
          paint,
        );
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_Confetti old) => old.t != t;
}
