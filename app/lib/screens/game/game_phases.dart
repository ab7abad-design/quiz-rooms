import 'package:brand/brand.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/app_state.dart';
import '../../models/game.dart';
import 'game_inputs.dart';
import 'game_widgets.dart';

Widget phaseBody(PhaseContext ctx) => switch (ctx.state.phase) {
  GamePhase.intro => IntroPhase(ctx: ctx),
  GamePhase.transition => TransitionPhase(ctx: ctx),
  GamePhase.rule => RulePhase(ctx: ctx),
  GamePhase.question => QuestionPhase(ctx: ctx),
  GamePhase.bluffPick => BluffPickPhase(ctx: ctx),
  GamePhase.reveal => RevealPhase(ctx: ctx),
  GamePhase.results => ResultsPhase(ctx: ctx),
  GamePhase.finished => FinishedPhase(ctx: ctx),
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

// --- Before the first question ------------------------------------------------

class IntroPhase extends StatelessWidget {
  const IntroPhase({super.key, required this.ctx});

  final PhaseContext ctx;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListView(
      padding: _pad,
      children: [
        Icon(Icons.lightbulb, size: 56, color: theme.colorScheme.primary),
        _gap,
        Text(
          context.t('game.intro.title'),
          textAlign: TextAlign.center,
          style: theme.textTheme.headlineSmall,
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(
          context.t('game.intro.body'),
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyLarge,
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(
          context.t('game.intro.rounds', {'n': ctx.state.totalRounds}),
          textAlign: TextAlign.center,
          style: theme.textTheme.titleMedium,
        ),
        _gap,
        PlayersStrip(ctx: ctx, showReady: true),
      ],
    );
  }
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
        ? context.t('game.round', params)
        : context.t(current.textKey, params);
    final count = current?.animation == 'countdown'
        ? (remaining.inMilliseconds / 1000).ceil().clamp(1, 9)
        : null;

    return Center(
      child: AnimatedSwitcher(
        duration: _anim(context, 250),
        transitionBuilder: (child, a) => ScaleTransition(
          scale: CurvedAnimation(parent: a, curve: Curves.easeOutBack),
          child: FadeTransition(opacity: a, child: child),
        ),
        child: Column(
          key: ValueKey('${current?.key}$count'),
          mainAxisSize: MainAxisSize.min,
          children: [
            if (count != null)
              Directionality(
                textDirection: TextDirection.ltr,
                child: Text(
                  '$count',
                  style: theme.textTheme.displayLarge?.copyWith(
                    color: theme.colorScheme.primary,
                  ),
                ),
              ),
            Padding(
              padding: _pad,
              child: Text(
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

class RulePhase extends StatelessWidget {
  const RulePhase({super.key, required this.ctx});

  final PhaseContext ctx;

  @override
  Widget build(BuildContext context) {
    final s = ctx.state;
    final rule = s.rule;
    final theme = Theme.of(context);
    if (rule == null) return const Center(child: CircularProgressIndicator());
    final opens = s.lifelineOpensAt;
    final lifelinesOpen = opens == null || !ctx.now().isBefore(opens);

    return ListView(
      padding: _pad,
      children: [
        TweenAnimationBuilder<double>(
          tween: Tween(begin: 0.85, end: 1),
          duration: _anim(context, 400),
          curve: Curves.easeOutBack,
          builder: (context, v, child) =>
              Transform.scale(scale: v, child: child),
          child: Card(
            child: Padding(
              padding: _pad,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    context.t('game.rule.title'),
                    style: theme.textTheme.labelLarge,
                  ),
                  if (rule.categoryName.isNotEmpty)
                    Text(
                      context.t('game.rule.category', {
                        'name': rule.categoryName,
                      }),
                      style: theme.textTheme.bodyMedium,
                    ),
                  const SizedBox(height: AppSpacing.sm),
                  Text(rule.formatName, style: theme.textTheme.headlineSmall),
                  Text(
                    context.t(
                      rule.formatKey == 'top_ten' && rule.topTenAttempts == 1
                          ? 'game.format.top_ten.how_one'
                          : 'game.format.${rule.formatKey}.how',
                      {'attempts': rule.topTenAttempts},
                    ),
                    style: theme.textTheme.bodyLarge,
                  ),
                  const Divider(height: AppSpacing.xl),
                  _RuleLine(
                    icon: rule.scoringKey == 'speed'
                        ? Icons.bolt
                        : Icons.check_circle_outline,
                    name: rule.scoringName,
                    how: context.t('game.scoring.${rule.scoringKey}.how'),
                  ),
                  for (final a in rule.addons)
                    _RuleLine(
                      icon: a.key == 'memory' ? Icons.visibility : Icons.flag,
                      name: a.name,
                      how: context.t(
                        a.key == 'first_correct' && rule.formatKey == 'top_ten'
                            ? 'game.addon.first_correct.top_ten'
                            : 'game.addon.${a.key}.how',
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        _gap,
        if (s.myLifeline != null)
          FeedbackLine(kind: 'good', text: context.t('game.lifeline.chosen'))
        else if (s.lifelines.isNotEmpty && lifelinesOpen) ...[
          Text(
            context.t('game.lifeline.title'),
            style: theme.textTheme.titleMedium,
          ),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              for (final l in s.lifelines)
                Tooltip(
                  message: l.description,
                  child: ActionChip(
                    avatar: const Icon(Icons.support),
                    label: Text(
                      context.t('game.lifeline.option', {
                        'name': l.name,
                        'n': l.usesLeft,
                      }),
                    ),
                    onPressed: () => _pick(context, l),
                  ),
                ),
            ],
          ),
        ],
      ],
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
              ListTile(title: Text(context.t('game.lifeline.pick_target'))),
              for (final p in others)
                ListTile(
                  leading: const Icon(Icons.ac_unit),
                  title: Text(p.name),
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

class _RuleLine extends StatelessWidget {
  const _RuleLine({required this.icon, required this.name, required this.how});

  final IconData icon;
  final String name;
  final String how;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: theme.colorScheme.primary),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(text: name, style: theme.textTheme.titleSmall),
                  TextSpan(text: ' — $how'),
                ],
              ),
              style: theme.textTheme.bodyMedium,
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

    // «الذاكرة»: the content shows first, then disappears.
    if (q.memory && q.opensAt != null && now.isBefore(q.opensAt!)) {
      return ListView(
        padding: _pad,
        children: [
          Text(
            context.t('game.question.memorize'),
            textAlign: TextAlign.center,
            style: theme.textTheme.headlineSmall,
          ),
          _gap,
          if (q.media != null)
            QuestionMediaView(media: q.media!, url: ctx.mediaUrl),
        ],
      );
    }

    final frozen = me.frozenUntil != null && now.isBefore(me.frozenUntil!);
    final answered = s.players.where((p) => p.answered).length;
    final line = outcomeLine(context, ctx.outcome);
    final hint = me.hint;
    final reading = q.opensAt != null && now.isBefore(q.opensAt!);

    final answerArea = Column(
      key: const ValueKey('answer'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (hint != null) ...[
          const SizedBox(height: AppSpacing.md),
          FeedbackLine(kind: 'info', text: hintText(context, hint)),
        ],
        if (line != null) ...[const SizedBox(height: AppSpacing.md), line],
        _gap,
        if (frozen)
          FeedbackLine(
            kind: 'bad',
            text: context.t('game.question.frozen', {
              's': ctx.left(me.frozenUntil).inSeconds + 1,
            }),
          )
        else
          switch (rule.formatKey) {
            'mcq' => ChoiceInput(ctx: ctx),
            'top_ten' => TopTenInput(ctx: ctx),
            'order' => OrderInput(ctx: ctx),
            'bluff' => BluffWriteInput(ctx: ctx),
            _ => TypedInput(ctx: ctx),
          },
        if (me.finished) ...[
          _gap,
          FeedbackLine(
            kind: 'info',
            text: context.t('game.question.answered_wait', {
              'n': answered,
              'm': s.players.length,
            }),
          ),
        ],
      ],
    );

    return ListView(
      padding: _pad,
      children: [
        if (s.side != null) ...[
          SideBanner(ctx: ctx),
          const SizedBox(height: AppSpacing.md),
        ],
        Text(q.prompt, style: theme.textTheme.headlineSmall),
        if (q.media != null && !q.memory) ...[
          const SizedBox(height: AppSpacing.md),
          QuestionMediaView(media: q.media!, url: ctx.mediaUrl),
        ],
        AnimatedSize(
          duration: _anim(context, 350),
          curve: Curves.easeOutCubic,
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
        _gap,
        PlayersStrip(ctx: ctx),
      ],
    );
  }
}

String hintText(BuildContext context, Map<String, dynamic> hint) =>
    switch (hint['kind']) {
      'first_letter' => context.t('game.hint.first_letter', {
        'text': hint['text'],
      }),
      'item' => context.t('game.hint.item', {
        'text': hint['text'],
        'position': hint['position'],
      }),
      'answer' => context.t('game.hint.answer', {
        'text': hint['text'],
        'position': hint['position'],
      }),
      _ => '${hint['text'] ?? ''}',
    };

class BluffPickPhase extends StatelessWidget {
  const BluffPickPhase({super.key, required this.ctx});

  final PhaseContext ctx;

  @override
  Widget build(BuildContext context) {
    final s = ctx.state;
    final me = s.me ?? const GameMe();
    final theme = Theme.of(context);
    final answered = s.players.where((p) => p.answered).length;
    return ListView(
      padding: _pad,
      children: [
        Text(s.question?.prompt ?? '', style: theme.textTheme.headlineSmall),
        const SizedBox(height: AppSpacing.sm),
        Text(context.t('game.bluff.pick'), style: theme.textTheme.titleMedium),
        _gap,
        if (me.wroteCorrect)
          FeedbackLine(kind: 'good', text: context.t('game.bluff.no_pick'))
        else if (me.pick != null)
          FeedbackLine(
            kind: 'info',
            text: context.t('game.question.answered_wait', {
              'n': answered,
              'm': s.players.length,
            }),
          )
        else
          for (final o in s.pickOptions)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: OutlinedButton(
                onPressed: () => ctx.onAnswer(PickAnswer(o.key)),
                child: Text(o.text),
              ),
            ),
        _gap,
        PlayersStrip(ctx: ctx),
      ],
    );
  }
}

// --- After the question ---------------------------------------------------------

class RevealPhase extends StatelessWidget {
  const RevealPhase({super.key, required this.ctx});

  final PhaseContext ctx;

  @override
  Widget build(BuildContext context) {
    final s = ctx.state;
    final r = s.reveal;
    final theme = Theme.of(context);
    final format = s.rule?.formatKey ?? '';
    if (r == null) return const Center(child: CircularProgressIndicator());
    final mine = s.me?.points ?? 0;
    final rankPoints = s.rule?.rankPointsFor(teams: s.teams) ?? const <int>[];
    final correctAnswers = [
      for (final a in r.answers)
        if (a.correct) a,
    ];

    String findersOf(int position) => [
      for (final p in r.players)
        if (p.found.contains(position)) p.name,
    ].join('، ');

    return ListView(
      padding: _pad,
      children: [
        Text(s.question?.prompt ?? '', style: theme.textTheme.titleLarge),
        _gap,
        Center(
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0.5, end: 1),
            duration: _anim(context, 450),
            curve: Curves.easeOutBack,
            builder: (context, v, child) =>
                Transform.scale(scale: v, child: child),
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: Text(
                context.t('game.reveal.your_points', {'n': mine}),
                style: theme.textTheme.displaySmall?.copyWith(
                  color: mine > 0
                      ? BrandColors.success
                      : theme.colorScheme.outline,
                ),
              ),
            ),
          ),
        ),
        _gap,
        Text(
          context.t('game.reveal.title'),
          style: theme.textTheme.titleMedium,
        ),
        const SizedBox(height: AppSpacing.sm),
        ...switch (format) {
          'bluff' => [
            for (final b in r.bluff)
              _RevealTile(
                good: b.correct,
                title: b.text,
                subtitle: [
                  if (b.authors.isNotEmpty)
                    context.t('game.reveal.authors', {
                      'names': b.authors.join('، '),
                    }),
                  if (b.pickers.isNotEmpty)
                    context.t('game.reveal.pickers', {
                      'names': b.pickers.join('، '),
                    }),
                ].join(' · '),
              ),
          ],
          'top_ten' => [
            for (final a in r.answers)
              _RevealTile(
                good: findersOf(a.position).isNotEmpty,
                leading: '${a.position}',
                title: a.text,
                trailing: a.position >= 1 && a.position <= rankPoints.length
                    ? context.t('game.points_short', {
                        'n': rankPoints[a.position - 1],
                      })
                    : null,
                subtitle: findersOf(a.position).isEmpty
                    ? null
                    : context.t('game.reveal.found_by', {
                        'names': findersOf(a.position),
                      }),
              ),
          ],
          'order' => [
            for (final a in r.answers)
              _RevealTile(good: true, leading: '${a.position}', title: a.text),
          ],
          _ => [
            for (final a in correctAnswers)
              _RevealTile(good: true, title: a.text),
          ],
        },
        _gap,
        for (final p in r.players)
          ListTile(
            dense: true,
            leading: Icon(
              p.correct ? Icons.check_circle : Icons.remove_circle_outline,
              color: p.correct
                  ? BrandColors.success
                  : theme.colorScheme.outline,
            ),
            title: Text(p.userId == ctx.myId ? context.t('game.you') : p.name),
            subtitle: p.lifelineName == null
                ? null
                : Text(
                    context.t('game.reveal.used_lifeline', {
                      'name': p.lifelineName,
                    }),
                  ),
            trailing: Text(
              context.t('game.points_short', {'n': p.points}),
              style: theme.textTheme.titleMedium,
            ),
          ),
      ],
    );
  }
}

class _RevealTile extends StatelessWidget {
  const _RevealTile({
    required this.good,
    required this.title,
    this.subtitle,
    this.leading,
    this.trailing,
  });

  final bool good;
  final String title;
  final String? subtitle;
  final String? leading;
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = good ? BrandColors.success : theme.colorScheme.outline;
    return Card(
      margin: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: ListTile(
        leading: leading == null
            ? Icon(
                good ? Icons.check_circle : Icons.circle_outlined,
                color: color,
              )
            : CircleAvatar(
                backgroundColor: color.withValues(alpha: 0.15),
                child: Text(leading!, style: TextStyle(color: color)),
              ),
        title: Text(title),
        subtitle: subtitle == null || subtitle!.isEmpty
            ? null
            : Text(subtitle!),
        trailing: trailing == null
            ? null
            : Text(trailing!, style: theme.textTheme.titleSmall),
      ),
    );
  }
}

class ResultsPhase extends StatelessWidget {
  const ResultsPhase({super.key, required this.ctx});

  final PhaseContext ctx;

  @override
  Widget build(BuildContext context) {
    final s = ctx.state;
    final theme = Theme.of(context);
    final changed =
        s.leaderIds.isNotEmpty && !listEquals(s.leaderIds, ctx.leadersBefore);
    return ListView(
      padding: _pad,
      children: [
        if (changed) ...[
          FeedbackLine(
            kind: 'good',
            text: context.t('transition.leader_change', {
              'name': s.leaderIds.map(s.nameOf).join('، '),
            }),
          ),
          _gap,
        ],
        Text(
          context.t('game.results.title'),
          style: theme.textTheme.titleLarge,
        ),
        const SizedBox(height: AppSpacing.sm),
        StandingsList(ctx: ctx),
      ],
    );
  }
}

/// Teams (in team mode) then players, by place.
class StandingsList extends StatelessWidget {
  const StandingsList({super.key, required this.ctx});

  final PhaseContext ctx;

  @override
  Widget build(BuildContext context) {
    final s = ctx.state;
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (s.teams)
          for (final t in s.teamStandings)
            Card(
              child: ListTile(
                leading: CircleAvatar(child: Text('${t.place}')),
                title: Text(context.t('game.results.team', {'n': t.team})),
                trailing: Text(
                  context.t('game.results.points', {'n': t.points}),
                  style: theme.textTheme.titleMedium,
                ),
              ),
            ),
        for (final st in s.standings)
          ListTile(
            selected: st.userId == ctx.myId,
            leading: CircleAvatar(child: Text('${st.place}')),
            title: Text(
              st.userId == ctx.myId
                  ? context.t('game.you')
                  : s.nameOf(st.userId),
            ),
            subtitle: s.teams && st.team != null
                ? Text(context.t('game.results.team', {'n': st.team}))
                : null,
            trailing: Text(
              context.t('game.results.points', {'n': st.points}),
              style: theme.textTheme.titleMedium,
            ),
          ),
      ],
    );
  }
}

class FinishedPhase extends StatelessWidget {
  const FinishedPhase({super.key, required this.ctx});

  final PhaseContext ctx;

  @override
  Widget build(BuildContext context) {
    final s = ctx.state;
    final theme = Theme.of(context);
    final winners = s.winnerIds;
    final iWon = winners.contains(ctx.myId);
    final winningTeam =
        s.teams && s.teamStandings.isNotEmpty && winners.isNotEmpty
        ? s.teamStandings.first.team
        : null;
    final title = winners.isEmpty
        ? context.t('game.finished.no_winner')
        : winningTeam != null
        ? context.t('game.finished.team_won', {'n': winningTeam})
        : context.t('transition.winner', {
            'name': winners.map(s.nameOf).join('، '),
          });

    return ListView(
      padding: _pad,
      children: [
        TweenAnimationBuilder<double>(
          tween: Tween(begin: 0.3, end: 1),
          duration: _anim(context, 600),
          curve: Curves.elasticOut,
          builder: (context, v, child) =>
              Transform.scale(scale: v, child: child),
          child: Icon(
            Icons.emoji_events,
            size: 96,
            color: winners.isEmpty
                ? theme.colorScheme.outline
                : BrandColors.accent,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(
          context.t('game.finished.title'),
          textAlign: TextAlign.center,
          style: theme.textTheme.titleMedium,
        ),
        Text(
          title,
          textAlign: TextAlign.center,
          style: theme.textTheme.headlineSmall,
        ),
        if (iWon) ...[
          const SizedBox(height: AppSpacing.sm),
          FeedbackLine(kind: 'good', text: context.t('game.finished.you_won')),
        ],
        _gap,
        StandingsList(ctx: ctx),
      ],
    );
  }
}

/// Board: who is on turn, and the cell's value.
class SideBanner extends StatelessWidget {
  const SideBanner({super.key, required this.ctx, this.picking = false});

  final PhaseContext ctx;
  final bool picking;

  @override
  Widget build(BuildContext context) {
    final s = ctx.state;
    final side = s.side!;
    final mine = ctx.canAnswer;
    final who = side.team != null
        ? context.t('game.board.team_leader', {
            'n': side.team,
            'name': side.leaderName ?? '',
          })
        : (side.name ?? '');
    final String text;
    if (picking) {
      text = mine
          ? context.t('game.board.your_pick')
          : context.t('game.board.their_pick', {'name': who});
    } else if (mine) {
      text = context.t(
        side.transfer ? 'game.board.passed_to_you' : 'game.board.your_answer',
        {'n': side.points ?? 0},
      );
    } else {
      text = context.t(
        side.transfer ? 'game.board.passed_to' : 'game.board.their_answer',
        {'name': who, 'n': side.points ?? 0},
      );
    }
    return FeedbackLine(kind: mine ? 'good' : 'info', text: text);
  }
}

/// The board: a column per category, a row per level. The side on turn taps
/// an open cell; used and empty cells cannot be picked.
class BoardPhase extends StatelessWidget {
  const BoardPhase({super.key, required this.ctx});

  final PhaseContext ctx;

  @override
  Widget build(BuildContext context) {
    final s = ctx.state;
    final board = s.board;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    if (board == null) return const Center(child: CircularProgressIndicator());
    final mine = ctx.canAnswer;

    Widget cell(String categoryId, int level) {
      final c = board.cell(categoryId, level);
      final label = context.t('game.points_short', {'n': c?.points ?? 0});
      return Padding(
        padding: const EdgeInsets.all(AppSpacing.xs),
        child: SizedBox(
          height: 48,
          child: switch (c?.state) {
            'open' => FilledButton.tonal(
              onPressed: mine
                  ? () => ctx.onPick?.call(categoryId, level)
                  : null,
              child: Text(label),
            ),
            'used' => Semantics(
              label: context.t('game.board.used'),
              child: Container(
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                ),
                child: Icon(Icons.check, color: scheme.outline),
              ),
            ),
            _ => Semantics(
              label: context.t('game.board.empty'),
              child: Container(
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  border: Border.all(color: scheme.outlineVariant),
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                ),
                child: Text('—', style: TextStyle(color: scheme.outline)),
              ),
            ),
          },
        ),
      );
    }

    return ListView(
      padding: _pad,
      children: [
        if (s.side != null) SideBanner(ctx: ctx, picking: true),
        _gap,
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minWidth: MediaQuery.sizeOf(context).width - AppSpacing.lg * 2,
            ),
            child: Table(
              defaultColumnWidth: const IntrinsicColumnWidth(),
              defaultVerticalAlignment: TableCellVerticalAlignment.middle,
              children: [
                TableRow(
                  children: [
                    for (final c in board.categories)
                      Padding(
                        padding: const EdgeInsets.all(AppSpacing.xs),
                        child: SizedBox(
                          width: 88,
                          child: Text(
                            c.name,
                            textAlign: TextAlign.center,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelLarge,
                          ),
                        ),
                      ),
                  ],
                ),
                for (final l in board.levels)
                  TableRow(
                    children: [
                      for (final c in board.categories) cell(c.id, l.level),
                    ],
                  ),
              ],
            ),
          ),
        ),
        _gap,
        StandingsList(ctx: ctx),
      ],
    );
  }
}
