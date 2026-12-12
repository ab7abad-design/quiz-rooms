import 'dart:math' as math;

import 'package:brand/brand.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/app_state.dart';
import '../../models/game.dart';
import '../../ui/look.dart';
import '../../ui/motion.dart';
import '../../ui/pill_button.dart';
import '../../ui/quiz_bot.dart';
import '../../ui/speech_bubble.dart';
import '../../ui/tint_text.dart';
import 'game_inputs.dart';
import 'game_look.dart';
import 'game_widgets.dart';

/// Who a side is, in words: the team's name, or the player's.
String sideName(BuildContext context, PhaseContext ctx, GameSide side) =>
    side.team != null ? ctx.team(context, side.team!).$1 : side.name ?? '';

/// Board: who is on turn (picking) or who answers (the question, the rule
/// card), and when the question passed on.
class SideLine extends StatelessWidget {
  const SideLine({super.key, required this.ctx, this.style});

  final PhaseContext ctx;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final s = ctx.state;
    final side = s.side;
    if (side == null) return const SizedBox.shrink();
    final mine = ctx.canAnswer;
    final team = side.team != null;
    final name = sideName(context, ctx, side);
    final params = {'team': name, 'name': team ? side.leaderName ?? '' : name};
    final String text;
    if (s.phase == GamePhase.board) {
      text = team
          ? context.tc(
              mine ? 'game.board.turn_my_team' : 'game.board.turn_team',
              params,
            )
          : context.tc(
              mine ? 'game.board.turn_me' : 'game.board.turn_player',
              params,
            );
    } else if (side.transfer) {
      text = context.tc(
        mine ? 'game.board.passed_me' : 'game.board.passed_player',
        {'name': name},
      );
    } else {
      text = team
          ? context.tc(
              mine ? 'game.board.answers_my_team' : 'game.board.answers_team',
              params,
            )
          : context.tc(
              mine ? 'game.board.answers_me' : 'game.board.answers_player',
              params,
            );
    }
    return AnimatedSwitcher(
      duration: Motion.of(context, Motion.fast),
      child: TintText(
        text,
        key: ValueKey(text),
        textAlign: TextAlign.center,
        style:
            style ??
            Theme.of(context).textTheme.titleSmall
                ?.copyWith(color: context.palette.title),
      ),
    );
  }
}

/// The reveal: who took the tile, or that it burned.
class BoardResult extends StatelessWidget {
  const BoardResult({super.key, required this.ctx});

  final PhaseContext ctx;

  @override
  Widget build(BuildContext context) {
    final cell = ctx.state.board?.playing;
    if (cell == null) return const SizedBox.shrink();
    final winner = cell.winner;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      child: FeedbackLine(
        kind: winner == null ? 'bad' : 'good',
        // The cross is the line's icon: ✕ is not in the bundled fonts.
        text: winner == null
            ? context.tc('game.board.burned_line')
            : context.tc('game.board.won', {
                'name': ctx.winnerLook(context, winner).$1,
              }),
      ),
    );
  }
}

/// The board screen: the category cards, and under them the panel with
/// whose turn it is, the sides with their points and my lifelines.
class BoardPhase extends StatelessWidget {
  const BoardPhase({super.key, required this.ctx});

  final PhaseContext ctx;

  /// Less room than this: the lifelines scroll with the board.
  static const _fullPanelHeight = 460.0;

  @override
  Widget build(BuildContext context) {
    final s = ctx.state;
    if (s.board == null) {
      return const Center(child: CircularProgressIndicator());
    }
    return LayoutBuilder(
      builder: (context, box) {
        final roomy = box.maxHeight >= _fullPanelHeight;
        return Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.md,
                  AppSpacing.sm,
                  AppSpacing.md,
                  AppSpacing.md,
                ),
                children: [
                  BoardGrid(ctx: ctx),
                  if (!roomy) _MyLifelines(ctx: ctx),
                ],
              ),
            ),
            // My pick is on its way: show it moves, the board is locked.
            if (ctx.canAnswer && ctx.onPick == null)
              const LinearProgressIndicator(minHeight: 3),
            _TurnPanel(ctx: ctx, lifelines: roomy),
          ],
        );
      },
    );
  }
}

/// Two columns of category cards.
class BoardGrid extends StatelessWidget {
  const BoardGrid({super.key, required this.ctx, this.still = false});

  final PhaseContext ctx;

  /// Behind the question sheet: no entrance motion.
  final bool still;

  @override
  Widget build(BuildContext context) {
    final board = ctx.state.board!;
    final cats = board.categories;

    Widget card(int i) {
      final c = _CategoryBlock(ctx: ctx, index: i, still: still);
      return still ? c : Enter(index: i, child: c);
    }

    return Column(
      children: [
        for (var i = 0; i < cats.length; i += 2)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: Row(
              children: [
                Expanded(child: card(i)),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: i + 1 < cats.length
                      ? card(i + 1)
                      : const SizedBox.shrink(),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// One category: its picture with a yellow name banner, and its point
/// tiles: one column, or one on each side with two questions per level.
class _CategoryBlock extends StatelessWidget {
  const _CategoryBlock({
    required this.ctx,
    required this.index,
    required this.still,
  });

  static const _tileHeight = 48.0;
  static const _tileWidth = 44.0;
  static const _wideTile = 60.0;

  final PhaseContext ctx;
  final int index;
  final bool still;

  @override
  Widget build(BuildContext context) {
    final board = ctx.state.board!;
    final theme = Theme.of(context);
    final p = context.palette;
    final (id: id, name: name) = board.categories[index];
    final color = p.tiles[index % p.tiles.length];
    final image = ctx.categoryImages[id];
    final two = board.perLevel > 1;
    final rows = math.max(board.levels.length, 1);
    final height =
        rows * _tileHeight + (rows - 1) * AppSpacing.xs + AppSpacing.xs * 2;

    Widget column(int slot) => SizedBox(
      width: two ? _tileWidth : _wideTile,
      child: Column(
        children: [
          for (final (i, l) in board.levels.indexed) ...[
            if (i > 0) const SizedBox(height: AppSpacing.xs),
            Expanded(
              child: _Tile(
                ctx: ctx,
                category: name,
                categoryId: id,
                level: l.level,
                points: l.points,
                slot: slot,
                still: still,
                // Tiles pop in scattered, not row by row.
                step: (index * 3 + i * 5 + slot * 2) % 8,
              ),
            ),
          ],
        ],
      ),
    );

    return Container(
      height: height + 2,
      padding: const EdgeInsets.all(AppSpacing.xs),
      decoration: BoxDecoration(
        color: Color.alphaBlend(Colors.white.withValues(alpha: .08), p.bg2),
        borderRadius: BorderRadius.circular(AppRadius.lg + 4),
        border: Border.all(color: Colors.white.withValues(alpha: .1)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          column(1),
          const SizedBox(width: AppSpacing.xs),
          Expanded(
            child: Container(
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(AppRadius.lg - 1),
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color.lerp(color, Colors.white, .15)!,
                    Color.lerp(color, p.bg2, .55)!,
                  ],
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: image == null
                        ? const Icon(
                            Icons.quiz_rounded,
                            size: 38,
                            color: Colors.white,
                          )
                        : Image.network(
                            image,
                            fit: BoxFit.cover,
                            excludeFromSemantics: true,
                            errorBuilder: (_, _, _) => const SizedBox.shrink(),
                          ),
                  ),
                  Container(
                    color: p.title,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 3,
                      vertical: AppSpacing.xs,
                    ),
                    child: TintText(
                      name,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: p.ink,
                        height: 1.2,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (two) ...[const SizedBox(width: AppSpacing.xs), column(2)],
        ],
      ),
    );
  }
}

/// One point tile: white while open; taken = the winner's colour with a ✓;
/// burned = ✕; the one being played glows.
class _Tile extends StatelessWidget {
  const _Tile({
    required this.ctx,
    required this.category,
    required this.categoryId,
    required this.level,
    required this.points,
    required this.slot,
    required this.still,
    required this.step,
  });

  final PhaseContext ctx;
  final String category;
  final String categoryId;
  final int level;
  final int points;
  final int slot;
  final bool still;
  final int step;

  @override
  Widget build(BuildContext context) {
    final s = ctx.state;
    final theme = Theme.of(context);
    final p = context.palette;
    final cell = s.board!.cell(categoryId, level, slot);
    final state = cell?.state ?? 'empty';
    final open = state == 'open';
    final used = state == 'used';
    final mine = ctx.canAnswer;
    final winner = cell?.winner;
    // Still being played: neither won nor burned yet.
    final playing =
        used &&
        winner == null &&
        (cell?.current ?? false) &&
        (s.phase == GamePhase.rule ||
            s.phase == GamePhase.question ||
            s.phase == GamePhase.bluffPick);
    final look = winner == null ? null : ctx.winnerLook(context, winner);

    final bg = open
        ? Colors.white.withValues(alpha: mine ? 1 : .85)
        : playing
        ? ctx.colors(context).$2
        : look?.$2 ?? Colors.white.withValues(alpha: used ? .14 : .05);
    // Light team and bot colours need a dark tick.
    final fg = open
        ? p.ink
        : look == null && !playing
        ? Colors.white.withValues(alpha: .8)
        : ThemeData.estimateBrightnessForColor(bg) == Brightness.light
        ? p.ink
        : Colors.white;

    final params = {'category': category, 'n': points};
    final label = open || playing
        ? context.t('game.board.tile', params)
        : look != null
        ? context.t('game.board.tile_won', {...params, 'name': look.$1})
        : used
        ? context.t('game.board.tile_burned', params)
        : context.t('game.board.empty');

    void tap() {
      if (used) {
        gameNote(context, context.tc('game.board.tile_taken'));
      } else if (open && !mine) {
        final side = s.side;
        if (side == null) return;
        gameNote(
          context,
          context.tc('game.board.not_turn', {
            'name': side.leaderName ?? side.name ?? '',
          }),
        );
      } else if (open) {
        ctx.onPick?.call(categoryId, level, slot);
      }
    }

    final tile = Semantics(
      button: open,
      enabled: open && mine,
      label: label,
      excludeSemantics: true,
      child: Pressable(
        onTap: still ? null : tap,
        child: AnimatedContainer(
          duration: Motion.of(context, Motion.fast),
          width: double.infinity,
          height: double.infinity,
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 3),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(AppRadius.md),
          ),
          child: open
              ? FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Directionality(
                    textDirection: TextDirection.ltr,
                    child: TintText(
                      '$points',
                      style: theme.textTheme.labelLarge?.copyWith(color: fg),
                    ),
                  ),
                )
              : Icon(
                  playing
                      ? Icons.more_horiz_rounded
                      : look != null
                      ? Icons.check_rounded
                      : used
                      ? Icons.close_rounded
                      : Icons.remove_rounded,
                  size: 20,
                  color: fg,
                ),
        ),
      ),
    );
    if (still) return tile;

    final reduced = Motion.reduced(context);
    final wait = Motion.stagger.inMilliseconds * step;
    final total = wait + Motion.medium.inMilliseconds;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: reduced ? 1 : 0, end: 1),
      duration: Duration(milliseconds: total),
      builder: (_, v, child) {
        final t = ((v * total - wait) / Motion.medium.inMilliseconds)
            .clamp(0.0, 1.0)
            .toDouble();
        return Transform.scale(
          scale: .6 + .4 * Motion.bounce.transform(t),
          child: Opacity(opacity: t, child: child),
        );
      },
      child: tile,
    );
  }
}

/// Under the board: whose turn, the team cards (or the players), and my
/// lifelines.
class _TurnPanel extends StatelessWidget {
  const _TurnPanel({required this.ctx, required this.lifelines});

  final PhaseContext ctx;
  final bool lifelines;

  @override
  Widget build(BuildContext context) {
    final s = ctx.state;
    final p = context.palette;
    final side = s.side;
    final who = side?.userId ?? side?.leaderId;
    final teams = <int>{
      for (final t in s.teamStandings) t.team,
      for (final pl in s.players) ?pl.team,
    }.toList()..sort();

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.md,
        AppSpacing.md,
        AppSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: p.bg1,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(AppRadius.sheet),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (who != null) ...[
                QuizBot(look: ctx.botOf(who), size: 28),
                const SizedBox(width: AppSpacing.sm),
              ],
              Flexible(child: SideLine(ctx: ctx)),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          LayoutBuilder(
            builder: (context, box) {
              final team = s.teams && teams.isNotEmpty;
              final children = team
                  ? [for (final t in teams) _TeamScore(ctx: ctx, team: t)]
                  : [
                      for (final pl in s.players)
                        _PlayerScore(ctx: ctx, player: pl),
                    ];
              if (team && teams.length <= 2) {
                return Row(
                  children: [
                    for (final (i, c) in children.indexed) ...[
                      if (i > 0) const SizedBox(width: AppSpacing.sm),
                      Expanded(child: c),
                    ],
                  ],
                );
              }
              return SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                clipBehavior: Clip.none,
                child: ConstrainedBox(
                  constraints: BoxConstraints(minWidth: box.maxWidth),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      for (final c in children)
                        Padding(
                          padding: const EdgeInsetsDirectional.only(
                            end: AppSpacing.sm,
                          ),
                          child: team ? SizedBox(width: 148, child: c) : c,
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
          if (lifelines) _MyLifelines(ctx: ctx),
        ],
      ),
    );
  }
}

/// A team: colour, name, its members' bots (tap one for their menu), points.
class _TeamScore extends StatelessWidget {
  const _TeamScore({required this.ctx, required this.team});

  final PhaseContext ctx;
  final int team;

  @override
  Widget build(BuildContext context) {
    final s = ctx.state;
    final theme = Theme.of(context);
    final (name, color) = ctx.team(context, team);
    final members = s.players.where((p) => p.team == team).toList();
    final points =
        s.teamStandings.where((t) => t.team == team).firstOrNull?.points ?? 0;
    final turn = s.side?.team == team;
    final bubble = [for (final m in members) ?ctx.bubble(m.userId)].firstOrNull;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        _TurnFrame(
          turn: turn,
          color: color,
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 9,
                          height: 9,
                          decoration: BoxDecoration(
                            color: color,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: AppSpacing.xs),
                        Flexible(
                          child: TintText(
                            name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelLarge,
                          ),
                        ),
                      ],
                    ),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          for (final m in members)
                            Tooltip(
                              message: m.name,
                              child: GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: ctx.menuFor(m.userId),
                                child: SizedBox(
                                  width: 32,
                                  height: 36,
                                  child: Center(
                                    child: QuizBot(
                                      look: ctx.botOf(m.userId),
                                      size: 28,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              TintText(
                '$points',
                style: theme.textTheme.titleLarge?.copyWith(
                  color: turn ? Colors.white : context.palette.sub,
                ),
              ),
            ],
          ),
        ),
        if (bubble != null)
          PositionedDirectional(
            start: AppSpacing.md,
            bottom: 60,
            child: IgnorePointer(
              child: SpeechBubble(key: ValueKey(bubble), text: bubble),
            ),
          ),
      ],
    );
  }
}

class _PlayerScore extends StatelessWidget {
  const _PlayerScore({required this.ctx, required this.player});

  final PhaseContext ctx;
  final GamePlayer player;

  @override
  Widget build(BuildContext context) {
    final s = ctx.state;
    final theme = Theme.of(context);
    final p = context.palette;
    final id = player.userId;
    final turn = s.side?.userId == id;
    final points =
        s.standings.where((x) => x.userId == id).firstOrNull?.points ?? 0;
    final bubble = ctx.bubble(id);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: ctx.menuFor(id),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          _TurnFrame(
            turn: turn,
            color: p.title,
            child: SizedBox(
              width: 52,
              child: Column(
                children: [
                  QuizBot(look: ctx.botOf(id), size: 32),
                  TintText(
                    id == ctx.myId ? context.tc('game.you') : player.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(color: p.sub),
                  ),
                  TintText(
                    '$points',
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: turn ? p.title : Colors.white,
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (bubble != null)
            PositionedDirectional(
              start: 0,
              bottom: 78,
              child: IgnorePointer(
                child: SpeechBubble(key: ValueKey(bubble), text: bubble),
              ),
            ),
        ],
      ),
    );
  }
}

/// The card of the side on turn glows and breathes.
class _TurnFrame extends StatelessWidget {
  const _TurnFrame({
    required this.turn,
    required this.color,
    required this.child,
  });

  final bool turn;
  final Color color;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    const radius = BorderRadius.all(Radius.circular(AppRadius.lg + 2));
    return Stack(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.sm,
            vertical: AppSpacing.xs + 2,
          ),
          decoration: BoxDecoration(
            color: turn
                ? color.withValues(alpha: .2)
                : Colors.white.withValues(alpha: .05),
            borderRadius: radius,
          ),
          child: child,
        ),
        if (turn)
          Positioned.fill(
            child: IgnorePointer(
              child: Pulse(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: radius,
                    border: Border.all(color: color, width: 2),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// «وسائلك»: on my turn, before the tile, tap one to use it on this tile's
/// question (if it does not suit that question it is not spent).
class _MyLifelines extends StatelessWidget {
  const _MyLifelines({required this.ctx});

  final PhaseContext ctx;

  @override
  Widget build(BuildContext context) {
    final s = ctx.state;
    final all = s.boardLifelines;
    if (all.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final p = context.palette;
    final none = s.lifelineUsesLeft == 0;

    void tap(LifelineOption l) {
      if (l.usesLeft <= 0 || none) {
        gameNote(context, context.tc('game.board.lifeline_used_up'));
      } else if (!ctx.canAnswer) {
        gameNote(context, context.tc('game.board.lifeline_turn'));
      } else if (l.needsTarget) {
        gameNote(
          context,
          context.tc('game.board.lifeline_on_card', {'name': l.name}),
        );
      } else {
        ctx.onPlan?.call(ctx.planned == l.key ? null : l.key);
      }
    }

    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.sm),
      child: Row(
        children: [
          TintText(
            context.tc('game.board.lifelines'),
            style: theme.textTheme.labelSmall?.copyWith(color: p.sub),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final l in all)
                    Builder(
                      builder: (context) {
                        final on = ctx.planned == l.key;
                        final open = ctx.canAnswer && l.usesLeft > 0 && !none;
                        return Padding(
                          padding: const EdgeInsetsDirectional.only(
                            end: AppSpacing.xs + 2,
                          ),
                          child: Tooltip(
                            message: l.description,
                            child: Semantics(
                              button: true,
                              enabled: open,
                              selected: on,
                              child: Pressable(
                                onTap: () => tap(l),
                                child: AnimatedOpacity(
                                  duration: Motion.of(context, Motion.fast),
                                  opacity: open || on ? 1 : .45,
                                  child: AnimatedContainer(
                                    duration: Motion.of(context, Motion.fast),
                                    constraints: const BoxConstraints(
                                      minHeight: 44,
                                    ),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: AppSpacing.sm + 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: on
                                          ? Colors.white
                                          : Colors.white.withValues(alpha: .06),
                                      borderRadius: BorderRadius.circular(
                                        AppRadius.md,
                                      ),
                                      border: Border.all(
                                        color: Colors.white.withValues(
                                          alpha: on ? 1 : .14,
                                        ),
                                      ),
                                    ),
                                    child: Row(
                                      children: [
                                        Icon(
                                          lifelineIcon(l.key),
                                          size: 18,
                                          color: on ? p.ink : Colors.white,
                                        ),
                                        const SizedBox(width: AppSpacing.xs),
                                        TintText(
                                          l.name,
                                          style: theme.textTheme.labelSmall
                                              ?.copyWith(
                                                color: on
                                                    ? p.ink
                                                    : Colors.white,
                                              ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
