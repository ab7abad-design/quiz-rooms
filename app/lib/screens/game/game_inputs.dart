import 'package:brand/brand.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/app_state.dart';
import '../../models/game.dart';
import 'game_widgets.dart';

/// Picture, emoji or video of a question.
class QuestionMediaView extends StatelessWidget {
  const QuestionMediaView({super.key, required this.media, required this.url});

  final QuestionMedia media;
  final String Function(String path) url;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return switch (media.kind) {
      'emoji' => Center(
        child: Text(media.emoji ?? '', style: theme.textTheme.displayMedium),
      ),
      'image' when media.path != null => ClipRRect(
        borderRadius: BorderRadius.circular(AppRadius.md),
        child: AspectRatio(
          aspectRatio: 4 / 3,
          child: Image.network(
            url(media.path!),
            fit: BoxFit.contain,
            semanticLabel: context.t('game.question.image'),
            errorBuilder: (_, _, _) => const Icon(Icons.broken_image),
          ),
        ),
      ),
      _ => GameMessage(
        icon: Icons.movie,
        text: context.t('game.question.video'),
      ),
    };
  }
}

/// Choices: one tap, final (unless «محاولة ثانية»).
class ChoiceInput extends StatelessWidget {
  const ChoiceInput({super.key, required this.ctx});

  final PhaseContext ctx;

  @override
  Widget build(BuildContext context) {
    final q = ctx.state.question!;
    final me = ctx.state.me ?? const GameMe();
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final o in q.options)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: me.choice == o.id
                ? FilledButton.icon(
                    onPressed: null,
                    style: FilledButton.styleFrom(
                      disabledBackgroundColor:
                          (me.correct ? BrandColors.success : scheme.error)
                              .withValues(alpha: 0.85),
                      disabledForegroundColor: scheme.onError,
                      minimumSize: const Size.fromHeight(56),
                    ),
                    icon: Icon(me.correct ? Icons.check : Icons.close),
                    label: Text(o.text),
                  )
                : OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(56),
                    ),
                    onPressed: me.finished || !ctx.canAnswer
                        ? null
                        : () => ctx.onAnswer(ChoiceAnswer(o.id)),
                    child: Text(o.text),
                  ),
          ),
      ],
    );
  }
}

/// One text box with a send button (typed answers, top ten, bluff fakes).
class AnswerField extends StatefulWidget {
  const AnswerField({
    super.key,
    required this.enabled,
    required this.label,
    required this.onSend,
  });

  final bool enabled;
  final String label;
  final Future<void> Function(String text) onSend;

  @override
  State<AnswerField> createState() => _AnswerFieldState();
}

class _AnswerFieldState extends State<AnswerField> {
  final _text = TextEditingController();
  final _focus = FocusNode();

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final t = _text.text.trim();
    if (t.isEmpty || !widget.enabled) return;
    _text.clear();
    await widget.onSend(t);
    if (mounted && widget.enabled) _focus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: TextField(
            controller: _text,
            focusNode: _focus,
            enabled: widget.enabled,
            autofocus: true,
            textInputAction: TextInputAction.send,
            onSubmitted: (_) => _send(),
            decoration: InputDecoration(labelText: widget.label),
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        IconButton.filled(
          tooltip: context.t('game.question.send'),
          onPressed: widget.enabled ? _send : null,
          icon: const Icon(Icons.send),
        ),
      ],
    );
  }
}

class TypedInput extends StatelessWidget {
  const TypedInput({super.key, required this.ctx});

  final PhaseContext ctx;

  @override
  Widget build(BuildContext context) {
    final me = ctx.state.me ?? const GameMe();
    return AnswerField(
      enabled: !me.finished && ctx.canAnswer,
      label: context.t('game.question.answer_hint'),
      onSend: (t) async => ctx.onAnswer(TextAnswer(t)),
    );
  }
}

/// Top ten: the ten slots (mine, taken by others with name and points,
/// still hidden), whose turn it is in team play, and the answer box.
class TopTenInput extends StatelessWidget {
  const TopTenInput({super.key, required this.ctx});

  final PhaseContext ctx;

  @override
  Widget build(BuildContext context) {
    final s = ctx.state;
    final q = s.question!;
    final me = s.me ?? const GameMe();
    final theme = Theme.of(context);
    final turn = s.turn;
    final myTeam = s.player(ctx.myId)?.team;
    final myTurn = turn == null || turn.team == myTeam;
    final left = turn != null
        ? turn.attemptsLeft
        : (s.rule?.topTenAttempts ?? 3) - me.attempts;
    final points = s.rule?.rankPointsFor(teams: s.teams) ?? const <int>[];
    final mine = {for (final f in me.found) f.position: f};
    final locked = {for (final f in s.locked) f.position: f};
    final count = q.answerCount == 0 ? 10 : q.answerCount;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (turn != null) ...[
          FeedbackLine(
            kind: myTurn ? 'good' : 'info',
            text: myTurn
                ? context.t('game.turn.yours')
                : context.t('game.turn.other', {'n': turn.team}),
          ),
          const SizedBox(height: AppSpacing.sm),
        ],
        AnswerField(
          enabled: !me.finished && myTurn && left > 0 && ctx.canAnswer,
          label: context.t('game.question.answer_hint'),
          onSend: (t) async => ctx.onAnswer(TextAnswer(t)),
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(
          context.t(
            turn != null
                ? 'game.turn.attempts_left'
                : 'game.question.attempts_left',
            {'n': left < 0 ? 0 : left},
          ),
          style: theme.textTheme.labelLarge,
        ),
        const SizedBox(height: AppSpacing.sm),
        for (var p = 1; p <= count; p++)
          _Slot(
            position: p,
            points: p <= points.length ? points[p - 1] : null,
            mine: mine[p],
            locked: mine[p] == null ? locked[p] : null,
          ),
      ],
    );
  }
}

class _Slot extends StatelessWidget {
  const _Slot({required this.position, this.points, this.mine, this.locked});

  final int position;
  final int? points;
  final FoundAnswer? mine;
  final FoundAnswer? locked;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final shown = mine ?? locked;
    final color = mine != null
        ? BrandColors.success
        : locked != null
        ? scheme.outline
        : scheme.surfaceContainerHighest;
    final text = switch ((mine, locked)) {
      (final FoundAnswer m, _) => m.text ?? '',
      (_, final FoundAnswer l) when l.text == null => context.t(
        'game.question.taken',
        {'name': l.name ?? ''},
      ),
      (_, final FoundAnswer l) => context.t('game.question.locked_by', {
        'text': l.text,
        'name': l.name ?? '',
      }),
      _ => '',
    };
    return AnimatedContainer(
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 300),
      margin: const EdgeInsets.only(bottom: AppSpacing.xs),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: shown == null ? 1 : 0.15),
        borderRadius: BorderRadius.circular(AppRadius.sm),
      ),
      child: Row(
        children: [
          SizedBox(
            width: AppSpacing.xl,
            child: Text('$position', style: theme.textTheme.titleSmall),
          ),
          Expanded(child: Text(text, style: theme.textTheme.bodyLarge)),
          if (shown != null && points != null)
            Padding(
              padding: const EdgeInsetsDirectional.only(end: AppSpacing.sm),
              child: Text(
                context.t('game.points_short', {'n': points}),
                style: theme.textTheme.titleSmall,
              ),
            ),
          if (mine != null) const Icon(Icons.check, color: BrandColors.success),
          if (locked != null) Icon(Icons.lock, color: scheme.outline),
        ],
      ),
    );
  }
}

/// Order: drag to arrange, then confirm once.
class OrderInput extends StatefulWidget {
  const OrderInput({super.key, required this.ctx});

  final PhaseContext ctx;

  @override
  State<OrderInput> createState() => _OrderInputState();
}

class _OrderInputState extends State<OrderInput> {
  late final List<GameOption> _items = [...widget.ctx.state.question!.options];

  @override
  Widget build(BuildContext context) {
    final me = widget.ctx.state.me ?? const GameMe();
    final theme = Theme.of(context);
    if (me.finished) {
      final byId = {
        for (final o in widget.ctx.state.question!.options) o.id: o,
      };
      final sent = [for (final id in me.order ?? const <String>[]) ?byId[id]];
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, o) in sent.indexed)
            ListTile(
              dense: true,
              leading: CircleAvatar(child: Text('${i + 1}')),
              title: Text(o.text),
            ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          context.t('game.question.order_help'),
          style: theme.textTheme.bodyMedium,
        ),
        const SizedBox(height: AppSpacing.sm),
        ReorderableListView(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          buildDefaultDragHandles: true,
          onReorderItem: (from, to) => setState(() {
            _items.insert(to, _items.removeAt(from));
          }),
          children: [
            for (final (i, o) in _items.indexed)
              Card(
                key: ValueKey(o.id),
                margin: const EdgeInsets.only(bottom: AppSpacing.xs),
                child: ListTile(
                  leading: CircleAvatar(child: Text('${i + 1}')),
                  title: Text(o.text),
                  trailing: const Icon(Icons.drag_handle),
                ),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        FilledButton.icon(
          onPressed: widget.ctx.canAnswer
              ? () => widget.ctx.onAnswer(
                  OrderAnswer([for (final o in _items) o.id]),
                )
              : null,
          icon: const Icon(Icons.done_all),
          label: Text(context.t('game.question.confirm_order')),
        ),
      ],
    );
  }
}

/// Bluff, stage 1: write a convincing fake answer.
class BluffWriteInput extends StatelessWidget {
  const BluffWriteInput({super.key, required this.ctx});

  final PhaseContext ctx;

  @override
  Widget build(BuildContext context) {
    final me = ctx.state.me ?? const GameMe();
    if (me.fake != null) {
      return FeedbackLine(
        kind: 'info',
        text: context.t('game.bluff.your_fake', {'text': me.fake}),
      );
    }
    return AnswerField(
      enabled: !me.finished && ctx.canAnswer,
      label: context.t(
        me.wroteCorrect ? 'game.bluff.write_fake' : 'game.bluff.write',
      ),
      onSend: (t) async => ctx.onAnswer(TextAnswer(t)),
    );
  }
}
