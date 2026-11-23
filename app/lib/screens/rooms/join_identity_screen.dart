import 'dart:async';
import 'dart:math' as math;

import 'package:brand/brand.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/app_state.dart';
import '../../models/models.dart';
import '../../ui/game_icons.dart';
import '../../ui/look.dart';
import '../../ui/motion.dart';
import '../../ui/pill_button.dart';
import '../../ui/quiz_bot.dart';
import '../../ui/tint_text.dart';
import 'room_ui.dart';
import 'waiting_room_screen.dart';

/// «من أنت؟»: the player's name and quiz-bot before entering a room. Both
/// are remembered for the next rooms. Every part, tab and option comes from
/// the dashboard; gold-only parts carry a crown.
class JoinIdentityScreen extends StatefulWidget {
  const JoinIdentityScreen({super.key, this.code, this.created = false});

  /// The room to enter; null = only save the name and bot («حسابي»).
  final String? code;

  /// The player just created this room.
  final bool created;

  @override
  State<JoinIdentityScreen> createState() => _JoinIdentityScreenState();
}

class _JoinIdentityScreenState extends State<JoinIdentityScreen> {
  late final _name = TextEditingController(
    text: context.app.account?.displayName ?? '',
  );
  late BotLook _look = _startLook();

  /// The look already saved on the server (compared on entry).
  late final BotLook _saved = _startLook();
  String _tab = 'color';
  bool _busy = false;
  String? _toast;
  Timer? _toastTimer;
  int _pop = 0;

  BotLook _startLook() {
    final cfg = context.app.config;
    final mine = BotLook.fromMap(context.app.account?.bot);
    String? pick(String kind, String? key) =>
        key ?? cfg?.setting<String>('character.default_$kind', '');
    return BotLook(
      color: pick('color', mine.color),
      face: pick('face', mine.face),
      extra: pick('extra', mine.extra),
    );
  }

  List<BotPart> _parts(String kind) => [
    for (final p in context.app.config?.botParts ?? const <BotPart>[])
      if (p.kind == kind) p,
  ];

  bool get _goldOk => context.app.account?.goldCharacters ?? false;

  @override
  void dispose() {
    _toastTimer?.cancel();
    _name.dispose();
    super.dispose();
  }

  void _say(String text) {
    setState(() => _toast = text);
    _toastTimer?.cancel();
    _toastTimer = Timer(const Duration(milliseconds: 2600), () {
      if (mounted) setState(() => _toast = null);
    });
  }

  void _choose(BotPart part) {
    if (part.gold && !_goldOk) {
      _say(context.tc('identity.gold_only', {'gold': context.goldWord}));
      return;
    }
    setState(() {
      _pop++;
      _look = switch (part.kind) {
        'color' => BotLook(
          color: part.key,
          face: _look.face,
          extra: _look.extra,
        ),
        'face' => BotLook(
          color: _look.color,
          face: part.key,
          extra: _look.extra,
        ),
        _ => BotLook(color: _look.color, face: _look.face, extra: part.key),
      };
    });
  }

  void _dice() {
    final r = math.Random();
    String? any(String kind) {
      final free = _parts(kind).where((p) => !p.gold || _goldOk).toList();
      return free.isEmpty ? null : free[r.nextInt(free.length)].key;
    }

    setState(() {
      _pop++;
      _look = BotLook(
        color: any('color'),
        face: any('face'),
        extra: any('extra'),
      );
    });
  }

  Future<void> _join() async {
    final name = _name.text.trim();
    if (name.isEmpty) return;
    final app = context.app;
    setState(() => _busy = true);
    try {
      final look = _look;
      if (look != _saved &&
          look.color != null &&
          look.face != null &&
          look.extra != null) {
        await app.backend.setMyBot(
          color: look.color!,
          face: look.face!,
          extra: look.extra!,
        );
        app.refreshAccount().ignore();
      }
      final code = widget.code;
      if (code == null) {
        if (name != app.account?.displayName) {
          await app.backend.updateProfile(displayName: name);
        }
        await app.refreshAccount();
        if (mounted) Navigator.of(context).pop();
        return;
      }
      final roomId = await app.backend.joinRoom(code, displayName: name);
      if (!mounted) return;
      await Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) =>
              WaitingRoomScreen(roomId: roomId, showShare: widget.created),
        ),
      );
    } catch (e) {
      if (mounted) showRoomError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = context.palette;
    final cfg = context.app.config;
    final maxLen = settingInt(context, 'profile.name_max_length', 16);
    final rawTabs = cfg?.settings['character.tabs'];
    final tabs = <String>[
      for (final t
          in (rawTabs is List ? rawTabs : const ['color', 'face', 'extra']))
        if (const {'color', 'face', 'extra'}.contains(t) &&
            _parts('$t').isNotEmpty)
          '$t',
    ];
    if (tabs.isNotEmpty && !tabs.contains(_tab)) _tab = tabs.first;
    final dice = cfg?.setting<bool>('character.dice', true) ?? true;
    final colorData = _parts('color')
        .where((c) => c.key == _look.color)
        .map((c) => c.data)
        .firstOrNull;
    final stageColor = GamePalette.parseColor(colorData?['main']) ?? p.accent;

    return Scaffold(
      appBar: AppBar(title: AppText('identity.who')),
      body: SafeArea(
        child: Stack(
          children: [
            Column(
              children: [
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.lg,
                      0,
                      AppSpacing.lg,
                      AppSpacing.xl,
                    ),
                    children: [
                      Center(
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            _Stage(color: stageColor, pop: _pop, look: _look),
                            if (dice)
                              PositionedDirectional(
                                bottom: 4,
                                end: -4,
                                child: Tooltip(
                                  message: context.t('identity.dice'),
                                  child: Pressable(
                                    onTap: _dice,
                                    child: Container(
                                      width: 48,
                                      height: 48,
                                      decoration: const BoxDecoration(
                                        color: Colors.white,
                                        shape: BoxShape.circle,
                                      ),
                                      child: Icon(
                                        Icons.casino_rounded,
                                        color: p.ink,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      TextField(
                        controller: _name,
                        maxLength: maxLen,
                        onChanged: (_) => setState(() {}),
                        textAlign: TextAlign.center,
                        style: theme.textTheme.titleMedium,
                        decoration: InputDecoration(
                          hintText: context.t('identity.name_hint'),
                          hintStyle: TextStyle(
                            color: context.textColor('identity.name_hint'),
                          ),
                        ),
                      ),
                      if (tabs.length > 1) ...[
                        const SizedBox(height: AppSpacing.sm),
                        SegmentedButton<String>(
                          showSelectedIcon: false,
                          segments: [
                            for (final t in tabs)
                              ButtonSegment(
                                value: t,
                                label: TintText(context.tc('identity.tab_$t')),
                              ),
                          ],
                          selected: {_tab},
                          onSelectionChanged: (s) =>
                              setState(() => _tab = s.single),
                        ),
                      ],
                      const SizedBox(height: AppSpacing.lg),
                      AnimatedSwitcher(
                        duration: Motion.reduced(context)
                            ? Duration.zero
                            : Motion.fast,
                        child: KeyedSubtree(
                          key: ValueKey(_tab),
                          child: _tab == 'color'
                              ? _ColorGrid(
                                  parts: _parts('color'),
                                  selected: _look.color,
                                  onPick: _choose,
                                )
                              : _BotGrid(
                                  parts: _parts(_tab),
                                  look: _look,
                                  kind: _tab,
                                  onPick: _choose,
                                ),
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.xl,
                    AppSpacing.sm,
                    AppSpacing.xl,
                    AppSpacing.lg,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AppText(
                        'identity.saved_hint',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: p.sub,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      PillButton(
                        label: context.tc(
                          widget.code == null
                              ? 'identity.save'
                              : 'identity.enter',
                        ),
                        onPressed: _busy || _name.text.trim().isEmpty
                            ? null
                            : _join,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (_toast != null)
              Positioned(
                left: AppSpacing.xl,
                right: AppSpacing.xl,
                bottom: 120,
                child: Semantics(
                  liveRegion: true,
                  child: Container(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(AppRadius.lg + 4),
                    ),
                    child: TintText(
                      _toast!,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: p.ink,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// The round stage in the bot's colour; the bot bobs gently and pops on
/// every change.
class _Stage extends StatefulWidget {
  const _Stage({required this.color, required this.pop, required this.look});

  final Color color;
  final int pop;
  final BotLook look;

  @override
  State<_Stage> createState() => _StageState();
}

class _StageState extends State<_Stage> with SingleTickerProviderStateMixin {
  late final AnimationController _bob = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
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
    final reduced = Motion.reduced(context);
    return TweenAnimationBuilder<double>(
      key: ValueKey(widget.pop),
      tween: Tween(begin: reduced ? 1 : .92, end: 1),
      duration: Motion.verySlow,
      curve: Motion.bounce,
      builder: (_, s, child) => Transform.scale(scale: s, child: child),
      child: AnimatedContainer(
        duration: Motion.fast,
        width: 200,
        height: 200,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            colors: [
              Color.lerp(widget.color, Colors.white, .25)!,
              widget.color,
            ],
          ),
          boxShadow: [
            BoxShadow(
              color: widget.color.withValues(alpha: .5),
              blurRadius: 40,
              spreadRadius: -10,
            ),
          ],
        ),
        child: AnimatedBuilder(
          animation: _bob,
          builder: (_, child) => Transform.translate(
            offset: Offset(0, -6 * Curves.easeInOut.transform(_bob.value)),
            child: child,
          ),
          child: Center(child: QuizBot(look: widget.look, size: 150)),
        ),
      ),
    );
  }
}

class _GoldMark extends StatelessWidget {
  const _GoldMark();

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(2),
    decoration: BoxDecoration(
      color: context.palette.gold,
      shape: BoxShape.circle,
    ),
    child: Icon(
      GameIcons.of(
        context.app.config?.setting<String>('brand.gold_icon', 'crown'),
      ),
      size: 14,
      color: context.palette.ink,
    ),
  );
}

class _ColorGrid extends StatelessWidget {
  const _ColorGrid({
    required this.parts,
    required this.selected,
    required this.onPick,
  });

  final List<BotPart> parts;
  final String? selected;
  final ValueChanged<BotPart> onPick;

  @override
  Widget build(BuildContext context) => Wrap(
    alignment: WrapAlignment.center,
    spacing: AppSpacing.md,
    runSpacing: AppSpacing.md,
    children: [
      for (final c in parts)
        Semantics(
          button: true,
          selected: c.key == selected,
          label: c.name,
          child: Pressable(
            onTap: () => onPick(c),
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                AnimatedContainer(
                  duration: Motion.quick,
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color:
                        GamePalette.parseColor(c.data['main']) ?? Colors.grey,
                    border: Border.all(
                      color: c.key == selected
                          ? Colors.white
                          : Colors.transparent,
                      width: 3.5,
                    ),
                  ),
                ),
                if (c.gold)
                  const PositionedDirectional(
                    top: -4,
                    end: -4,
                    child: _GoldMark(),
                  ),
              ],
            ),
          ),
        ),
    ],
  );
}

class _BotGrid extends StatelessWidget {
  const _BotGrid({
    required this.parts,
    required this.look,
    required this.kind,
    required this.onPick,
  });

  final List<BotPart> parts;
  final BotLook look;
  final String kind;
  final ValueChanged<BotPart> onPick;

  @override
  Widget build(BuildContext context) {
    final selected = kind == 'face' ? look.face : look.extra;
    return GridView.count(
      crossAxisCount: 4,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: AppSpacing.sm,
      crossAxisSpacing: AppSpacing.sm,
      children: [
        for (final part in parts)
          Semantics(
            button: true,
            selected: part.key == selected,
            label: part.name,
            child: Pressable(
              onTap: () => onPick(part),
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  AnimatedContainer(
                    duration: Motion.quick,
                    padding: const EdgeInsets.all(AppSpacing.xs),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(
                        alpha: part.key == selected ? .22 : .07,
                      ),
                      borderRadius: BorderRadius.circular(AppRadius.lg),
                      border: Border.all(
                        color: part.key == selected
                            ? Colors.white
                            : Colors.transparent,
                        width: 2,
                      ),
                    ),
                    child: Center(
                      child: QuizBot(
                        size: 60,
                        look: kind == 'face'
                            ? BotLook(
                                color: look.color,
                                face: part.key,
                                extra: look.extra,
                              )
                            : BotLook(
                                color: look.color,
                                face: look.face,
                                extra: part.key,
                              ),
                      ),
                    ),
                  ),
                  if (part.gold)
                    const PositionedDirectional(
                      top: -4,
                      end: -4,
                      child: _GoldMark(),
                    ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
