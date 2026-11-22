import 'package:brand/brand.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/app_state.dart';
import '../../models/game.dart';
import '../../ui/look.dart';
import '../../ui/motion.dart';
import '../../ui/pill_button.dart';
import '../../ui/tint_text.dart';
import 'game_look.dart';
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
        child: TintText(
          media.emoji ?? '',
          style: theme.textTheme.displayMedium,
        ),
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
        text: context.tc('game.question.video'),
      ),
    };
  }
}

/// A short note after tapping something that cannot be picked.
void gameNote(BuildContext context, String text) =>
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: TintText(text)));

/// One answer row or tile, shared by choices and the bluff pick: the picked
/// one is green, the rest dim once sent; removed ones are struck through.
class AnswerOption extends StatelessWidget {
  const AnswerOption({
    super.key,
    required this.index,
    required this.text,
    required this.onTap,
    this.picked = false,
    this.wrong = false,
    this.removed = false,
    this.dimmed = false,
    this.tag,
  });

  static const letters = ['أ', 'ب', 'ج', 'د', 'هـ', 'و', 'ز', 'ح'];

  final int index;
  final String text;
  final VoidCallback? onTap;
  final bool picked;

  /// Only where the verdict shows at once (the board).
  final bool wrong;
  final bool removed;
  final bool dimmed;

  /// «خدعتك».
  final String? tag;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = context.palette;
    final good = theme.extension<BrandExtras>()?.success ?? BrandColors.success;
    final fill = wrong ? theme.colorScheme.error : good;
    final mine = tag != null;
    final bg = picked
        ? fill
        : removed
        ? Colors.black.withValues(alpha: .35)
        : mine
        ? p.title.withValues(alpha: .12)
        : Colors.white.withValues(alpha: .09);
    final border = picked
        ? Color.lerp(fill, Colors.white, .35)!
        : mine
        ? p.title.withValues(alpha: .5)
        : Colors.white.withValues(alpha: .14);
    // The green is light: dark words on it keep the contrast.
    final fg = picked
        ? (wrong ? Colors.white : p.ink)
        : removed
        ? Colors.white.withValues(alpha: .6)
        : Colors.white;
    return Semantics(
      button: onTap != null,
      selected: picked,
      label: removed ? '$text · ${context.t('game.question.removed')}' : null,
      child: Pressable(
        onTap: onTap,
        child: AnimatedOpacity(
          duration: Motion.of(context, Motion.fast),
          opacity: dimmed ? .45 : 1,
          child: AnimatedContainer(
            duration: Motion.of(context, Motion.fast),
            constraints: const BoxConstraints(minHeight: 56),
            padding: const EdgeInsets.all(AppSpacing.sm),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(AppRadius.lg + 4),
              border: Border.all(color: border, width: 2),
            ),
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: fg.withValues(alpha: .14),
                    borderRadius: BorderRadius.circular(AppRadius.md),
                  ),
                  child: TintText(
                    index < letters.length ? letters[index] : '${index + 1}',
                    style: theme.textTheme.titleSmall?.copyWith(color: fg),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm + 2),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      TintText(
                        text,
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: fg,
                          decoration: removed
                              ? TextDecoration.lineThrough
                              : null,
                          decorationColor: fg,
                        ),
                      ),
                      if (mine)
                        TintText(
                          tag!,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: picked ? fg : p.title,
                          ),
                        ),
                    ],
                  ),
                ),
                if (picked)
                  Icon(
                    wrong ? Icons.cancel_rounded : Icons.check_circle_rounded,
                    color: fg,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Choices: rows lettered أ ب ج د; one tap, final (unless «محاولة ثانية»).
/// The pick turns green; right and wrong show on the reveal (the board
/// tells at once, as the turn passes).
class ChoiceInput extends StatelessWidget {
  const ChoiceInput({super.key, required this.ctx});

  final PhaseContext ctx;

  @override
  Widget build(BuildContext context) {
    final q = ctx.state.question!;
    final me = ctx.state.me ?? const GameMe();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, o) in q.options.indexed)
          Enter(
            index: i,
            child: Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: AnswerOption(
                index: i,
                text: o.text,
                picked: me.choice == o.id,
                wrong: ctx.showsVerdict && !me.correct,
                removed: o.removed,
                dimmed: me.finished && me.choice != o.id,
                onTap: me.finished || !ctx.canAnswer
                    ? null
                    : o.removed
                    ? () => gameNote(
                        context,
                        context.tc('game.question.removed_tap'),
                      )
                    : () => ctx.onAnswer(ChoiceAnswer(o.id)),
              ),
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
    this.sendLabel,
    this.stacked = false,
    this.sent,
    this.labelKey,
  });

  /// The label's text key, for its dashboard colour.
  final String? labelKey;

  /// The button's words (default «أرسل»).
  final String? sendLabel;

  /// The big button under the field (typed answers, bluff).
  final bool stacked;

  /// What was sent, shown in the locked field.
  final String? sent;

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
    final p = context.palette;
    final sent = widget.sent;
    final button = PillButton(
      expand: widget.stacked,
      height: widget.stacked ? 56 : 46,
      color: sent == null ? null : Colors.white.withValues(alpha: .18),
      label: sent != null
          ? context.tc('game.question.sent')
          : widget.sendLabel ?? context.tc('game.question.answer_send'),
      onPressed: widget.enabled ? _send : null,
    );
    final field = TextField(
      controller: _text,
      focusNode: _focus,
      enabled: widget.enabled,
      autofocus: true,
      textAlign: widget.stacked ? TextAlign.center : TextAlign.start,
      textInputAction: TextInputAction.send,
      onSubmitted: (_) => _send(),
      style: TextStyle(color: p.ink, fontWeight: FontWeight.w600),
      decoration: InputDecoration(
        hintText: sent ?? widget.label,
        hintStyle: TextStyle(
          color: sent == null && widget.labelKey != null
              ? context.textColor(widget.labelKey!) ??
                    p.ink.withValues(alpha: .6)
              : p.ink.withValues(alpha: .6),
        ),
        filled: false,
        border: InputBorder.none,
        enabledBorder: InputBorder.none,
        focusedBorder: InputBorder.none,
        disabledBorder: InputBorder.none,
      ),
    );
    final box = AnimatedContainer(
      duration: Motion.of(context, Motion.fast),
      padding: const EdgeInsetsDirectional.fromSTEB(
        AppSpacing.lg,
        AppSpacing.xs,
        AppSpacing.xs,
        AppSpacing.xs,
      ),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: widget.enabled ? 1 : .6),
        borderRadius: BorderRadius.circular(AppRadius.card),
      ),
      child: widget.stacked
          ? field
          : Row(
              children: [
                Expanded(child: field),
                button,
              ],
            ),
    );
    if (!widget.stacked) return box;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        box,
        const SizedBox(height: AppSpacing.sm),
        button,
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
      stacked: true,
      sent: me.finished ? me.lastInput : null,
      enabled: !me.finished && ctx.canAnswer,
      label: context.t('game.question.answer_hint'),
      labelKey: 'game.question.answer_hint',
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
                ? context.tc('game.turn.yours')
                : context.tc('game.turn.other', {'n': turn.team}),
          ),
          const SizedBox(height: AppSpacing.sm),
        ],
        AnswerField(
          enabled: !me.finished && myTurn && left > 0 && ctx.canAnswer,
          label: context.t('game.question.answer_hint'),
          labelKey: 'game.question.answer_hint',
          onSend: (t) async => ctx.onAnswer(TextAnswer(t)),
        ),
        const SizedBox(height: AppSpacing.sm),
        TintText(
          context.tc(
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
      (_, final FoundAnswer l) when l.text == null => context.tc(
        'game.question.taken',
        {'name': l.name ?? ''},
      ),
      (_, final FoundAnswer l) => context.tc('game.question.locked_by', {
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
            child: TintText('$position', style: theme.textTheme.titleSmall),
          ),
          Expanded(child: TintText(text, style: theme.textTheme.bodyLarge)),
          if (shown != null && points != null)
            Padding(
              padding: const EdgeInsetsDirectional.only(end: AppSpacing.sm),
              child: TintText(
                context.tc('game.points_short', {'n': points}),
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

  /// The item the hint fixed in its right place.
  int? _locked;

  @override
  void initState() {
    super.initState();
    final hint = widget.ctx.state.me?.hint;
    if (hint?['kind'] != 'item') return;
    final from = _items.indexWhere((o) => o.id == hint?['id']);
    final at = (hint?['position'] as num?)?.toInt() ?? 0;
    if (from < 0 || at < 1 || at > _items.length) return;
    _items.insert(at - 1, _items.removeAt(from));
    _locked = at - 1;
  }

  /// Moves an item; the locked one never changes place.
  void _move(int from, int to) {
    final fixed = _locked;
    if (from == fixed || from == to) return;
    final free = [..._items];
    GameOption? held;
    var at = from;
    var target = to;
    if (fixed != null) {
      held = free.removeAt(fixed);
      if (from > fixed) at--;
      // Landing on the locked row means passing it.
      if (to > fixed) {
        target--;
      } else if (to == fixed && from > fixed) {
        target--;
      }
    }
    target = target.clamp(0, free.length - 1);
    free.insert(target, free.removeAt(at));
    if (held != null) free.insert(fixed!, held);
    setState(() => _items.setAll(0, free));
  }

  /// The next place above (-1) or below (+1), passing the locked row.
  int? _next(int from, int step) {
    var to = from + step;
    if (to == _locked) to += step;
    return to < 0 || to >= _items.length ? null : to;
  }

  @override
  Widget build(BuildContext context) {
    final ctx = widget.ctx;
    final me = ctx.state.me ?? const GameMe();
    if (me.finished) {
      final byId = {for (final o in ctx.state.question!.options) o.id: o};
      final sent = [for (final id in me.order ?? const <String>[]) ?byId[id]];
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, o) in sent.indexed)
            _OrderRow(number: i + 1, text: o.text),
          const SizedBox(height: AppSpacing.sm),
          PillButton(
            color: Colors.white.withValues(alpha: .18),
            label: context.tc('game.question.sent'),
            onPressed: null,
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TintText(
          context.tc('game.question.order_tip'),
          style: Theme.of(context).textTheme.bodyMedium,
        ),
        const SizedBox(height: AppSpacing.sm),
        // Drag by the handle, or use the arrows (both work).
        ReorderableListView(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          buildDefaultDragHandles: false,
          onReorderItem: _move,
          children: [
            for (final (i, o) in _items.indexed)
              _OrderRow(
                key: ValueKey(o.id),
                number: i + 1,
                text: o.text,
                locked: i == _locked,
                trailing: i == _locked
                    ? null
                    : [
                        for (final (step, icon, tip) in const [
                          (
                            -1,
                            Icons.keyboard_arrow_up_rounded,
                            'game.question.move_up',
                          ),
                          (
                            1,
                            Icons.keyboard_arrow_down_rounded,
                            'game.question.move_down',
                          ),
                        ])
                          IconButton(
                            tooltip: context.t(tip),
                            color: Colors.white,
                            disabledColor: Colors.white24,
                            onPressed: _next(i, step) == null
                                ? null
                                : () => _move(i, _next(i, step)!),
                            icon: Icon(icon),
                          ),
                        ReorderableDragStartListener(
                          index: i,
                          child: const Padding(
                            padding: EdgeInsets.all(AppSpacing.sm),
                            child: Icon(
                              Icons.drag_indicator_rounded,
                              color: Colors.white70,
                            ),
                          ),
                        ),
                      ],
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        PillButton(
          label: context.tc('game.question.send_order'),
          onPressed: ctx.canAnswer
              ? () => ctx.onAnswer(OrderAnswer([for (final o in _items) o.id]))
              : null,
        ),
      ],
    );
  }
}

/// One item of the order question; the hinted one is gold with a lock.
class _OrderRow extends StatelessWidget {
  const _OrderRow({
    super.key,
    required this.number,
    required this.text,
    this.locked = false,
    this.trailing,
  });

  final int number;
  final String text;
  final bool locked;
  final List<Widget>? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.xs + 2),
      child: Material(
        // Opaque, so a dragged row hides the ones under it.
        color: Color.alphaBlend(
          locked
              ? p.title.withValues(alpha: .18)
              : Colors.white.withValues(alpha: .09),
          p.bg2,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          side: BorderSide(
            color: locked
                ? p.title.withValues(alpha: .6)
                : Colors.white.withValues(alpha: .14),
          ),
        ),
        child: Container(
          constraints: const BoxConstraints(minHeight: 52),
          padding: const EdgeInsetsDirectional.only(start: AppSpacing.sm),
          child: Row(
            children: [
              Container(
                width: 30,
                height: 30,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: locked ? p.title : Colors.white.withValues(alpha: .12),
                  borderRadius: BorderRadius.circular(AppRadius.sm + 1),
                ),
                child: TintText(
                  '$number',
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: locked ? p.ink : Colors.white,
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: TintText(text, style: theme.textTheme.titleSmall),
              ),
              if (locked)
                Padding(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: Icon(
                    Icons.lock_rounded,
                    color: p.title,
                    semanticLabel: context.t('game.question.locked_item'),
                  ),
                ),
              ...?trailing,
            ],
          ),
        ),
      ),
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
        text: context.tc('game.bluff.your_fake', {'text': me.fake}),
      );
    }
    return AnswerField(
      stacked: true,
      sendLabel: context.tc('game.bluff.send'),
      enabled: !me.finished && ctx.canAnswer,
      label: context.t(
        me.wroteCorrect ? 'game.bluff.write_fake' : 'game.bluff.write',
      ),
      labelKey: me.wroteCorrect ? 'game.bluff.write_fake' : 'game.bluff.write',
      onSend: (t) async => ctx.onAnswer(TextAnswer(t)),
    );
  }
}
